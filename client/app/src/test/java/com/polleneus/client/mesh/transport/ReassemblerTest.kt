package com.polleneus.client.mesh.transport

import com.polleneus.client.mesh.crypto.Crypto
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Wire-spec §11 reassembly bounds (the client-side fix for the spec's reference-status gap):
 * totalLen pinned BEFORE allocation, one in-flight stream per peer, a global stream cap, and
 * disconnect cleanup — the OOM-under-flood class from #67, one layer down.
 */
class ReassemblerTest {

    private val total = Crypto.WIRE_LEN   // 1513

    private fun feedWhole(r: Reassembler, peer: String, idHex: String, blob: ByteArray): ByteArray? {
        var out: ByteArray? = null
        var off = 0
        while (off < blob.size) {
            val n = minOf(180, blob.size - off)
            out = r.feed(peer, idHex, blob.size, off, blob.copyOfRange(off, off + n))
            off += n
        }
        return out
    }

    @Test
    fun `happy path reassembles and frees the stream`() {
        val r = Reassembler(total)
        val blob = ByteArray(total) { (it % 251).toByte() }
        val out = feedWhole(r, "aa:bb", "id1", blob)
        assertNotNull(out)
        assertArrayEquals(blob, out)
        assertEquals("completed stream is freed", 0, r.inFlight())
    }

    @Test
    fun `hostile totalLen never allocates`() {
        val r = Reassembler(total)
        // The pre-fix client allocated an attacker-claimed totalLen up to 8 MiB per stream.
        for (hostile in intArrayOf(0, 1, total - 1, total + 1, 8 * 1024 * 1024, Int.MAX_VALUE, -1)) {
            assertNull("totalLen=$hostile must be rejected pre-allocation",
                r.feed("aa:bb", "id-$hostile", hostile, 0, ByteArray(64)))
        }
        assertEquals("nothing was buffered", 0, r.inFlight())
    }

    @Test
    fun `chunk beyond total is rejected`() {
        val r = Reassembler(total)
        assertNull(r.feed("aa:bb", "id1", total, total - 10, ByteArray(64)))  // off+len > total
        assertNull(r.feed("aa:bb", "id1", total, -1, ByteArray(64)))          // negative offset
        assertNull(r.feed("aa:bb", "id1", total, 0, ByteArray(0)))            // empty chunk
        assertNull(r.feed("aa:bb", "id1", total, total, ByteArray(1)))        // offset == total
    }

    @Test
    fun `a near-MAX offset does not overflow the window check`() {
        val r = Reassembler(total)
        // off + chunk.size wraps negative in 32-bit arithmetic; a naive `> total` check passes and
        // the copy throws AIOOBE -> process crash. The overflow-safe check must return null instead.
        assertNull(r.feed("aa:bb", "id1", total, Int.MAX_VALUE - 8, ByteArray(64)))
        assertNull(r.feed("aa:bb", "id1", total, Int.MAX_VALUE, ByteArray(1)))
        assertEquals("nothing was buffered", 0, r.inFlight())
    }

    @Test
    fun `one in-flight stream per peer - a new id replaces the stale stream`() {
        val r = Reassembler(total)
        // A hostile peer opens many never-completing streams with distinct ids:
        for (i in 0 until 1000) {
            r.feed("aa:bb", "id-$i", total, 0, ByteArray(180))
        }
        assertEquals("a single peer holds at most ONE stream", 1, r.inFlight())
        // ...and the replacement didn't corrupt a fresh, complete stream afterwards:
        val blob = ByteArray(total) { 7 }
        assertArrayEquals(blob, feedWhole(r, "aa:bb", "id-fresh", blob))
    }

    @Test
    fun `global stream cap bounds memory across many peers`() {
        val r = Reassembler(total, maxStreams = 4)
        for (i in 0 until 100) {
            r.feed("peer-$i", "id-$i", total, 0, ByteArray(180))   // never completes
        }
        assertEquals("stream count is capped", 4, r.inFlight())
        // A capped-out NEW peer is refused (no allocation)...
        assertNull(r.feed("peer-new", "id-new", total, 0, ByteArray(180)))
        // ...but an EXISTING peer's stream still completes fine.
        val blob = ByteArray(total) { 9 }
        assertArrayEquals(blob, feedWhole(r, "peer-0", "id-0b", blob))
    }

    @Test
    fun `disconnect drops the incomplete stream`() {
        val r = Reassembler(total)
        r.feed("aa:bb", "id1", total, 0, ByteArray(180))
        assertEquals(1, r.inFlight())
        r.onDisconnect("aa:bb")
        assertEquals("incomplete state freed on disconnect", 0, r.inFlight())
    }

    // ---- OFFER sizing to the granted MTU (spec §6) ----

    @Test
    fun `offer is sized to the negotiated MTU not the requested one`() {
        val ids = (0 until 40).map { i -> ByteArray(32) { i.toByte() } }
        // Granted 517 (the request honored): 16 ids = 512 B — the pre-fix behavior.
        assertEquals(16 * 32, MeshTransport.offerCapIds(ids, 517).size)
        // Granted 185: 5 ids = 160 B — the pre-fix client would still have written 512 B and failed.
        assertEquals(5 * 32, MeshTransport.offerCapIds(ids, 185).size)
        // Degenerate grant: empty offer, never a negative-size crash.
        assertEquals(0, MeshTransport.offerCapIds(ids, 23).size)
        assertEquals(0, MeshTransport.offerCapIds(ids, 0).size)
    }

    @Test
    fun `offer preserves id order and bytes`() {
        val ids = (0 until 3).map { i -> ByteArray(32) { (i + 1).toByte() } }
        val out = MeshTransport.offerCapIds(ids, 517)
        assertEquals(96, out.size)
        for (i in 0 until 3) {
            assertArrayEquals(ids[i], out.copyOfRange(i * 32, i * 32 + 32))
        }
    }
}
