package com.art.kubus.ar.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ArPlacementTransformTest {
    @Test
    fun parsesFiniteLocalYawAndPositiveScale() {
        val transform = ArPlacementTransform.parse(
            mapOf("localYawRadians" to (Math.PI / 2), "localScale" to 1.5),
        )

        assertEquals(Math.PI / 2, transform?.localYawRadians?.toDouble() ?: 0.0, 0.0001)
        assertEquals(90f, transform?.localYawDegrees ?: 0f, 0.0001f)
        assertEquals(1.5f, transform?.localScale ?: 0f, 0.0001f)
    }

    @Test
    fun rejectsInvalidTransformsAndPreservesOmittedValues() {
        val original = ArPlacementTransform(localYawRadians = 0.25f, localScale = 2f)

        assertEquals(original, ArPlacementTransform.parse(emptyMap<Any, Any>(), original))
        assertNull(ArPlacementTransform.parse(mapOf("localScale" to 0)))
        assertNull(ArPlacementTransform.parse(mapOf("localYawRadians" to Double.NaN)))
    }
}
