package com.oxwald.player

import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Binder
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Parcel
import android.os.ParcelFileDescriptor
import android.os.Parcelable
import android.os.Process
import com.ryanheise.just_audio.OxwaldPcmTap
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedOutputStream
import java.io.DataOutputStream
import java.io.IOException
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/** Local, signed OxwaldAudio clients can consume Player PCM without capturing other apps. */
class OxwaldAudioSourceService : Service() {
    private val devices = object : AudioDeviceCallback() {
        override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) {
            if (routeId > 0 && removed.any { it.id == routeId }) stopRemoteRoute()
        }
    }

    override fun onCreate() {
        super.onCreate()
        getSystemService(AudioManager::class.java).registerAudioDeviceCallback(devices, main)
    }

    override fun onDestroy() {
        getSystemService(AudioManager::class.java).unregisterAudioDeviceCallback(devices)
        disconnect()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = if (intent?.action == ACTION) endpoint else null

    override fun onUnbind(intent: Intent?): Boolean {
        disconnect()
        return false
    }

    private fun enforcePeer() {
        val caller = Binder.getCallingUid()
        val signed = packageManager.checkSignatures(Process.myUid(), caller) == PackageManager.SIGNATURE_MATCH
        val audio = packageManager.getPackagesForUid(caller)?.any(peerPackages::contains) == true
        if (!signed || !audio) throw SecurityException("OxwaldAudio signing identity required")
    }

    private val endpoint = object : Binder() {
        override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
            if (code == INTERFACE_TRANSACTION) {
                reply?.writeString(DESCRIPTOR)
                return true
            }
            if (code !in OPEN_STREAM..VERSION || reply == null) return super.onTransact(code, data, reply, flags)
            enforcePeer()
            data.enforceInterface(DESCRIPTOR)
            when (code) {
                OPEN_STREAM -> {
                    val token = data.readStrongBinder() ?: throw IllegalArgumentException("Client binder required")
                    val reader = openStream(token)
                    reply.writeNoException()
                    reply.writeTypedObject(reader, Parcelable.PARCELABLE_WRITE_RETURN_VALUE)
                }
                COMMAND -> {
                    val success = command(data.readString(), data.readInt())
                    reply.writeNoException()
                    reply.writeInt(if (success) 1 else 0)
                }
                VERSION -> {
                    reply.writeNoException()
                    reply.writeInt(1)
                }
            }
            return true
        }
    }

    private class PcmStream(val ownerUid: Int, val token: IBinder, val writer: ParcelFileDescriptor) :
        OxwaldPcmTap.Consumer, IBinder.DeathRecipient {
        private val frames = ArrayBlockingQueue<Frame>(8)
        private val closed = AtomicBoolean(false)
        private val worker = Thread(::write, "oxwald-audio-pcm").apply { isDaemon = true }

        fun start() = worker.start()

        override fun frame(timeNs: Long, rate: Int, channels: Int, encoding: Int, epoch: Int, start: Long, pcm: ByteArray) {
            if (closed.get()) return
            val frame = Frame(timeNs, rate, channels, encoding, epoch, start, pcm)
            if (!frames.offer(frame)) {
                frames.poll()
                frames.offer(frame)
            }
        }

        private fun write() {
            try {
                DataOutputStream(BufferedOutputStream(ParcelFileDescriptor.AutoCloseOutputStream(writer))).use { out ->
                    out.writeInt(PCM_MAGIC)
                    out.flush()
                    while (!closed.get()) {
                        val frame = frames.poll(1, TimeUnit.SECONDS) ?: continue
                        out.writeInt(frame.pcm.size)
                        out.writeLong(frame.timeNs + delayMs * 1_000_000L)
                        out.writeInt(frame.rate)
                        out.writeInt(frame.channels)
                        out.writeInt(frame.encoding)
                        out.writeInt(frame.epoch)
                        out.writeLong(frame.start)
                        out.write(frame.pcm)
                        out.flush()
                    }
                }
            } catch (_: IOException) {
                // A disconnected receiver must never block the playback thread.
            } catch (_: InterruptedException) {
                // Revoked or signed out.
            } finally {
                disconnect(this)
            }
        }

        override fun binderDied() = disconnect(this)

        fun close() {
            if (!closed.compareAndSet(false, true)) return
            OxwaldPcmTap.unsubscribe(this)
            runCatching { token.unlinkToDeath(this, 0) }
            runCatching { writer.close() }
            worker.interrupt()
            frames.clear()
        }
    }

    private data class Frame(
        val timeNs: Long, val rate: Int, val channels: Int, val encoding: Int, val epoch: Int, val start: Long,
        val pcm: ByteArray,
    )

    companion object {
        const val ACTION = "com.oxwald.player.audio.BIND_SOURCE"
        private const val DESCRIPTOR = "com.oxwald.player.audio.IPcmSourceV1"
        private const val OPEN_STREAM = IBinder.FIRST_CALL_TRANSACTION
        private const val COMMAND = OPEN_STREAM + 1
        private const val VERSION = OPEN_STREAM + 2
        private const val PCM_MAGIC = 0x4f585031 // OXP1
        private val peerPackages = setOf("com.oxwald.audio", "ru.oxwald.audio", "com.oxwald.audio.debug")
        private val main = Handler(Looper.getMainLooper())
        private val mutex = Any()
        private var stream: PcmStream? = null
        private var channel: MethodChannel? = null
        private var routeId = 0
        private var routeEpoch = 0
        @Volatile private var delayMs = 0
        @Volatile private var authorized = false

        fun attach(bridge: MethodChannel) {
            channel = bridge
        }

        fun detach(bridge: MethodChannel) {
            if (bridge != channel) return
            setAuthorized(false)
            channel = null
        }

        fun setAuthorized(value: Boolean) {
            if (value == authorized) return
            authorized = value
            if (!value) {
                disconnect()
            } else if (synchronized(mutex) { stream == null }) {
                stopRemoteRoute()
            }
        }

        private fun openStream(token: IBinder): ParcelFileDescriptor? = synchronized(mutex) {
            if (!authorized || stream != null) return null
            val (reader, writer) = ParcelFileDescriptor.createReliablePipe()
            val candidate = PcmStream(Binder.getCallingUid(), token, writer)
            try {
                token.linkToDeath(candidate, 0)
                check(OxwaldPcmTap.subscribe(candidate)) { "A PCM stream is already running" }
                stream = candidate
                candidate.start()
                reader
            } catch (e: Exception) {
                candidate.close()
                reader.close()
                throw e
            }
        }

        private fun disconnect(expected: PcmStream? = null) {
            val detached = synchronized(mutex) {
                val old = stream
                if (expected != null && expected !== old) return
                stream = null
                delayMs = 0
                old
            }
            detached?.close()
            main.post {
                if (synchronized(mutex) { stream == null }) stopRemoteRoute()
            }
        }

        private fun stopRemoteRoute() {
            if (routeId != 0) {
                val epoch = ++routeEpoch
                if (OxwaldPcmTap.selectRoute(-1)) routeId = -1
                channel?.invokeMethod("audioPlayback", false, object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        // Keep the output muted if the playback engine has not stopped yet.
                        if (result == true && epoch == routeEpoch && OxwaldPcmTap.selectRoute(0)) routeId = 0
                    }
                    override fun error(code: String, message: String?, details: Any?) = Unit
                    override fun notImplemented() = Unit
                })
            }
        }

        private fun command(name: String?, value: Int): Boolean {
            val owner = Binder.getCallingUid()
            if (!authorized || synchronized(mutex) { stream?.ownerUid != owner }) return false
            val completed = CountDownLatch(1)
            val accepted = AtomicBoolean(false)
            fun finish(ok: Boolean) {
                accepted.set(ok)
                completed.countDown()
            }
            main.post {
                if (!authorized || synchronized(mutex) { stream?.ownerUid != owner } || completed.count == 0L) {
                    finish(false)
                    return@post
                }
                when (name) {
                    "pause", "resume" -> {
                        val bridge = channel
                        if (bridge == null) finish(false) else bridge.invokeMethod(
                            "audioPlayback", name == "resume", object : MethodChannel.Result {
                                override fun success(result: Any?) = finish(result == true)
                                override fun error(code: String, message: String?, details: Any?) = finish(false)
                                override fun notImplemented() = finish(false)
                            },
                        )
                    }
                    "set_output_route" -> {
                        val selected = OxwaldPcmTap.selectRoute(value)
                        if (selected) {
                            routeId = value
                            routeEpoch++
                        }
                        finish(selected)
                    }
                    "apply_av_delay_ms" -> {
                        if (value in 0..5000) delayMs = value
                        finish(value in 0..5000)
                    }
                    else -> finish(false)
                }
            }
            if (completed.await(5, TimeUnit.SECONDS)) return accepted.get()
            completed.countDown()
            return false
        }
    }
}
