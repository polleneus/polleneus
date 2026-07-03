package com.polleneus.client.mesh.transport

import com.polleneus.client.mesh.crypto.Crypto
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** V5 + TTL-cap: the wire validator enforces the spec bounds (≤7d TTL, constant blob length). */
class WireBoundsTest {

    private fun wire(creation: Long, ttlMs: Int, bodyLen: Int = Crypto.WIRE_LEN - Crypto.TTL_HDR_LEN): ByteArray =
        Crypto.withTtlHeader(creation, ttlMs, ByteArray(bodyLen) { 0x5a })

    private fun idOf(w: ByteArray) = MeshStore.sha256(w)

    @Test
    fun `7d ttl is accepted, beyond-spec ttl is rejected`() {
        val now = 1_000_000_000_000L
        val ok = wire(now, 7 * 24 * 60 * 60 * 1000)
        assertNotNull(validateWire(idOf(ok), ok, now))
        val bad = wire(now, 8 * 24 * 60 * 60 * 1000)   // 8d: accepted by the old 30d cap
        assertNull(validateWire(idOf(bad), bad, now))
    }

    @Test
    fun `non-uniform wire length is rejected`() {
        val now = 1_000_000_000_000L
        val short = wire(now, 3_600_000, bodyLen = 100)
        assertNull(validateWire(idOf(short), short, now))
        val long = wire(now, 3_600_000, bodyLen = Crypto.WIRE_LEN - Crypto.TTL_HDR_LEN + 1)
        assertNull(validateWire(idOf(long), long, now))
    }
}
