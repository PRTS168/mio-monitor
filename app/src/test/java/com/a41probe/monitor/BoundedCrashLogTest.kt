package com.a41probe.monitor

import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class BoundedCrashLogTest {
    @get:Rule val temporary = TemporaryFolder()

    @Test fun keepsRecentRecordsWhenHistoryExceedsLineLimit() {
        val old = (1..2100).joinToString("\n") { "old-$it" }
        val result = BoundedCrashLog.bounded("newest\nmiddle\n$old")
        assertTrue(result.startsWith("newest\nmiddle\nold-1"))
        assertFalse(result.contains("old-2100"))
        assertTrue(result.lines().size <= BoundedCrashLog.MAX_LINES)
    }

    @Test fun boundsMultibyteTextWithoutSplittingUnicode() {
        val result = BoundedCrashLog.bounded("最新异常\n" + "温度🌡".repeat(100_000))
        assertTrue(result.startsWith("最新异常"))
        assertTrue(result.toByteArray(Charsets.UTF_8).size <= BoundedCrashLog.MAX_BYTES)
        assertFalse(result.contains('\uFFFD'))
        assertTrue(result.endsWith("[日志已截断]"))
    }

    @Test fun serializesConcurrentWritesAndBoundsHugeExceptions() {
        val file = File(temporary.root, "crash.log")
        BoundedCrashLog.append(file, "earliest\n", IllegalStateException("x".repeat(400_000)))
        val threads = (1..4).map { index ->
            Thread { BoundedCrashLog.append(file, "record-$index\n", RuntimeException("message-$index")) }
        }
        threads.forEach { it.start() }
        threads.forEach { it.join() }
        val result = file.readText()
        (1..4).forEach { assertTrue(result.contains("record-$it")) }
        assertTrue(file.length() <= BoundedCrashLog.MAX_BYTES)
        assertTrue(result.lines().size <= BoundedCrashLog.MAX_LINES)
        assertFalse(File(temporary.root, "crash.log.tmp").exists())
    }
}
