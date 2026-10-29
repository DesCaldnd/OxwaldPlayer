package com.oxwald.platform.permissions

/** Wire states of one permission (`oxwald/permissions`). */
enum class PermissionState(val wire: String) {
    GRANTED("granted"),
    DENIED("denied"),

    /** Denied with "don't ask again" (or by policy): only the app settings screen can grant it. */
    PERMANENTLY_DENIED("permanentlyDenied"),

    /** Not applicable on this API level (e.g. POST_NOTIFICATIONS below 33, all-files access below 30). */
    NOT_APPLICABLE("notApplicable"),
}

/** Which runtime permissions apply on [sdkInt] (pure). */
class PermissionPolicy(private val sdkInt: Int) {
    val audioPermission: String
        get() = if (sdkInt >= 33) READ_MEDIA_AUDIO else READ_EXTERNAL_STORAGE

    val notificationPermission: String?
        get() = if (sdkInt >= 33) POST_NOTIFICATIONS else null

    /** `MANAGE_EXTERNAL_STORAGE` ("All files access") exists from API 30. */
    val manageAllFilesSupported: Boolean get() = sdkInt >= 30

    /** Runtime permissions to ask for in one dialog, skipping granted ones. */
    fun toRequest(includeNotifications: Boolean, isGranted: (String) -> Boolean): List<String> =
        listOfNotNull(audioPermission, if (includeNotifications) notificationPermission else null)
            .filterNot(isGranted)

    companion object {
        const val READ_MEDIA_AUDIO = "android.permission.READ_MEDIA_AUDIO"
        const val READ_EXTERNAL_STORAGE = "android.permission.READ_EXTERNAL_STORAGE"
        const val POST_NOTIFICATIONS = "android.permission.POST_NOTIFICATIONS"

        /**
         * State of a runtime permission. Android only reveals "don't ask again" right after a request: denied and no
         * rationale to show ⇒ permanently denied. Without a fresh request the answer is plain
         * [PermissionState.DENIED].
         */
        fun stateOf(granted: Boolean, justRequested: Boolean, shouldShowRationale: Boolean): PermissionState = when {
            granted -> PermissionState.GRANTED
            justRequested && !shouldShowRationale -> PermissionState.PERMANENTLY_DENIED
            else -> PermissionState.DENIED
        }

        fun manageAllFilesState(supported: Boolean, isManager: Boolean): PermissionState = when {
            !supported -> PermissionState.NOT_APPLICABLE
            isManager -> PermissionState.GRANTED
            else -> PermissionState.DENIED
        }

        fun statusWire(audio: PermissionState, notifications: PermissionState, manageAllFiles: PermissionState) =
            mapOf("audio" to audio.wire, "notifications" to notifications.wire, "manageAllFiles" to manageAllFiles.wire)
    }
}
