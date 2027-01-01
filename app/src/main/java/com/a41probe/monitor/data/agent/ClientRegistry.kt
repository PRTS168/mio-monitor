package com.a41probe.monitor.data.agent

/** Admission and teardown share one lock; connection IDs are independent of peer IPs. */
internal class ClientRegistry<T>(private val limit: Int = 8) {
    private val clients = LinkedHashMap<Long, T>()
    private var accepting = true
    @Synchronized fun add(id: Long, client: T): Boolean {
        if (!accepting || clients.size >= limit || clients.containsKey(id)) return false
        clients[id] = client
        return true
    }
    @Synchronized fun remove(id: Long) { clients.remove(id) }
    @Synchronized fun snapshot(): List<T> = clients.values.toList()
    @Synchronized fun seal(): List<T> = snapshot().also { accepting = false }
    @Synchronized fun drain(): List<T> = seal().also { clients.clear() }
    @get:Synchronized val size: Int get() = clients.size
}
