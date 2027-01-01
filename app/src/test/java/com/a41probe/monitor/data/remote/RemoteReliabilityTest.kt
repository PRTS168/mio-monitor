package com.a41probe.monitor.data.remote

import com.a41probe.monitor.data.agent.AgentState
import com.a41probe.monitor.data.agent.ClientRegistry
import com.a41probe.monitor.data.agent.MonitorClient
import com.a41probe.monitor.data.agent.RegistrationRetry
import com.a41probe.monitor.data.agent.TelemetryOutbox
import com.a41probe.monitor.data.agent.awaitClientShutdown
import com.a41probe.monitor.data.monitor.DeviceEntry
import com.a41probe.monitor.data.monitor.DeviceSource
import com.a41probe.monitor.data.monitor.MonitorSession
import com.a41probe.monitor.data.monitor.OwnedSessions
import com.a41probe.monitor.data.monitor.ResolveQueue
import com.a41probe.monitor.data.monitor.markDiscoveredLost
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.launch
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.withTimeout
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.net.Socket
import java.util.concurrent.Callable
import java.util.concurrent.Executors

class RemoteReliabilityTest {
    @Test fun staleConnectionCannotEraseReplacementOrWriteItsState() {
        val owners = OwnedSessions<MonitorSession>()
        val old = MonitorSession("device")
        val fresh = MonitorSession("device")
        val oldSocket = Socket()
        val freshSocket = Socket()
        try {
            old.attach(oldSocket)
            fresh.attach(freshSocket)
            owners.replace("device", old)
            assertSame(old, owners.replace("device", fresh))
            old.cancel() // Old coroutine finally runs after the replacement was installed.
            assertFalse(owners.remove("device", old))
            var state = "online"
            assertFalse(owners.withCurrent("device", old) { state = "retrying" })
            assertEquals("online", state)
            assertTrue(owners.current("device", fresh))
            assertTrue(oldSocket.isClosed)
            assertFalse(freshSocket.isClosed)
            assertSame(fresh, owners.drain().single())
            assertFalse(owners.withCurrent("device", fresh) { state = "online again" })
        } finally {
            oldSocket.close()
            freshSocket.close()
        }
    }

    @Test fun cancellationClosesBothConnectingAndLateInstalledSockets() {
        val owner = MonitorSession("device")
        val job = Job()
        owner.job = job
        val connecting = Socket()
        val late = Socket()
        assertTrue(owner.attach(connecting))
        owner.cancel()
        assertTrue(connecting.isClosed)
        assertTrue(job.isCancelled)
        assertFalse(owner.attach(late))
        assertTrue(late.isClosed)
    }

    @Test fun lostDiscoveryUpdatesExistingOnlineEntryAndPreservesManualConnection() {
        val discovered = DeviceEntry("auto", "host", 1, "service", state = ConnState.ONLINE)
        val manual = discovered.copy(key = "manual", source = DeviceSource.MANUAL)
        val other = discovered.copy(key = "other", serviceName = "other-service")
        val updated = markDiscoveredLost(listOf(discovered, manual, other), "service")
        assertEquals(ConnState.OFFLINE, updated[0].state)
        assertEquals("设备已离开局域网", updated[0].log)
        assertSame(manual, updated[1])
        assertSame(other, updated[2])
    }

    @Test fun stoppedScanAndOldRequestCallbacksCannotCompleteNewScan() {
        val queue = ResolveQueue<String>()
        val firstEpoch = queue.start()
        queue.add(firstEpoch, "device", "old address")
        val old = queue.next()!!
        queue.stop()
        assertFalse(queue.present(old))
        val secondEpoch = queue.start()
        queue.add(secondEpoch, "device", "new address")
        val fresh = queue.next()!!
        assertFalse(queue.finish(old))
        queue.add(firstEpoch, "late", "must be ignored")
        assertTrue(queue.present(fresh))
        assertTrue(queue.finish(fresh))
        assertNull(queue.next())
    }

    @Test fun losingThenRediscoveringSameNameInvalidatesOldResolution() {
        val queue = ResolveQueue<String>()
        val epoch = queue.start()
        queue.add(epoch, "device", "old address")
        val old = queue.next()!!
        assertTrue(queue.lost(epoch, "device"))
        queue.add(epoch, "device", "new address")
        val fresh = queue.next()!!
        assertFalse(queue.present(old))
        assertFalse(queue.finish(old, retry = true))
        assertEquals("new address", fresh.value)
        assertTrue(queue.present(fresh))
    }

    @Test fun internalResolveErrorRetriesExactlyOnce() {
        val queue = ResolveQueue<String>()
        val epoch = queue.start()
        queue.add(epoch, "device", "address")
        val first = queue.next()!!
        assertTrue(queue.finish(first, retry = true))
        val retry = queue.next()!!
        assertTrue(retry.retried)
        assertTrue(queue.finish(retry, retry = true))
        assertNull(queue.next())
    }

