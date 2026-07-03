package com.polleneus.client.mesh.transport

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * V4: the responder's single pairing slot must never wedge shut, but a LIVE ceremony must never be
 * disrupted by a COMMIT — not from a third device (a stage-3-tail preemption would abort a verified
 * pairing before it persists) and not from the bound peer (a stray/spoofed COMMIT would tear the
 * ceremony down). So a COMMIT rebinds ONLY when no ceremony is actively running (a free slot, or a
 * stalled one already cleared by the ceremony timeout). A completed ceremony nulls serverState, so
 * re-pair after success never reaches the arbiter at all.
 */
class PairSlotTest {
    private val COMMIT = 1   // frameRound == commitRound in these tests
    private val OTHER = 9

    @Test fun `a COMMIT into a free (non-running) slot binds fresh`() =
        assertEquals(SlotAction.BIND_FRESH,
            pairSlotAction("AA", ceremonyRunning = false, writerAddr = "AA", frameRound = COMMIT, commitRound = COMMIT))

    @Test fun `a stale slot accepts a re-pair COMMIT from any address once the timeout cleared the wedge`() =
        assertEquals(SlotAction.BIND_FRESH, pairSlotAction("AA", false, "BB", COMMIT, COMMIT))

    @Test fun `a third device must NOT preempt a live ceremony with a COMMIT — the security fix`() =
        assertEquals(SlotAction.IGNORE, pairSlotAction("AA", true, "BB", COMMIT, COMMIT))

    @Test fun `a COMMIT from the bound peer during a live ceremony must NOT tear it down`() =
        assertEquals(SlotAction.IGNORE, pairSlotAction("AA", true, "AA", COMMIT, COMMIT))

    @Test fun `mid-ceremony non-COMMIT frames from the bound address deliver`() =
        assertEquals(SlotAction.DELIVER, pairSlotAction("AA", true, "AA", OTHER, COMMIT))

    @Test fun `non-COMMIT frames from strangers are ignored`() =
        assertEquals(SlotAction.IGNORE, pairSlotAction("AA", true, "BB", OTHER, COMMIT))
}
