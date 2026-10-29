package com.oxwald.platform

/** Mirrors core `AudioOutput` (Dart). */
enum class OutputKind(val wire: String) {
    HEADPHONES("headphones"),
    BLUETOOTH_SPEAKER("bluetoothSpeaker"),
    CAR("car"),
    SPEAKER("speaker"),
    UNKNOWN("unknown"),
}

/** Android-free snapshot of an `AudioDeviceInfo` (+ optional bonded `BluetoothClass.deviceClass`). */
data class OutputDeviceInfo(
    val type: Int,
    val id: Int,
    val name: String,
    val address: String = "",
    /** `BluetoothClass.getDeviceClass()` of the bonded device, null when unknown (e.g. no BLUETOOTH_CONNECT). */
    val btDeviceClass: Int? = null,
)

/** Android-free snapshot of an `AudioDeviceAttributes` returned by `getAudioDevicesForAttributes`. */
data class RoutedDevice(val type: Int, val address: String = "")

data class ResolvedOutput(val kind: OutputKind, val id: String, val name: String) {
    fun toMap(): Map<String, Any> = mapOf("kind" to kind.wire, "id" to id, "name" to name)
}

/**
 * Pure mapping from the set of connected output devices to the current output (spec §5.3, §8.4 ctx_output).
 * Android exposes no public "current media route" before API 33, so we follow the AOSP media routing priority:
 * hearing aid > BLE audio > A2DP > wired > USB > dock/line/HDMI > bus (automotive) > built-in speaker.
 */
object OutputDeviceMapping {
    // android.media.AudioDeviceInfo.TYPE_* (kept here to stay Android-free).
    const val TYPE_BUILTIN_EARPIECE = 1
    const val TYPE_BUILTIN_SPEAKER = 2
    const val TYPE_WIRED_HEADSET = 3
    const val TYPE_WIRED_HEADPHONES = 4
    const val TYPE_LINE_ANALOG = 5
    const val TYPE_LINE_DIGITAL = 6
    const val TYPE_BLUETOOTH_SCO = 7
    const val TYPE_BLUETOOTH_A2DP = 8
    const val TYPE_HDMI = 9
    const val TYPE_HDMI_ARC = 10
    const val TYPE_USB_DEVICE = 11
    const val TYPE_USB_ACCESSORY = 12
    const val TYPE_DOCK = 13
    const val TYPE_AUX_LINE = 19
    const val TYPE_BUS = 21
    const val TYPE_USB_HEADSET = 22
    const val TYPE_HEARING_AID = 23
    const val TYPE_BUILTIN_SPEAKER_SAFE = 24
    const val TYPE_BLE_HEADSET = 26
    const val TYPE_BLE_SPEAKER = 27
    const val TYPE_HDMI_EARC = 29
    const val TYPE_BLE_BROADCAST = 30
    const val TYPE_DOCK_ANALOG = 31

    // android.bluetooth.BluetoothClass.Device.*
    const val BT_AUDIO_VIDEO_WEARABLE_HEADSET = 0x0404
    const val BT_AUDIO_VIDEO_HANDSFREE = 0x0408
    const val BT_AUDIO_VIDEO_LOUDSPEAKER = 0x0414
    const val BT_AUDIO_VIDEO_HEADPHONES = 0x0418
    const val BT_AUDIO_VIDEO_CAR_AUDIO = 0x0420

    private val priority = listOf(
        TYPE_HEARING_AID,
        TYPE_BLE_HEADSET,
        TYPE_BLE_SPEAKER,
        TYPE_BLE_BROADCAST,
        TYPE_BLUETOOTH_A2DP,
        TYPE_WIRED_HEADPHONES,
        TYPE_WIRED_HEADSET,
        TYPE_USB_HEADSET,
        TYPE_USB_DEVICE,
        TYPE_USB_ACCESSORY,
        TYPE_DOCK,
        TYPE_DOCK_ANALOG,
        TYPE_LINE_ANALOG,
        TYPE_LINE_DIGITAL,
        TYPE_AUX_LINE,
        TYPE_HDMI,
        TYPE_HDMI_ARC,
        TYPE_HDMI_EARC,
        TYPE_BUS,
        // TYPE_BLUETOOTH_SCO is deliberately absent: it carries calls only, media never routes there.
        TYPE_BUILTIN_SPEAKER,
        TYPE_BUILTIN_SPEAKER_SAFE,
        TYPE_BUILTIN_EARPIECE,
    )

