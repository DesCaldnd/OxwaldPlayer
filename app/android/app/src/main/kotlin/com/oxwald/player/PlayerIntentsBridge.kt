package com.oxwald.player

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.DigestInputStream
import java.security.MessageDigest
import java.util.ArrayDeque
import java.util.Locale
import java.util.UUID
import java.util.concurrent.Executors

/** Buffers ACTION_VIEW until the signed-in Dart app has mounted. */
internal class PlayerIntentsBridge(context: Context, messenger: BinaryMessenger) {
    private val app = context.applicationContext
    private val channel = MethodChannel(messenger, "com.oxwald.player/integrations")
    private val pending = ArrayDeque<Uri>()
    private val offeredContent = LinkedHashMap<String, Uri>()
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var authorized = false

    init {
        OxwaldAudioSourceService.attach(channel)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setAuthorized" -> {
                    authorized = call.arguments == true
                    if (!authorized) offeredContent.clear()
                    OxwaldAudioSourceService.setAuthorized(authorized)
                    result.success(null)
                }
                "takePending" -> takePending(result)
                "copyAudio" -> copyApprovedAudio(call.arguments as? String, result)
                else -> result.notImplemented()
            }
        }
    }

    fun receive(intent: Intent?): Boolean {
        if (intent?.action != Intent.ACTION_VIEW) return false
        val uri = intent.data ?: return false
        if (uri.scheme != "oxwald-player" && uri.scheme != "content") return false
        if (uri.scheme == "content" && intent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION == 0) return false
        if (pending.size >= 16) pending.removeFirst()
        pending.addLast(uri)
        channel.invokeMethod("incoming", null)
        return true
    }

    private fun takePending(result: MethodChannel.Result) {
        if (!authorized || pending.isEmpty()) return result.success(emptyList<Any>())
        val batch = pending.toList()
        pending.clear()
        val actions = batch.mapNotNull { uri ->
            when (uri.scheme) {
                "oxwald-player" -> mapOf("link" to uri.toString())
                "content" -> {
                    if (offeredContent.size >= 16) offeredContent.remove(offeredContent.keys.first())
                    val token = UUID.randomUUID().toString()
                    offeredContent[token] = uri
                    mapOf("content" to token)
                }
                else -> null
            }
        }
        result.success(actions)
    }

    private fun copyApprovedAudio(token: String?, result: MethodChannel.Result) {
        val uri = if (authorized) offeredContent.remove(token) else null
        if (uri == null) return result.success(null)
        io.execute {
            val file = runCatching { copyAudio(uri) }.getOrNull()
            main.post { result.success(if (authorized) file?.path else null) }
        }
    }

    private fun copyAudio(uri: Uri): File? {
        val resolver = app.contentResolver
        val displayName = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }.orEmpty()
        val ext = displayName.substringAfterLast('.', "").lowercase(Locale.ROOT).ifEmpty {
            MimeTypeMap.getSingleton().getExtensionFromMimeType(resolver.getType(uri)).orEmpty()
        }
        if (ext !in audioExtensions) return null
        val storage = app.getExternalFilesDir(Environment.DIRECTORY_MUSIC) ?: app.filesDir
        val directory = File(storage, "Imports").apply { mkdirs() }
        val temp = File.createTempFile("audio-", ".part", directory)
        try {
            val digest = MessageDigest.getInstance("SHA-256")
            val input = resolver.openInputStream(uri) ?: return null
            DigestInputStream(input, digest).use { source ->
                temp.outputStream().use { source.copyTo(it) }
            }
            val key = digest.digest().joinToString("") { "%02x".format(it) }
            val name = displayName.substringBeforeLast('.').replace(Regex("[^\\p{L}\\p{N} _.-]"), "_")
                .take(100).trim(' ', '.').ifEmpty { "Audio" }
            val file = File(directory, "$name-${key.take(24)}.$ext")
            check(file.exists() || temp.renameTo(file)) { "Unable to save imported audio" }
            return file
        } finally {
            temp.delete()
        }
    }

    fun close() {
        authorized = false
        OxwaldAudioSourceService.detach(channel)
        channel.setMethodCallHandler(null)
        io.shutdown()
    }

    private companion object {
        val audioExtensions = setOf("mp3", "flac", "m4b", "opus", "ogg", "wav", "m4a", "aac")
    }
}
