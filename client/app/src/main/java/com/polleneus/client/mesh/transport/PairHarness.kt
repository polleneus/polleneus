package com.polleneus.client.mesh.transport

/**
 * Pure bundle selection for the two DEBUG pairing hooks — extracted here and JVM-tested
 * (`PairHarnessTest`) so a future refactor cannot silently break the self-consistency the ceremony
 * depends on: the REVEAL must match the COMMIT iff the tamper hook is OFF, in BOTH the honest and
 * the decoy-swap modes. (Same "extract the security-sensitive decision into a pure, tested
 * function" pattern as `pairSlotAction` / `DutyPolicy`.)
 *
 *   swap   → COMMIT and REVEAL a decoy identity: commit-CONSISTENT identity substitution. Every
 *            cryptographic check passes by design; the ceremony completes cleanly but the SAS
 *            diverges from honest — the class the human SAS compare is the only defense against.
 *   tamper → REVEAL a byte-flipped copy of whatever was committed: commit-INCONSISTENT. The honest
 *            peer's verifyCommit fails → SECURITY-ABORT (PR #65's proven reject path).
 *
 * `commitBasis` is the bundle we COMMIT to and compute the SAS over; `reveal` is what we send at
 * REVEAL. The decoy is supplied as a thunk so an unarmed (swap == false) build never forces its
 * keygen — decoy() is invoked only when the swap hook is armed.
 */
internal fun harnessBundles(
    real: ByteArray,
    tamper: Boolean,
    swap: Boolean,
    decoy: () -> ByteArray,
): Pair<ByteArray, ByteArray> {
    val commitBasis = if (swap) decoy() else real
    val reveal = if (tamper) commitBasis.copyOf().also { it[0] = (it[0] + 1).toByte() } else commitBasis
    return commitBasis to reveal
}
