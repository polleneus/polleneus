package com.polleneus.client.ui.messages

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import java.time.Instant

/**
 * Pure TTL math for the burn-down bar and the detail Fades row — the CT-14 urgent
 * threshold (§4: ABSOLUTE "~1h", not a fraction of lifetime) and the CT-13 expired-label
 * edge. Converged with iOS `Ttl.swift`; the design system §4 is normative.
 */
class TtlMathTest {

    private val now: Instant = Instant.parse("2026-07-08T12:00:00Z")

    // ---- CT-14: urgent = absolute < 1h remaining ----

    @Test
    fun `urgent under one hour remaining`() {
        assertTrue(isUrgent(now, now.plus(Duration.ofMinutes(40))))
        assertTrue(isUrgent(now, now.plusSeconds(1)))
    }

    @Test
    fun `not urgent at or above one hour remaining`() {
        // boundary: exactly 1h is NOT urgent (iOS: remaining < 3600)
        assertFalse(isUrgent(now, now.plus(Duration.ofHours(1))))
        // 5h left on a 7-day message = fraction 0.03 — the old rule fired here, ~8h early
        assertFalse(isUrgent(now, now.plus(Duration.ofHours(5))))
    }

    @Test
    fun `not urgent once faded`() {
        assertFalse(isUrgent(now, now)) // zero remaining
        assertFalse(isUrgent(now, now.minus(Duration.ofMinutes(3)))) // expired
    }

    // ---- CT-13 edge: the detail Fades row label ----

    @Test
    fun `fades row label says faded once expired, never in faded`() {
        assertEquals("faded", fadesRowLabel(now, now.minus(Duration.ofMinutes(3))))
        assertEquals("faded", fadesRowLabel(now, now))
    }

    @Test
    fun `fades row label is the fade label without its prefix`() {
        assertEquals("in 2d 3h", fadesRowLabel(now, now.plus(Duration.ofDays(2).plusHours(3).plusMinutes(1))))
        assertEquals("in 3h 5m", fadesRowLabel(now, now.plus(Duration.ofHours(3).plusMinutes(5).plusSeconds(30))))
        assertEquals("in 40 min", fadesRowLabel(now, now.plus(Duration.ofMinutes(40))))
    }
}
