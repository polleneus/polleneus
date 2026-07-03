package com.polleneus.client.mesh.transport

import com.polleneus.client.mesh.crypto.Crypto
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Security finding 1 (blacklist-poisoning DoS) / wire-spec Q44. The receive path MUST NEVER write
 * the permanent expired-set — only a genuine TTL sweep of already-accepted inventory may
 * ([MeshStore.sweep]). A receive-path blacklist keyed on the attacker-CLAIMED id lets one
 * unauthenticated malformed frame permanently suppress a target message (never re-requested from
 * any peer), and — with distinct attacker-chosen ids — grows expiredSeen without bound (relay OOM).
 */
class ReceivePoisonTest {

    private val now = 1_000_000_000_000L
    private val bodyLen = Crypto.WIRE_LEN - Crypto.TTL_HDR_LEN

    private fun wire(creation: Long, ttlMs: Int, fill: Byte): ByteArray =
        Crypto.withTtlHeader(creation, ttlMs, ByteArray(bodyLen) { fill })

    private fun idHex(w: ByteArray) = MeshStore.hex(MeshStore.sha256(w))

    @Test
    fun `a poison frame does not blacklist the real message id`() {
        val store = MeshStore()
        // The genuine message the attacker wants to suppress.
        val real = wire(now, 3_600_000, 0x11)
        val realIdHex = idHex(real)

        // Attacker frame: correct length, CLAIMS the real id, but carries junk bytes so its
        // SHA-256 will not match — validateWire rejects it on the content-address check.
        val poison = wire(now, 3_600_000, 0x22)
        assertNull("poison is rejected", admitReceived(store, realIdHex, poison, now))

        // The real id must NOT have been poisoned into the expired-set...
        assertFalse("real id not poisoned into the expired-set", store.wasExpired(realIdHex))
        // ...and the genuine message must still be acceptable afterward.
        assertNotNull("genuine message still accepted after the poison attempt",
            admitReceived(store, realIdHex, real, now))
        assertTrue(store.has(realIdHex))
    }

    @Test
    fun `a flood of malformed frames never grows the expired-set`() {
        val store = MeshStore()
        for (i in 0 until 200) {
            // Distinct attacker-CHOSEN id, unrelated junk bytes.
            val fakeIdHex = MeshStore.hex(MeshStore.sha256(byteArrayOf(i.toByte(), 0x7f)))
            val junk = wire(now, 3_600_000, (i and 0xff).toByte())
            assertNull(admitReceived(store, fakeIdHex, junk, now))
            assertFalse("attacker-chosen id $i must not be remembered", store.wasExpired(fakeIdHex))
        }
    }

    @Test
    fun `an already-expired arrival is dropped but not blacklisted (only sweep blacklists)`() {
        val store = MeshStore()
        // id-correct, valid length, valid ttl range, but already expired in flight.
        val old = wire(now - 10 * 60_000, 60_000, 0x33)  // created 10 min ago, 1-min ttl
        val oldIdHex = idHex(old)
        assertNull("expired-in-flight is dropped", admitReceived(store, oldIdHex, old, now))
        assertFalse("a dropped expired arrival is not blacklisted by the receive path",
            store.wasExpired(oldIdHex))
    }

    @Test
    fun `a valid fresh blob is accepted and stored`() {
        val store = MeshStore()
        val w = wire(now, 3_600_000, 0x44)
        val h = idHex(w)
        assertNotNull(admitReceived(store, h, w, now))
        assertTrue(store.has(h))
    }

    @Test
    fun `a duplicate is dropped without blacklisting (still held, still wanted)`() {
        val store = MeshStore()
        val w = wire(now, 3_600_000, 0x55)
        val h = idHex(w)
        assertNotNull(admitReceived(store, h, w, now))          // first: accepted
        assertNull("re-arrival of a held blob is a no-op drop", admitReceived(store, h, w, now))
        assertTrue("the blob is still held", store.has(h))
        assertFalse("a duplicate must not be blacklisted", store.wasExpired(h))
    }

    @Test
    fun `a blob that self-evicts on arrival is dropped without blacklisting`() {
        val store = MeshStore()
        // Fill to capacity with strictly younger blobs so an older arrival is the eviction victim.
        for (i in 0 until MeshStore.MAX_BLOBS) {
            val young = Crypto.withTtlHeader(now, 3_600_000,
                ByteArray(bodyLen).also { it[0] = (i ushr 8).toByte(); it[1] = i.toByte() })
            val yh = idHex(young)
            assertNotNull(admitReceived(store, yh, young, now))
        }
        val stale = wire(now - 30 * 60_000, 3_600_000, 0x66)   // older creation -> the victim
        val staleHex = idHex(stale)
        assertNull("an arriving oldest-cohort blob self-evicts", admitReceived(store, staleHex, stale, now))
        assertFalse(store.has(staleHex))
        assertFalse("an evicted-on-arrival blob must not be blacklisted", store.wasExpired(staleHex))
    }
}
