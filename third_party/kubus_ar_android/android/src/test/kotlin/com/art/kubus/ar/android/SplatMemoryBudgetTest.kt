package com.art.kubus.ar.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SplatMemoryBudgetTest {
    @Test
    fun estimatesRendererDecodedFileAndMarginFromSceneViewFigures() {
        val need = SplatMemoryBudget.estimate(
            pointCount = 400_000L,
            fileBytes = 50L * 1024L * 1024L,
            isLowRamDevice = false,
        )

        assertEquals(51_200_000L, need.rendererBytes)
        assertEquals(22_400_000L, need.decodedBytes)
        assertEquals(52_428_800L, need.fileBytes)
        assertEquals(33_554_432L, need.marginBytes)
        assertEquals(159_583_232L, need.processBytes)
        assertEquals(108_383_232L, need.javaHeapBytes)
    }

    @Test
    fun requiresBothSystemAndJavaHeapHeadroomAndRejectsLowMemoryState() {
        val need = SplatMemoryBudget.estimate(100L, 3_200L, false)
        assertTrue(
            SplatMemoryBudget.hasHeadroom(
                pointCount = 100L,
                fileBytes = 3_200L,
                availableMemoryBytes = need.processBytes + 1_000L,
                thresholdBytes = 1_000L,
                lowMemory = false,
                isLowRamDevice = false,
                freeJavaHeapBytes = need.javaHeapBytes,
            ),
        )
        assertFalse(
            SplatMemoryBudget.hasHeadroom(
                pointCount = 100L,
                fileBytes = 3_200L,
                availableMemoryBytes = need.processBytes + 999L,
                thresholdBytes = 1_000L,
                lowMemory = false,
                isLowRamDevice = false,
                freeJavaHeapBytes = need.javaHeapBytes,
            ),
        )
        assertFalse(
            SplatMemoryBudget.hasHeadroom(
                pointCount = 100L,
                fileBytes = 3_200L,
                availableMemoryBytes = need.processBytes + 1_000L,
                thresholdBytes = 1_000L,
                lowMemory = true,
                isLowRamDevice = false,
                freeJavaHeapBytes = need.javaHeapBytes,
            ),
        )
    }

    @Test
    fun lowRamDevicesKeepTheLargerMarginAndHeapHeadroomMatchesSceneView() {
        val normal = SplatMemoryBudget.estimate(1L, 32L, false)
        val lowRam = SplatMemoryBudget.estimate(1L, 32L, true)
        assertEquals(32L * 1024L * 1024L, normal.marginBytes)
        assertEquals(64L * 1024L * 1024L, lowRam.marginBytes)
        assertEquals(320L, SplatMemoryBudget.javaHeapHeadroom(512L, 256L, 64L))
    }
}
