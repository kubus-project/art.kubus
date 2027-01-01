package com.art.kubus.ar.android

internal enum class ModelNodeReply {
    AVAILABLE,
    FAILED,
    CANCELLED,
}

/** Claims the single terminal reply for one model item. */
internal class ModelNodeReplyGate {
    private var answered = false

    @Synchronized
    fun claim(reply: ModelNodeReply): ModelNodeReply? {
        if (answered) return null
        answered = true
        return reply
    }
}
