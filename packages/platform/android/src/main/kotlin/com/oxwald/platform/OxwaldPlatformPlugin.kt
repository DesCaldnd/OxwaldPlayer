package com.oxwald.platform

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Channels:
 *  - MethodChannel `oxwald/audio_focus`: configure({behavior, duckLevel}), request() → granted|delayed|failed,
 *    abandon(), setPlaying({playing}).
 *  - EventChannel `oxwald/audio_focus/events`: {type: pause|resume|duck|unduck|noisy, reason, level?}.
 *  - EventChannel `oxwald/output_device`: {kind, id, name}; the current device is sent on listen.
 */
class OxwaldPlatformPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var focusMethods: MethodChannel
    private lateinit var focusEvents: EventChannel
    private lateinit var outputEvents: EventChannel

    private var focus: AudioFocusController? = null
    private var output: OutputDeviceMonitor? = null
    private var focusSink: EventChannel.EventSink? = null
    private var outputSink: EventChannel.EventSink? = null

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
    }
}
