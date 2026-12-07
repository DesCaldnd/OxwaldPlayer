package com.oxwald.player

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class PlayerUpdateFileProvider : FileProvider()

internal class PlayerUpdateInstaller(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.oxwald.player/update")
    private val digestPattern = Regex("[0-9a-f]{64}")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "install") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val build = call.argument<Number>("build")?.toLong()
            val version = call.argument<String>("version")
            val signer = call.argument<String>("signer")
            val opened = build != null && version != null && signer != null &&
                runCatching { install(build, version, signer) }.getOrDefault(false)
            result.success(opened)
        }
    }

    @Suppress("DEPRECATION")
    private fun install(build: Long, version: String, signer: String): Boolean {
        if (!digestPattern.matches(signer)) return false
        val apk = File(activity.cacheDir, "player-update/OxwaldPlayer-android.apk")
        if (!apk.isFile || apk.length() <= 0L) return false
        val packages = activity.packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }
        val archive = packages.getPackageArchiveInfo(apk.absolutePath, flags) ?: return false
        val installed = packages.getPackageInfo(activity.packageName, flags)
        if (archive.packageName != activity.packageName || archive.versionName != version ||
            buildNumber(archive) != build || buildNumber(installed) >= build ||
            certificate(archive) != signer || certificate(installed) != signer
        ) return false
        if (!packages.canRequestPackageInstalls()) {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.fromParts("package", activity.packageName, null)))
            return false
        }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.player-update", apk)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        activity.startActivity(intent)
        return true
    }

    @Suppress("DEPRECATION")
    private fun buildNumber(pkg: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) pkg.longVersionCode else pkg.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun certificate(pkg: PackageInfo): String? {
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            pkg.signingInfo?.apkContentsSigners
        } else {
            pkg.signatures
        }
        val signature = signatures?.singleOrNull() ?: return null
        return MessageDigest.getInstance("SHA-256").digest(signature.toByteArray()).joinToString("") { "%02x".format(it) }
    }

    fun close() = channel.setMethodCallHandler(null)
}
