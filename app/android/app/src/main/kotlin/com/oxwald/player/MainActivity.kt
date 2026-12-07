package com.oxwald.player

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// AudioServiceActivity shares the FlutterEngine with the audio_service foreground service.
class MainActivity : AudioServiceActivity() {
    private var updateInstaller: PlayerUpdateInstaller? = null
    private var passSso: PlayerSsoBridge? = null
    private var passkeyBridge: PlayerPasskeyBridge? = null
    private var passkeyChannel: MethodChannel? = null
    private var ecosystemIntents: PlayerIntentsBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        ecosystemIntents = PlayerIntentsBridge(this, messenger).also { receiveEcosystemIntent(intent, it) }
        updateInstaller = PlayerUpdateInstaller(this, messenger)
        passSso = PlayerSsoBridge(this, messenger)
        val passkeys = PlayerPasskeyBridge(this)
        passkeyBridge = passkeys
        passkeyChannel = MethodChannel(messenger, "com.oxwald.player/passkey").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "authenticatePasskey" -> passkeys.authenticate(
                        call.argument<String>("options"), call.argument<Boolean>("immediate") ?: false, result
                    )
                    "cancelPasskey" -> {
                        passkeys.cancel()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        ecosystemIntents?.let { receiveEcosystemIntent(intent, it) }
    }

    private fun receiveEcosystemIntent(intent: Intent?, bridge: PlayerIntentsBridge) {
        if (bridge.receive(intent)) intent?.data = null
    }

    @Deprecated("Handles the activity result of the trusted OxwaldPass SSO broker")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (passSso?.onActivityResult(requestCode, resultCode, data) != true) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        ecosystemIntents?.close()
        ecosystemIntents = null
        updateInstaller?.close()
        updateInstaller = null
        passSso?.close()
        passSso = null
        passkeyChannel?.setMethodCallHandler(null)
        passkeyChannel = null
        passkeyBridge?.cancel()
        passkeyBridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
