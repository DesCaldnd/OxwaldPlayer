package com.oxwald.platform

import android.Manifest
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper

/**
 * Watches connected audio outputs and reports the current one (kind/id/name) whenever it changes.
 * Bluetooth car detection needs the bonded device class, which requires BLUETOOTH_CONNECT on API 31+ (or BLUETOOTH
 * before); without it Bluetooth outputs degrade to `bluetoothSpeaker` (or `headphones` for BLE headsets).
 */
class OutputDeviceMonitor(
    private val context: Context,
    private val onChanged: (ResolvedOutput) -> Unit,
) {
    private val handler = Handler(Looper.getMainLooper())
    private val audioManager = context.getSystemService(AudioManager::class.java)
    private var registered = false
    private var last: ResolvedOutput? = null

    private val callback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) = update()

        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) = update()
    }

    fun start() {
        if (registered) return
        registered = true
        last = null
        // registerAudioDeviceCallback immediately reports all current devices via onAudioDevicesAdded.
        audioManager.registerAudioDeviceCallback(callback, handler)
        update()
    }

    fun stop() {
        if (!registered) return
        registered = false
        audioManager.unregisterAudioDeviceCallback(callback)
    }

    fun current(): ResolvedOutput = OutputDeviceMapping.resolve(snapshot(), routed())

    private fun update() {
        val now = current()
        if (now != last) {
            last = now
            onChanged(now)
        }
    }

    private fun snapshot(): List<OutputDeviceInfo> =
        audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).filter { it.isSink }.map { info ->
            val address = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.address.orEmpty() else ""
            OutputDeviceInfo(
                type = info.type,
                id = info.id,
                name = info.productName?.toString().orEmpty(),
                address = address,
                btDeviceClass = if (isBluetooth(info.type)) bluetoothClassOf(address) else null,
            )
        }

    private fun routed(): List<RoutedDevice> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return emptyList()
        return try {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            audioManager.getAudioDevicesForAttributes(attrs).map { RoutedDevice(it.type, it.address.orEmpty()) }
        } catch (_: RuntimeException) {
            emptyList()
        }
    }

    private fun isBluetooth(type: Int) = type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
        type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
        (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            (type == AudioDeviceInfo.TYPE_BLE_HEADSET || type == AudioDeviceInfo.TYPE_BLE_SPEAKER))

    private fun bluetoothClassOf(address: String): Int? {
        if (address.isBlank()) return null
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Manifest.permission.BLUETOOTH_CONNECT
        } else {
            @Suppress("DEPRECATION")
            Manifest.permission.BLUETOOTH
        }
        if (context.checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) return null
        return try {
            val adapter = context.getSystemService(BluetoothManager::class.java)?.adapter ?: return null
            adapter.getRemoteDevice(address).bluetoothClass?.deviceClass
        } catch (_: SecurityException) {
            null
        } catch (_: IllegalArgumentException) {
            null // Anonymised / invalid MAC address.
        }
    }
}
