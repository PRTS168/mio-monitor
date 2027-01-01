package com.a41probe.monitor.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ThermalPoliciesTest {
    @Test fun pmicElectricalNamesAreExcludedWithoutDiscardingRealOrUnknownPmicTemperatures() {
        listOf(
            "pm8350b-ibat-lvl0", "pm8350c-bcl-lvl2", "PM8998_BCL_LEVEL1",
            "pm1234a-bcl-voltage", "pm8350b_vbat", "pm8350b-isense-trim",
        ).forEach { name ->
            assertNull(name, TelemetryParsers.thermalZone(0, name, -1328, DataState.UNAVAILABLE))
        }
        listOf(
            "pm8350b-therm", "pm8998_tz", "pm8350b-bcl-lvl0-therm",
            "socd", "socd-therm", "bcl-warn", "vendor-new-zone",
        ).forEach { name ->
            assertEquals(name, -1.328, TelemetryParsers.thermalZone(0, name, -1328, DataState.UNAVAILABLE)?.tempC)
        }
    }

    @Test fun liveHalTypesDisambiguateSysfsNamesWithoutADefaultSocNameBlacklist() {
        val parsed = ThermalDumpParser.parse("""
            Cached temperatures:
                Temperature{mValue=6.0, mType=8, mName=cached-only, mStatus=0}
            Current temperatures from HAL:
                Temperature{mValue=6.0, mType=8, mName=socd, mStatus=0}
                Temperature{mValue=-1328.0, mType=BCL_CURRENT, mName=vendor-current, mStatus=0}
                Temperature{mValue=6.0, mType=BCL_PERCENTAGE, mName=shared, mStatus=0}
                Temperature{mValue=42.0, mType=13, mName=SHARED, mStatus=0}
                Temperature{mValue=-4.0, mType=42, mName=vendor-new-zone, mStatus=0}
        """.trimIndent())!!
        assertEquals(setOf("socd", "vendor-current"), parsed.nonTemperatureNames)
        assertEquals(listOf("SHARED", "vendor-new-zone"), parsed.temps.map { it.name })
        val names = listOf(" SocD ", "vendor-current", "shared", "cached-only", "socd-therm", "vendor-new-zone")
        val zones = names.mapIndexed { id, name -> ThermalZone(id, name, 0.0) }
        assertEquals(names.drop(2), ThermalSemantics.temperatureZones(zones, parsed).map { it.name })
        assertEquals(zones, ThermalSemantics.temperatureZones(zones, null))
        val temperatureHal = ThermalDumpParser.parse("Current temperatures from HAL:\nTemperature{mValue=42.0, mType=SOC, mName=socd, mStatus=0}")!!
        assertEquals(zones, ThermalSemantics.temperatureZones(zones, temperatureHal))
    }

    @Test fun bulkReadingsApplyHalEvidenceBeforeSnapshotStatisticsAndKeepSourceMetadata() {
        val bulk = BulkReader.parseBulk("""
            /sys/class/thermal/thermal_zone0/temp:-1328
            /sys/class/thermal/thermal_zone1/temp:0
            /sys/class/thermal/thermal_zone2/temp:6
            /sys/class/thermal/thermal_zone3/temp:-5000
            /sys/class/thermal/thermal_zone4/temp:0
            ==LOAD==
            0.1 0.2 0.3 1/100 200
        """.trimIndent(), mapOf(
            0 to "pm8350b-ibat-lvl0", 1 to "pm8350c-bcl-lvl1", 2 to "socd",
            3 to "cpu-thermal", 4 to "pm8998_tz",
        ), emptyMap(), Priv.SHIZUKU)!!
        val hal = ThermalDumpParser.parse("Current temperatures from HAL:\nTemperature{mValue=6.0, mType=8, mName=socd, mStatus=0}")!!
        val zones = ThermalSemantics.temperatureZones(bulk.zones, hal)
        assertEquals(listOf("cpu-thermal", "pm8998_tz"), zones.map { it.name })
        assertEquals(listOf(-5.0, 0.0), zones.map { it.tempC })
        assertEquals(listOf(-5000, 0), zones.map { it.tempMC })
        assertTrue(zones.all { it.priv == Priv.SHIZUKU && it.state == DataState.OK })
        assertNotNull(bulk.load)
        assertEquals(-2.5, Snapshot(thermalAll = zones).thermalAvg)
    }

    @Test fun sourceUnitsAreExplicitAndInvalidBatterySysfsFallsBackToBroadcast() {
        assertEquals(0.037, ThermalSemantics.milliCelsius(37))
        assertEquals(37.0, ThermalSemantics.milliCelsius(37_000))
        assertEquals(37.0, ThermalSemantics.deciCelsius(370))
        assertEquals(37.0, ThermalSemantics.batteryTemperature(-2730, 370))
        assertEquals(-0.1, ThermalSemantics.batteryTemperature(null, -1))
        assertNull(ThermalSemantics.batteryTemperature(Int.MAX_VALUE, Int.MIN_VALUE))
    }

    @Test fun peripheralNamesAndZeroOrSubzeroTemperaturesAreNotAssumedInvalid() {
        listOf("usb", "usb-therm", "mmw_pa0", "sdr-therm", "sub1-therm", "camera-0", "vendor-new-zone").forEach { name ->
            val zone = TelemetryParsers.thermalZone(0, name, 25_000, DataState.NEED_PRIV, Priv.FREE)
            assertEquals(name, zone?.name)
            assertEquals(25.0, zone?.tempC)
            assertEquals(Priv.FREE, zone?.priv)
        }
        val cold = TelemetryParsers.thermalZone(0, "cpu-thermal", -5_000, DataState.UNAVAILABLE)!!
        val zero = TelemetryParsers.thermalZone(1, "ambient", 0, DataState.UNAVAILABLE)!!
        val snapshot = Snapshot(thermalAll = listOf(cold, zero))
        assertEquals(listOf(0.0, -5.0), ThermalReader.topN(snapshot.thermalAll).map { it.tempC })
        assertEquals(-5.0, snapshot.maxThermal?.tempC)
        assertEquals(-2.5, snapshot.thermalAvg)
        listOf("bcl-lvl0", "BCL_LVL1", "ibat-lvl2", "vbat").forEach { name ->
            assertNull(TelemetryParsers.thermalZone(0, name, 33_000, DataState.UNAVAILABLE))
        }
    }

    @Test fun ambiguousNamesDoNotEstablishAJunctionTemperature() {
        val snapshot = Snapshot(thermalAll = listOf(
            ThermalZone(0, "ap-therm", 90.0),
            ThermalZone(1, "socd", 95.0),
            ThermalZone(2, "CPU0", 41.0),
            ThermalZone(3, "usb-therm", 99.0),
        ))
        assertEquals("CPU0", snapshot.maxThermal?.name)
        assertNull(Snapshot(thermalAll = snapshot.thermalAll.filter { it.name != "CPU0" }).maxThermal)
    }

    @Test fun currentHalSectionDoesNotRequireACoolingSectionAndSkipsCachedValues() {
        val parsed = ThermalDumpParser.parse("""
            Thermal Status: 2
            Cached temperatures:
                Temperature{mValue=99.0, mType=0, mName=CPU0, mStatus=0}
            Current temperatures from HAL:
                Temperature{mValue=34.9, mType=0, mName=CPU0, mStatus=0}
                Temperature{mValue=0.0, mType=18, mName=ambient, mStatus=0}
        """.trimIndent())!!
        assertEquals(2, parsed.status)
        assertEquals(listOf(34.9, 0.0), parsed.temps.map { it.tempC })
    }

    @Test fun halElectricalTypesAreExcludedButUsbPaAndUnknownTemperatureTypesRemain() {
        val parsed = ThermalDumpParser.parse("""
            Current temperatures from HAL:
                Temperature{mValue=4200.0, mType=6, mName=BCL, mStatus=0}
                Temperature{mValue=25.0, mType=7, mName=ibat, mStatus=0}
                Temperature{mValue=50.0, mType=8, mName=soc, mStatus=0}
                Temperature{mValue=32.0, mType=4, mName=usb, mStatus=0}
                Temperature{mValue=40.0, mType=5, mName=pa, mStatus=0}
                Temperature{mValue=-4.0, mType=42, mName=vendor, mStatus=0}
            Current cooling devices from HAL:
                Temperature{mValue=100.0, mType=0, mName=notCurrent, mStatus=0}
        """.trimIndent())!!
        assertEquals(listOf("usb", "pa", "vendor"), parsed.temps.map { it.name })
        assertEquals(listOf(32.0, 40.0, -4.0), parsed.temps.map { it.tempC })
    }

    @Test fun nonFiniteAndOutOfRangeHalValuesStayUnavailable() {
        val parsed = ThermalDumpParser.parse("""
            Thermal Status: 9
            Current temperatures from HAL:
                Temperature{mValue=NaN, mType=0, mName=CPU0, mStatus=0}
                Temperature{mValue=Infinity, mType=1, mName=GPU0, mStatus=0}
                Temperature{mValue=-273.0, mType=3, mName=skin, mStatus=0}
                Temperature{mValue=999.0, mType=2, mName=battery, mStatus=0}
        """.trimIndent())!!
        assertNull(parsed.status)
        assertEquals(4, parsed.temps.size)
        assertTrue(parsed.temps.all { it.tempC == null })
        assertNull(ThermalDumpParser.parse("Permission Denial: can't dump thermalservice"))
    }

    @Test fun frameworkAndHidlThresholdsKeepExactSensorNameAndCanonicalType() {
        val parsed = ThermalDumpParser.parse("""
            Temperature static thresholds from HAL:
                TemperatureThreshold{mType=0, mName=CPU0, mHotThrottlingThresholds=[NaN, 45.0, 60.0, 85.0, NaN, NaN, 115.0], mColdThrottlingThresholds=[]}
                {.type = GPU, .name = GPU0, .hotThrottlingThresholds = [NaN, NaN, NaN, 90.0, NaN, NaN, 120.0], .coldThrottlingThresholds = []}
                TemperatureThreshold{mType=1, mName=CPU0, mHotThrottlingThresholds=[NaN, NaN, NaN, 80.0, NaN, NaN, 110.0]}
                TemperatureThreshold{mType=6, mName=BCL, mHotThrottlingThresholds=[NaN, NaN, NaN, 90.0, NaN, NaN, 110.0]}
                TemperatureThreshold{mType=3, mName=skin, mHotThrottlingThresholds=[NaN, NaN, NaN, Infinity, NaN, NaN, NaN]}
        """.trimIndent())!!
        assertEquals(listOf("CPU", "GPU", "GPU"), parsed.thresholds.map { it.type })
        assertEquals(listOf("CPU0", "GPU0", "CPU0"), parsed.thresholds.map { it.name })
        assertEquals(listOf(85.0, 90.0, 80.0), parsed.thresholds.map { it.throttleC })
        assertEquals(listOf(115.0, 120.0, 110.0), parsed.thresholds.map { it.shutdownC })
    }

    @Test fun failedReadsCannotKeepHalSamplesFreshForeverAndExplicitEmptyHalClearsOldSensors() {
        var now = 0L
        val cache = ThermalHalCache({ now })
        val sample = ThermalHalReader.HalData(3, listOf(HalTemp("CPU0", 0, 50.0)), emptyList(), setOf("socd"))
        val ambiguousZone = listOf(ThermalZone(0, "socd", 0.0))
        assertTrue(cache.needsRefresh())
        cache.update(sample)
        now = 4_999L
        assertFalse(cache.needsRefresh())
        assertEquals(sample, cache.current())
        assertTrue(ThermalSemantics.temperatureZones(ambiguousZone, cache.current()).isEmpty())
        now = 5_000L
        assertTrue(cache.needsRefresh())
        now = 30_001L
        assertNull(cache.current())
        assertEquals(ambiguousZone, ThermalSemantics.temperatureZones(ambiguousZone, cache.current()))
        val empty = ThermalDumpParser.parse("Thermal Status: 0\nHAL Ready: false")!!
        cache.update(empty)
        assertEquals(0, cache.current()?.status)
        assertTrue(cache.current()!!.temps.isEmpty())
        assertTrue(cache.current()!!.nonTemperatureNames.isEmpty())
    }

    @Test fun bulkThermalVirtualPathAndCoolingStatesKeepSourceAndMissingSemantics() {
        val bulk = BulkReader.parseBulk("""
            /sys/devices/virtual/thermal/thermal_zone0/temp:37000
            ==LOAD==
            0.2 0.1 0.1 1/100 200
            ==COOL==
            /sys/devices/virtual/thermal/cooling_device0/cur_state:3
            /sys/devices/virtual/thermal/cooling_device1/cur_state:99
            /sys/devices/virtual/thermal/cooling_device2/cur_state:-1
        """.trimIndent(), mapOf(0 to "usb-therm"), mapOf(
            0 to ("Processor" to 10), 1 to ("Fan" to 5), 2 to ("Battery" to 3),
        ), Priv.ROOT)!!
        assertEquals(37.0, bulk.zones.single().tempC)
        assertEquals(Priv.ROOT, bulk.zones.single().priv)
        assertEquals(listOf(3, null, null), bulk.cooling.map { it.cur })
        assertTrue(bulk.cooling.first().active)
        assertEquals(0.3f, bulk.cooling.first().ratio)
        assertNotNull(BulkReader.parseBulk("==LOAD==\n0.1 0.1 0.1 1/100 200", emptyMap(), emptyMap(), Priv.SHIZUKU))
    }
}
