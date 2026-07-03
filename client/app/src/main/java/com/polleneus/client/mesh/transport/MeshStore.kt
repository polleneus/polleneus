package com.polleneus.client.mesh.transport

import com.polleneus.client.mesh.crypto.Crypto
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap

/**
 * The content-addressed store-carry-forward store (client build of the spike's M1 store).
 * id (hex) -> full wire blob = [ttlHdr(12)] ‖ sealed ‖ tag. id == SHA-256(wire), so the store
 * is self-verifying and naturally deduplicating. TTL expiry + aggregate budgets bound it.
 *
 * Everything a phone holds — messages for it AND relayed-blind blobs for others — lives here.
 */
class MeshStore(private val rnd: java.util.Random = java.util.Random()) {
    companion object {
        const val ID_LEN = 32
        const val MAX_BLOBS = 2000
        const val MAX_BYTES = 64L * 1024 * 1024
        // TTL bounds (ms): 1 minute .. 7 days. The 7-day ceiling is the design invariant-5 cap on a
        // signed absolute TTL; honest nodes reject over-cap blobs as malformed (anti-immortality).
        // (Was 30 d — a client-vs-spec mismatch found 2026-07-03; the wider window let a modified
        // client inject 4x-spec-lifetime blobs that honest nodes would carry.)
        const val MIN_TTL_MS = 60_000L
        const val MAX_TTL_MS = 7L * 24 * 60 * 60 * 1000
        const val MAX_FUTURE_SKEW_MS = 5L * 60 * 1000

        fun sha256(b: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(b)
        fun hex(b: ByteArray): String = b.joinToString("") { "%02x".format(it) }
        fun unhex(s: String): ByteArray =
            ByteArray(s.length / 2) { ((s[it * 2].digitToInt(16) shl 4) or s[it * 2 + 1].digitToInt(16)).toByte() }
    }

    private data class Entry(val wire: ByteArray, val expiryAt: Long, val creationMs: Long)

    private val lock = Any()
    private val map = HashMap<String, Entry>()  // eviction is by creation age, not insertion order
    private val expiredSeen = ConcurrentHashMap<String, Long>()  // recently-expired ids (don't re-accept)
    private var bytes = 0L

    val count: Int get() = synchronized(lock) { map.size }

    /**
     * Add a wire blob under its content-address id. Buffer contract (soup-sim §5):
     * accept-then-evict-to-fit — the incoming blob competes on age like everything held, so a
     * forged-old arrival into a full buffer evicts ITSELF. Returns true iff the blob is fresh
     * AND survived. Policy inputs: {creationMs, size} only — never authorship (invariant lint).
     */
    fun add(id: String, wire: ByteArray, expiryAt: Long): Boolean = synchronized(lock) {
        if (map.containsKey(id)) return false
        map[id] = Entry(wire, expiryAt, Crypto.ttlCreationMs(wire))
        bytes += wire.size
        evictToFit()
        map.containsKey(id)
    }

    fun get(id: String): ByteArray? = synchronized(lock) { map[id]?.wire }

    fun has(id: String): Boolean = synchronized(lock) { map.containsKey(id) }

    fun wasExpired(id: String): Boolean = expiredSeen.containsKey(id)

    // NOTE: there is deliberately no public "rememberExpired" on the receive path. Only [sweep] —
    // genuine TTL expiry of inventory this node already accepted — writes expiredSeen. Blacklisting
    // an attacker-supplied id at receive time is the blacklist-poisoning DoS (security finding 1).

    /** All live ids, for the OFFER inventory. */
    fun inventory(): List<ByteArray> = synchronized(lock) { map.keys.map { unhex(it) } }

    /** Drop everything whose absolute expiry has passed. Returns dropped ids (for a "faded" tick). */
    fun sweep(now: Long): List<String> = synchronized(lock) {
        val dead = map.filter { it.value.expiryAt <= now }.keys.toList()
        dead.forEach { id -> map.remove(id)?.let { bytes -= it.wire.size }; expiredSeen[id] = 0 }
        dead
    }

    fun wipe() = synchronized(lock) { map.clear(); expiredSeen.clear(); bytes = 0 }

    /**
     * V7 (parent §9.5): victim = a uniformly-random member of the OLDEST-BY-CREATION cohort
     * (randomized tie-break, retain younger) — never closest-to-TTL. O(n) scan per eviction is
     * fine at MAX_BLOBS=2000; a flood pays O(n) per arriving blob it bounces.
     */
    private fun evictToFit() {
        while (map.size > MAX_BLOBS || bytes > MAX_BYTES) {
            var oldest = Long.MAX_VALUE
            map.values.forEach { if (it.creationMs < oldest) oldest = it.creationMs }
            val cohort = map.entries.filter { it.value.creationMs == oldest }.map { it.key }
            val victim = cohort[rnd.nextInt(cohort.size)]
            map.remove(victim)?.let { bytes -= it.wire.size }
            // A capacity eviction must NOT blacklist the id: the blob may still be alive elsewhere
            // in the mesh. Marking it seen here would (a) grow expiredSeen at flood rate → OOM the
            // relay under the exact flood the cap exists to survive, and (b) permanently blackhole a
            // still-live message from the OFFER 'want' filter. Only genuine TTL expiry (sweep) marks
            // a seen id. (Bounded, sim-style eviction-anti-resurrection within a window is DEFERRED.)
        }
    }
}

/**
 * Validate a freshly-received wire blob before storing: content-address integrity + TTL sanity.
 * Returns the absolute expiry (creationMs+ttl) if acceptable, or null to drop.
 */
fun validateWire(id: ByteArray, wire: ByteArray, now: Long): Long? {
    if (wire.size != Crypto.WIRE_LEN) return null     // uniform soup: one fixed blob length (V5)
    if (!MessageDigest.isEqual(MeshStore.sha256(wire), id)) return null  // id != SHA-256(wire)
    val creationMs = Crypto.ttlCreationMs(wire)
    val ttlMs = Crypto.ttlTtlMs(wire).toLong() and 0xffffffffL
    if (ttlMs < MeshStore.MIN_TTL_MS || ttlMs > MeshStore.MAX_TTL_MS) return null
    if (creationMs > now + MeshStore.MAX_FUTURE_SKEW_MS) return null
    val expiry = creationMs + ttlMs
    if (now >= expiry) return null  // already expired in flight
    return expiry
}

/**
 * Receive-path admission (security finding 1 / wire-spec Q44). Validate a freshly-received blob
 * and, if sound, store it. Returns the absolute expiry iff it was stored fresh (caller then
 * trial-opens with it), or null if it was dropped (invalid, duplicate, or evicted-on-arrival).
 *
 * CRITICAL: the receive path NEVER writes the permanent expired-set. Only [MeshStore.sweep] —
 * genuine TTL expiry of inventory this node accepted and vouched for — may remember an id.
 * Blacklisting on the attacker-CLAIMED id here would let a single unauthenticated malformed frame
 * permanently suppress a target message (it is never re-requested from any peer), and streaming
 * distinct ids would grow expiredSeen without bound → relay OOM. A validation failure (bad length,
 * id != SHA-256(wire), ttl out of range, future skew, expired in flight) is drop-and-FORGET.
 */
fun admitReceived(store: MeshStore, idHex: String, wire: ByteArray, now: Long): Long? {
    val expiry = validateWire(MeshStore.unhex(idHex), wire, now) ?: return null  // drop-and-FORGET
    return if (store.add(idHex, wire, expiry)) expiry else null
}
