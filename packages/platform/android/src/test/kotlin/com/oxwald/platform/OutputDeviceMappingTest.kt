package com.oxwald.platform

import com.oxwald.platform.OutputDeviceMapping as M
import org.junit.Assert.assertEquals
import org.junit.Test

class OutputDeviceMappingTest {
    private val speaker = OutputDeviceInfo(M.TYPE_BUILTIN_SPEAKER, id = 2, name = "Pixel 9")
    private val earpiece = OutputDeviceInfo(M.TYPE_BUILTIN_EARPIECE, id = 1, name = "Pixel 9")
    private val wired = OutputDeviceInfo(M.TYPE_WIRED_HEADPHONES, id = 10, name = "Headphones")
    private val a2dp = OutputDeviceInfo(M.TYPE_BLUETOOTH_A2DP, id = 20, name = "WH-1000XM5", address = "AA:BB")
    private val sco = OutputDeviceInfo(M.TYPE_BLUETOOTH_SCO, id = 21, name = "WH-1000XM5", address = "AA:BB")

    private fun kind(type: Int, btClass: Int? = null) =
        M.kindOf(OutputDeviceInfo(type, 1, "x", btDeviceClass = btClass))

    @Test
    fun kindOfEveryType() {
        for (t in listOf(M.TYPE_WIRED_HEADPHONES, M.TYPE_WIRED_HEADSET, M.TYPE_USB_HEADSET, M.TYPE_HEARING_AID,
            M.TYPE_USB_DEVICE, M.TYPE_USB_ACCESSORY, M.TYPE_BLE_HEADSET)) {
            assertEquals("type $t", OutputKind.HEADPHONES, kind(t))
        }
        for (t in listOf(M.TYPE_BLUETOOTH_A2DP, M.TYPE_BLUETOOTH_SCO, M.TYPE_BLE_SPEAKER, M.TYPE_BLE_BROADCAST)) {
            assertEquals("type $t", OutputKind.BLUETOOTH_SPEAKER, kind(t))
        }
        assertEquals(OutputKind.CAR, kind(M.TYPE_BUS))
        for (t in listOf(M.TYPE_BUILTIN_SPEAKER, M.TYPE_BUILTIN_SPEAKER_SAFE, M.TYPE_BUILTIN_EARPIECE, M.TYPE_DOCK,
            M.TYPE_DOCK_ANALOG, M.TYPE_LINE_ANALOG, M.TYPE_LINE_DIGITAL, M.TYPE_AUX_LINE, M.TYPE_HDMI,
            M.TYPE_HDMI_ARC, M.TYPE_HDMI_EARC)) {
            assertEquals("type $t", OutputKind.SPEAKER, kind(t))
        }
        assertEquals(OutputKind.UNKNOWN, kind(0))
        assertEquals(OutputKind.UNKNOWN, kind(25)) // remote submix
    }

    @Test
    fun bluetoothClassRefinesKind() {
        assertEquals(OutputKind.CAR, kind(M.TYPE_BLUETOOTH_A2DP, M.BT_AUDIO_VIDEO_CAR_AUDIO))
        assertEquals(OutputKind.CAR, kind(M.TYPE_BLUETOOTH_A2DP, M.BT_AUDIO_VIDEO_HANDSFREE))
        assertEquals(OutputKind.HEADPHONES, kind(M.TYPE_BLUETOOTH_A2DP, M.BT_AUDIO_VIDEO_HEADPHONES))
        assertEquals(OutputKind.HEADPHONES, kind(M.TYPE_BLUETOOTH_A2DP, M.BT_AUDIO_VIDEO_WEARABLE_HEADSET))
        assertEquals(OutputKind.BLUETOOTH_SPEAKER, kind(M.TYPE_BLUETOOTH_A2DP, M.BT_AUDIO_VIDEO_LOUDSPEAKER))
        assertEquals(OutputKind.BLUETOOTH_SPEAKER, kind(M.TYPE_BLUETOOTH_A2DP, 0x041C)) // portable audio
        assertEquals(OutputKind.CAR, kind(M.TYPE_BLE_HEADSET, M.BT_AUDIO_VIDEO_CAR_AUDIO))
        assertEquals(OutputKind.BLUETOOTH_SPEAKER, kind(M.TYPE_BLE_HEADSET, M.BT_AUDIO_VIDEO_LOUDSPEAKER))
        assertEquals(OutputKind.CAR, kind(M.TYPE_BLE_SPEAKER, M.BT_AUDIO_VIDEO_HANDSFREE))
        // Wired kinds ignore any class.
        assertEquals(OutputKind.HEADPHONES, kind(M.TYPE_WIRED_HEADPHONES, M.BT_AUDIO_VIDEO_CAR_AUDIO))
    }

    @Test
    fun withoutPermissionBluetoothDegradesToSpeaker() {
        assertEquals(OutputKind.BLUETOOTH_SPEAKER, M.bluetoothKind(null, OutputKind.BLUETOOTH_SPEAKER))
        assertEquals(OutputKind.BLUETOOTH_SPEAKER, M.resolve(listOf(speaker, a2dp)).kind)
    }

