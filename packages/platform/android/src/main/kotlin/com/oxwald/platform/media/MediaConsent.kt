package com.oxwald.platform.media

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.content.IntentSender
import io.flutter.plugin.common.PluginRegistry

/**
 * Shows a MediaStore consent dialog (`createWriteRequest` / `createDeleteRequest`) through
 * `startIntentSenderForResult` and reports whether the user allowed it. Main thread only; one dialog at a time.
 */
class MediaConsent : PluginRegistry.ActivityResultListener {
    var activity: Activity? = null
    private var pending: ((Result<Boolean>) -> Unit)? = null

    /** [callback] gets true (allowed), false (declined) or a failure (no activity, busy, launch error). */
    fun request(intent: PendingIntent, callback: (Result<Boolean>) -> Unit) {
        val a = activity ?: return callback(Result.failure(ConsentException("no_activity", "No foreground activity")))
        if (pending != null) return callback(Result.failure(ConsentException("busy", "A consent dialog is open")))
        pending = callback
        try {
            a.startIntentSenderForResult(intent.intentSender, REQUEST_CODE, null, 0, 0, 0)
        } catch (e: IntentSender.SendIntentException) {
            pending = null
            callback(Result.failure(ConsentException("consent_failed", e.message ?: "Cannot show the dialog")))
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val cb = pending ?: return true
        pending = null
        cb(Result.success(resultCode == Activity.RESULT_OK))
        return true
    }

    /** On a configuration change the result reaches the recreated activity, so a pending dialog is kept. */
    fun detach(configChange: Boolean) {
        activity = null
        if (configChange) return
        pending?.invoke(Result.failure(ConsentException("no_activity", "Activity detached during the dialog")))
        pending = null
    }

    class ConsentException(val code: String, message: String) : Exception(message)

    companion object {
        const val REQUEST_CODE = 0x0A5E
    }
}