    @Test fun lateTimeoutCannotReleaseAnotherPendingResolution() {
        val queue = ResolveQueue<String>()
        val epoch = queue.start()
        queue.add(epoch, "first", "one")
        queue.add(epoch, "second", "two")
        val expired = queue.next()!!
        assertTrue(queue.finish(expired))
        val current = queue.next()!!
        assertFalse(queue.finish(expired))
        assertTrue(queue.current(current))
        assertNull(queue.next())
    }

    @Test fun registrationRetryHasFiniteExponentialBudgetAndCanReset() {
        val retry = RegistrationRetry()
        val delays = (1..5).map { retry.beginAttempt(); retry.nextDelayMs() }
        assertEquals(listOf(1_000L, 2_000L, 4_000L, 8_000L, null), delays)
        retry.reset()
        retry.beginAttempt()
        assertEquals(1_000L, retry.nextDelayMs())
    }

    @Test fun slowReaderReceivesLatestSnapshotAndByeBypassesBacklog() = runBlocking {
        val outgoing = TelemetryOutbox()
        repeat(100) { outgoing.offerSnapshot("snapshot-" + it) }
        assertEquals("snapshot-99", outgoing.next()!!.json)
        outgoing.offerSnapshot("obsolete")
        outgoing.finish("bye")
        outgoing.offerSnapshot("too late")
        outgoing.finish("duplicate bye")
        val last = outgoing.next()!!
        assertEquals("bye", last.json)
        assertTrue(last.terminal)
        outgoing.close()
    }

    @Test fun disconnectedClientUnblocksSuspendedWriter() = runBlocking {
        val outgoing = TelemetryOutbox()
        val waiting = async(start = CoroutineStart.UNDISPATCHED) { outgoing.next() }
        outgoing.close()
        assertNull(waiting.await())
    }

    @Test fun gracefulShutdownBoundsBlockedPeersAndClosesSocketsOnCancellation() = runBlocking {
        val blocked = CompletableDeferred<Unit>()
        var closed = false
        withTimeout(2_000) {
            awaitClientShutdown(listOf(blocked), timeoutMs = 1) { closed = true }
        }
        assertTrue(closed)
        assertFalse(blocked.isCompleted)
        closed = false
        val shutdown = launch(start = CoroutineStart.UNDISPATCHED) {
            awaitClientShutdown(listOf(blocked)) { closed = true }
        }
        shutdown.cancelAndJoin()
        assertTrue(closed)
    }

    @Test fun concurrentAdmissionNeverExceedsEightAndSealedRegistryRejectsNewClients() {
        val clients = ClientRegistry<Long>()
        val pool = Executors.newFixedThreadPool(8)
        try {
            val accepted = pool.invokeAll((1L..32L).map { id -> Callable { clients.add(id, id) } })
                .count { it.get() }
            assertEquals(8, accepted)
            assertEquals(8, clients.size)
            assertEquals(8, clients.seal().size)
            clients.remove(clients.snapshot().first())
            assertFalse(clients.add(99, 99))
            assertEquals(7, clients.drain().size)
            assertEquals(0, clients.size)
            assertFalse(clients.add(100, 100))
        } finally { pool.shutdownNow() }
    }

    @Test fun sameIpReconnectDoesNotDisappearWhenOldConnectionCloses() {
        AgentState.clearClients()
        try {
            AgentState.addClient(MonitorClient("same-host", 1, 1))
            AgentState.addClient(MonitorClient("same-host", 2, 2))
            AgentState.removeClient(1)
            assertEquals(listOf(2L), AgentState.clients.value.map { it.id })
        } finally { AgentState.clearClients() }
    }

    @Test fun concurrentClientStateUpdatesAreNotLost() {
        AgentState.clearClients()
        val pool = Executors.newFixedThreadPool(8)
        try {
            pool.invokeAll((1L..32L).map { id -> Callable { AgentState.addClient(MonitorClient("host", id, id)) } })
                .forEach { it.get() }
            assertEquals(32, AgentState.clients.value.size)
        } finally { pool.shutdownNow(); AgentState.clearClients() }
    }

    @Test fun wireHandlesUtf8TruncationAndInvalidFrameLengths() {
        val bytes = ByteArrayOutputStream()
        Wire.writeFrame(DataOutputStream(bytes), "传感器 snapshot")
        assertEquals("传感器 snapshot", Wire.readFrame(DataInputStream(ByteArrayInputStream(bytes.toByteArray()))))
        assertNull(Wire.readFrame(DataInputStream(ByteArrayInputStream(bytes.toByteArray().dropLast(1).toByteArray()))))
        for (length in listOf(-1, 0, Wire.MAX_FRAME + 1)) {
            val frame = ByteArrayOutputStream().also { DataOutputStream(it).writeInt(length) }
            try {
                Wire.readFrame(DataInputStream(ByteArrayInputStream(frame.toByteArray())))
                fail("invalid length accepted: " + length)
            } catch (_: IOException) { }
        }
        for (invalid in listOf("", "a".repeat(Wire.MAX_FRAME + 1))) {
            try {
                Wire.writeFrame(DataOutputStream(ByteArrayOutputStream()), invalid)
                fail("invalid outgoing frame accepted")
            } catch (_: IOException) { }
        }
    }
}
