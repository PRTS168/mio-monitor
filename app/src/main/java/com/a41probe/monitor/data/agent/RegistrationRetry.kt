package com.a41probe.monitor.data.agent

/** At most five attempts per registration, with bounded exponential delays. */
internal class RegistrationRetry(private val maxAttempts: Int = 5) {
    private var attempts = 0
    fun reset() { attempts = 0 }
    fun beginAttempt() { attempts++ }
    fun nextDelayMs(): Long? =
        if (attempts >= maxAttempts) null else (1_000L shl (attempts - 1).coerceIn(0, 4))
}
