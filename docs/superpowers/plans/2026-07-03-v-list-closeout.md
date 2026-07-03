# V-list Closeout Implementation Plan (V3 · V4 · V5 · V7 · TTL cap · demo runway)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the remaining pre-audit engineering debts in `client/` (phase-v-prep §2) plus the
TTL-validator/spec mismatch found 2026-07-03, then run the owed hardware demo runway (V6 + leftovers)
on one fleet flash.

**Architecture:** Four independent code PRs (wire bounds, DEGRADED contract state, pairing slot
arbitration, eviction policy), one small debug-gated MITM-swap harness PR, then a single hardware
session that produces the evidence for V6 + all owed demos on the post-merge build. Each PR follows
the project loop: build → in-loop adversarial review → PR (merge is a human gate).

**Tech Stack:** Kotlin/Compose Android app in `client/` (Gradle, minSdk 26), JVM unit tests (JUnit4),
crypto in `mesh/crypto/Crypto.java` (BouncyCastle, JVM-tested).

## Global Constraints

- **Identity boundary:** all GitHub work as the project identity per the **local runbook §3**
  (mechanics live there, never in this repo). PRs always `--base main`; merges are human-gated —
  every PR task ends at "PR opened", never merged by the agent.
- **No local/lab details in committed files:** device serials, LAN IPs, machine paths stay in
  `spike/` (git-ignored). Hardware tasks below reference `spike/LAB.md` procedures by name only.
- **Copy law:** every user-facing string must pass `CopyLawTest` (banned: secure, guaranteed,
  delivered/delivery, online/offline, anonymous…, forward-secre…, etc.). New copy goes through the
  same gate; allowlist additions are a copy-review decision.
- **Honesty:** every PR body states what is proven (with evidence) vs DEFERRED. No claim without a
  measurement or a test. Adversarial review runs in-loop before `pr create`.
- **B1 gates all shipping:** debug APKs only; nothing here creates a release artifact.
- **Test command (Windows):** `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "<CLASS>"`.
- Wire-format changes in Task 1 are lab-safe (no released builds exist; the fleet reflashes in
  Task 6) but mean old-build blobs no longer validate — flash all three nodes together.
- Commits end with the `Co-Authored-By:` + `Claude-Session:` trailers from the session footer.

**PR sequencing:** Tasks 1–5 branch off `main` independently. Task 1 and Task 4 both touch
`MeshStore.kt`; Task 4's branch is created after Task 1's PR is opened and rebases onto it if both
are open simultaneously (Task 4's diff is confined to `Entry`/`add`/`evictToFit`, Task 1's to
companion constants + `validateWire` — conflicts are trivial). Task 6 (hardware) runs only after
Tasks 1–5 are merged by the human.

---

### Task 1: Wire bounds — pin the payload cap (V5), fixed-size padding, TTL cap to spec

The design's one-liner promises a soup of **fixed-size** blobs and caps text at 255 (§2 non-goals);
the sim models fixed `size` blobs (soup-sim spec §5). The client today seals variable-length
plaintext (wire size = 1268 + text length → message length is observable) and `maxPlaintextBytes`
is a 2048 B placeholder. Also `MeshStore.MAX_TTL_MS` accepts 30-day wire TTLs while the design
(§6 Knob 1) caps at ≤ 7 d — a modified client could inject 4×-spec-lifetime blobs that honest
nodes would carry.

**Decision (documented here, surfaced in the PR for sign-off):** cap = **255 bytes** of UTF-8
(conservative reading of the design's "text > 255 chars" non-goal; multibyte text gets fewer
glyphs — the compose counter already counts bytes). Inner plaintext is padded to a fixed
289 B = senderId(32) ‖ len(2, big-endian) ‖ text(≤255, zero-padded). Padding lives **inside** the
seal (invisible on the wire); every wire blob becomes exactly
`12 (ttl hdr) + 1176 (KEM hdr) + 289+16 (AEAD) + 32 (sender tag) = 1525 B`.

> **Superseded (2026-07-03):** the Q7/Q10 pre-freeze hardening changed the KEM header (raw 32-B
> ephemeral X25519, not 44-B SPKI), so the blob is now **1513 B** (`12 + 1164 + 289+16 + 32`). This
> is a *record of the V5 plan as executed*; the current normative layout is
> `specs/2026-07-03-wire-protocol-v1.md`. The 1525-B figures and commit-message examples below are
> left as the historical plan.

**Files:**
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/crypto/Crypto.java` (constants + pad/unpad, near the TTL section ~line 471)
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/transport/MeshStore.kt` (TTL cap, wire-length check in `validateWire`)
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/RealMeshController.kt:71-73` (cap), `:283-297` (send), `:326-334` (open path)
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/MockMeshController.kt:83`
- Test: `client/app/src/test/java/com/polleneus/client/mesh/crypto/CryptoTest.java` (add cases)
- Test: `client/app/src/test/java/com/polleneus/client/mesh/transport/WireBoundsTest.kt` (new)

**Interfaces:**
- Produces: `Crypto.PLAINTEXT_CAP = 255`, `Crypto.INNER_LEN = 289`, `Crypto.WIRE_LEN = 1525`,
  `byte[] Crypto.padInner(byte[] senderId32, byte[] text)`,
  `byte[][] Crypto.unpadInner(byte[] inner)` → `{senderId(32), text}` or `null` if malformed.
- Consumes: existing `Crypto.seal/open/withTtlHeader/senderTag`, `MeshStore.validateWire`.
- Task 6 relies on: all fleet nodes reflashed together after this merges.

- [ ] **Step 1: Write the failing tests (Crypto side, Java)**

Append to `CryptoTest.java`:

```java
@Test
public void padInner_roundTrips_and_isFixedLength() {
    byte[] sid = new byte[32]; java.util.Arrays.fill(sid, (byte) 7);
    byte[] text = "hei polleneus — æøå".getBytes(java.nio.charset.StandardCharsets.UTF_8);
    byte[] inner = Crypto.padInner(sid, text);
    assertEquals(Crypto.INNER_LEN, inner.length);
    byte[][] out = Crypto.unpadInner(inner);
    assertArrayEquals(sid, out[0]);
    assertArrayEquals(text, out[1]);
}

@Test
public void padInner_rejectsOverCap() {
    byte[] sid = new byte[32];
    byte[] big = new byte[Crypto.PLAINTEXT_CAP + 1];
    try { Crypto.padInner(sid, big); fail("over-cap text must be rejected"); }
    catch (IllegalArgumentException expected) { }
}

@Test
public void unpadInner_rejectsMalformed() {
    assertNull(Crypto.unpadInner(new byte[Crypto.INNER_LEN - 1]));      // wrong length
    byte[] lenLies = new byte[Crypto.INNER_LEN];
    lenLies[32] = (byte) 0x7f; lenLies[33] = (byte) 0xff;               // len 32767 > cap
    assertNull(Crypto.unpadInner(lenLies));
}

@Test
public void wireLength_isConstantRegardlessOfTextLength() throws Exception {
    Crypto.Identity bob = Crypto.randomIdentity();
    byte[] sid = new byte[32];
    for (String s : new String[] {"", "x", new String(new char[255]).replace('\0', 'q')}) {
        byte[] inner = Crypto.padInner(sid, s.getBytes(java.nio.charset.StandardCharsets.UTF_8));
        byte[] sealed = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), inner);
        byte[] wire = Crypto.withTtlHeader(1000L, 3_600_000, concat(sealed, Crypto.randomTag()));
        assertEquals(Crypto.WIRE_LEN, wire.length);
    }
}
```

