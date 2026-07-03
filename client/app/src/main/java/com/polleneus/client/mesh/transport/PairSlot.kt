package com.polleneus.client.mesh.transport

/** Verdict for a CHR_PAIR server write while a slot is already bound. Pure — JVM-tested (V4). */
internal enum class SlotAction { BIND_FRESH, DELIVER, IGNORE }

/**
 * V4 slot arbitration. The single responder slot must never wedge shut (the unified transport
 * keeps GATT links alive for mesh traffic, so a disconnect can NEVER be relied on to clear it),
 * but a live mid-ceremony slot must not be stealable by a third device (MITM-hijack guard).
 *
 * A fresh COMMIT rebinds when: the writer IS the bound peer (it restarted its ceremony — worst
 * case an attacker on the same link address, which is the same adversary), OR no ceremony is
 * actively running (stale/dead slot), OR the slot is in the stage-3 tail (our KC is queued; the
 * ceremony is cryptographically complete on our side — the V-list wedge).
 */
internal fun pairSlotAction(
    boundAddr: String?,
    stage: Int,
    ceremonyRunning: Boolean,
    writerAddr: String,
    frameRound: Int,
    commitRound: Int,
): SlotAction {
    val isCommit = frameRound == commitRound
    return when {
        isCommit && (writerAddr == boundAddr || !ceremonyRunning || stage >= 3) -> SlotAction.BIND_FRESH
        writerAddr == boundAddr -> SlotAction.DELIVER
        else -> SlotAction.IGNORE
    }
}
