package com.art.kubus.ar.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ModelNodeReplyGateTest {
    @Test
    fun availableAnswersOnce() {
        val gate = ModelNodeReplyGate()

        assertEquals(ModelNodeReply.AVAILABLE, gate.claim(ModelNodeReply.AVAILABLE))
    }

    @Test
    fun availableTwiceAnswersOnlyOnce() {
        val gate = ModelNodeReplyGate()

        assertEquals(ModelNodeReply.AVAILABLE, gate.claim(ModelNodeReply.AVAILABLE))
        assertNull(gate.claim(ModelNodeReply.AVAILABLE))
    }

    @Test
    fun failedAnswersOnce() {
        val gate = ModelNodeReplyGate()

        assertEquals(ModelNodeReply.FAILED, gate.claim(ModelNodeReply.FAILED))
        assertNull(gate.claim(ModelNodeReply.AVAILABLE))
    }

    @Test
    fun removalCancelsOnce() {
        val gate = ModelNodeReplyGate()

        assertEquals(ModelNodeReply.CANCELLED, gate.claim(ModelNodeReply.CANCELLED))
        assertNull(gate.claim(ModelNodeReply.AVAILABLE))
    }

    @Test
    fun shutdownCancelsOnce() {
        val gate = ModelNodeReplyGate()

        assertEquals(ModelNodeReply.CANCELLED, gate.claim(ModelNodeReply.CANCELLED))
        assertNull(gate.claim(ModelNodeReply.FAILED))
    }

    @Test
    fun stateAfterRemovalIsIgnored() {
        val gate = ModelNodeReplyGate()

        gate.claim(ModelNodeReply.CANCELLED)

        assertNull(gate.claim(ModelNodeReply.AVAILABLE))
        assertNull(gate.claim(ModelNodeReply.FAILED))
    }
}
