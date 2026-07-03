package com.polleneus.client.mesh.transport

import com.polleneus.client.mesh.crypto.Crypto
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random

/**
 * V7 (P5/parent §9.5, soup-sim §5): eviction = oldest-by-creation cohort, randomized tie-break
 * (retain younger), accept-then-evict-to-fit. The adversarial property: a hostile flood of
 * forged-OLD blobs must not evict younger legitimate carried blobs — the flood self-evicts.
 * DOCUMENTED RESIDUAL: forged-YOUNG floods displace oldest-first exactly as the model allows;
 * the designed counter (P2 mint-cost) is not in the v1 client — a B1 disclosure, not a gap here.
 */
class MeshStoreEvictionTest {

    private fun wire(creation: Long, n: Int): ByteArray =
        Crypto.withTtlHeader(creation, 3_600_000, ByteArray(64) { (n and 0xff).toByte() }
            .also { it[0] = (n ushr 8).toByte() })

    private fun idOf(w: ByteArray) = MeshStore.hex(MeshStore.sha256(w))

    private fun fill(store: MeshStore, creation: Long, count: Int, tag: Int): List<String> =
        (0 until count).map { i ->
            val w = wire(creation, tag * 100_000 + i)
            val id = idOf(w); store.add(id, w, creation + 3_600_000); id
        }

    @Test
    fun `hostile forged-old flood cannot evict younger legitimate blobs`() {
        val store = MeshStore(Random(42))
        val legit = fill(store, creation = 2_000_000L, count = 1_900, tag = 1)
        fill(store, creation = 1_000_000L, count = 5_000, tag = 2)     // attacker, forged older
        val survivors = legit.count { store.has(it) }
        assertEquals("every younger legitimate blob survives the old-cohort flood", 1_900, survivors)
        assertTrue(store.count <= MeshStore.MAX_BLOBS)
    }

    @Test
    fun `exact victim - eviction removes the oldest-by-creation cohort only`() {
        val store = MeshStore(Random(7))
        val old = fill(store, creation = 1_000L, count = 500, tag = 3)
        val young = fill(store, creation = 9_000L, count = 1_500, tag = 4)
        fill(store, creation = 5_000L, count = 500, tag = 5)           // middle age, forces 500 evictions
        assertEquals("all young survive", 1_500, young.count { store.has(it) })
        assertEquals("victims all came from the oldest cohort", 0, old.count { store.has(it) })
    }

    @Test
    fun `incoming blob that is itself the oldest bounces (accept-then-evict-to-fit)`() {
        val store = MeshStore(Random(1))
        fill(store, creation = 5_000L, count = MeshStore.MAX_BLOBS, tag = 6)
        val stale = wire(creation = 100L, n = 999_999)
        assertFalse("an arriving oldest-cohort blob is the eviction victim",
            store.add(idOf(stale), stale, 100L + 3_600_000))
        assertFalse(store.has(idOf(stale)))
    }

    @Test
    fun `tie-break within a same-age cohort is by the injected rng, caps hold`() {
        val store = MeshStore(Random(1234))
        fill(store, creation = 4_000L, count = MeshStore.MAX_BLOBS + 200, tag = 7)
        assertEquals(MeshStore.MAX_BLOBS, store.count)                 // deterministic under the seed
    }
}