    @Test
    fun stableIds() {
        assertEquals("bt:AA:BB", M.stableId(a2dp))
        assertEquals("bt:AA:BB", M.stableId(sco))
        assertEquals("bt:Buds", M.stableId(OutputDeviceInfo(M.TYPE_BLE_HEADSET, 5, "Buds")))
        assertEquals("bt:Spk", M.stableId(OutputDeviceInfo(M.TYPE_BLE_SPEAKER, 5, "Spk")))
        assertEquals("bt:7", M.stableId(OutputDeviceInfo(M.TYPE_BLE_BROADCAST, 7, "")))
        assertEquals("builtin:speaker", M.stableId(speaker))
        assertEquals("builtin:speaker", M.stableId(earpiece))
        assertEquals("builtin:speaker", M.stableId(OutputDeviceInfo(M.TYPE_BUILTIN_SPEAKER_SAFE, 3, "")))
        assertEquals("wired:Headphones", M.stableId(wired))
        assertEquals("wired:Headset", M.stableId(OutputDeviceInfo(M.TYPE_WIRED_HEADSET, 3, "Headset")))
        val usbHeadset = OutputDeviceInfo(M.TYPE_USB_HEADSET, 3, "DAC", "card=1;device=0")
        assertEquals("usb:card=1;device=0", M.stableId(usbHeadset))
        assertEquals("usb:DAC", M.stableId(OutputDeviceInfo(M.TYPE_USB_DEVICE, 3, "DAC")))
        assertEquals("usb:Acc", M.stableId(OutputDeviceInfo(M.TYPE_USB_ACCESSORY, 3, "Acc")))
        assertEquals("type9:TV", M.stableId(OutputDeviceInfo(M.TYPE_HDMI, 3, "TV")))
    }

    @Test
    fun prefersExternalOutputsOverSpeaker() {
        assertEquals(
            ResolvedOutput(OutputKind.SPEAKER, "builtin:speaker", "Pixel 9"),
            M.resolve(listOf(earpiece, speaker)),
        )
        assertEquals(OutputKind.HEADPHONES, M.resolve(listOf(speaker, wired)).kind)
        assertEquals("bt:AA:BB", M.resolve(listOf(speaker, wired, sco, a2dp)).id)
        assertEquals("WH-1000XM5", M.resolve(listOf(sco, a2dp, speaker)).name)
        val usb = OutputDeviceInfo(M.TYPE_USB_HEADSET, 30, "DAC")
        assertEquals("usb:DAC", M.resolve(listOf(speaker, usb)).id)
        val hdmi = OutputDeviceInfo(M.TYPE_HDMI, 31, "TV")
        assertEquals(OutputKind.SPEAKER, M.resolve(listOf(speaker, hdmi)).kind)
        assertEquals("type9:TV", M.resolve(listOf(speaker, hdmi)).id)
    }

    @Test
    fun scoOnlyHeadsetDoesNotCountForMedia() {
        assertEquals(OutputKind.SPEAKER, M.resolve(listOf(speaker, sco)).kind)
    }

    @Test
    fun automotiveBusIsCar() {
        val bus = OutputDeviceInfo(M.TYPE_BUS, 40, "bus0_media_out", "bus0_media_out")
        assertEquals(
            ResolvedOutput(OutputKind.CAR, "type21:bus0_media_out", "bus0_media_out"),
            M.resolve(listOf(bus)),
        )
    }

    @Test
    fun carHeadUnitDetectedWithClass() {
        val car = a2dp.copy(name = "VW", btDeviceClass = M.BT_AUDIO_VIDEO_CAR_AUDIO)
        assertEquals(ResolvedOutput(OutputKind.CAR, "bt:AA:BB", "VW"), M.resolve(listOf(speaker, car)))
    }

    @Test
    fun routedDeviceWinsOverPriority() {
        // API 33+: the system says media goes to the wired headset even though A2DP is connected.
        val all = listOf(a2dp, wired, speaker)
        assertEquals("wired:Headphones", M.resolve(all, listOf(RoutedDevice(M.TYPE_WIRED_HEADPHONES))).id)
        assertEquals("bt:AA:BB", M.resolve(all, listOf(RoutedDevice(M.TYPE_BLUETOOTH_A2DP, "AA:BB"))).id)
        // Routed device not in the connected list (address mismatch) → fall back to priority.
        assertEquals("bt:AA:BB", M.resolve(all, listOf(RoutedDevice(M.TYPE_BLUETOOTH_A2DP, "CC"))).id)
        assertEquals("builtin:speaker", M.resolve(all, listOf(RoutedDevice(M.TYPE_BUILTIN_SPEAKER))).id)
    }

    @Test
    fun noDevicesIsUnknown() {
        assertEquals(ResolvedOutput(OutputKind.UNKNOWN, "unknown", ""), M.resolve(emptyList()))
        assertEquals(OutputKind.UNKNOWN, M.resolve(listOf(OutputDeviceInfo(25, 1, "submix"))).kind)
    }

    @Test
    fun wireFormat() {
        assertEquals(
            mapOf("kind" to "bluetoothSpeaker", "id" to "bt:AA:BB", "name" to "Spk"),
            ResolvedOutput(OutputKind.BLUETOOTH_SPEAKER, "bt:AA:BB", "Spk").toMap(),
        )
        assertEquals(
            listOf("headphones", "bluetoothSpeaker", "car", "speaker", "unknown"),
            OutputKind.entries.map { it.wire },
        )
    }
}
