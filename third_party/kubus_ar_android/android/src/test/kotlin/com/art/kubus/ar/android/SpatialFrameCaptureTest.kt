package com.art.kubus.ar.android

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SpatialFrameCaptureTest {
    @Test
    fun yuvPlaneCopyHonorsRowAndPixelStrides() {
        val y = CopiedFramePlane(
            byteArrayOf(1, 2, 3, 4, 99, 99, 5, 6, 7, 8),
            rowStride = 6,
            pixelStride = 1,
            bufferStart = 0,
        )
        val u = CopiedFramePlane(
            byteArrayOf(9, 99, 10, 99),
            rowStride = 4,
            pixelStride = 2,
            bufferStart = 0,
        )
        val v = CopiedFramePlane(
            byteArrayOf(11, 99, 12, 99),
            rowStride = 4,
            pixelStride = 2,
            bufferStart = 0,
        )

        assertArrayEquals(
            byteArrayOf(1, 2, 3, 4, 5, 6, 7, 8, 11, 9, 12, 10),
            SpatialFrameCapture.toNv21(4, 2, y, u, v),
        )
    }

    @Test
    fun frameReplyIsClaimedOnceAndDisposeHandsBackWhatIsUnanswered() {
        val gate = SpatialFrameReplyGate()
        val first = Any()
        val afterDispose = Any()
        assertTrue(gate.register(first))
        assertTrue(gate.claim(first))
        assertFalse(gate.claim(first))

        assertTrue(gate.register(afterDispose))
        assertEquals(listOf(afterDispose), gate.dispose())
        assertFalse(gate.claim(afterDispose))
        assertEquals(emptyList<Any>(), gate.dispose())
        assertFalse(gate.register(Any()))
    }
}
