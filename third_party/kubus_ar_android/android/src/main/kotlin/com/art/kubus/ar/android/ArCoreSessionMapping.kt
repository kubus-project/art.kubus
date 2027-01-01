package com.art.kubus.ar.android

internal data class ArSessionFailure(val code: String, val message: String)

internal object ArCoreSessionMapping {
    fun from(error: Throwable): ArSessionFailure {
        val code = generateSequence(error) { it.cause }
            .map { failureCode(it.javaClass.simpleName) }
            .firstOrNull { it != "arcore_session_unavailable" }
            ?: "arcore_session_unavailable"
        return messageFor(code)
    }

    fun fromSceneViewFailureName(simpleName: String): ArSessionFailure =
        messageFor(failureCode(simpleName))

    private fun messageFor(code: String): ArSessionFailure {
        val message = when (code) {
            "camera_unavailable" -> "The camera is currently unavailable."
            "camera_permission_required" -> "Camera access is needed to start AR."
            "arcore_install_required" -> "Google Play Services for AR must be installed."
            "arcore_update_required" -> "Google Play Services for AR needs an update."
            "app_update_required" -> "This app needs an update before AR can start."
            "arcore_unsupported_device" -> "AR is not supported on this device."
            "arcore_install_declined" -> "Google Play Services for AR installation was declined."
            else -> "The AR session could not start."
        }
        return ArSessionFailure(code, message)
    }

    private fun failureCode(simpleName: String): String {
        val name = simpleName.lowercase()
        return when {
            "camerapermission" in name || "permissiondenied" in name ->
                "camera_permission_required"
            "cameranotavailable" in name -> "camera_unavailable"
            "arcorenotinstalled" in name -> "arcore_install_required"
            "userdeclined" in name -> "arcore_install_declined"
            "devicenotcompatible" in name -> "arcore_unsupported_device"
            "sdktooold" in name || "appupdaterequired" in name ->
                "app_update_required"
            "apktooold" in name ||
                ("arcore" in name && "update" in name) -> "arcore_update_required"
            else -> "arcore_session_unavailable"
        }
    }
}
