package com.art.kubus.ar.android

import io.github.sceneview.core.splat.SplatParser
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.io.RandomAccessFile
import java.util.zip.GZIPOutputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class SplatHeaderReaderTest {
    @Test
    fun readsRawSplatPointCountFromItsFixedRecordSize() {
        val file = temporaryFile(ByteArray(64), ".splat")
        try {
            val header = SplatHeaderReader.read(file, "splat")
            assertEquals(ArSplatFormat.SPLAT, header.format)
            assertEquals(2L, header.pointCount)
        } finally {
            file.delete()
        }
    }

    @Test
    fun readsSpzVersionAndPointCountFromTheHeader() {
        val file = temporaryFile(spzHeader(4, 321), ".spz")
        try {
            val header = SplatHeaderReader.read(file, "spz")
            assertEquals(ArSplatFormat.SPZ, header.format)
            assertEquals(321L, header.pointCount)
        } finally {
            file.delete()
        }
    }

    @Test
    fun readsTheHeaderInsideAPackedSpz() {
        for (version in 2..3) {
            val content = spzHeader(version, 321) + ByteArray(321 * 20)
            val packed = gzip(content)
            val file = temporaryFile(packed, ".spz")
            try {
                val header = SplatHeaderReader.read(file, "spz")
                assertEquals(ArSplatFormat.SPZ, header.format)
                assertEquals(321L, header.pointCount)
                assertEquals(packed.size.toLong(), header.fileBytes)
                assertEquals(content.size * 2L, header.unpackingBytes)
            } finally {
                file.delete()
            }
        }
    }

    @Test
    fun sceneViewReadsTheSamePackedSpz() {
        // 9 + 1 + 3 + 3 bytes and a rotation of 3 (version 2) or 4 bytes a point.
        for ((version, stride) in listOf(2 to 19, 3 to 20)) {
            val packed = gzip(spzHeader(version, 7) + ByteArray(7 * stride) { 64 })
            val file = temporaryFile(packed, ".spz")
            try {
                val cloud = SplatParser.parse(packed, "scan.spz", 1L shl 20)
                assertEquals(SplatHeaderReader.read(file, "spz").pointCount, cloud.count.toLong())
            } finally {
                file.delete()
            }
        }
    }

    @Test
    fun refusesAPackedSpzThatIsDamagedCutForeignOrTooNewForItsContainer() {
        val good = gzip(spzHeader(3, 50) + ByteArray(50 * 20) { it.toByte() })
        val damaged = good.copyOf().also { it[good.size - 6] = (it[good.size - 6] + 1).toByte() }
        for (bytes in listOf(
            good.copyOf(good.size - 10),
            good.copyOf(5),
            good.copyOf(2),
            good.copyOf(1),
            ByteArray(0),
            spzHeader(4, 50).copyOf(15),
            damaged,
            gzip("not a scan at all, only text".toByteArray(Charsets.US_ASCII)),
            gzip(ByteArray(3)),
            gzip(spzHeader(1, 50) + ByteArray(50 * 20)),
            gzip(spzHeader(4, 50) + ByteArray(50 * 20)),
            spzHeader(3, 50),
        )) {
            val file = temporaryFile(bytes, ".spz")
            try {
                assertThrows(SplatHeaderException::class.java) {
                    SplatHeaderReader.read(file, "spz")
                }
            } finally {
                file.delete()
            }
        }
    }

    @Test
    fun refusesASmallSpzThatUnpacksBeyondTheByteBudget() {
        val packed = ByteArrayOutputStream().also { out ->
            GZIPOutputStream(out).use { gzip ->
                gzip.write(spzHeader(3, 50))
                val block = ByteArray(1024 * 1024)
                repeat((SplatHeaderReader.MAX_BYTES / block.size).toInt()) { gzip.write(block) }
            }
        }.toByteArray()
        val file = temporaryFile(packed, ".spz")
        try {
            assertThrows(SplatHeaderException::class.java) {
                SplatHeaderReader.read(file, "spz")
            }
        } finally {
            file.delete()
        }
    }

    @Test
    fun readsBinaryLittleEndianPlyVertexCount() {
        val headerBytes = (
            "ply\nformat binary_little_endian 1.0\n" +
                "element vertex 123\nproperty float x\nend_header\n"
            ).toByteArray(Charsets.US_ASCII)
        val file = temporaryFile(headerBytes, ".ply")
        try {
            val header = SplatHeaderReader.read(file, "ply")
            assertEquals(ArSplatFormat.PLY, header.format)
            assertEquals(123L, header.pointCount)
        } finally {
            file.delete()
        }
    }

    @Test
    fun refusesUnsupportedFormatAndPointCountBeforeParserAllocation() {
        val wrongFormat = temporaryFile(spzHeader(1, 10), ".spz")
        val tooManyPoints = temporaryFile(spzHeader(4, SplatHeaderReader.MAX_POINTS.toInt() + 1), ".spz")
        try {
            assertThrows(SplatHeaderException::class.java) {
                SplatHeaderReader.read(wrongFormat, "sog")
            }
            assertThrows(SplatHeaderException::class.java) {
                SplatHeaderReader.read(tooManyPoints, "spz")
            }
        } finally {
            wrongFormat.delete()
            tooManyPoints.delete()
        }
    }

    @Test
    fun refusesOversizeFileBeforeReadingItsPayload() {
        val file = File.createTempFile("splat-size-", ".spz")
        try {
            RandomAccessFile(file, "rw").use {
                it.setLength(SplatHeaderReader.MAX_BYTES + 1)
            }
            assertThrows(SplatHeaderException::class.java) {
                SplatHeaderReader.read(file, "spz")
            }
        } finally {
            file.delete()
        }
    }

    private fun spzHeader(version: Int, points: Int): ByteArray =
        ByteBuffer.allocate(16).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("NGSP".toByteArray(Charsets.US_ASCII))
            putInt(version)
            putInt(points)
            put(0) // degree of the spherical harmonics
            put(12) // fractional bits of a position
            put(0)
            put(0)
        }.array()

    private fun gzip(content: ByteArray): ByteArray =
        ByteArrayOutputStream().also { out ->
            GZIPOutputStream(out).use { it.write(content) }
        }.toByteArray()

    private fun temporaryFile(bytes: ByteArray, suffix: String): File =
        File.createTempFile("splat-header-", suffix).apply { writeBytes(bytes) }
}
