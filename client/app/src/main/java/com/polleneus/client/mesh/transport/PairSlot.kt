package com.polleneus.client.mesh.transport

/** Verdict for a CHR_PAIR server write while a slot is already bound. Pure — JVM-tested (V4). */
internal enum class SlotAction { BIND_FRESH, DELIVER, IGNORE }

/**
 * V4 slot arbitration. The single responder slot must never wedge shut (the unified transport keeps
 * GATT links alive for mesh traffic, so a disconnect can NEVER be relied on to clear it), but a LIVE
 * ceremony must never be disrupted by a COMMIT:
 *  - a third device's COMMIT in the stage-3 tail would abort a cryptographically-verified pairing
 *    before afterPairServed persists it (a security regression), and
 *  - even the bound peer's stray/retransmitted/spoofed COMMIT mid-ceremony would tear it down.
 *
 * Rule: a COMMIT (re)binds the slot ONLY when no ceremony is actively running — the slot is free, or
 * a stalled ceremony has already been cleared by the ceremony timeout (which the ceremonyGen guard
 * makes reliable). A COMPLETED ceremony nulls serverState in afterPairServed, so re-pair after
 * success never even reaches the arbiter. During a running ceremony, only non-COMMIT frames from the
 * bound peer are delivered; everything else is ignored. Cost: re-pair after a genuine wedge waits for
 * the ceremony timeout to fire — safety over latency, the right trade for pairing.
 */
internal fun pairSlotAction(
    boundAddr: String?,
    ceremonyRunning: Boolean,
    writerAddr: String,
    frameRound: Int,
    commitRound: Int,
): SlotAction {
    val isCommit = frameRound == commitRound
    return when {
        isCommit && !ceremonyRunning -> SlotAction.BIND_FRESH        // free / timeout-cleared slot → (re)bind
        !isCommit && writerAddr == boundAddr -> SlotAction.DELIVER   // live-ceremony frames from the bound peer
        else -> SlotAction.IGNORE                                    // never let a COMMIT disrupt a running ceremony
    }
}
