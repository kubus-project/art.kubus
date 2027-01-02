package com.art.kubus.ar.android

internal data class SplatMemoryNeed(
    val rendererBytes: Long,
    val decodedBytes: Long,
    val fileBytes: Long,
    val marginBytes: Long,
) {
    val processBytes: Long get() = rendererBytes + decodedBytes + fileBytes + marginBytes
    val javaHeapBytes: Long get() = decodedBytes + fileBytes + marginBytes
}

/** Memory figures follow SceneView 4.88.0's Splat.kt and SplatNode.kt. */
internal object SplatMemoryBudget {
    const val RENDERER_BYTES_PER_POINT = 128L
    const val DECODED_BYTES_PER_POINT = 56L
    const val NORMAL_MARGIN_BYTES = 32L * 1024L * 1024L
    const val LOW_RAM_MARGIN_BYTES = 64L * 1024L * 1024L

    fun estimate(
        pointCount: Long,
        fileBytes: Long,
        isLowRamDevice: Boolean,
    ): SplatMemoryNeed {
        require(pointCount > 0L)
        require(fileBytes > 0L)
        val margin = if (isLowRamDevice) LOW_RAM_MARGIN_BYTES else NORMAL_MARGIN_BYTES
        return SplatMemoryNeed(
            rendererBytes = pointCount * RENDERER_BYTES_PER_POINT,
            decodedBytes = pointCount * DECODED_BYTES_PER_POINT,
            fileBytes = fileBytes,
            marginBytes = margin,
        )
    }

    fun hasHeadroom(
        pointCount: Long,
        fileBytes: Long,
        availableMemoryBytes: Long,
        thresholdBytes: Long,
        lowMemory: Boolean,
        isLowRamDevice: Boolean,
        freeJavaHeapBytes: Long,
    ): Boolean {
        if (lowMemory) return false
        val need = estimate(pointCount, fileBytes, isLowRamDevice)
        val systemHeadroom = (availableMemoryBytes - thresholdBytes).coerceAtLeast(0L)
        return systemHeadroom >= need.processBytes &&
            freeJavaHeapBytes >= need.javaHeapBytes
    }

    fun javaHeapHeadroom(
        maxMemoryBytes: Long,
        totalMemoryBytes: Long,
        freeMemoryBytes: Long,
    ): Long =
        (maxMemoryBytes - (totalMemoryBytes - freeMemoryBytes).coerceAtLeast(0L))
            .coerceAtLeast(0L)
}
