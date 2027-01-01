package com.a41probe.monitor.data.monitor

/** Pure state machine: late scan/request callbacks can never complete newer work. */
internal class ResolveQueue<T> {
    data class Request<T>(val epoch: Long, val name: String, val value: T, val retried: Boolean = false)
    private val queue = ArrayDeque<Request<T>>()
    private val seen = HashSet<String>()
    private var epoch = 0L
    private var enabled = false
    private var pending: Request<T>? = null

    fun start(): Long {
        stop()
        enabled = true
        return epoch
    }
    fun stop() {
        epoch++
        enabled = false
        queue.clear()
        seen.clear()
        pending = null
    }
    fun active(token: Long): Boolean = enabled && token == epoch
    fun add(token: Long, name: String, value: T) {
        if (active(token) && seen.add(name)) queue.addLast(Request(token, name, value))
    }
    fun lost(token: Long, name: String): Boolean {
        if (!active(token)) return false
        seen.remove(name)
        queue.removeAll { it.name == name }
        if (pending?.name == name) pending = null
        return true
    }
    fun next(): Request<T>? {
        if (!enabled || pending != null) return null
        return queue.removeFirstOrNull()?.also { pending = it }
    }
    fun current(request: Request<T>): Boolean = active(request.epoch) && pending === request
    fun present(request: Request<T>): Boolean = current(request) && request.name in seen
    fun finish(request: Request<T>, retry: Boolean = false): Boolean {
        if (!current(request)) return false
        pending = null
        if (retry && !request.retried && request.name in seen) {
            queue.addLast(request.copy(retried = true))
        }
        return true
    }
}
