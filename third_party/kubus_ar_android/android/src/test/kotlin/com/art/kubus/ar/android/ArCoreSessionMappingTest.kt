package com.art.kubus.ar.android

import org.junit.Assert.assertEquals
import org.junit.Test

class ArCoreSessionMappingTest {
    private class UnavailableApkTooOldException : RuntimeException()
    private class UnavailableSdkTooOldException : RuntimeException()
    private class UnavailableDeviceNotCompatibleException : RuntimeException()

    @Test
    fun mapsArCoreAvailabilityFailuresToStableWordsAndCodes() {
        assertEquals(
            ArSessionFailure(
                "arcore_update_required",
                "Google Play Services for AR needs an update.",
            ),
            ArCoreSessionMapping.from(UnavailableApkTooOldException()),
        )
        assertEquals(
            "app_update_required",
            ArCoreSessionMapping.from(UnavailableSdkTooOldException()).code,
        )
        assertEquals(
            "arcore_unsupported_device",
            ArCoreSessionMapping.from(UnavailableDeviceNotCompatibleException()).code,
        )
    }

    @Test
    fun mapsWrappedFailuresWithoutShowingExceptionText() {
        val failure = ArCoreSessionMapping.from(
            IllegalStateException("private implementation detail", UnavailableApkTooOldException()),
        )

        assertEquals("arcore_update_required", failure.code)
        assertEquals("Google Play Services for AR needs an update.", failure.message)
    }

    @Test
    fun mapsSceneViewTypedFailureNames() {
        assertEquals(
            "arcore_install_required",
            ArCoreSessionMapping.fromSceneViewFailureName("ArCoreNotInstalled").code,
        )
        assertEquals(
            "arcore_unsupported_device",
            ArCoreSessionMapping.fromSceneViewFailureName("DeviceNotCompatible").code,
        )
    }
}
