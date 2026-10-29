package com.oxwald.platform.permissions

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PermissionPolicyTest {
    @Test
    fun audioPermissionByApiLevel() {
        assertEquals(PermissionPolicy.READ_EXTERNAL_STORAGE, PermissionPolicy(26).audioPermission)
        assertEquals(PermissionPolicy.READ_EXTERNAL_STORAGE, PermissionPolicy(32).audioPermission)
        assertEquals(PermissionPolicy.READ_MEDIA_AUDIO, PermissionPolicy(33).audioPermission)
    }

    @Test
    fun notificationsAndAllFiles() {
        assertNull(PermissionPolicy(32).notificationPermission)
        assertEquals(PermissionPolicy.POST_NOTIFICATIONS, PermissionPolicy(34).notificationPermission)
        assertFalse(PermissionPolicy(29).manageAllFilesSupported)
        assertTrue(PermissionPolicy(30).manageAllFilesSupported)
    }

    @Test
    fun requestListSkipsGrantedAndInapplicable() {
        val none: (String) -> Boolean = { false }
        assertEquals(
            listOf(PermissionPolicy.READ_MEDIA_AUDIO, PermissionPolicy.POST_NOTIFICATIONS),
            PermissionPolicy(33).toRequest(true, none),
        )
        assertEquals(listOf(PermissionPolicy.READ_MEDIA_AUDIO), PermissionPolicy(33).toRequest(false, none))
        assertEquals(listOf(PermissionPolicy.READ_EXTERNAL_STORAGE), PermissionPolicy(28).toRequest(true, none))
        assertEquals(
            listOf(PermissionPolicy.POST_NOTIFICATIONS),
            PermissionPolicy(33).toRequest(true) { it == PermissionPolicy.READ_MEDIA_AUDIO },
        )
        assertTrue(PermissionPolicy(33).toRequest(true) { true }.isEmpty())
    }

    @Test
    fun states() {
        assertEquals(PermissionState.GRANTED, PermissionPolicy.stateOf(true, justRequested = true, shouldShowRationale = false))
        assertEquals(PermissionState.DENIED, PermissionPolicy.stateOf(false, justRequested = false, shouldShowRationale = false))
        assertEquals(PermissionState.DENIED, PermissionPolicy.stateOf(false, justRequested = true, shouldShowRationale = true))
        assertEquals(
            PermissionState.PERMANENTLY_DENIED,
            PermissionPolicy.stateOf(false, justRequested = true, shouldShowRationale = false),
        )
        assertEquals(PermissionState.NOT_APPLICABLE, PermissionPolicy.manageAllFilesState(false, true))
        assertEquals(PermissionState.GRANTED, PermissionPolicy.manageAllFilesState(true, true))
        assertEquals(PermissionState.DENIED, PermissionPolicy.manageAllFilesState(true, false))
    }

    @Test
    fun wire() {
        assertEquals(
            mapOf("audio" to "granted", "notifications" to "notApplicable", "manageAllFiles" to "permanentlyDenied"),
            PermissionPolicy.statusWire(
                PermissionState.GRANTED,
                PermissionState.NOT_APPLICABLE,
                PermissionState.PERMANENTLY_DENIED,
            ),
        )
        assertEquals("denied", PermissionState.DENIED.wire)
    }
}
