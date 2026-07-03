package com.polleneus.client.mesh.transport

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * V4: the responder's single pairing slot must never wedge shut. A COMMIT rebinding is allowed
 * from the same address (peer restarted), from anyone when no ceremony is actively running
 * (stale slot), and in the stage-3 tail (KC queued, final read lost — the V-list bug). A
 * DIFFERENT address must NOT preempt a live mid-ceremony slot (MITM-hijack guard).
 */
class PairSlotTest {
    private val COMMIT = 1   // frameRound == commitRound in these tests
    private val OTHER = 9

    @Test fun `stage3 wedged slot accepts a re-pair COMMIT — the V-list bug`() =
        assertEquals(SlotAction.BIND_FRESH,
            pairSlotAction("AA", stage = 3, ceremonyRunning = true, writerAddr = "AA", frameRound = COMMIT, commitRound = COMMIT))

    @Test fun `stage3 slot accepts a COMMIT even from a rotated address`() =
        assertEquals(SlotAction.BIND_FRESH,
            pairSlotAction("AA", 3, true, "BB", COMMIT, COMMIT))

    @Test fun `same address may always restart with a COMMIT`() =
        assertEquals(SlotAction.BIND_FRESH, pairSlotAction("AA", 1, true, "AA", COMMIT, COMMIT))

    @Test fun `different address must not hijack a live ceremony`() =
        assertEquals(SlotAction.IGNORE, pairSlotAction("AA", 1, true, "BB", COMMIT, COMMIT))

    @Test fun `different address may claim a stale slot`() =
        assertEquals(SlotAction.BIND_FRESH, pairSlotAction("AA", 1, false, "BB", COMMIT, COMMIT))

    @Test fun `dead partial hold (stage 0) never blocks a newcomer`() =
        assertEquals(SlotAction.BIND_FRESH, pairSlotAction("AA", 0, false, "BB", COMMIT, COMMIT))

    @Test fun `mid-ceremony frames from the bound address deliver`() =
        assertEquals(SlotAction.DELIVER, pairSlotAction("AA", 2, true, "AA", OTHER, COMMIT))

    @Test fun `non-COMMIT frames from strangers are ignored`() =
        assertEquals(SlotAction.IGNORE, pairSlotAction("AA", 1, true, "BB", OTHER, COMMIT))
}