    private fun isBluetooth(type: Int) = type == TYPE_BLUETOOTH_A2DP || type == TYPE_BLUETOOTH_SCO ||
        type == TYPE_BLE_HEADSET || type == TYPE_BLE_SPEAKER || type == TYPE_BLE_BROADCAST

    /** Classifies a single device. */
    fun kindOf(device: OutputDeviceInfo): OutputKind = when (device.type) {
        TYPE_WIRED_HEADPHONES, TYPE_WIRED_HEADSET, TYPE_USB_HEADSET, TYPE_HEARING_AID -> OutputKind.HEADPHONES
        // USB DACs / accessories are almost always used with headphones.
        TYPE_USB_DEVICE, TYPE_USB_ACCESSORY -> OutputKind.HEADPHONES
        TYPE_BLE_HEADSET -> bluetoothKind(device.btDeviceClass, OutputKind.HEADPHONES)
        TYPE_BLUETOOTH_A2DP, TYPE_BLUETOOTH_SCO, TYPE_BLE_SPEAKER, TYPE_BLE_BROADCAST ->
            bluetoothKind(device.btDeviceClass, OutputKind.BLUETOOTH_SPEAKER)
        TYPE_BUS -> OutputKind.CAR
        // Built-in speaker and external wired loudspeakers (dock, line-out, HDMI).
        TYPE_BUILTIN_SPEAKER, TYPE_BUILTIN_SPEAKER_SAFE, TYPE_BUILTIN_EARPIECE, TYPE_DOCK, TYPE_DOCK_ANALOG,
        TYPE_LINE_ANALOG, TYPE_LINE_DIGITAL, TYPE_AUX_LINE, TYPE_HDMI, TYPE_HDMI_ARC, TYPE_HDMI_EARC,
        -> OutputKind.SPEAKER
        else -> OutputKind.UNKNOWN
    }

    /** Bluetooth class → kind; without class information we degrade to [fallback]. */
    fun bluetoothKind(deviceClass: Int?, fallback: OutputKind): OutputKind = when (deviceClass) {
        BT_AUDIO_VIDEO_CAR_AUDIO, BT_AUDIO_VIDEO_HANDSFREE -> OutputKind.CAR
        BT_AUDIO_VIDEO_HEADPHONES, BT_AUDIO_VIDEO_WEARABLE_HEADSET -> OutputKind.HEADPHONES
        BT_AUDIO_VIDEO_LOUDSPEAKER -> OutputKind.BLUETOOTH_SPEAKER
        else -> fallback
    }

    /**
     * Stable identifier for per-device profiles (EQ etc.). `AudioDeviceInfo.id` changes on reconnect, so we use
     * the address for Bluetooth/USB and the product name otherwise.
     */
    fun stableId(device: OutputDeviceInfo): String {
        val prefix = when {
            isBluetooth(device.type) -> "bt"
            device.type == TYPE_BUILTIN_SPEAKER || device.type == TYPE_BUILTIN_SPEAKER_SAFE ||
                device.type == TYPE_BUILTIN_EARPIECE -> return "builtin:speaker"
            device.type == TYPE_USB_HEADSET || device.type == TYPE_USB_DEVICE ||
                device.type == TYPE_USB_ACCESSORY -> "usb"
            device.type == TYPE_WIRED_HEADPHONES || device.type == TYPE_WIRED_HEADSET -> "wired"
            else -> "type${device.type}"
        }
        val key = device.address.ifBlank { device.name }.ifBlank { device.id.toString() }
        return "$prefix:$key"
    }

    /**
     * Picks the current output among [devices] (sinks only). When [routed] is non-empty (API 33+
     * `AudioManager.getAudioDevicesForAttributes(USAGE_MEDIA)`), a connected routed device wins over the priority
     * list.
     */
    fun resolve(devices: List<OutputDeviceInfo>, routed: List<RoutedDevice> = emptyList()): ResolvedOutput {
        val candidates = devices.filter { it.type in priority }
        val routedDevice = routed.firstNotNullOfOrNull { r ->
            devices.firstOrNull { it.type == r.type && (r.address.isBlank() || r.address == it.address) }
        }
        val chosen = routedDevice ?: candidates.minByOrNull { priority.indexOf(it.type) }
            ?: return ResolvedOutput(OutputKind.UNKNOWN, "unknown", "")
        return ResolvedOutput(kindOf(chosen), stableId(chosen), chosen.name)
    }
}
