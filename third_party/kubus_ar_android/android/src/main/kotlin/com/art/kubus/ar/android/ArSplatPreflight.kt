package com.art.kubus.ar.android

import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.EOFException
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.GZIPInputStream
import java.util.zip.ZipException

internal enum class ArSplatFormat { SPLAT, SPZ, PLY }

internal data class ArSplatHeader(
    val format: ArSplatFormat,
    val pointCount: Long,
    val fileBytes: Long,
    /** What SceneView keeps beside the file while it unpacks a packed scan. */
    val unpackingBytes: Long = 0L,
)

internal class SplatHeaderException(message: String) : IOException(message)

/** Reads only the format header before SceneView allocates a decoded cloud. */
internal object SplatHeaderReader {
    const val MAX_BYTES = 50L * 1024L * 1024L
    const val MAX_POINTS = 400_000L
    private const val RAW_SPLAT_BYTES_PER_POINT = 32L
    private const val MAX_PLY_HEADER_BYTES = 64 * 1024
    private const val SPZ_HEADER_BYTES = 16

    /** SceneView 4.88.0's SpzParser: the version 4 streams and its growing buffer. */
    private const val SPZ4_UNPACKING_BYTES_PER_POINT = 29L

    fun read(file: File, formatName: String): ArSplatHeader {
        val format = when (formatName.trim().lowercase()) {
            "splat" -> ArSplatFormat.SPLAT
            "spz" -> ArSplatFormat.SPZ
            "ply" -> ArSplatFormat.PLY
            else -> throw SplatHeaderException("Unsupported Gaussian scan format")
        }
        val length = file.length()
        if (length <= 0L || length > MAX_BYTES) {
            throw SplatHeaderException("Gaussian scan exceeds the byte budget")
        }
        var unpackingBytes = 0L
        val points = when (format) {
            ArSplatFormat.SPLAT -> {
                if (length % RAW_SPLAT_BYTES_PER_POINT != 0L) {
                    throw SplatHeaderException("Raw SPLAT has a partial point record")
                }
                length / RAW_SPLAT_BYTES_PER_POINT
            }
            ArSplatFormat.SPZ -> {
                val spz = readSpzHeader(file)
                unpackingBytes = spz.unpackingBytes
                spz.pointCount
            }
            ArSplatFormat.PLY -> readPlyHeader(file)
        }
        if (points <= 0L || points > MAX_POINTS) {
            throw SplatHeaderException("Gaussian scan exceeds the point budget")
        }
        return ArSplatHeader(format, points, length, unpackingBytes)
    }

    private class SpzHeader(val pointCount: Long, val unpackingBytes: Long)

    /**
     * Versions 2 and 3 are one gzip file with the header inside, version 4 has a
     * readable header. The packed content is counted to its end, so that a small
     * file cannot unpack into more than the budget.
     */
    private fun readSpzHeader(file: File): SpzHeader =
        BufferedInputStream(FileInputStream(file)).use { input ->
            input.mark(2)
            val packed = input.read() == 0x1f && input.read() == 0x8b
            input.reset()
            if (!packed) {
                val points = spzPointCount(input, versions = 4..4)
                return@use SpzHeader(points, points * SPZ4_UNPACKING_BYTES_PER_POINT)
            }
            try {
                GZIPInputStream(input).use { content ->
                    val points = spzPointCount(content, versions = 2..3)
                    var unpacked = SPZ_HEADER_BYTES.toLong()
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val count = content.read(buffer)
                        if (count < 0) break
                        unpacked += count
                        if (unpacked > MAX_BYTES) {
                            throw SplatHeaderException("Unpacked SPZ exceeds the byte budget")
                        }
                    }
                    // SceneView may hold the content twice while its buffer grows.
                    SpzHeader(points, unpacked * 2)
                }
            } catch (error: ZipException) {
                throw SplatHeaderException("SPZ content is damaged")
            } catch (error: EOFException) {
                throw SplatHeaderException("SPZ content is incomplete")
            }
        }

    private fun spzPointCount(input: InputStream, versions: IntRange): Long {
        val bytes = ByteArray(SPZ_HEADER_BYTES)
        var offset = 0
        while (offset < bytes.size) {
            val count = input.read(bytes, offset, bytes.size - offset)
            if (count < 0) throw SplatHeaderException("SPZ header is incomplete")
            offset += count
        }
        if (!bytes.copyOfRange(0, 4).contentEquals("NGSP".toByteArray(Charsets.US_ASCII))) {
            throw SplatHeaderException("SPZ magic is invalid")
        }
        val header = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        if (header.getInt(4) !in versions) {
            throw SplatHeaderException("SPZ version is unsupported")
        }
        return header.getInt(8).toLong() and 0xffff_ffffL
    }

    private fun readPlyHeader(file: File): Long {
        var binaryLittleEndian = false
        var pointCount: Long? = null
        var lineBytes = ByteArrayOutputStream()
        var totalBytes = 0
        var ended = false
        FileInputStream(file).use { input ->
            while (totalBytes < MAX_PLY_HEADER_BYTES) {
                val next = input.read()
                if (next < 0) break
                totalBytes += 1
                if (next == '\n'.code) {
                    val line = lineBytes.toString(Charsets.US_ASCII.name()).trim()
                    when {
                        line == "format binary_little_endian 1.0" -> binaryLittleEndian = true
                        line.startsWith("element vertex ") -> {
                            pointCount = line.substringAfterLast(' ').toLongOrNull()
                        }
                        line == "end_header" -> {
                            ended = true
                            break
                        }
                    }
                    lineBytes = ByteArrayOutputStream()
                } else if (next != '\r'.code) {
                    lineBytes.write(next)
                }
            }
        }
        if (!ended || !binaryLittleEndian) {
            throw SplatHeaderException("PLY must have a binary little-endian header")
        }
        return pointCount ?: throw SplatHeaderException("PLY vertex count is missing")
    }
}

