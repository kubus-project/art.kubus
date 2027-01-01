package com.art.kubus.ar.android

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.io.RandomAccessFile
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
            put(12)
            put(0)
            put(0)
            put(0)
        }.array()

    private fun temporaryFile(bytes: ByteArray, suffix: String): File =
        File.createTempFile("splat-header-", suffix).apply { writeBytes(bytes) }
}