(`concat` is already a helper in `Crypto`; if it is private, use
`java.nio.ByteBuffer.allocate(a.length + b.length).put(a).put(b).array()` inline in the test.)

- [ ] **Step 2: Run to verify failure**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "com.polleneus.client.mesh.crypto.CryptoTest"`
Expected: compile FAILURE (`PLAINTEXT_CAP` / `padInner` not defined).

- [ ] **Step 3: Implement the Crypto constants + pad/unpad**

In `Crypto.java`, directly under the TTL section header comment (`// ==== TTL / EPHEMERALITY ====`):

```java
// ============================================================= FIXED-SIZE INNER PLAINTEXT (V5)
//
// The design promises a soup of FIXED-SIZE blobs (parent one-liner; sim models fixed size) and
// caps text at 255 (§2 non-goals). Variable-length seals leak message length on the wire, so the
// inner plaintext is padded to a constant before sealing:
//     inner = sender_contact_id(32) ‖ text_len(2 BE) ‖ text ‖ zeros   — total INNER_LEN
// Padding sits INSIDE the AEAD: relays see only the constant WIRE_LEN.

/** Hard cap on message text, in UTF-8 BYTES (design §2: text >255 is a non-goal). */
public static final int PLAINTEXT_CAP = 255;
/** senderId(32) + len(2) + PLAINTEXT_CAP, zero-padded — the constant sealed-plaintext size. */
public static final int INNER_LEN = 32 + 2 + PLAINTEXT_CAP;
/** Every valid wire blob is exactly this long: ttlHdr + KEM header + AEAD(INNER_LEN) + senderTag. */
public static final int WIRE_LEN = TTL_HDR_LEN + HEADER_LEN + INNER_LEN + 16 + SENDER_TAG_LEN;

/** Pack the fixed-size inner plaintext. Throws if text exceeds PLAINTEXT_CAP. */
public static byte[] padInner(byte[] senderId32, byte[] text) {
    if (senderId32 == null || senderId32.length != 32) throw new IllegalArgumentException("senderId must be 32B");
    if (text == null || text.length > PLAINTEXT_CAP) throw new IllegalArgumentException("text exceeds PLAINTEXT_CAP");
    byte[] inner = new byte[INNER_LEN];
    System.arraycopy(senderId32, 0, inner, 0, 32);
    inner[32] = (byte) (text.length >>> 8);
    inner[33] = (byte) text.length;
    System.arraycopy(text, 0, inner, 34, text.length);
    return inner;
}

/** Unpack; returns {senderId(32), text} or null if the inner plaintext is malformed. */
public static byte[][] unpadInner(byte[] inner) {
    if (inner == null || inner.length != INNER_LEN) return null;
    int len = ((inner[32] & 0xff) << 8) | (inner[33] & 0xff);
    if (len > PLAINTEXT_CAP) return null;
    byte[] sid = new byte[32];
    System.arraycopy(inner, 0, sid, 0, 32);
    byte[] text = new byte[len];
    System.arraycopy(inner, 34, text, 0, len);
    return new byte[][] { sid, text };
}
```

- [ ] **Step 4: Run CryptoTest to verify pass**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "com.polleneus.client.mesh.crypto.CryptoTest"`
Expected: ALL PASS (existing 13 + new 4).

- [ ] **Step 5: Write the failing store-side tests (Kotlin)**

Create `client/app/src/test/java/com/polleneus/client/mesh/transport/WireBoundsTest.kt`:

```kotlin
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
```

- [ ] **Step 6: Run to verify failure**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "com.polleneus.client.mesh.transport.WireBoundsTest"`
Expected: FAIL — the 8d-TTL case passes validation under the 30d cap, and non-uniform lengths are accepted.

- [ ] **Step 7: Implement the store-side bounds**

In `MeshStore.kt` companion (lines 19–22), change:

```kotlin
        // TTL bounds (ms): 1 minute .. 7 days — the design §6 Knob-1 cap. (Was 30d from the
        // spike's permissive range: a modified client could inject 4×-spec-lifetime blobs that
        // honest nodes would carry. Found 2026-07-03, closed with V5.)
        const val MIN_TTL_MS = 60_000L
        const val MAX_TTL_MS = 7L * 24 * 60 * 60 * 1000
```

In `validateWire` (after the size floor check, before the content-address check):

```kotlin
    if (wire.size != Crypto.WIRE_LEN) return null     // uniform soup: one fixed blob length (V5)
```

(`Crypto` is already imported in `MeshStore.kt`.)

- [ ] **Step 8: Run to verify pass**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "com.polleneus.client.mesh.transport.WireBoundsTest"`
Expected: PASS.

- [ ] **Step 9: Wire the controller ends**

`RealMeshController.kt` — three edits:

Lines 71–73 (cap):

```kotlin
    // V5: the real cap — 255 UTF-8 bytes (design §2 non-goal beyond), padded inside the seal so
    // every wire blob is exactly Crypto.WIRE_LEN. The transport owns this value (kickoff Q2).
    private val _maxPlaintext = MutableStateFlow(Crypto.PLAINTEXT_CAP)
```

In `send()` — replace the two lines building `inner` (`val inner = myId + bytes` and its cap check
above) with:

```kotlin
        if (bytes.size > _maxPlaintext.value) return ReleaseResult.Refused("message is larger than the mesh can carry")
        // ...
        val inner = Crypto.padInner(myId, bytes)   // fixed-size inner: no length signal on the wire
