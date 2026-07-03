package com.polleneus.client.mesh.transport

/**
 * DATA-stream reassembly with the wire-spec §11 memory bounds (pre-audit hardening — closes the
 * spec's §11 reference-status gap; the OOM class from #67, one layer down):
 *
 *  - a stream whose claimed `totalLen` != the fixed wire length is rejected BEFORE allocating
 *    (every valid mesh blob is exactly `Crypto.WIRE_LEN`; anything else is hostile or corrupt —
 *    previously an attacker-claimed totalLen allocated up to 8 MiB per stream);
 *  - ONE in-flight stream per peer (a conformant central pushes blobs one at a time, so a new id
 *    from the same peer replaces its stale stream instead of accumulating);
 *  - a global stream cap bounds memory even across many concurrent peers;
 *  - incomplete state is dropped on peer disconnect ([onDisconnect]).
 *
 * Overlap/duplicate chunks keep the old tolerant semantics (`got = max(...)`): a gap zero-fills
 * and the completed blob then fails the content-address check in validateWire — corruption is
 * caught by the id, not here. Pure JVM (no Android imports) so the policy is unit-testable.
 */
class Reassembler(
    private val expectedTotal: Int,
    private val maxStreams: Int = MAX_STREAMS,
) {
    companion object {
        /** Global bound on concurrent incomplete streams — far above the handful of real BLE
         *  links a phone holds, small enough that hostile never-completing streams stay ~24 KB. */
        const val MAX_STREAMS = 16
    }

    private class Buf(val total: Int) { val buf = ByteArray(total); var got = 0 }

    private val byPeer = HashMap<String, Pair<String, Buf>>()   // peer -> (idHex, buffer)

    /** Feed one DATA frame's fields; returns the completed blob iff this chunk completed it. */
    @Synchronized
    fun feed(peer: String, idHex: String, total: Int, off: Int, chunk: ByteArray): ByteArray? {
        if (total != expectedTotal) return null                          // §11: pin BEFORE allocating
        // Overflow-safe window check: never compute off + chunk.size (a near-MAX_VALUE offset would
        // wrap negative and pass a naive `> total`, then AIOOBE on the copy — a one-frame remote DoS).
        if (off < 0 || off > total || chunk.isEmpty() || chunk.size > total - off) return null
        var entry = byPeer[peer]
        if (entry == null || entry.first != idHex) {
            if (entry == null && byPeer.size >= maxStreams) return null  // global cap
            entry = idHex to Buf(total)                                  // replaces any stale stream
            byPeer[peer] = entry
        }
        val b = entry.second
        System.arraycopy(chunk, 0, b.buf, off, chunk.size)
        b.got = maxOf(b.got, off + chunk.size)
        if (b.got >= b.total) {
            byPeer.remove(peer)
            return b.buf
        }
        return null
    }

    /** Drop any incomplete stream held for a disconnecting peer. */
    @Synchronized
    fun onDisconnect(peer: String) { byPeer.remove(peer) }

    @Synchronized
    fun inFlight(): Int = byPeer.size
}
