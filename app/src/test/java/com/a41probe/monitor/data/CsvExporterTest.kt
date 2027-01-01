package com.a41probe.monitor.data

import org.junit.Assert.*
import org.junit.Test

class CsvExporterTest {
    @Test fun keepsBomChineseAndQuotedFields() {
        val csv = CsvExporter.buildCsv(Snapshot(), emptyMap(), "测试,\"设备\"", "test", 1000L)
        assertTrue(csv.startsWith("\uFEFF# META\n"))
        assertTrue(csv.contains("\"测试,\"\"设备\"\"\""))
        assertTrue(csv.contains("# RAW"))
        assertTrue(csv.contains("# RENDERED"))
        assertTrue(csv.contains("\"meta.exported_epoch_ms\",\"1000\""))
    }

    @Test fun usesDisplayedPowerAndKeepsMissingReadingsBlank() {
        val csv = CsvExporter.buildCsv(Snapshot(), emptyMap(), "test", "test")
        assertTrue(csv.contains("\"battery.power_shown\",\"\",\"W\""))
        assertTrue(csv.contains("\"battery.capacity\",\"\",\"%\""))
    }

    @Test fun escapesNewlinesWithoutChangingData() {
        assertEquals("\"a\n\"\"b\"\"\"", CsvExporter.csvEscape("a\n\"b\""))
    }
}
