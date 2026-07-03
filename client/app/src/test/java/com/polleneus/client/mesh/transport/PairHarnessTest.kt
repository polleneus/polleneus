package com.polleneus.client.mesh.transport

import com.polleneus.client.mesh.crypto.Crypto
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Locks the DEBUG pairing-hook bundle selection (`harnessBundles`). The load-bearing property is
 * self-consistency: the REVEAL must verify against the COMMIT iff the tamper hook is OFF, in BOTH
 * the honest and the decoy-swap modes — a broken selection (e.g. a missed decoy site making COMMIT
 * and REVEAL disagree) would fail HERE instead of masquerading on hardware as a spurious abort.
 * Uses the real Crypto commit/verify + SAS, so this is not a re-test of the branch logic alone.
 */
class PairHarnessTest {
    private val real = Crypto.bundle(Crypto.randomIdentity())
    private val decoy = Crypto.bundle(Crypto.randomIdentity())
    private val peer = Crypto.bundle(Crypto.randomIdentity())

    private fun pick(tamper: Boolean, swap: Boolean) = harnessBundles(real, tamper, swap) { decoy }

    /** True iff the honest peer's verifyCommit would accept this (commitBasis, reveal) pair. */
    private fun commitConsistent(basis: ByteArray, reveal: ByteArray) =
        Crypto.verifyCommit(reveal, Crypto.commit(basis))

    @Test fun `honest — basis is real, reveal verifies`() {
        val (basis, reveal) = pick(tamper = false, swap = false)
        assertArrayEquals(real, basis)
        assertTrue(commitConsistent(basis, reveal))
    }

    @Test fun `swap — commit-CONSISTENT decoy, basis is decoy, ceremony would complete`() {
        val (basis, reveal) = pick(tamper = false, swap = true)
        assertArrayEquals(decoy, basis)
        assertTrue("swapped REVEAL must still verify against the swapped COMMIT", commitConsistent(basis, reveal))
    }

    @Test fun `tamper — reveal diverges from commit, honest peer would abort`() {
        val (basis, reveal) = pick(tamper = true, swap = false)
        assertArrayEquals(real, basis)
        assertFalse("tampered REVEAL must fail verifyCommit", commitConsistent(basis, reveal))
    }

    @Test fun `tamper over swap — still commit-INCONSISTENT`() {
        val (basis, reveal) = pick(tamper = true, swap = true)
        assertArrayEquals(decoy, basis)
        assertFalse(commitConsistent(basis, reveal))
    }

    @Test fun `swap moves the SAS basis onto the decoy so the SAS diverges`() {
        val honestSas = Crypto.sasOverBundles(pick(tamper = false, swap = false).first, peer)
        val swapSas = Crypto.sasOverBundles(pick(tamper = false, swap = true).first, peer)
        assertNotEquals("a swapped identity must change the SAS the human compares", honestSas, swapSas)
    }

    @Test fun `decoy is not realized on an unarmed or tamper-only path (shipping-safety)`() {
        var forced = false
        // swap == false: the decoy thunk must never run, so a release/tamper-only build pays no keygen.
        harnessBundles(real, tamper = true, swap = false) { forced = true; decoy }
        assertFalse("decoy keygen must not run when the swap hook is off", forced)
    }
}
