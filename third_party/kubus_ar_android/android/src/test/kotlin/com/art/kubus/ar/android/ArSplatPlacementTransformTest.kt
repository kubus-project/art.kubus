package com.art.kubus.ar.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ArSplatPlacementTransformTest {
    @Test
    fun parsesRecordedScaleOrientationAndFloorOrigin() {
        val transform = ArSplatPlacementTransform.parse(
            mapOf(
                "scaleMetres" to 1.7,
                "recordedScale" to mapOf("x" to 1.0, "y" to 2.0, "z" to 0.5),
                "orientation" to mapOf(
                    "x" to 0.0,
                    "y" to 0.0,
                    "z" to 0.7071068,
                    "w" to 0.7071068,
                ),
                "floorOrigin" to mapOf("x" to 0.0, "y" to 1.0, "z" to 0.0),
            ),
        )!!

        assertEquals(1.7f, transform.scaleMetres)
        assertEquals(
            listOf(1f, 2f, 0.5f),
            listOf(
                transform.recordedScale!!.x,
                transform.recordedScale!!.y,
                transform.recordedScale!!.z,
            ),
        )
        assertEquals(0.7071068f, transform.orientation[2])
        assertEquals(1f, transform.floorOrigin.y)
        assertNull(transform.fitMetres)
    }

    @Test
    fun defaultsToNamedFloorFitWhenNoServerTransformExists() {
        val transform = ArSplatPlacementTransform.parse(emptyMap<String, Any>())!!

        assertEquals(ArSplatPlacementTransform.DEFAULT_SCALE_METRES, transform.scaleMetres)
        assertEquals(1f, transform.orientation[0])
        assertEquals(0f, transform.orientation[3])
        assertEquals(1f, transform.floorOrigin.y)
        assertNull(transform.recordedScale)
        assertEquals(ArSplatPlacementTransform.DEFAULT_SCALE_METRES, transform.fitMetres)
    }

    @Test
    fun refusesNonFiniteOrNonPositiveRecordedTransformValues() {
        assertNull(
            ArSplatPlacementTransform.parse(
                mapOf("scaleMetres" to Double.NaN),
            ),
        )
        assertNull(
            ArSplatPlacementTransform.parse(
                mapOf("recordedScale" to listOf(1.0, 0.0, 1.0)),
            ),
        )
        assertNull(
            ArSplatPlacementTransform.parse(
                mapOf("scaleMetres" to 10_001.0),
            ),
        )
    }
}
