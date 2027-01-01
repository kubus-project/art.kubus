package com.art.kubus.ar.android

/** Local controls applied below an immutable ARCore world anchor. */
internal data class ArPlacementTransform(
    val localYawRadians: Float = 0f,
    val localScale: Float = 1f,
) {
    val localYawDegrees: Float
        get() = Math.toDegrees(localYawRadians.toDouble()).toFloat()

    companion object {
        fun parse(
            arguments: Map<*, *>,
            fallback: ArPlacementTransform = ArPlacementTransform(),
        ): ArPlacementTransform? {
            val yawValue = arguments["localYawRadians"]
            val scaleValue = arguments["localScale"]
            val yaw = (yawValue as? Number)?.toFloat() ?: fallback.localYawRadians
            val scale = (scaleValue as? Number)?.toFloat() ?: fallback.localScale
            if (!yaw.isFinite() || !scale.isFinite() || scale <= 0f) return null
            if ((yawValue != null && yawValue !is Number) ||
                (scaleValue != null && scaleValue !is Number)
            ) return null
            return ArPlacementTransform(yaw, scale)
        }
    }
}
