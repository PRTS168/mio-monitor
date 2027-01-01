package com.a41probe.monitor.data.monitor

/** Identity-based ownership also guards state writes, not just map cleanup. */
internal class OwnedSessions<T : Any> {
    private val values = HashMap<String, T>()

    @Synchronized fun replace(key: String, owner: T): T? = values.put(key, owner)
    @Synchronized fun contains(key: String): Boolean = values.containsKey(key)
    @Synchronized fun remove(key: String): T? = values.remove(key)
    @Synchronized fun remove(key: String, owner: T): Boolean {
        if (values[key] !== owner) return false
        values.remove(key)
        return true
    }
    @Synchronized fun current(key: String, owner: T): Boolean = values[key] === owner
    @Synchronized fun withCurrent(key: String, owner: T, action: () -> Unit): Boolean {
        if (values[key] !== owner) return false
        action()
        return true
    }
    @Synchronized fun drain(): List<T> = values.values.toList().also { values.clear() }
}
