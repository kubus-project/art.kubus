package com.art.kubus.ar.android

import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.Image
import com.google.ar.core.Frame
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer

internal data class CopiedFramePlane(
    val bytes: ByteArray,
    val rowStride: Int,
    val pixelStride: Int,
    val bufferStart: Int,
)

internal data class SpatialFrameSnapshot(
    val width: Int,
    val height: Int,
    val y: CopiedFramePlane,
    val u: CopiedFramePlane,
    val v: CopiedFramePlane,
    val metadata: Map<String, Any>,
    val optionalPlanes: Map<String, Any>,
)

private data class CopiedCameraImage(
    val width: Int,
    val height: Int,
    val planes: Array<CopiedFramePlane>,
    val timestampNanos: Long,
)

/** Copy ARCore planes while open; convert and encode off the UI thread. */
internal object SpatialFrameCapture {
    fun copy(frame: Frame): SpatialFrameSnapshot {
        val camera = frame.camera
        check(camera.trackingState.name == "TRACKING") {
            "The camera is not tracking yet."
        }

        val pose = camera.pose
        val poseMatrix = FloatArray(16)
        pose.toMatrix(poseMatrix, 0)
        val intrinsics = camera.imageIntrinsics
        val focal = intrinsics.focalLength
        val center = intrinsics.principalPoint
        val dimensions = intrinsics.imageDimensions

        val rgb = frame.acquireCameraImage().use { image ->
            require(image.format == ImageFormat.YUV_420_888) { "Unexpected camera image format." }
            CopiedCameraImage(
                width = image.width,
                height = image.height,
                planes = arrayOf(
                    copyPlane(image.planes[0]),
                    copyPlane(image.planes[1]),
                    copyPlane(image.planes[2]),
                ),
                timestampNanos = image.timestamp,
            )
        }
        val timestamp = rgb.timestampNanos
        val optional = mutableMapOf<String, Any>("depthAvailable" to false)
        try {
            frame.acquireDepthImage16Bits().use { depth ->
                val plane = copyPlane(depth.planes[0])
                optional["depth"] = plane.bytes
                optional["depthWidth"] = depth.width
                optional["depthHeight"] = depth.height
                optional["depthRowStride"] = plane.rowStride
                optional["depthPixelStride"] = plane.pixelStride
                optional["depthAvailable"] = true
            }
        } catch (_: Exception) {
            optional["depthAvailable"] = false
        }
        try {
            frame.acquireRawDepthConfidenceImage().use { confidence ->
                val plane = copyPlane(confidence.planes[0])
                optional["depthConfidence"] = plane.bytes
                optional["confidenceWidth"] = confidence.width
                optional["confidenceHeight"] = confidence.height
                optional["confidenceRowStride"] = plane.rowStride
                optional["confidencePixelStride"] = plane.pixelStride
            }
        } catch (_: Exception) {
            // Confidence is absent on sessions that do not expose it.
        }

        val metadata = mapOf<String, Any>(
            "timestampNanos" to timestamp,
            "poseTranslation" to pose.translation.toList(),
            "poseRotation" to pose.rotationQuaternion.toList(),
            "poseMatrix" to poseMatrix.toList(),
            "intrinsics" to mapOf(
                "width" to dimensions[0],
                "height" to dimensions[1],
                "fx" to focal[0],
                "fy" to focal[1],
                "cx" to center[0],
                "cy" to center[1],
                "matrix" to listOf(
                    focal[0], 0f, center[0],
                    0f, focal[1], center[1],
                    0f, 0f, 1f,
                ),
            ),
        )
        return SpatialFrameSnapshot(
            width = rgb.width,
            height = rgb.height,
            y = rgb.planes[0],
            u = rgb.planes[1],
            v = rgb.planes[2],
            metadata = metadata,
            optionalPlanes = optional,
        )
    }

    fun encode(snapshot: SpatialFrameSnapshot): Map<String, Any> {
        checkNotInterrupted()
        val nv21 = toNv21(snapshot.width, snapshot.height, snapshot.y, snapshot.u, snapshot.v)
        checkNotInterrupted()
        val output = ByteArrayOutputStream()
        val compressed = YuvImage(nv21, ImageFormat.NV21, snapshot.width, snapshot.height, null)
            .compressToJpeg(Rect(0, 0, snapshot.width, snapshot.height), 92, output)
        check(compressed) { "The camera frame could not be encoded." }
        checkNotInterrupted()
        return buildMap {
            putAll(snapshot.metadata)
            putAll(snapshot.optionalPlanes)
            put("rgb", output.toByteArray())
        }
    }

    internal fun toNv21(
        width: Int,
        height: Int,
        y: CopiedFramePlane,
        u: CopiedFramePlane,
        v: CopiedFramePlane,
    ): ByteArray {
        require(width > 0 && height > 0 && width % 2 == 0 && height % 2 == 0)
        val nv21 = ByteArray(width * height * 3 / 2)
        var target = 0
        for (row in 0 until height) {
            checkNotInterrupted()
            for (column in 0 until width) {
                nv21[target++] = sample(y, row, column)
            }
        }
        for (row in 0 until height / 2) {
            checkNotInterrupted()
            for (column in 0 until width / 2) {
                nv21[target++] = sample(v, row, column)
                nv21[target++] = sample(u, row, column)
            }
        }
        return nv21
    }

    private fun copyPlane(plane: Image.Plane): CopiedFramePlane {
        val buffer = plane.buffer.duplicate()
        val start = buffer.position()
        val bytes = ByteArray(buffer.remaining())
        buffer.get(bytes)
        return CopiedFramePlane(bytes, plane.rowStride, plane.pixelStride, start)
    }

    private fun sample(plane: CopiedFramePlane, row: Int, column: Int): Byte {
        val source = row * plane.rowStride + column * plane.pixelStride - plane.bufferStart
        require(source in plane.bytes.indices) { "The camera plane ended before its stride data." }
        return plane.bytes[source]
    }

    private fun checkNotInterrupted() {
        if (Thread.currentThread().isInterrupted) {
            throw InterruptedException("Frame capture cancelled")
        }
    }
}