internal data class ArSplatVector3(val x: Float, val y: Float, val z: Float)

/** Validated manifest transform applied inside the placed world anchor. */
internal data class ArSplatPlacementTransform(
    val scaleMetres: Float = DEFAULT_SCALE_METRES,
    val recordedScale: ArSplatVector3? = null,
    val position: ArSplatVector3 = ArSplatVector3(0f, 0f, 0f),
    val orientation: FloatArray = floatArrayOf(1f, 0f, 0f, 0f),
    val floorOrigin: ArSplatVector3 = ArSplatVector3(0f, 1f, 0f),
) {
    /** Metres the scan is fitted to, or null when its size was recorded. */
    val fitMetres: Float? get() = if (recordedScale == null) scaleMetres else null

    companion object {
        const val DEFAULT_SCALE_METRES = 1.2f
        private const val MIN_SCALE = 1e-6f
        private const val MAX_SCALE = 1e4f

        fun parse(arguments: Map<*, *>): ArSplatPlacementTransform? {
            fun vec3(value: Any?, fallback: ArSplatVector3): ArSplatVector3? {
                if (value == null) return fallback
                val items = when (value) {
                    is List<*> -> value.takeIf {
                        it.size == 3 && it.all { item -> item is Number }
                    }
                    is Map<*, *> -> listOf(value["x"], value["y"], value["z"])
                        .takeIf { items -> items.all { it is Number } }
                    else -> null
                } ?: return null
                val result = ArSplatVector3(
                    (items[0] as Number).toFloat(),
                    (items[1] as Number).toFloat(),
                    (items[2] as Number).toFloat(),
                )
                return result.takeIf {
                    it.x.isFinite() && it.y.isFinite() && it.z.isFinite()
                }
            }

            val scaleRaw = arguments["scaleMetres"]
            val scaleMetres = (scaleRaw as? Number)?.toFloat() ?: DEFAULT_SCALE_METRES
            if (!scaleMetres.isFinite() || scaleMetres !in MIN_SCALE..MAX_SCALE) {
                return null
            }
            if (scaleRaw != null && scaleRaw !is Number) return null
            val scaleFallback = ArSplatVector3(1f, 1f, 1f)
            val recordedScale = vec3(arguments["recordedScale"], scaleFallback)
                ?: return null
            val hasRecordedScale = arguments["recordedScale"] != null
            if (hasRecordedScale &&
                listOf(recordedScale.x, recordedScale.y, recordedScale.z).any {
                    it !in MIN_SCALE..MAX_SCALE
                }
            ) return null
            val position = vec3(arguments["splatPosition"], ArSplatVector3(0f, 0f, 0f))
                ?: return null
            if (listOf(position.x, position.y, position.z).any { kotlin.math.abs(it) > 1e6f }) {
                return null
            }
            val floorOrigin = vec3(arguments["floorOrigin"], ArSplatVector3(0f, 1f, 0f))
                ?: return null
            if (listOf(floorOrigin.x, floorOrigin.y, floorOrigin.z).any { kotlin.math.abs(it) > 1f }) {
                return null
            }

            val rawOrientation = arguments["orientation"]
            val orientationList = if (rawOrientation == null) {
                listOf(1f, 0f, 0f, 0f)
            } else {
                val values = when (rawOrientation) {
                    is List<*> -> rawOrientation.takeIf {
                        it.size == 4 && it.all { value -> value is Number }
                    }
                    is Map<*, *> -> listOf(
                        rawOrientation["x"],
                        rawOrientation["y"],
                        rawOrientation["z"],
                        rawOrientation["w"],
                    ).takeIf { items -> items.all { it is Number } }
                    else -> null
                } ?: return null
                values.map { (it as Number).toFloat() }
            }
            if (orientationList.any { !it.isFinite() }) return null
            val norm = kotlin.math.sqrt(orientationList.sumOf { (it * it).toDouble() }).toFloat()
            if (!norm.isFinite() || norm <= 1e-6f) return null
            val orientation = orientationList.map { it / norm }.toFloatArray()
            return ArSplatPlacementTransform(
                scaleMetres = scaleMetres,
                recordedScale = if (hasRecordedScale) recordedScale else null,
                position = position,
                orientation = orientation,
                floorOrigin = floorOrigin,
            )
        }
    }
}