```

In `onBlobReceived()` — replace the open-path parsing (`if (pt != null && pt.size >= ID_LEN) { val
sid = pt.copyOfRange(0, ID_LEN); ... val text = String(pt, ID_LEN, ...)` ) with:

```kotlin
        val pt = Crypto.open(me, sealed)
        val parts = if (pt != null) Crypto.unpadInner(pt) else null
        if (parts != null) {
            val sid = parts[0]
            val claimedHex = MeshStore.hex(sid)
            val text = String(parts[1], Charsets.UTF_8)
            // ... rest of the branch unchanged (rec lookup, verify, messages[idHex] = ...)
```

`MockMeshController.kt:83`:

```kotlin
    private val _maxPlaintext = MutableStateFlow(Crypto.PLAINTEXT_CAP) // Q2: mirrors the transport-owned real cap
```

(add `import com.polleneus.client.mesh.crypto.Crypto` if missing).

- [ ] **Step 10: Full test suite + build**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest :app:assembleDebug`
Expected: BUILD SUCCESSFUL, all tests green (CopyLawTest included — the one new user-visible string
reuses the existing refusal copy).

- [ ] **Step 11: Update `docs/superpowers/phase-v-prep.md`** — strike V5's row like the done rows:
`~~V5~~ | ~~Q2: pin the real payload cap~~ | **DONE (PR #NN):** cap pinned at 255 UTF-8 bytes;
inner plaintext padded to a constant 289 B inside the seal → every wire blob exactly 1525 B;
validateWire enforces uniform length AND the ≤7d design TTL cap (the spike's 30d wire-accept
range was 4× spec — found + closed here).`

- [ ] **Step 12: Adversarial review, commit, PR**

Run the in-loop adversarial review (superpowers:requesting-code-review) over the diff; fix or
honestly document findings. Then:

```bash
git checkout -b client/v5-wire-bounds
git add -A
git commit -m "client: V5 wire bounds — 255B cap, fixed 1525B blobs, TTL validator to 7d spec cap"
git push -u origin client/v5-wire-bounds
```

Open the PR per local runbook §3 (`--base main`), body: what changed, the 30d→7d finding, the
fixed-size rationale (design one-liner + sim fixed-size), evidence = test list. **Stop — merge is
the human's.**

---

### Task 2: V3 — DEGRADED becomes a named contract state

Bluetooth-off and permission-missing currently collapse into `PAUSED` (RealMeshController.kt:114,
:122) — the UI names the reason only via a home-tile hint, and the contract hides a real state
transition from review. `PAUSED` must mean exactly one thing: *the human chose off*.

**Files:**
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/MeshController.kt:71` (enum + reason + flow)
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/RealMeshController.kt` (guards :108-124, receiver, pause/resume)
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/MockMeshController.kt` (new override)
- Modify: `client/app/src/main/java/com/polleneus/client/ui/home/HomeScreen.kt:83,124-135`
- Modify: `client/app/src/main/java/com/polleneus/client/service/MeshService.kt:222-227`
- Modify: `docs/superpowers/specs/2026-07-02-phase-x-client-kickoff.md` (§4 normative semantics — the contract amendment itself)
- Modify: `docs/superpowers/phase-v-prep.md` (strike V3)

**Interfaces:**
- Produces: `MeshState.DEGRADED`, `enum class DegradedReason { BLUETOOTH_OFF, PERMISSION_MISSING }`,
  `val degradedReason: StateFlow<DegradedReason?>` on `MeshController`.
- Semantics (copy into the spec amendment verbatim): *`DEGRADED` = the human wants the mesh on but
  the radio path is unavailable; `degradedReason` names why; recovery is automatic when the radio
  path returns. `PAUSED` remains exclusively the human's choice.*

- [ ] **Step 1: Amend the contract + spec first**

`MeshController.kt` — extend the enum and interface:

```kotlin
enum class MeshState { RELAYING, LISTENING, PAUSED, DEGRADED }

/** Why the mesh is DEGRADED. Null whenever meshState != DEGRADED. */
enum class DegradedReason { BLUETOOTH_OFF, PERMISSION_MISSING }
```

In the interface, under `meshState` (line 24), update the KDoc and add:

```kotlin
    /**
     * RELAYING = active, ≥1 nearby · LISTENING = active, alone (a working state) ·
     * PAUSED = the human chose off · DEGRADED = the human wants the mesh on but the radio
     * path is unavailable (see degradedReason); recovery is automatic.
     */
    val meshState: StateFlow<MeshState>

    /** Names why the mesh is DEGRADED; null in every other state. */
    val degradedReason: StateFlow<DegradedReason?>
```

`2026-07-02-phase-x-client-kickoff.md` §4: add `DEGRADED` to the contract sketch comment
(`// RELAYING | LISTENING | PAUSED | DEGRADED`) and append to the "Load-bearing semantics
(normative)" bullets:

```markdown
- `DEGRADED` = the human wants the mesh on but the radio path is unavailable
  (`degradedReason`: bluetooth off / permission missing); recovery is automatic when the path
  returns. `PAUSED` remains exclusively the human's choice. *(Amended 2026-07-03, V3 — the two
  conditions previously collapsed into PAUSED with a home-tile hint, hiding a real transition.)*
```

- [ ] **Step 2: Implement the controller state machine**

`RealMeshController.kt`:

```kotlin
    private val _degradedReason = MutableStateFlow<DegradedReason?>(null)
    override val degradedReason: StateFlow<DegradedReason?> = _degradedReason.asStateFlow()
```

Replace the two `startTransport()` guards (lines 110–124):

```kotlin
        if (!com.polleneus.client.system.Perms.ble(ctx)) {
            // Fresh install pre-grant, or the human revoked at the OS level. The human's intent
            // is ON — this is DEGRADED, not PAUSED (V3 contract amendment).
            Log.w("PN-CTRL", "transport not started — BLE permissions not granted")
            _degradedReason.value = DegradedReason.PERMISSION_MISSING
            _meshState.value = MeshState.DEGRADED
            return
        }
        val adapter = (ctx.getSystemService(Context.BLUETOOTH_SERVICE) as android.bluetooth.BluetoothManager).adapter
        if (adapter == null || !adapter.isEnabled) {
            Log.w("PN-CTRL", "transport not started — bluetooth is off")
            _degradedReason.value = DegradedReason.BLUETOOTH_OFF
            _meshState.value = MeshState.DEGRADED
            return
        }
```

After the successful `t.start()` / `_meshState.value = MeshState.LISTENING` line add
`_degradedReason.value = null`. In `pause()` and `panicWipe()` add `_degradedReason.value = null`
next to the `MeshState.PAUSED` assignment (PAUSED = human intent; no reason).

Live transitions — add to the class:

```kotlin
    /** V3: live radio-path transitions. System broadcasts still reach NOT_EXPORTED receivers. */
    private val btStateRx = object : android.content.BroadcastReceiver() {
        override fun onReceive(c: Context, i: android.content.Intent) {
            when (i.getIntExtra(android.bluetooth.BluetoothAdapter.EXTRA_STATE, -1)) {
                android.bluetooth.BluetoothAdapter.STATE_OFF ->
                    if (transport != null) {                       // running → radio yanked
                        transport?.stop(); transport = null
                        _nearby.value = 0
                        _degradedReason.value = DegradedReason.BLUETOOTH_OFF
                        _meshState.value = MeshState.DEGRADED
                    }
                android.bluetooth.BluetoothAdapter.STATE_ON ->
                    if (_meshState.value == MeshState.DEGRADED) startTransport()   // auto-recover
            }
        }
    }

    init {
        androidx.core.content.ContextCompat.registerReceiver(
            ctx.applicationContext, btStateRx,
            android.content.IntentFilter(android.bluetooth.BluetoothAdapter.ACTION_STATE_CHANGED),
            androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }
```

`MockMeshController.kt` — add:

```kotlin
    override val degradedReason: StateFlow<DegradedReason?> = MutableStateFlow(null).asStateFlow()
```

- [ ] **Step 3: Name the state in the UI (copy-law-safe words)**

`HomeScreen.kt` — the state label/status `when`s gain a branch each (collect
`controller.degradedReason` alongside the state):

```kotlin
                            MeshState.DEGRADED -> when (degradedReason) {
                                DegradedReason.PERMISSION_MISSING -> "Permission needed"
                                else -> "Bluetooth off"
                            }
```

and for the sub-line:

```kotlin
                            MeshState.DEGRADED -> "not carrying · not receiving · not relaying"
```

`HomeScreen.kt:83`: `val paused = state == MeshState.PAUSED` stays (the resume affordance is for
human-paused); DEGRADED renders the label above instead of the old hint path — remove the
now-redundant home-tile hint if it exists in this file (search for the bluetooth hint string and
delete that branch).

`MeshService.kt:222-227`:

```kotlin
            MeshState.DEGRADED -> if (s.degradedReason == DegradedReason.PERMISSION_MISSING)
                "Permission needed — not relaying" else "Bluetooth off — not relaying"
```

(extend the service's state snapshot `s` with `degradedReason` the same way `state` is collected).

- [ ] **Step 4: Full suite + build**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest :app:assembleDebug`
Expected: BUILD SUCCESSFUL; CopyLawTest green ("Bluetooth off", "Permission needed" contain no
banned terms).

- [ ] **Step 5: Update `phase-v-prep.md`** — strike V3 with: contract + spec amended, DEGRADED +
reason live, auto-recovery on adapter ON, hardware verify owed to the Task-6 session (D0).

- [ ] **Step 6: Adversarial review, commit, PR**

```bash
git checkout -b client/v3-degraded-state
git add -A
git commit -m "client: V3 — DEGRADED is a named contract state (bluetooth-off / permission-missing), auto-recovering"
git push -u origin client/v3-degraded-state
```

PR per runbook §3, `--base main`; body cites the spec amendment section. **Stop at PR.**

---

### Task 3: V4 — pairing slot arbitration (re-pair COMMIT must never be blocked)

Root cause (traced 2026-07-03): `onPairServerWrite`'s `when (s.stage)` has **no stage-3 branch** —
after the responder queues its KC (stage 2→3), if the initiator's final read never completes
(crash, retry, RF hiccup), `serverState` wedges at stage 3 forever. The V1 unified transport keeps
the GATT link alive for mesh traffic, so **no disconnect ever clears it**, and line 1007
(`s.deviceAddr != d.address`) silently swallows every future COMMIT — including a legitimate
re-pair. Bonus latent bug found in the same trace: `armCeremonyTimeout`'s closure checks only the
`ceremonyRunning` boolean, so a stale timer from ceremony 1 can kill ceremony 2.

Fix: a pure, JVM-tested slot-arbitration function + a ceremony generation counter. Preemption
rules are security-sensitive — a different device must never steal an **actively running**
ceremony (MITM hijack), but a fresh COMMIT may rebind when the slot is same-address (peer
restarted), stale (`!ceremonyRunning`), or in the stage-3 tail.

**Files:**
- Create: `client/app/src/main/java/com/polleneus/client/mesh/transport/PairSlot.kt`
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/transport/MeshTransport.kt` (`onPairServerWrite` ~:986-1033, `armCeremonyTimeout` :815-819, `tryBeginExchange` :797-798)
- Test: `client/app/src/test/java/com/polleneus/client/mesh/transport/PairSlotTest.kt`
- Modify: `docs/superpowers/phase-v-prep.md` (strike V4)

**Interfaces:**
- Produces: `enum class SlotAction { BIND_FRESH, DELIVER, IGNORE }` and
  `fun pairSlotAction(boundAddr: String?, stage: Int, ceremonyRunning: Boolean, writerAddr: String, frameRound: Int, commitRound: Int): SlotAction`
  (internal to the transport package; `frameRound` is the raw first byte of the incoming frame,
  `commitRound` is the transport's `R_COMMIT` constant — grep `R_COMMIT` in `MeshTransport.kt` for
  the value and pass it through so the pure file stays constant-free).

- [ ] **Step 1: Write the failing tests**

Create `PairSlotTest.kt`:

```kotlin
package com.polleneus.client.mesh.transport

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * V4: the responder's single pairing slot must never wedge shut. A COMMIT rebinding is allowed
 * from the same address (peer restarted), from anyone when no ceremony is actively running
 * (stale slot), and in the stage-3 tail (KC queued, final read lost — the V-list bug). A
 * DIFFERENT address must NOT preempt a live mid-ceremony slot (MITM-hijack guard).
 */
class PairSlotTest {
    private val COMMIT = 1   // frameRound == commitRound in these tests
    private val OTHER = 9

    @Test fun `stage3 wedged slot accepts a re-pair COMMIT — the V-list bug`() =
        assertEquals(SlotAction.BIND_FRESH,
            pairSlotAction("AA", stage = 3, ceremonyRunning = true, writerAddr = "AA", frameRound = COMMIT, commitRound = COMMIT))

    @Test fun `stage3 slot accepts a COMMIT even from a rotated address`() =
        assertEquals(SlotAction.BIND_FRESH,
            pairSlotAction("AA", 3, true, "BB", COMMIT, COMMIT))

    @Test fun `same address may always restart with a COMMIT`() =
        assertEquals(SlotAction.BIND_FRESH, pairSlotAction("AA", 1, true, "AA", COMMIT, COMMIT))

    @Test fun `different address must not hijack a live ceremony`() =
        assertEquals(SlotAction.IGNORE, pairSlotAction("AA", 1, true, "BB", COMMIT, COMMIT))

    @Test fun `different address may claim a stale slot`() =
        assertEquals(SlotAction.BIND_FRESH, pairSlotAction("AA", 1, false, "BB", COMMIT, COMMIT))

    @Test fun `dead partial hold (stage 0) never blocks a newcomer`() =
        assertEquals(SlotAction.BIND_FRESH, pairSlotAction("AA", 0, false, "BB", COMMIT, COMMIT))

    @Test fun `mid-ceremony frames from the bound address deliver`() =
        assertEquals(SlotAction.DELIVER, pairSlotAction("AA", 2, true, "AA", OTHER, COMMIT))

    @Test fun `non-COMMIT frames from strangers are ignored`() =
        assertEquals(SlotAction.IGNORE, pairSlotAction("AA", 1, true, "BB", OTHER, COMMIT))
}
```

- [ ] **Step 2: Run to verify failure**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "com.polleneus.client.mesh.transport.PairSlotTest"`
Expected: compile FAILURE (`pairSlotAction` not defined).

- [ ] **Step 3: Implement `PairSlot.kt`**

```kotlin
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
```

- [ ] **Step 4: Run to verify pass**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "com.polleneus.client.mesh.transport.PairSlotTest"`
Expected: 8/8 PASS.

- [ ] **Step 5: Wire it into `onPairServerWrite` + fix the stale-timer bug**

In `MeshTransport.kt`, restructure `onPairServerWrite` so the existing `s == null` block becomes a
private `bindFreshFromFrame(d: BluetoothDevice, value: ByteArray)` (same code, same comments), and
the bound path consults the arbiter first:

```kotlin
    private fun onPairServerWrite(d: BluetoothDevice, value: ByteArray) {
        if (!pairMode) return
        val s = serverState ?: return bindFreshFromFrame(d, value)

        // V4: a wedged slot (stage-3 tail / stale / same-peer restart) must never swallow a
        // legitimate re-pair COMMIT. Arbitration is pure + JVM-tested (PairSlot.kt).
        when (pairSlotAction(s.deviceAddr, s.stage, ceremonyRunning, d.address, value[0].toInt(), R_COMMIT)) {
            SlotAction.BIND_FRESH -> {
                ceremonyRunning = false               // the old ceremony, if any, is dead
                serverState = null
                return bindFreshFromFrame(d, value)
            }
            SlotAction.IGNORE -> return
            SlotAction.DELIVER -> { /* fall through to the stage machine below */ }
        }

        val msg = s.reasm.accept(value) ?: return
        when (s.stage) {
            // ... stages 0/1/2 exactly as before ...
        }
    }
```

(The frame's first byte is the round — `pairFrame` packs `f[0] = round`. `value.size` is always
≥ 1 here because `PairReasm.accept` already rejects frames shorter than the 9-byte header; still,
guard `value.isEmpty()` → return at the top.)

Stale-timer fix — replace `armCeremonyTimeout` and its callers:

```kotlin
    private var ceremonyGen = 0

    private fun armCeremonyTimeout() {
        val gen = ++ceremonyGen
        handler.postDelayed({
            // V4: generation-guarded — a stale timer from a superseded ceremony must not kill
            // the one currently running.
            if (ceremonyRunning && gen == ceremonyGen) pairFail("timed out — move the phones closer and try again")
        }, CEREMONY_TIMEOUT_MS)
    }
```

(`bindFreshFromFrame`'s `if (!ceremonyRunning) { ceremonyRunning = true; armCeremonyTimeout() }`
now re-arms with a fresh generation after a BIND_FRESH, which is exactly right.)

- [ ] **Step 6: Full suite + build**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest :app:assembleDebug`
Expected: BUILD SUCCESSFUL, all green.

- [ ] **Step 7: Update `phase-v-prep.md`** — strike V4: root cause (stage-3 tail + kept-alive GATT
link ⇒ no clearing disconnect), the arbitration rules, the stale-timer generation guard found in
the same trace; hardware re-verify owed to Task-6 D0 (pair → confirm → forget → immediate re-pair,
plus the PR #65 tamper-reject control re-run).

- [ ] **Step 8: Adversarial review, commit, PR**

```bash
git checkout -b client/v4-pair-slot
git add -A
git commit -m "client: V4 — pairing slot arbitration (stage-3 wedge, stale slots, MITM-hijack guard) + ceremony-timeout generation fix"
git push -u origin client/v4-pair-slot
```

PR per runbook §3. Body must flag: touches the hardware-proven V1 ceremony path → merge should
wait for the Task-6 D0 hardware re-verify OR the human accepts the JVM-test evidence; state both
options honestly. **Stop at PR.**

---

### Task 4: V7 — eviction to the modeled policy + the adversarial-eviction test

The client evicts **insertion-order FIFO** (`MeshStore.enforceBudget` takes `map.keys.first()`);
the modeled policy (soup-sim spec §5, parent §9.5) is **oldest-by-creation cohort with randomized
tie-break (retain younger), never closest-to-TTL**, with an **accept-then-evict-to-fit** buffer
contract. Under the modeled policy a hostile flood of forged-OLD blobs self-evicts and cannot
displace younger legitimate traffic. Honest residual (goes in the PR + a code comment): an
attacker forging **young** `creation_ts` displaces oldest-first exactly as the model allows — the
designed counter is P2 mint-cost/tokens, absent in the v1 client; and there is no per-neighbor
share cap (the sim never implemented one either — the spec §5 mention is aspirational). Both are
B1-disclosure lines, not silent gaps.

**Files:**
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/transport/MeshStore.kt` (Entry, add, enforceBudget→evictToFit)
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/RealMeshController.kt:300,304-307` (send handles a bounced add)
- Test: `client/app/src/test/java/com/polleneus/client/mesh/transport/MeshStoreEvictionTest.kt`
- Modify: `docs/superpowers/phase-v-prep.md` (strike V7)

**Interfaces:**
- Produces: `MeshStore(rnd: java.util.Random = java.util.Random())` (injectable tie-break),
  `add(id, wire, expiryAt): Boolean` now returns **false if the blob was evicted-on-arrival**
  (it was the oldest cohort in a full buffer) — callers already treat false as "not stored".
- Policy reads ONLY `{creationMs (from the wire header), size}` — never sender/recipient/authorship
  (sim invariant lint, soup-sim spec §0).

- [ ] **Step 1: Write the failing tests**

Create `MeshStoreEvictionTest.kt`:

```kotlin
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
```

- [ ] **Step 2: Run to verify failure**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "com.polleneus.client.mesh.transport.MeshStoreEvictionTest"`
Expected: compile FAILURE (no `MeshStore(Random)` constructor), then after a stub, the forged-old
test FAILS under FIFO (legit blobs inserted first are evicted first).

- [ ] **Step 3: Implement the modeled policy**

`MeshStore.kt`:

```kotlin
class MeshStore(private val rnd: java.util.Random = java.util.Random()) {
```

```kotlin
    private data class Entry(val wire: ByteArray, val expiryAt: Long, val creationMs: Long)
```

Replace `add` + `enforceBudget`:

```kotlin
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
            expiredSeen[victim] = 0   // no-resurrection: an evicted id is not re-accepted
        }
    }
```

Delete the old `enforceBudget` and the now-unused `addedAt`/`seq` bits (`nowSeq`, `seq`) if nothing
else references them (`rememberExpired` uses `nowSeq()` — change it to store `0` like `sweep` does).
Add `import com.polleneus.client.mesh.crypto.Crypto` if missing.

**Eviction + seen-record note:** marking evicted ids in `expiredSeen` matches the sim's
no-resurrection guarantee (soup-sim §5) — without it, a flood cycle could re-inject what it just
displaced. Mention in the PR body.

`RealMeshController.send()` — honest bounce handling. Replace the unconditional
`meshStore.add(...)` line:

```kotlin
        if (!meshStore.add(id, wire, creationMs + ttl.toMillis())) {
            // Accept-then-evict bounced our own release: the buffer is full of younger traffic.
            // Honest refusal beats claiming "Released" for a blob no radio will ever see.
            return ReleaseResult.Refused("the mesh buffer is full — try again in a moment")
        }
```

- [ ] **Step 4: Run to verify pass**

Run: `cd client && .\gradlew.bat :app:testDebugUnitTest --tests "com.polleneus.client.mesh.transport.MeshStoreEvictionTest"`
Expected: 4/4 PASS. Then the full suite: `.\gradlew.bat :app:testDebugUnitTest` — WireBoundsTest
(Task 1) must still pass (validateWire is untouched).

- [ ] **Step 5: Update `phase-v-prep.md`** — strike V7: policy aligned to the model
(oldest-by-creation cohort + random tie-break + accept-then-evict + no-resurrection), the
adversarial test, and the TWO disclosed residuals (forged-young flood per the model; no
per-neighbor share cap anywhere incl. the sim) → both named for B1.

- [ ] **Step 6: Adversarial review, commit, PR**

```bash
git checkout -b client/v7-eviction-policy
git add -A
git commit -m "client: V7 — eviction to the modeled policy (oldest-by-creation cohort) + adversarial-eviction test"
git push -u origin client/v7-eviction-policy
```

PR per runbook §3. **Stop at PR.**

---

### Task 5: MITM identity-swap harness (debug-gated; the owed "fuller MITM")

PR #65 proved the **commit-inconsistent** tamper path (security-abort). The owed harness proves
the **commit-consistent identity substitution** class — an attacker who commits AND reveals a
swapped bundle passes every cryptographic check by design; the SAS human comparison is the
designed defense, and we owe the demonstration that it fires.

**Files:**
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/transport/MeshTransport.kt` (decoy identity + swap flag, next to `debugTamperReveal`)
- Modify: `client/app/src/main/java/com/polleneus/client/mesh/RealMeshController.kt` (plumb the flag, next to `setDebugTamper` :178-182)
- Modify: whatever wires `setDebugTamper` in `MainActivity` (grep `setDebugTamper`) — add the
  parallel `setDebugMitmSwap` intent extra, same debuggable-build gate.

**Interfaces:**
- Produces: `MeshTransport.debugMitmSwap: Boolean` — when true, the transport uses a
  session-random **decoy identity bundle** for commit, reveal, K_pair derivation and SAS, in both
  roles. Ceremony completes cleanly; the SAS differs from the honest pairing's SAS.
- Debug-gated identically to `debugTamperReveal`: debuggable build + private intent extra only;
  `false` in every shipping path.

- [ ] **Step 1: Implement the swap in the transport**

In `MeshTransport.kt`, next to `debugTamperReveal`:

```kotlin
    /**
     * DEBUG-ONLY MITM harness (commit-CONSISTENT identity substitution): commit AND reveal a
     * session-random decoy bundle, derive K_pair/SAS from it. Every cryptographic check passes
     * BY DESIGN — the SAS human comparison is the defense this proves. Never true in shipping.
     */
    @Volatile var debugMitmSwap = false

    /**
     * Session-random decoy identity, used ONLY while debugMitmSwap is armed. Generated lazily on
     * first armed use (once per transport instance), so an unarmed shipping build never pays the
     * keygen. It is a fully self-consistent identity — the whole point of a commit-CONSISTENT
     * swap is that every cryptographic check still passes; only the SAS diverges from honest.
     */
    private val decoyIdentity: Crypto.Identity by lazy { Crypto.randomIdentity() }
    private val decoyBundle: ByteArray by lazy { Crypto.bundle(decoyIdentity) }

    /** The identity the pairing crypto runs under: the decoy when the MITM harness is armed. */
    private fun effIdentity(): Crypto.Identity = if (debugMitmSwap) decoyIdentity else identity
    /** The bundle to commit / SAS over: the decoy when the MITM harness is armed. */
    private fun effBundle(): ByteArray = if (debugMitmSwap) decoyBundle else myBundle
```

Then re-point `revealBundle()` at `effBundle()` so REVEAL is consistent with COMMIT in BOTH hooks
(tamper still flips a byte of the effective bundle; swap reveals the decoy honestly):

```kotlin
    /** The bundle to send at REVEAL: the effective (real or decoy) one, byte-flipped under tamper. */
    private fun revealBundle(): ByteArray =
        if (debugTamperReveal) effBundle().copyOf().also { it[0] = (it[0] + 1).toByte() } else effBundle()
```

Now substitute `effBundle()` for `myBundle` and `effIdentity()` for `identity` at the **eight
pairing-crypto call sites** (grep-verified — these are the only ceremony uses; the mesh-relay
`Crypto.contactId(me)` node identity is deliberately left honest, so the decoy affects pairing
only):

- initiator COMMIT (`onServicesDiscovered`, ~:884): `Crypto.commit(myBundle)` → `Crypto.commit(effBundle())`
- initiator CT decap (`onPairCentralMsg` stage 2, ~:936): `Crypto.kemDecapsulate(identity, msg)` → `Crypto.kemDecapsulate(effIdentity(), msg)`
- initiator K_pair (~:938): `Crypto.deriveKpairPq(identity, peerX, ss)` → `Crypto.deriveKpairPq(effIdentity(), peerX, ss)`
- initiator SAS (~:948): `Crypto.sasOverBundles(myBundle, pb)` → `Crypto.sasOverBundles(effBundle(), pb)`
- responder COMMIT reply (`onPairServerWrite` stage 0, ~:1019): `Crypto.commit(myBundle)` → `Crypto.commit(effBundle())`
- responder fresh-bind COMMIT (`bindFreshFromFrame`, ~:1053): `Crypto.commit(myBundle)` → `Crypto.commit(effBundle())`
- responder K_pair (`afterPairServed` R_REVEAL, ~:1078): `Crypto.deriveKpairPq(identity, peerX, enc.ss)` → `Crypto.deriveKpairPq(effIdentity(), peerX, enc.ss)`
- responder SAS (`afterPairServed` R_KC, ~:1087): `Crypto.sasOverBundles(myBundle, pb)` → `Crypto.sasOverBundles(effBundle(), pb)`

**Why no JVM test here (honesty note for the PR body):** this is a *behavioral BLE harness*, not a
pure unit. A JVM test would only re-derive `sasOverBundles(decoyBundle, peer) != sasOverBundles(
myBundle, peer)` — i.e. re-test `Crypto`, giving false confidence that the *wiring* works. The real
proof is the end-to-end ceremony on hardware (Task 6, D4). We deliberately do not fake a unit here.
The one thing the build DOES enforce: `debugMitmSwap` defaults `false` and no shipping path sets it
(verified in Step 4).

- [ ] **Step 2: Plumb the flag through `RealMeshController`**

Next to `setDebugTamper` (the block at ~:226–230), add the parallel MITM control, and apply it to a
later-created transport the same way `debugTamper` is (in `startTransport`, next to the
`t.debugTamperReveal = debugTamper` line at ~:182):

```kotlin
    /**
     * DEBUG-ONLY: arm the commit-CONSISTENT MITM identity-swap harness (decoy bundle for the whole
     * ceremony → clean completion, divergent SAS). MainActivity only calls this under a debuggable
     * build + a private intent extra. Stored so a later-created transport inherits it.
     */
    @Volatile private var debugMitm = false
    fun setDebugMitmSwap(on: Boolean) {
        debugMitm = on
        transport?.debugMitmSwap = on
    }
```

In `startTransport()`, directly after `t.debugTamperReveal = debugTamper`:

```kotlin
            t.debugMitmSwap = debugMitm         // debug-only; false in every shipping path
```

- [ ] **Step 3: Wire the `MainActivity` intent extra (same debuggable gate)**

In `MainActivity.onCreate`, next to the existing `pn_tamper` block (~:42–45), add a parallel
`pn_mitm` extra under the same `debuggable` guard:

```kotlin
        if (debuggable && intent?.getBooleanExtra("pn_mitm", false) == true) {
            app.controller.setDebugMitmSwap(true)
        }
```

- [ ] **Step 4: Build + confirm the shipping default is off**

Run: `cd client && .\gradlew.bat :app:assembleDebug :app:testDebugUnitTest`
Expected: BUILD SUCCESSFUL; existing suite green (no new tests — see the honesty note in Step 1).

Then confirm no shipping path arms it — search `client/app/src/main` for
`debugMitmSwap`, `setDebugMitmSwap`, and `pn_mitm` (the Grep tool, or on Windows PowerShell
`Select-String -Path app\src\main\* -Recurse -Pattern "debugMitmSwap|setDebugMitmSwap|pn_mitm"`).
Expected: exactly the definitions above — the two setters, the `@Volatile var … = false` default,
the `startTransport` apply, and the `MainActivity` extra **behind the `debuggable` guard**. No
call site sets it outside that guard.

- [ ] **Step 5: Update `docs/superpowers/phase-v-prep.md`**

The V1 row already lists "a fuller identity-swap MITM harness" as owed. Amend that clause to note
the code is landed and the demonstration is owed to Task 6:

```markdown
Owed: 3-node relay-while-pairing; ~~a fuller identity-swap MITM harness~~ **identity-swap MITM
harness landed (PR #NN, debug-gated `pn_mitm`): commit-CONSISTENT decoy identity → ceremony
completes cleanly, SAS diverges from honest; on-fleet human-reject demo owed to Phase B (D4).**
```

- [ ] **Step 6: Adversarial review, commit, PR**

Run the in-loop adversarial review (superpowers:requesting-code-review) over the diff. The review
must specifically confirm: (a) the decoy path cannot be reached without the debuggable gate; (b)
`effIdentity()/effBundle()` are substituted at **every** ceremony site (a missed site would make
COMMIT and REVEAL disagree → a spurious security-abort that looks like the wrong defense firing);
(c) `contactId(me)` / the advertised token stay honest (harness scope = pairing crypto only). Then:

```bash
git checkout -b client/mitm-swap-harness
git add -A
git commit -m "client: debug-gated MITM identity-swap harness (commit-consistent decoy → clean ceremony, divergent SAS)"
git push -u origin client/mitm-swap-harness
```

Open the PR per local runbook §3 (`--base main`), body: what the harness proves (the SAS compare is
a real defense against identity substitution), the debug-gating, the no-JVM-test rationale, and that
the on-fleet human-reject demo is owed to Task 6 / D4. **Stop — merge is the human's.**

---

### Task 6: Phase-B hardware session — one fleet flash, all owed on-fleet evidence

Everything left before B1 that only the phone lab can answer, captured in **one** session on the
**post-merge** build. This task produces *evidence*, not code — no PR, no merge. It runs **only
after Tasks 1–5 are merged by the human** (Task 1's wire-format change means old-build blobs no
longer validate, so the whole fleet must reflash together).

**Fleet:** the three client nodes named in `spike/LAB.md` (an S-series phone, a second S-series
phone, a tablet — serials/IPs live in `LAB.md §6`, never here). Roles below are **A / B / C** by
position, not by device.

**Standing lab hygiene (each demo):** run the *force-stop-before-run*, *kill-stray-advertisers*,
*screens-on-unless-noted*, and *status-133 retry* procedures from `LAB.md §6`. `adb`'s exact path
and per-node serials are in `LAB.md §6`; below, `adb -s <NODE>` is a placeholder for that.

**Evidence sink:** capture each demo's logcat slice + a screen photo into the local session folder
per `LAB.md`; the sanitized results (pass/fail + the key measured lines) land in the public ledger
in Step 8. Log tags: **`PN-CTRL`** (controller/state) and **`PN-MESH`** (transport/ceremony/duty).

- [ ] **Step 0: Reflash the whole fleet from the post-merge build**

After the human merges Tasks 1–5 and `main` is green, build one debug APK and install it on **all
three** nodes (the *build + install* procedure in `LAB.md`):

Run: `cd client && .\gradlew.bat :app:assembleDebug`
Then install the one APK on A, B, and C. Confirm each node's build stamp matches (so no node is
still validating against the pre-V5 30-day / variable-length wire).
Expected: three nodes on the same build; a sanity pair (A↔B) reaches
`PN-MESH … PAIR ceremony complete … sas=<6 digits>` and a sealed A→B message shows in B's inbox.

- [ ] **Step 1: D1 — V6 three-node multi-hop (client store-carry-forward)**

Goal: prove a blob reaches C from A **only via B's relay**, on the client (not the spike harness).

Setup: place A and C out of direct BLE range with B between them (the *three-node line topology*
in `LAB.md`); pair A↔B and B↔C so both links are trusted; leave all three in LISTENING/RELAYING.
Action: from A, release a sealed message addressed so C can open it; watch B relay it.
Expected:
- B logcat: `PN-MESH` shows the blob receive + re-flood (a relay of A's content-address id).
- C logcat: `PN-MESH` shows the same content-address id arriving, then `PN-CTRL` verified open.
- C inbox: the message appears VERIFIED with a live TTL; A and C never directly connected
  (confirm no A↔C connection in either node's `PN-MESH` connect log).
Evidence: the matching content-address id across A→B→C, and the absence of a direct A–C link.

- [ ] **Step 2: D2 — V4 re-pair-without-restart + the #65 tamper-reject control**

Goal: prove the pairing slot no longer wedges (V4 DoD) and the reject path still fires.
Action A (re-pair): pair A↔B to completion (`sas=` logged, human-confirmed); on A, *forget* B;
immediately re-pair A↔B **without restarting either app**.
Expected: the second ceremony completes — `PN-MESH … PAIR ceremony complete … sas=<digits>` on
both — with no force-stop, proving the arbiter cleared the slot (no stage-3 wedge).
Action B (tamper-reject control, re-run of PR #65): relaunch A with the tamper hook
(`adb -s <A> shell am start … --ez pn_tamper true`, debuggable gate) and attempt A→B.
Expected: B **security-aborts** — `PN-MESH` logs the commitment-mismatch abort, B's screen shows
"CODES DIDN'T MATCH · NOTHING WAS SAVED", nothing persists in B's contacts. Then a clean control
(no hook) completes normally.
Evidence: two `PAIR ceremony complete` lines for the re-pair; the abort line + screen for tamper.

- [ ] **Step 3: D3 — V3 live BT-toggle DEGRADED + auto-recover**

Goal: prove the live `ACTION_STATE_CHANGED` path (Task 2) transitions to DEGRADED and auto-recovers.
Action: with A running and RELAYING/LISTENING, toggle A's Bluetooth **off** at the OS level, wait,
then toggle it **on** — do not touch the app.
Expected:
- On BT off: `PN-CTRL` transitions to `DEGRADED` with reason `BLUETOOTH_OFF`; nearby count → 0;
  the home strip reads "Bluetooth off" (copy-law-safe), not PAUSED; radar stops sweeping.
- On BT on: the receiver auto-calls `startTransport`; `PN-MESH … mesh transport ON`; state returns
  to LISTENING/RELAYING with **no human tap**.
Evidence: the DEGRADED→auto-recover logcat pair + the two home-strip photos.

- [ ] **Step 4: D4 — MITM identity-swap human-reject (Task 5 harness)**

Goal: prove the SAS compare defeats a commit-CONSISTENT identity substitution.
Action: first pair A↔B honestly and **record the SAS** (`sas=` in `PN-MESH`, and the on-screen 6
digits). Forget the pairing. Relaunch A with the swap armed
(`adb -s <A> shell am start … --ez pn_mitm true`, debuggable gate) and re-pair A↔B.
Expected: the ceremony **completes cleanly** (no abort — every crypto check passes by design), but
the SAS shown on A and B is **different** from the honest SAS recorded above. A human comparing
against the known-good value **rejects** — demonstrating the SAS is the working defense against
identity swap.
Evidence: honest `sas=X` vs swapped `sas=Y` (X≠Y) from the two `PAIR ceremony complete` lines +
both screen photos; note that both nodes agreed with each other on Y (self-consistent decoy).

- [ ] **Step 5: D5 — both-dark single-window blob hop (V2 remaining)**

Goal: prove a **new** blob crosses between two screen-OFF nodes in one duty window.
Setup: pair A↔B; turn **both** screens off so both run the RS#5 duty cycler (the *both-dark
duty-window* procedure in `LAB.md`). Action: with both dark, release a fresh sealed A→B message
(A's `kick()` opens a send-side window) and let the windowed scan/reconcile carry it.
Expected: B — screen OFF (`PN-MESH … DUTY screen=off`, `mScreenState=OFF`) — receives the sealed
blob and `PN-CTRL` decrypts it verified within the window; the content-address id matches A's.
Evidence: B's screen-off duty log + the verified open of A's exact id, all while both dark.

- [ ] **Step 6: D6 — client deep-Doze soak**

Goal: characterize survival under enforced Doze (the client analogue of the spike M10 soak).
Setup: A and B paired; put B into deep Doze (the *forced-Doze soak* procedure in `LAB.md` —
`dumpsys deviceidle force-idle`), screens off, over a multi-hour window; periodically release from A.
Expected: B's FGS survives Doze; the duty cycler's alarm backstop (`PN-MESH … backstopKick`/
`dutyBackstop`) keeps windows opening; at least one A→B message lands during the soak. Record the
soak duration and how many of N releases arrived (honest fraction, not a rounded claim).
Evidence: soak duration, delivered/attempted count, the backstop log cadence.

- [ ] **Step 7: Triage — any demo that fails is a finding, not a silent skip**

For each of D1–D6: if it passes, record the evidence. If it fails or is flaky, write the failure as
a finding (what was expected, what happened, the logcat) and decide honestly: a code defect →
becomes a new PR before B1; a documented limit → a B1-disclosure line. **No demo is quietly
dropped**; a skipped demo is stated as skipped with the reason.

- [ ] **Step 8: Land the sanitized evidence in the public ledger**

Update the two public docs (no serials/IPs/paths — sanitized results only):
- `docs/superpowers/phase-v-prep.md`: strike **V6** (multi-hop re-demonstrated on the client, D1)
  and mark the owed DoD verifies done — V4 re-pair (D2), V3 live BT-toggle (D3), the MITM
  human-reject (D4), the both-dark hop + Doze soak (D5/D6, V2 remainder) — each with its measured
  line. Any failing demo is recorded as an open item instead.
- Update the local `spike/PROJECT-RUNBOOK.md §0` "Owed (Phase-B hardware-bound)" list: remove what
  D1–D6 closed; keep the usability pass (§3, human-organized) and any parallel characterization
  (battery A/B, M3/M5, B2 anonymity numbers) as still-open.

Commit the public-doc update via a normal PR per runbook §3 (`--base main`); the local runbook edit
stays local. **No code merges in this task** — it is evidence + ledger only.

---

## Done definition (whole plan)

The pre-audit **code** V-list is closed when Tasks 1–5 are merged (V5 wire bounds + TTL cap, V3
DEGRADED state, V4 slot arbitration, V7 eviction policy, and the MITM-swap harness). The pre-audit
**hardware** runway is closed when Task 6's D1–D6 have recorded evidence (pass, or a logged finding
routed to a fix/disclosure). What remains for B1 after that is **not** in this plan and stays open:
the **outsider usability pass** (phase-v-prep §3), the **TalkBack full audit**, **battery A/B +
M3/M5** characterization, and the **B2 field-anonymity numbers** — plus B1 itself, the independent
security audit that gates all shipping. No installable build ships before B1.