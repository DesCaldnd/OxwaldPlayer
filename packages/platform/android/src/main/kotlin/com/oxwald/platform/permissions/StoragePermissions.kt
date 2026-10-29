package com.oxwald.platform.permissions

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * Storage/notification permissions (`oxwald/permissions`). Needs an Activity for requests and settings screens;
 * status works with the application context alone. One request may be in flight at a time.
 */
class StoragePermissions(private val context: Context) : PluginRegistry.RequestPermissionsResultListener {
    private val policy = PermissionPolicy(Build.VERSION.SDK_INT)
    var activity: Activity? = null
    private var pending: MethodChannel.Result? = null
    private var pendingAsked: Set<String> = emptySet()

    private fun granted(permission: String) =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun rationale(permission: String) = activity?.shouldShowRequestPermissionRationale(permission) ?: true

    private fun stateOf(permission: String?, justRequested: Boolean): PermissionState {
        if (permission == null) return PermissionState.NOT_APPLICABLE
        return PermissionPolicy.stateOf(granted(permission), justRequested, rationale(permission))
    }

    private fun isManager(): Boolean = Build.VERSION.SDK_INT >= 30 && Environment.isExternalStorageManager()

    fun status(asked: Set<String> = emptySet()): Map<String, String> = PermissionPolicy.statusWire(
        audio = stateOf(policy.audioPermission, policy.audioPermission in asked),
        notifications = stateOf(policy.notificationPermission, policy.notificationPermission in asked),
        manageAllFiles = PermissionPolicy.manageAllFilesState(policy.manageAllFilesSupported, isManager()),
    )

    fun request(includeNotifications: Boolean, result: MethodChannel.Result) {
        val a = activity ?: return result.error("no_activity", "Permission requests need a foreground activity", null)
        if (pending != null) return result.error("busy", "A permission request is already running", null)
        val ask = policy.toRequest(includeNotifications, ::granted)
        if (ask.isEmpty()) return result.success(status())
        pending = result
        pendingAsked = ask.toSet()
        a.requestPermissions(ask.toTypedArray(), REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val r = pending ?: return true
        pending = null
        val asked = pendingAsked
        pendingAsked = emptySet()
        r.success(status(asked))
        return true
    }

    /** Opens "All files access" for this app (API 30+); returns false when unsupported or no screen exists. */
    fun openManageAllFilesSettings(): Boolean {
        if (Build.VERSION.SDK_INT < 30) return false
        val pkg = Uri.parse("package:${context.packageName}")
        return start(Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, pkg)) ||
            start(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
    }

    /** Opens the app's details screen (to grant permanently denied permissions). */
    fun openAppSettings(): Boolean =
        start(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}")))

    private fun start(intent: Intent): Boolean {
        val a = activity
        return try {
            if (a != null) {
                a.startActivity(intent)
            } else {
                context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    /**
     * The activity went away. On a configuration change the result reaches the recreated activity, so a pending request
     * is kept; otherwise it fails.
     */
    fun detach(configChange: Boolean) {
        activity = null
        if (configChange) return
        pending?.error("no_activity", "Activity detached during the permission request", null)
        pending = null
        pendingAsked = emptySet()
    }

    companion object {
        const val REQUEST_CODE = 0x0A5D
    }
}
