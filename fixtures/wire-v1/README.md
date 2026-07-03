# wire-v1 conformance fixtures — the cross-platform interop gate

These vectors pin the **wire-protocol v1** contract
(`docs/superpowers/specs/2026-07-03-wire-protocol-v1.md`, §12). Both platforms' CI MUST pass them;
a mismatch on either side blocks merge. **The committed bytes are the contract** — the spec prose
explains them, but when a byte here and a sentence there disagree, file an issue (do not diverge
silently).

**Byte-fields rule:** `*_hex` fields (lowercase hex) are the contract — **compare bytes, never
platform Strings** (Swift `==` is canonical-equivalence, not byte equality). Plain string fields
(`text`, `expected_display`, notes) are documentation.

- **Android (reference):** `client/…/WireFixturesConformanceTest.java` runs in `testDebugUnitTest`
  on every push.
- **iOS (I3 DoD):** a mirror suite that imports the pinned keys, reproduces every derived value,
  opens the sealed blob, honors every verdict, **and runs a live seal→open + encapsulate→decapsulate
  round-trip with the pinned identities** (the KATs cover only the decap/verify direction; the
  randomized send direction is gated by the live round-trip).

## Files

| File | Spec | What it pins |
|---|---|---|
| `identities.json` | §9, §12.3 | 3 identities: FIPS 203 seed (`d‖z`), clamped X25519 scalar, key encodings, contactId/token/key-chunk display, bundle layout + length (1250 B), SPKI prefixes |
| `xwing-combiner.json` | §4, §12.1 | Official X-Wing draft-06 combiner KATs |
| `derivations.json` | §10.4–10.5, §12.4 | decap-direction KEM KAT, `ss_x25519`, `K_pair`/`K_auth`, commits, `KC(I/R)`, SAS |
| `sas.json` | §12.5 | SAS vectors incl. the ordering-trap pair and the unsigned-reduction pair |
| `sealed-blob.json` | §2–§5, §12.2 | Full 1513-B wire decap KAT + `sender_tag` over the pinned 1469-B `sealed_blob` = `wire[12..1480]` |
| `negative-wire.json` | §7–§8, §12.7 | 7 invalid wires (verdict **drop, never blacklist**) + 4 accept-side boundary wires exactly ON the valid edge of every §7 comparison |
| `post-decrypt.json` | §3, §5, §12.8 | Wire-valid blobs with machine-readable recipient verdicts: `reject-inner` (nonzero padding), `display-replaced` (invalid UTF-8 → U+FFFD, never drop), `unproven` (tag mismatch, never drop). Each pins `inner_hex` so "inner rejected" is distinguishable from "decrypt failed". |
| `pairing-transcript.json` | §10, §12.6 | Byte-exact ceremony transcripts (incl. round-0 `R_TOKEN`), happy + commit-mismatch tamper path, round-0 tie/length verdict vectors |

Multi-byte integers in wire/frame bytes are big-endian per the spec.

## Importing the pinned keys on iOS (CryptoKit)

- **ML-KEM-768:** `mlkem_seed_hex` is the FIPS 203 64-byte seed (`d‖z`, Algorithm 16) — Apple
  documents `MLKEM768.PrivateKey(seedRepresentation:)` as exactly this format. Prefer the
  `init(seedRepresentation:publicKey:)` overload, passing the pinned `mlkem_pub_spki_hex` raw key
  (trailing 1184 B): a wrong-key import then throws loudly instead of deriving garbage.
- **Run this check FIRST at I3:** seed import → derived encapsulation key == the trailing 1184 B of
  `mlkem_pub_spki_hex`. The Android-side proof of seed semantics is a deterministic replay through
  the same BouncyCastle keygen (circular by construction); the iOS import is the first genuinely
  cross-implementation confirmation. If it mismatches, suspect the fixtures' seed semantics before
  your own code, and file an issue.
- **⚠ Do NOT parse `mlkem_priv_pkcs8_hex`.** It is BouncyCastle 1.79's internal storage form,
  asserted on Android only — a bare nested OCTET STRING, NOT the ratified RFC 9935 `seed [0]`
  CHOICE (bc-java issue #1969; the two differ by one byte at offset 20). A standards-compliant
  parser (SwiftASN1) will reject or misread it. `mlkem_seed_hex` is the sole cross-platform
  private-key format. This also couples the field's exact bytes to BC 1.79: a BC upgrade rewrites
  it (and `mlkem_pkcs8_prefix_hex`) on regen.
- **X25519:** `x25519_scalar_clamped_hex` is the RFC 7748 **clamped** scalar
  (`Curve25519.KeyAgreement.PrivateKey(rawRepresentation:)`). Clamping is idempotent — importing
  the clamped scalar reproduces the pinned public key.
- Public keys are X.509 SPKI (`*_pub_spki_hex`); the raw X25519 key is the trailing 32 bytes.

**⚠ Native `XWingMLKEM768X25519` is a dead end for the KATs.** CryptoKit's X-Wing type constructs
only from its own 32-byte X-Wing seed (SHAKE-256-expanded) or an integrity-checked blob — there is
no component-key init, and no X-Wing seed exists that expands to the pinned independent
(ML-KEM seed, X25519 scalar) pair. Passing these fixtures requires **manual composition**: MLKEM768
decapsulation + X25519 + the draft-06 combiner by hand — which needs a **SHA3-256 implementation**
(CryptoKit has none; the kickoff spec §5a(d) records the SHAKE/SHA3 gap). Plan that dependency
(vendored or third-party — audit-relevant) before starting I3, per spec §4's combiner-KAT path.

## Regenerating (Android reference machine)

```
cd client && ./gradlew :app:testDebugUnitTest --tests "*FixtureRegenerate" -Dpolleneus.regenFixtures=1
```

The conformance gate REFUSES to run in the same invocation as a regen (it would green-validate
fresh output); regenerate with the `--tests` filter, then rerun the suite clean. Identity /
derivation / SAS vectors regenerate byte-identically **on the pinned BC 1.79** (deterministic
labeled streams; a BC upgrade may rewrite provider-encoding fields). The seal and KEM-encapsulation
vectors consume real randomness inside the reference code (fidelity over stability — the generator
never reimplements a construction), so those bytes rewrite on every regen: **expect diffs there,
and review them like code.** Regenerate only for a deliberate wire change — which is a flag-day
(spec §13) and needs the spec bumped in the same PR.

## Honest scope

- The round-0 (`R_TOKEN`) transcript frames and tie/length verdict vectors encode the **§10.1 v1
  target**. iOS builds to them now; the Android client still uses advert-service-data discovery and
  conforms at Q28 (Phase B). On Android today they are fixture-shape checks only — no round-0
  handler exists to gate behaviorally (disclosed in the test).
- ML-KEM **seed↔key equivalence with FIPS 203 is proven cross-implementation only when the iOS
  import passes** (see "run this check FIRST"); until then it rests on Apple's documented seed
  format plus BC's replay determinism.
- These fixtures prove **byte-compatibility of the crypto + framing**. They do not exercise live
  BLE behavior (MTU negotiation, long reads, reassembly bounds) — that is on-fleet Phase-B work.
