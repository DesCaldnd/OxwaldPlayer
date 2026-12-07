package com.oxwald.platform

import android.os.Handler
import android.os.Looper
import com.oxwald.platform.equalizer.EqualizerController
import com.oxwald.platform.location.LocationController
import com.oxwald.platform.media.MediaConsent
import com.oxwald.platform.media.MediaFileOps
import com.oxwald.platform.media.MediaStoreRows
import com.oxwald.platform.media.MediaStoreSource
import com.oxwald.platform.pcm.PcmDecoder
import com.oxwald.platform.pcm.PcmErrors
import com.oxwald.platform.pcm.PcmOptions
import com.oxwald.platform.permissions.StoragePermissions
import com.oxwald.platform.tags.CoverSizing
import com.oxwald.platform.tags.TagEdit
import com.oxwald.platform.tags.TagReaderService
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Channels:
 *  - MethodChannel `oxwald/audio_focus`: configure({behavior, duckLevel}), request() → granted|delayed|failed,
 *    abandon(), setPlaying({playing}).
 *  - EventChannel `oxwald/audio_focus/events`: {type: pause|resume|duck|unduck|noisy, reason, level?}.
 *  - EventChannel `oxwald/output_device`: {kind, id, name}; the current device is sent on listen.
 *  - MethodChannel `oxwald/media_store`: queryAudio({afterId, pageSize}) → {rows: [entry], lastId, hasMore}.
 *  - EventChannel `oxwald/media_store/changes`: null per ContentObserver change of the audio collection.
 *  - MethodChannel `oxwald/permissions`: status() / request({notifications}) →
 *    {audio, notifications, manageAllFiles};
 *    openManageAllFilesSettings() / openAppSettings() → bool.
 *  - MethodChannel `oxwald/location`: status() / request() → permission state (granted when coarse or fine is granted;
 *    both are requested together; never background); lastKnown() → {lat, lon, accuracy?, timeMs, speed?} | null;
 *    setPlaying({playing, car}); countryIso() → "RU" | null (network → SIM → locale, offline).
 *  - EventChannel `oxwald/location/fixes`: fixes in the same shape; updates (PASSIVE + NETWORK providers, 15 min /
 *    500 m, 90 s / 100 m in road mode while playing and moving; GPS in road mode with precise permission) run only while it is listened to.
 *  - MethodChannel `oxwald/tags`: readTags({paths}) → [{path, tags} | {path, error}]; extractCover({path, maxPx}) →
 *    cached JPEG path or null; clearCoverCache() → deleted count.
 *  - MethodChannel `oxwald/pcm`: decode({path, startMs, durationMs}) → {pcm: little-endian float32 bytes, sampleRate,
 *    channels}; errors: bad_args | not_found | unsupported | timeout | decode_failed.
 *  - MethodChannel `oxwald/media_files`: writeTags({edits: [{path, fields, cover?, removeCover?}]}) and
 *    deleteFiles({paths}) → [{path, ok, code?, error?}] (one consent dialog per call on API 30+; errors: no_activity |
 *    busy | consent_failed | bad_args); resolveUris({paths}) → {path: contentUri};
 *    saveDownloadedAudio({sourcePath, relativeDir, fileName, mimeType?}) → saved path or content URI.
 *  - MethodChannel `oxwald/equalizer`: isAvailable() → bool, attach({sessionId}), detach(), deviceBandFrequencies() →
 *    [Hz], apply({frequenciesHz, gainsDb, preampDb}), setEnabled({enabled}) (§5.4).
 */
class OxwaldPlatformPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    private lateinit var focusMethods: MethodChannel
    private lateinit var focusEvents: EventChannel
    private lateinit var outputEvents: EventChannel

    private var focus: AudioFocusController? = null
    private var output: OutputDeviceMonitor? = null
    private var focusSink: EventChannel.EventSink? = null
    private var outputSink: EventChannel.EventSink? = null

    private lateinit var mediaMethods: MethodChannel
    private lateinit var mediaEvents: EventChannel
    private lateinit var permissionMethods: MethodChannel
    private lateinit var tagMethods: MethodChannel
    private lateinit var locationMethods: MethodChannel
    private lateinit var locationEvents: EventChannel
    private var location: LocationController? = null
    private var mediaStore: MediaStoreSource? = null
    private var permissions: StoragePermissions? = null
    private var tags: TagReaderService? = null
    private lateinit var pcmMethods: MethodChannel
    private lateinit var fileMethods: MethodChannel
    private var pcm: PcmDecoder? = null
    private lateinit var equalizerMethods: MethodChannel
    private var equalizer: EqualizerController? = null
    private val consent = MediaConsent()
    private var fileOps: MediaFileOps? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var io: ExecutorService? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        val messenger = binding.binaryMessenger

        focus = AudioFocusController(context) { action -> focusSink?.success(action.toMap()) }.also { it.start() }

        focusMethods = MethodChannel(messenger, FOCUS_METHODS).also { it.setMethodCallHandler(this) }
        focusEvents = EventChannel(messenger, FOCUS_EVENTS).also {
            it.setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    focusSink = events
                }

                override fun onCancel(arguments: Any?) {
                    focusSink = null
                }
            })
        }

        val monitor = OutputDeviceMonitor(context) { device -> outputSink?.success(device.toMap()) }
        output = monitor
        outputEvents = EventChannel(messenger, OUTPUT_EVENTS).also {
            it.setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    outputSink = events
                    monitor.start() // emits the current device immediately
                }

                override fun onCancel(arguments: Any?) {
                    monitor.stop()
                    outputSink = null
                }
            })
        }

        val store = MediaStoreSource(context.contentResolver)
        mediaStore = store
        io = Executors.newSingleThreadExecutor { r -> Thread(r, "oxwald-media-store").apply { isDaemon = true } }
        mediaMethods = MethodChannel(messenger, MEDIA_METHODS).also { it.setMethodCallHandler(::onMediaCall) }
        mediaEvents = EventChannel(messenger, MEDIA_EVENTS).also {
            it.setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    store.startWatching { events.success(null) }
                }

                override fun onCancel(arguments: Any?) = store.stopWatching()
            })
        }
        permissions = StoragePermissions(context)
        permissionMethods = MethodChannel(messenger, PERMISSION_METHODS)
            .also { it.setMethodCallHandler(::onPermissionCall) }
        val loc = LocationController(context)
        location = loc
        locationMethods = MethodChannel(messenger, LOCATION_METHODS).also { it.setMethodCallHandler(::onLocationCall) }
        locationEvents = EventChannel(messenger, LOCATION_EVENTS).also {
            it.setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    loc.onFix = { fix -> events.success(fix.toWire()) }
                    loc.start()
                }

                override fun onCancel(arguments: Any?) {
                    loc.stop()
                    loc.onFix = null
                }
            })
        }
        tags = TagReaderService(context)
        tagMethods = MethodChannel(messenger, TAG_METHODS).also { it.setMethodCallHandler(::onTagCall) }
        pcm = PcmDecoder()
        pcmMethods = MethodChannel(messenger, PCM_METHODS).also { it.setMethodCallHandler(::onPcmCall) }
        fileOps = MediaFileOps(context, consent)
        fileMethods = MethodChannel(messenger, FILE_METHODS).also { it.setMethodCallHandler(::onFileCall) }
        equalizer = EqualizerController()
        equalizerMethods = MethodChannel(messenger, EQUALIZER_METHODS).also { it.setMethodCallHandler(::onEqualizerCall) }
    }

    private fun onEqualizerCall(call: MethodCall, result: MethodChannel.Result) {
        val eq = equalizer ?: return result.error("detached", "Plugin is not attached", null)
        fun doubles(key: String) = call.argument<List<Any?>>(key).orEmpty().filterIsInstance<Number>().map { it.toDouble() }
        when (call.method) {
            "isAvailable" -> result.success(eq.isAvailable())
            "attach" -> {
                eq.attach(call.argument<Number>("sessionId")?.toInt() ?: 0)
                result.success(null)
            }
            "detach" -> {
                eq.detach()
                result.success(null)
            }
            "deviceBandFrequencies" -> result.success(eq.deviceBandFrequencies())
            "apply" -> {
                eq.apply(doubles("frequenciesHz"), doubles("gainsDb"), call.argument<Number>("preampDb")?.toDouble() ?: 0.0)
                result.success(null)
            }
            "setEnabled" -> {
                eq.setEnabled(call.argument<Boolean>("enabled") ?: false)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun onPcmCall(call: MethodCall, result: MethodChannel.Result) {
        val decoder = pcm ?: return result.error("detached", "Plugin is not attached", null)
        when (call.method) {
            "decode" -> {
                val path = call.argument<String>("path") ?: return result.error("bad_args", "path is required", null)
                val start = call.argument<Number>("startMs")?.toLong() ?: 0L
                val duration = call.argument<Number>("durationMs")?.toLong()
                    ?: return result.error("bad_args", "durationMs is required", null)
                decoder.decode(path, start, duration) { r ->
                    r.fold({ result.success(it) }, { result.error(PcmErrors.code(it), it.message, null) })
                }
            }
            "decodeWindows" -> {
                val path = call.argument<String>("path") ?: return result.error("bad_args", "path is required", null)
                val raw = call.argument<List<Map<String, Any?>>>("windows")
                    ?: return result.error("bad_args", "windows is required", null)
                val windows = raw.map { w ->
                    val s = (w["startMs"] as? Number)?.toLong() ?: 0L
                    val d = (w["durationMs"] as? Number)?.toLong() ?: return result.error("bad_args", "durationMs", null)
                    s to d
                }
                val options = PcmOptions(
                    mono = call.argument<Boolean>("mono") ?: false,
                    targetSampleRate = call.argument<Number>("targetSampleRate")?.toInt() ?: 0,
                )
                decoder.decodeWindows(path, windows, options) { r ->
                    r.fold({ result.success(it) }, { result.error(PcmErrors.code(it), it.message, null) })
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun onFileCall(call: MethodCall, result: MethodChannel.Result) {
        val ops = fileOps ?: return result.error("detached", "Plugin is not attached", null)
        val reply: (Result<Any?>) -> Unit = { r ->
            r.fold({ result.success(it) }, { e ->
                val code = (e as? MediaConsent.ConsentException)?.code ?: "failed"
                result.error(code, e.message, null)
            })
        }
        when (call.method) {
            "writeTags" -> {
                val edits = try {
                    call.argument<List<Any?>>("edits").orEmpty().map(TagEdit::fromWire)
                } catch (e: IllegalArgumentException) {
                    return result.error("bad_args", e.message, null)
                }
                if (edits.isEmpty()) return result.success(emptyList<Any>())
                ops.writeTags(edits, reply)
            }
            "deleteFiles" -> {
                val paths = call.argument<List<Any?>>("paths").orEmpty().filterIsInstance<String>()
                if (paths.isEmpty()) return result.success(emptyList<Any>())
                ops.deleteFiles(paths, reply)
            }
            "resolveUris" -> {
                val paths = call.argument<List<Any?>>("paths").orEmpty().filterIsInstance<String>()
                ops.resolveUris(paths, reply)
            }
            "saveDownloadedAudio" -> {
                val sourcePath = call.argument<String>("sourcePath")
                    ?: return result.error("bad_args", "sourcePath is required", null)
                val relativeDir = call.argument<String>("relativeDir")
                    ?: return result.error("bad_args", "relativeDir is required", null)
                val fileName = call.argument<String>("fileName")
                    ?: return result.error("bad_args", "fileName is required", null)
                val mimeType = call.argument<String>("mimeType")
                ops.saveDownloadedAudio(sourcePath, relativeDir, fileName, mimeType, reply)
            }
            else -> result.notImplemented()
        }
    }

    private fun onMediaCall(call: MethodCall, result: MethodChannel.Result) {
        val store = mediaStore ?: return result.error("detached", "Plugin is not attached", null)
        val executor = io ?: return result.error("detached", "Plugin is not attached", null)
        when (call.method) {
            "queryAudio" -> {
                val afterId = call.argument<Number>("afterId")?.toLong() ?: 0L
                val pageSize = MediaStoreRows.clampPageSize(call.argument<Number>("pageSize")?.toInt())
                executor.execute {
                    try {
                        val page = store.queryPage(afterId, pageSize).toWire()
                        main.post { result.success(page) }
                    } catch (e: SecurityException) {
                        main.post { result.error("permission", e.message, null) }
                    } catch (e: Exception) {
                        main.post { result.error("query_failed", e.message, null) }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun onPermissionCall(call: MethodCall, result: MethodChannel.Result) {
        val p = permissions ?: return result.error("detached", "Plugin is not attached", null)
        when (call.method) {
            "status" -> result.success(p.status())
            "request" -> p.request(call.argument<Boolean>("notifications") ?: false, result)
            "openManageAllFilesSettings" -> result.success(p.openManageAllFilesSettings())
            "openAppSettings" -> result.success(p.openAppSettings())
            else -> result.notImplemented()
        }
    }

    private fun onLocationCall(call: MethodCall, result: MethodChannel.Result) {
        val l = location ?: return result.error("detached", "Plugin is not attached", null)
        when (call.method) {
            "status" -> result.success(l.status())
            "request" -> l.request(result)
            "lastKnown" -> result.success(l.lastKnown()?.toWire())
            "setPlaying" -> {
                l.setPlaying(call.argument<Boolean>("playing") ?: false, call.argument<Boolean>("car") ?: false)
                result.success(null)
            }
            "countryIso" -> result.success(l.countryIso())
            else -> result.notImplemented()
        }
    }

    private fun onTagCall(call: MethodCall, result: MethodChannel.Result) {
        val reader = tags ?: return result.error("detached", "Plugin is not attached", null)
        when (call.method) {
            "readTags" -> {
                val paths = call.argument<List<Any?>>("paths").orEmpty().filterIsInstance<String>()
                reader.readTags(paths) { result.success(it) }
            }
            "extractCover" -> {
                val path = call.argument<String>("path") ?: return result.error("bad_args", "path is required", null)
                val maxPx = call.argument<Number>("maxPx")?.toInt()?.takeIf { it > 0 } ?: CoverSizing.DEFAULT_MAX_PX
                reader.extractCover(path, maxPx) { r ->
                    r.fold({ result.success(it) }, { result.error("cover_failed", it.message, null) })
                }
            }
            "clearCoverCache" -> reader.clearCoverCache { result.success(it) }
            else -> result.notImplemented()
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        consent.activity = binding.activity
        binding.addActivityResultListener(consent)
        permissions?.let {
            it.activity = binding.activity
            binding.addRequestPermissionsResultListener(it)
        }
        location?.let {
            it.activity = binding.activity
            binding.addRequestPermissionsResultListener(it)
        }
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = detachActivity(configChange = true)

    override fun onDetachedFromActivity() = detachActivity(configChange = false)

    private fun detachActivity(configChange: Boolean) {
        activityBinding?.removeActivityResultListener(consent)
        consent.detach(configChange)
        permissions?.let { p ->
            activityBinding?.removeRequestPermissionsResultListener(p)
            p.detach(configChange)
        }
        location?.let { l ->
            activityBinding?.removeRequestPermissionsResultListener(l)
            l.detach(configChange)
        }
        activityBinding = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        focusMethods.setMethodCallHandler(null)
        focusEvents.setStreamHandler(null)
        outputEvents.setStreamHandler(null)
        focus?.dispose()
        output?.stop()
        focus = null
        output = null
        focusSink = null
        outputSink = null

        mediaMethods.setMethodCallHandler(null)
        mediaEvents.setStreamHandler(null)
        permissionMethods.setMethodCallHandler(null)
        tagMethods.setMethodCallHandler(null)
        locationMethods.setMethodCallHandler(null)
        locationEvents.setStreamHandler(null)
        location?.dispose()
        location = null
        pcmMethods.setMethodCallHandler(null)
        fileMethods.setMethodCallHandler(null)
        equalizerMethods.setMethodCallHandler(null)
        equalizer?.detach()
        equalizer = null
        pcm?.dispose()
        fileOps?.dispose()
        pcm = null
        fileOps = null
        mediaStore?.stopWatching()
        tags?.dispose()
        io?.shutdownNow()
        mediaStore = null
        tags = null
        permissions = null
        io = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val controller = focus ?: return result.error("detached", "Plugin is not attached", null)
        when (call.method) {
            "configure" -> {
                val behavior = FocusBehavior.fromWire(call.argument<String>("behavior"))
                val duck = call.argument<Number>("duckLevel")?.toDouble() ?: FocusPolicy.DEFAULT_DUCK_LEVEL
                controller.configure(behavior, duck)
                result.success(null)
            }
            "request" -> result.success(controller.request())
            "abandon" -> {
                controller.abandon()
                result.success(null)
            }
            "setPlaying" -> {
                controller.setPlaying(call.argument<Boolean>("playing") ?: false)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        const val FOCUS_METHODS = "oxwald/audio_focus"
        const val FOCUS_EVENTS = "oxwald/audio_focus/events"
        const val OUTPUT_EVENTS = "oxwald/output_device"
        const val MEDIA_METHODS = "oxwald/media_store"
        const val MEDIA_EVENTS = "oxwald/media_store/changes"
        const val PERMISSION_METHODS = "oxwald/permissions"
        const val LOCATION_METHODS = "oxwald/location"
        const val LOCATION_EVENTS = "oxwald/location/fixes"
        const val TAG_METHODS = "oxwald/tags"
        const val PCM_METHODS = "oxwald/pcm"
        const val FILE_METHODS = "oxwald/media_files"
        const val EQUALIZER_METHODS = "oxwald/equalizer"
    }
}
