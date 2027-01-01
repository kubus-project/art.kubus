package com.art.kubus.ar.android

import java.util.Collections
import java.util.IdentityHashMap

/** Settles each frame request exactly once: by the worker, or by teardown with a cancellation. */
internal class SpatialFrameReplyGate {
    private val lock = Any()
    private val pending: MutableSet<Any> = Collections.newSetFromMap(IdentityHashMap<Any, Boolean>())
    private var disposed = false

    fun register(request: Any): Boolean = synchronized(lock) {
        !disposed && pending.add(request)
    }

    fun claim(request: Any): Boolean = synchronized(lock) {
        !disposed && pending.remove(request)
    }

    /** Ends the gate and hands back the requests nobody has answered yet. */
    fun dispose(): List<Any> = synchronized(lock) {
        disposed = true
        pending.toList().also { pending.clear() }
    }
}
