# polleneus — Vision & Architecture Spec

**Status:** Living design document (vision / endgoal). We keep tinkering; red-team reviews feed back in.
**Version:** v0.7 — 2026-06-30 (FS-posture honesty reconcile: forward secrecy is the TARGET architecture but **DEFERRED in v1** — static recipient key, seizure-limit disclosed — per the 2026-06-29 FS decision memo, gated on B4 + B1; core architecture unchanged since v0.5)
**Codename:** originally *meldingx* (Norwegian *melding* = "message").
**Authors:** the polleneus project, with design synthesis and three multi-agent adversarial red-team passes.

> **One-liner.** polleneus is an offline-first, **sealed-sender** (content & recipient hidden), **time-limited "message in a bottle."**
> You encrypt a short message to a friend's opaque ID. Your phone drops it into a *uniform soup* of
> fixed-size encrypted blobs that every nearby phone carries and re-shares blindly over Bluetooth. Only
> your friend can recognize and open it. Messages **expire on a timer (and your own copy is crypto-erased
> on-device — device-local, not durable everywhere; §7).** Internet is an optional,
> anonymized accelerator — never required.

> **The honest promise (say this in the app, not just the doc).**
> *"We hide **what's in the bottle** and **who it's for**. We **cannot fully hide who threw it** — a one-off throw blends into the crowd, but a persistent thrower or a dense sensor grid can localize the origin (§12 / originator-anonymity-limit). And we can't stop the finder from keeping it."*
> Concretely: **an attacker cannot deny service to, or deanonymize, friend-to-friend traffic in a dense
> gathering without physically deploying O(crowd-size) radios and sensors.** Flooding is bounded to a
> **cost** — O(rented sequential cores + K physical radios) — **not made impossible.** That is the real,
> falsifiable guarantee. We do **not** claim "leaves no durable trace" — see §12.

> **Scope.** Works at the scale of a **dense gathering** (stadium / protest / campus / blacked-out
> neighborhood), not a metropolis. Undirected flooding *buys* the anonymity and *caps* the scale; we
> embrace that and engineer around the real wall (airtime, §11), not the imagined one (storage).

---

## 0. Changelog

- **v0.6 (2026-06-29 — honesty reconcile, pre-B1 red-team).** This v0.5 doc predated the 2026-06-28 per-feature
  specs (esp. P5 key-management) and the B3 reframe; an **in-loop adversarial red-team** flagged three overclaims,
  now corrected here (conservative direction only; core architecture unchanged): (1) **deletion is computational
  & construction-conditional, NOT "exact / w.p. 1"** — the v0.5 "de-inversion" over-corrected; the governing
  statement is **P5 §3** (depends on the still-UNSPECIFIED FS/puncturable KEM + an honest SE/TEE erase). (2)
  **Dropped the unqualified "anonymous" / "we hide who threw the bottle"** headline — originator-anonymity was
  retired as a goal (single-throw origin ~29% exposed, persistent author ~72%; **B3** / originator-anonymity-limit);
  posture is *content + recipient hidden; origin conceded & bounded*. (3) **Origination defenses (manufactured
  cover / self-loops) measured NULL** — retracted from §10 / §12.2 / the threat table; posture is *originating
  blends into participating*; only the always-on Poisson-mixing floor stands. Also renamed invariant 5
  "Self-destruct" → "Ephemeral" (the §13-banned term). **Medium/low red-team
  threat-model + clock completions also folded in this pass:** §3 splits deniable-auth out of the device-seizure
  row into a recipient-turned-informant row (DSA-06) and adds **active/malicious-relay** (INV-02),
  **colluding/coerced-recipient** (INV-03), and **clock-manipulation** (INV-05) rows; the FS time-ratchet is
  restated as advancing on a **monotonic local boot-clock** (P5 §3 FJB), with gossip-median kept only for
  expiry sanity (SEAL-05 → §5.2/§6/§16-P3, boot-reset catch-up left OPEN per P5 §10.1); the "out of model" RF
  line is re-scoped to *finite O(crowd) grid = in-model & conceded; free/omniscient = out-of-model* (INV-06,
  harmonized with §12.2); the sealed-ack is labeled a real origination (INV-04); "small constant key size" is
  qualified as the unproven #1 FS-KEM feasibility item (SEAL-06); a single canonical cross-type wire PDU + P6
  conformance test is now required (INV-07); and §9.3's token rate-limit is restated as conditional (→ D for a
  burst holder, bounded by the §9.5 quota Q; AF-2, with a cross-doc note that the residual still needs a
  release-blocker entry). The **SAS** is now pinned as a quantified security parameter in **P1 v0.2** (§5.1);
  the remaining lower-severity items (the anti-flood spec gaps in the P2 token-source spec) stay queued for the
  spec-completion pass.
- **v0.5 (this doc).** Honesty pass folding the `polleneus/research` adversarial-evidence findings (and the
  measured simulator results). Corrections, all in the *conservative* direction: **deletion guarantee
  de-inverted** — time-ratcheted crypto-shred of *your own copy* is **exact** (key destroyed ⇒ undecryptable
  w.p. 1), not "≥1−p"; the optional Bloom-Filter-Encryption puncture's `p` is **collateral over-deletion**
  (an *availability* cost: an unrelated kept blob may be lost), **not** a chance the deleted message survives —
  the real limit is that deletion is **device-local** (can't reach a hostile retainer's ciphertext, screenshots,
  backups, notifications). **Device-linkage empirics corrected**: PHY fingerprinting uniquely links **~40–50%**
  of handsets in an open crowd (worst-case ~1.0 closed-set/lab), not "~100%"; we still *assume* ≈1.0 as the
  conservative design posture. **"per-device cap" → "per-chain rate-friction"** (Douceur: no true offline
  serverless quota; a device runs many chains, faster hash HW lowers latency). **ZK-spend deferred to post-v1**
  — v1 uses a simpler *audited* spend primitive (blind-RSA / BBS show); bespoke Fiat-Shamir ZK ships only after
  the §9.5 re-spec + a layered audit (88% of disclosed SNARK bugs break soundness). iOS reframed **accelerator,
  not symmetric peer**. Measured anchors confirmed: connectivity floor d_c≈4.51 (delivery 0.5 just above it,
  saturation ~d 6–7); airtime model corrected (no /n_channels; ~3× less optimistic); source-localization
  measurably exposes the *originator* (~29% exact-catch at high passive-grid coverage — ~35× the random floor, though below the pre-registered 0.5 "clean-deanonymization" bar) while receiver+content
  stay hidden — motivating the §10 origination defenses.
- **v0.4.** Third red-team: designed + selected the **link-local token source**, then attacked all
  four v0.3 primitives. Adopted the **"Reciprocity Hourglass"** token source (§9 — Witnessed-Relay-Reciprocity
  spine × hash-based sequential **PoSW** + zero-knowledge nullifier; *earn-by-relaying* or *sweat-mint*). Red-team
  fixes folded in: **token-anchored nullifier + gossiped seen-set** (rescues the relay-token rate-limit — the
  per-neighbor anchor had made one token worth ~D slots); **dropped the standalone class-group VDF** and unified
  mint-cost on hash-PoSW (the VDF "age-floor backstops immortality" claim was backwards — a floor can't expire
  anything); **token TTL + re-priced discount**; **time-ratcheted forward secrecy** (FS driven by the clock, not
  by reading — closes the seizure/message-suppression hole) with the crypto-shred guarantee **restated as
  probabilistic (≤ p)**; **probabilistic, time-bounded origination license + manufactured cover** (the hard gate
  self-deadlocked at the percolation cliff and its "send anyway" fallback was a tell); anonymity now reported as
  a **measured source-estimator probability**, not the cover-ratio K. Killed two overclaims ("never decryptable
  again"; "VDF age-floor backstops immortality").
- **v0.3.** Second red-team (9 experts). Reframed the scale wall storage → **airtime**; anonymity claim →
  **origination-event K-anonymity**; honest bottle promise. Added rateless reconciliation, link-local relay
  tokens, receive-before-originate gate + Poisson mixing + self-loops, hop-energy + gossip clock, sliding-window
  seen-record, ferrying + NAN/LoRa, truth-in-labeling UX, the 6-phase roadmap, the "opt-in accelerator" rule.
- **v0.2.** Pivoted spray-and-wait → pure flooding; recipient tombstone → sender-owned delete; three-knob
  lifetime; seen-record; panic/duress; scaling math; dense-gathering scope.
- **v0.1.** Initial brainstorm + 11-agent review (broke all five v0.1 guarantees; drove v0.2).

---

## 1. The Core Mental Model — the "uniform soup"

No routing. A soup of fixed-size encrypted blobs.

- Every phone **carries** a bounded set of blobs it cannot read and continuously **re-shares** them over BLE.
- Neighbors don't blindly re-dump everything — they **reconcile sets** (§8) and exchange only the difference.
- Every phone runs **cover traffic** so its output looks identical whether or not it's really sending (§10).
- On meeting a new blob a phone **trial-decrypts** once: success → "mine"; failure → carry, re-share, learn nothing.
- Blobs die on a **timer** (plus optional crypto-shred). Dropped/expired IDs are remembered briefly.

That's the system. Everything below is the careful version.

**Why no routing?** Routing is metadata. Pure flooding has no path, no destination, no wavefront-from-a-source to point back at you. The price is scale — paid in *airtime*, §11.

---

## 2. Goals, Non-Goals, and the Design Rule

### Goals (ranked)
1. **Works with no internet** — full function in a total blackout.
2. **Hide who talks to whom**, from everyone but the two ends — including *which blob is real*.
3. **Ephemeral** — TTL-bounded; your own copy becomes unreadable at expiry (and optionally after read) by **on-device crypto-erase** (a **computational, construction-conditional** guarantee — it depends on the FS/puncturable KEM + an honest SE/TEE erase; **not** information-theoretic "w.p. 1" — see P5 §3). Device-local only — not durable erasure elsewhere (§7).

### Non-goals (v1)
Group chat; media; multi-device sync; text > 255 chars; guaranteed/real-time delivery; metropolis-wide offline delivery; durable deletion against a hostile node that retains ciphertext; a true per-sender quota.

### The Design Rule (generalized from the §9 internet-bridge philosophy)
> **Every capability that bends an invariant must be an opt-in *accelerator* that the BLE-only / offline / uniform core never depends on.** This governs Wi-Fi Aware/LoRa (§14), the internet bridge (§15), and the optional global delete (§7). The core must always run, and pass tests, with all of them disabled.

### The seven invariants (what alternatives must preserve)
1. No internet required. 2. Pure flooding, no routing/targeting metadata on the wire. 3. Anonymity via uniformity (real ≈ cover ≈ relayed). 4. Sealed-sender, no identity on the wire. 5. Ephemeral / time-limited (absolute signed TTL + optional device-local shred). 6. No server/account; OOB identity only. 7. Dense-gathering scope.

---

## 3. Threat Model

| Actor | Capability | Posture |
|---|---|---|
| Curious relay | Carries opaque blobs | ✅ Learns nothing |
| One-time co-located sniffer | RF logging, short window | ✅ Learns only "runs the app & emits blobs" |
| **SDR / PHY-fingerprinting adversary** | CFO/IQ radiometrics, **survives MAC/payload rotation**. Empirically links **~40–50%** of distinct handsets uniquely in an open crowd (worst-case ~1.0 in closed-set/temperature-stable lab) — not "~100%" | ⚠️ **Design posture: assume device-linkage ≈ 1.0** (conservative — defend as if perfectly labeled). Defense rests on *origination-event anonymity*, reported as a **measured source-estimator probability** (§10) — the only property that survives device labeling |
| **Multi-sensor mesh** (dozen Pi+BLE sniffers) | Triangulate each ID's *first sighting* → first-emergence provenance | ⚠️ **Made expensive, NOT countered.** The origination defenses (license / manufactured-cover) **measured NULL** (originator-anonymity-limit §2); honest posture = *originating blends into participating* (single-throw origin ~29% exposed, ~35× the random floor). Only the always-on Poisson-mixing floor stands. |
| Persistent wide-coverage adversary | Blanket sensors + long-term statistical disclosure | ❌ Not defeated, only made to cost O(crowd-size) hardware; K is per-session and decays across repeat attendance |
| Network/internet observer | Logs bridge traffic | ⚠️ Defended only via Tor/mixnet bridge (§15) |
| Resourced flooder (state, GPU/ASIC/botnet) | Mass-mint, mains power | ⚠️ Bounded by **sequential-PoSW mint-cost** + **token-anchored link-local relay tokens** (§9); not a quota — flooding costs **O(rented sequential cores + K physical radios)**, not impossible |
| Device-seizure / coercion | Seize/coerce a phone, extract keys | ⚠️ **v1 (shipping): TTL expiry + panic/duress wipe** (device-local deletion of identity/contacts/store, validated on hardware). **Time-ratcheted forward secrecy is the TARGET but DEFERRED** (v1 = static recipient key → already-received *unexpired* mail is recoverable on seizure; §5.2, gated on B4/B1). **SE/TEE-wrapped keys (StrongBox) owed at/before B1** — spike keys are raw-at-rest (H4). **Deniable auth does NOT help here** — a seized/coerced device already holds plaintext + the in-seal sender id (P5 §6/§8). |
| **Sender incrimination by a recipient-turned-informant** | Recipient later tries to *prove to a third party* who authored a message they received | ⚠️ **Deniable authenticator** (designated-verifier MAC, §5 / P5 §6): the recipient is convinced of authorship but cannot produce *transferable* proof — they could have forged the tag themselves. Protects only against the *recipient proving authorship later*, **NOT** against device seizure. (PQ-deniability of this exact construction is an open audit item, P5 §10.3.) |
| **Active / malicious relay** (Byzantine insider; + eclipse / Sybil ring) | Forwards selectively, zeroes hop-energy on disliked blobs, floods garbage nullifiers, refuses/poisons reconciliation | ⚠️ **Partly defended, partly accepted-and-disclosed.** Multipath flooding + the immutable 256-bit message-ID make single-relay censorship *local*, not venue-wide; reconciliation poisoning is bounded (per-neighbor decode caps + fast-drop, §8) and the seen-record is flood-robust (FIFO-by-time, §6). **OPEN (audit item):** the unauthenticated decrement-only hop-energy (§5.1) needs a **max-merge rule** (a held blob keeps the *max* energy seen across neighbors, never adopts a lower value) and an explicit **availability/censorship** analysis — today it is justified only for *life-shortening*, not for availability. Venue-wide denial still costs O(crowd) radios (eclipse ring). |
| **Compromised / colluding / coerced recipient** | Reveals which byte-uniform blob is the target; retains/screenshots its plaintext | ⚠️ **Conceded for origin + device-local deletion; bounded.** Knowing the target blob, the recipient (or external correlation) feeds the §10/§12.2 spatial grid and defeats sender-**origin** anonymity (cross-ref originator-anonymity-limit §5) and device-local deletion of *that* message. It does **NOT** yield *transferable* proof of authorship (deniable auth, §5.2) and cannot reach other recipients' content. |
| **Clock-manipulation actor** (Sybil / forged `creation-ts`) | Inject future-dated blobs under many fabricated "independent" identities to skew the §6 gossip-median forward | ⚠️ **Bounded, with a monotonic fallback.** A forward skew could expire blobs early and (worse) advance the §5 FS ratchet to shred *unread* keys; mitigated by the trimmed-median over many independent senders + per-blob sequential-PoSW cost + the local-RTC cross-check (self-flags *clock-untrusted*). **Normative fix (P5 §3 FJB):** the FS ratchet advances on a **monotonic local boot-clock**, never directly on gossiped time, so gossip can only *lag* deletion, never accelerate it; under *clock-untrusted* it falls back to that local lower bound. **OPEN:** boot-reset catch-up (P5 §10.1). |

**In model (conceded):** a **finite, O(crowd-size)-cost** passive RF/sensor grid — the ~29% / ~72% origin leak (§10 / §12.2) is measured against exactly this finite grid and is *conceded*, not defended away. **Out of model:** a *free / omniscient / global* RF observer (zero-cost ubiquitous coverage beyond the dense-gathering scope, invariant 7) — excluding it buys **no** anonymity claim, since the origin leak is already conceded against the finite grid; and persistent *targeted* surveillance of a *named* individual.

---

## 4. Identity & Keys

> **As-built v1 supersedes this section (2026-07-03).** The shipped v1 identity is an
> **(ML-KEM-768, X25519)** keypair — post-quantum, **no Ed25519 signing key** (sender-auth is a deniable
> HMAC over a pairwise key, not a signature). Contact id, bundle, and the pairing ceremony are pinned
> byte-exact in `specs/2026-07-03-wire-protocol-v1.md` §9–§10. The Ed25519/QR-fingerprint framing below is
> the original design intent, retained for rationale; build to the wire spec.

- **Identity = a keypair:** X25519 (encrypt) + Ed25519 (sign), shown as a fingerprint + QR.
- **Out-of-band exchange only**, via a **mutual-presence ceremony** (§13): hold phones together, mutual QR + a 3-emoji / 4-word **SAS** both humans confirm (far higher completion than digit comparison; the ~13–14% one-way-scan completion rate is a real risk).
- **Persistent local trust states:** `Verified-in-person` / `Unverified` / `Key-changed!`. A key mismatch **quarantines** messages behind a tap ("verify in person"), never silently drops — closing the supervised-MITM / silent-rotation gap (no key-transparency server exists, so detection must be local + loud).
- **Forward secrecy — the TARGET architecture, but DEFERRED in v1.** The target is **time-ratcheted forward-secure decryption** (§5; a CHK03-shape FS-PKE on the classical X-Wing leg), not a serverless prekey batch (which exhausts). **v1 ships with FS DEFERRED — a static recipient key** — because the only realistic instantiation needs a pairing dependency (a B1 audit surface) at a low-end cost not yet cleared end-to-end (B4 — the dominant pairing-decrypt primitive is now *measured* on a low-end phone and is cheap, but the full scheme + StrongBox erase/endurance remain). The honest v1 seizure limit is **disclosed in-app** (§5.2): already-received, not-yet-expired mail is recoverable from a seized recipient device; v1's mitigations are **TTL expiry + panic/duress wipe** (device-local deletion). **No "FS theatre"** — a retained static decap key with a side-derived per-epoch key gives *zero* FS (a seizer re-derives every epoch) — ships in its place.

---

## 5. The Envelope & Crypto

### 5.1 Header split

> **As-built v1 supersedes this table (2026-07-03).** The shipped v1 wire header is just
> `creation_ms (u64) ‖ ttl_ms (u32)` — **no `message-ID`, `sequential-PoSW proof`, `hop-energy`, or
> `version` fields exist on the wire** (the id is `SHA-256(wire)`, content-addressed; versioning rides the
> `SVC` UUID). The full byte layout is `specs/2026-07-03-wire-protocol-v1.md` §2. The richer header below is
> original design intent; those fields were not built for v1.

| Field | Mutable? | Bound by |
|---|---|---|
| `message-ID` (**256-bit**, `= H(domain‖secret‖ephemeral_pk‖creation_ts)`, non-truncatable) | No | proof + auth |
| `creation-ts`, `global-TTL` (≤ 7 d), `ephemeral_pk`, `version`, **sequential-PoSW proof** | No | proof + auth |
| `hop-energy` counter (born at B, **decrement-only**, floored at 0) | Yes | unauthenticated by design (can only *shorten* life — §6) |

### 5.2 Encryption (serverless, deniable; forward secrecy DEFERRED in v1)
- **Forward secrecy — DEFERRED in v1; TARGET = time-ratcheted, not puncture-on-read.** Fine-grained time **sub-epochs** inside the ≤7 d TTL; decryption keys for elapsed sub-epochs are deleted on a schedule driven by a **monotonic, local, hardware-backed boot-clock — whether or not the message was read.** (This **supersedes** this doc's earlier "the §6 gossip-median clock drives the ratchet"; the governing statement is **P5 §3 FJB** — gossiped time is Sybil-skewable and a forward skew could shred unread keys early, so it may only *lag* deletion, never accelerate it. The §6 gossip-median clock is retained **only as an expiry-sanity cross-check**, not as the FS driver.) So a seizer cannot freeze the clock to recover unread mail (the *message-suppression* hole the old read-triggered design had), and the pre-read seizure window is bounded. **OPEN:** the boot-reset catch-up path remains a known data-loss gap (P5 §10.1) — not yet solved; do not overclaim it. Per-message **disappear-after-read** is an *optional extra* puncture on top, not the FS mechanism — and is **rejected for v1** (BFE/puncture = MB–GB secret keys / O(n) decrypt, B4 / FS memo; a vision-doc option only, off by default).
- **v1 FS posture (DECISION MEMO 2026-06-29, ratified).** The target *primitive* is settled by the invariants: under *stable address + no server + one-shot*, FS can only come from the recipient **evolving + crypto-erasing** a secret that decapsulates a **fixed** public address (CHK03-shape FS-PKE) — there is no cheap symmetric-ratchet escape, and a static key with a side-derived `k_e` is **FS theatre** (a seizer re-decapsulates). The realistic instantiation is **classical-only:** put FS on the **classical leg** of the hybrid (an **anonymous** HIBE — **BKP/SXDH**; detailed in the [FS-KEM spec](2026-06-30-fs-kem-spec.md), which **supersedes the earlier BBG pick** — sealed-sender trial-decrypt requires key-privacy, which BKP has and BBG lacks; note this makes it **no longer stock X-Wing**, so the combiner is re-proven there), keep **ML-KEM-768 static**; **1-hour epochs** via a CHK time-tree whose depth ℓ is sized to the **address lifetime** (not the TTL). **FS window ≥ TTL (by construction, in the target design)** — you cannot let the device read 6-day-old *unexpired* mail and have already shredded that key, so sub-epochs only clean the trailing edge *beyond* TTL, never below it. **CLASSICAL-ONLY HONESTY GUARD:** classical FS and PQ confidentiality defend **disjoint** adversaries — classical FS protects against present-day classical seizure and gives **zero** against a future quantum attacker (Shor recovers the classical secret from public values without ever touching the evolved key). **Never claim "post-quantum *and* forward-secret" against one quantum-capable seizing adversary in v1** — that conjunction is false. **v1 ships FS DEFERRED** (static key, limit disclosed; mitigations = TTL + panic/duress) behind two real gates: a **B4 on-device pairing-decrypt benchmark** on a named low-end phone, and a **B1 audit of the research-grade pairing dependency** (the practical blocker, more than the crypto math). PQ-FS stays **DEFERRED** — no standardized, mobile-validated post-quantum FS-PKE exists.
- **Honest restatement (superseded by P5 §3 — see note).** Deleting *your own copy* is **computational and construction-conditional, NOT "w.p. 1"** (this corrects the v0.5 "exact/probability-1" framing, which over-corrected the older "≥1−p"; the governing statement is P5 §3): the time-ratchet destroys the elapsed-sub-epoch key, so the blob becomes **computationally undecryptable *assuming* the forward-secure KEM (now specified — BKP-HIBE + CHK time-tree, [fs-kem-spec](2026-06-30-fs-kem-spec.md); UNAUDITED, NOT built) is sound and the SE/TEE honors the crypto-erase** (it also assumes the AEAD/KEM stay unbroken — the harvest-now-decrypt-later threat X-Wing exists to delay). There is no "survives with probability p" for the time-ratchet path, **but it is not unconditional certainty either.** The `p` only appears if you use the *optional* Bloom-Filter-Encryption puncture for per-message disappear-after-read — and there `p` is a **false-positive OVER-deletion**: with probability ~p an *unrelated, not-meant-to-be-deleted* blob is collaterally rendered unreadable. That is an **availability cost (you may lose mail you wanted to keep)**, NOT a chance the targeted message survives. Time-ratcheting (no "survives with probability `p`" term) is the default for exactly this reason; BFE puncture is opt-in with its availability `p` surfaced. **(Feasibility caveat: the FS-KEM construction and its key/state size + per-puncture cost are UNSPECIFIED and are the #1 feasibility audit item — P5 §10.2 / the B4 benchmark; the earlier "small constant key size" was optimistic vs. the BFE/SafetyPin cost reality, P5 §2 — DEFERRED, not settled.)** **The real limit on "delete" is not `p` — it is that deletion is DEVICE-LOCAL** (see §7): it cannot reach ciphertext a hostile relay retains, screenshots, OS backups, or notification mirrors.
- **Hardware-honored shred.** Key state is wrapped under a key held in **SE/TEE (StrongBox)**-backed Keystore (auth-bound, `setUnlockedDeviceRequired`); ratchet/puncture rewrites only the encrypted blob, and "shred"/panic-wipe = destroy the wrapping key (crypto-erase immune to wear-leveled NAND remnants). Surface in-app where SE/TEE is unavailable.
- **Sealed-sender:** fresh ephemeral per message; sender identity + authenticator live **inside** the seal (anonymous to the world, authenticated to the friend).
- **Deniable authentication:** a **static pairwise shared-key MAC** (designated-verifier-style) keyed by a per-contact secret `K_pair` established **once at pairing** — `X25519(static,static) ‖ a stored ML-KEM shared secret`, binding the **sender's static identity** (not the per-message KEM secret alone, which would authenticate nothing) — and bound to the message content hash. Because **both** peers hold `K_pair` the recipient could have forged the tag, so it is **not transferable proof** under coercion; being symmetric it is **post-quantum** (the proven route — symmetric-setting deniable auth, Dodis–Katz–Smith–Walfish TCC 2009). Construction + audit detail in the P5 key-management spec §6/§10.3.
- **Key-committing AEAD** (not vanilla Poly1305) so trial-decrypt is unambiguous — important before the PQ hybrid, where ML-KEM non-binding could otherwise make "is this mine?" ambiguous.
- **Authenticated transcript (deniable — NOT a transferable signature):** the deniable authenticator above binds `domain‖version‖sender‖recipient‖message-ID‖ephemeral_pk‖global-TTL‖creation_ts‖text` (defeats surreptitious forwarding / signature-lifting). It must carry **no per-message non-repudiable signature** — that would break deniability (P5 §2/§6).
- **PQ migration:** **X-Wing (X25519+ML-KEM-768) hybrid**, both components always, version bound into the transcript; treat the classical↔hybrid envelope-size change as a **flag-day**, never a mixed population (a size difference is a fingerprint).

---

## 6. Lifetime & Retention

### Knob 1 — Global TTL (sender-owned, authoritative)
Signed, absolute, ≤ 7 d. After `creation-ts + TTL` every honest node deletes the blob. **No node may extend or reset it.** (Reset-on-hop = immortal-message bug — forbidden.)

> **No proof can expire a message — only the signed TTL can.** The sequential-PoSW iteration count (§9) is a **minimum-age floor** (an anti-spam cost + clock-skew sanity check); it proves work happened *before* verification, never that a blob is *young enough to keep*. Expiry is solely the signed TTL + per-session nullifier freshness. (This corrects the v0.3 "age-floor backstops immortality" overclaim.)

> **The clock-trust hole (and its fix).** "It's expired" = `local_clock ≥ creation-ts + TTL`, but a blackout has no NTP, RTCs drift, and `creation-ts` is sender-signed (forgeable). Two backstops:
> - **Hop-energy decrement (§5.1):** a blob born with budget B loses 1 per re-share, floored at 0; energy-0 ⇒ local drop **regardless of clock.** The *safe dual* of reset-on-hop — it can only ever *shorten* life, so it's safe to leave unauthenticated.
> - **Gossip-median mesh clock:** each phone passively estimates a trimmed-median "freshest creation-ts seen across many independent senders" from the trial-decrypt stream; if its RTC disagrees beyond a threshold it flags itself clock-untrusted and expires by hop-energy. **This clock is for *expiry sanity* only — it does NOT drive the §5 FS time-ratchet** (that advances on a **monotonic local boot-clock**, P5 §3 FJB), so a Sybil-skewable gossip median can never accelerate key deletion (SEAL-05 / the §3 clock-manipulation actor). Under *clock-untrusted* the ratchet falls back to that monotonic local lower bound and never advances on gossiped input. (Boot-reset catch-up remains OPEN, P5 §10.1.)

### Knob 2 — Relay retention (you, carrying others' soup)
Size-cap primary ("≤ X GB, evict per policy"); time-cap as a labeled low-power mode. **Density-adaptive auto-knobs (§9)** make the globally-healthy behavior the locally-rational default, dissolving the tragedy-of-the-commons without identity.

### Knob 3 — Inbox policy (you, as recipient)
Disappear-after-read (an optional extra puncture, §5 — **rejected for v1**, vision-doc option only) + inbox size cap.

### Seen-record (anti-resurrection / anti-replay) — sliding-window, not monolithic
A **sliding-window aging filter** (cuckoo with fingerprint+timestamp, or two-generation A2): an ID can't be re-accepted within window W, and **W ≥ maxTTL + margin even under maximal flood** because aging is FIFO-by-time, not FP-by-saturation. The cuckoo variant supports **exact deletion** for panic-purge; per-ID retention keyed to that ID's own TTL. (Also hosts the gossiped seen-**nullifier** set, §9.)

### Token TTL
Relay tokens (§9) also carry a **signed TTL (≤ 7 d)** so a pre-mined war-chest can't be stockpiled and dumped in a blackout.

### Panic / duress
"Delete-all" → wipe soup + inbox, IDs into the seen-record; **encrypt-at-rest + SE/TEE-wrapped keys** (locked seized phone yields nothing); **duress variant** wipes + rotates identity.

---

## 7. Deletion Model

- **Default = time-ratcheted crypto-shred (§5).** Sub-epoch keys are deleted on the clock, so your copy becomes **computationally** unreadable (key destroyed ⇒ undecryptable **assuming the FS-KEM is sound and** SE/TEE honors the erase — construction-conditional, P5 §2/§3; **not** "w.p. 1") *to you and any future seizer of your device* with **zero wire signal.** A read can optionally puncture the per-message key sooner. Every other node's copy dies at the global TTL. (No "≥1−p" survival term — that was an inverted framing; see §5.2.)
- **Optional global early-delete = decoupled, gated token, sender-fired, OFF by default, labeled "emits a detectable signal."** `delete-token = H(domain_delete‖secret)` is **decoupled from `message-ID`** (purge without proving the blob was real; mint decoy deletes for cover). Red-team hardening: (1) emitting a delete **costs the same anti-abuse spend as any wire action** (a relay-token, per §9) to stop an unauthenticated flush-DoS firehose; (2) a held blob is purged **only on an exact full-length match** to a per-blob delete-tag committed **inside the sealed transcript** (no loose/prefix match → no eviction of blobs the attacker didn't author); (3) real + decoy deletes ride the §10 **Poisson outbound queue** to decorrelate emission from read events; (4) honestly disclaim that seizing the secret retroactively links `delete-token → message-ID`.
- **Honest framing:** "delete" means *your own copy is exactly crypto-erased + every honest node drops it at TTL* — it is **DEVICE-LOCAL, best-effort**, **not** durable erasure against a hostile relay that retains ciphertext, and it cannot reach screenshots, OS backups, or notification mirrors. (If the optional BFE puncture is used, its `p` is an availability cost — collateral over-deletion of unrelated blobs — not a chance this message survives.)

---

## 8. Transport & Gossip — beating the airtime wall

**The real scale wall is airtime, not storage** (BLE has 3 advertising channels, no hopping; at ~200 co-located advertisers collision probability is high; a 1 KB blob is several chained PDUs). The buffer holding the soup does **not** mean the radio can stir it. So the gossip layer must move *minimal bytes*:

- **Rateless set reconciliation (Erlay-style IBLT / minisketch).** Two neighbors exchange a compact **sketch** of their 256-bit ID *sets* and transfer only the **symmetric difference** (cost ∝ difference, not set size). Rateless ⇒ a 2-second brush still makes progress; a long sit fully reconciles. **Fixes airtime, trial-decrypt cost, and battery at once, and gives anti-abuse a hook** (a neighbor who "wants everything" / whose sketch never decodes is fast-droppable *without identity*). The sketch's wire framing must be fixed-size / non-fingerprintable to keep invariant 4. The same channel carries the gossiped seen-**nullifier** set (§9).
- Fall back to Bloom have/want when the difference is huge; bound decode attempts per neighbor (poisoning).
- **Connectionless first:** exchange the sketch + a proof-prefix over advertising/scan-response; open a connection only for the tiny difference transfer.
- **Platform reality (must be specified, not assumed):** publish a **per-platform transport matrix**; **iOS background cannot emit a generic ID-free blob to Android** (overflow-bitmask advertising — wire-fingerprintable as Apple — throttled cadence, no manufacturer-data carry; **iOS↔iOS-background is a dead zone**). So **iOS is an ACCELERATOR, not a symmetric always-on peer** — foreground-favored, with the background emission gap an explicit, surfaced limitation, not a silent invariant-3 violation.
- **"Good crypto is not enough":** outer-frame MAC keyed by the blob's proof, parser fuzzing, **no pre-encryption compression**, constant ID-free advertisements (cf. Bluetooth Mesh Private Beacons).
- **One canonical cross-type wire PDU (invariants 3 & 4).** Byte-uniformity is today asserted *per object type* — message blobs (§11), delete-tokens (§7), seen-nullifier gossip (§9.3), reconciliation sketches (this section). What is still required is a **single fixed-size PDU shared across *all* emitted object types**, so a relay cannot classify an exchange (blob vs delete vs nullifier-gossip vs sketch) by size — otherwise a delete emission can be size-correlated to a prior read, breaking invariant 4. Pad/segment every object type to that one size, and confirm the deniable-auth **+64 B** tag (which lives *inside* the sealed blob, so it must not enlarge any one type relative to the others) still fits the chosen size for **every** emitted type. A **P6 conformance test must assert byte-identity across all emitted object types** (§16-P6). [conformance / audit item]

---

## 9. Anti-Abuse — bound rate without a quota

A true per-sender quota is **fundamentally incompatible** with invariants 3 & 4 (you can't meter an identity you refuse to carry). Build the **achievable shadow**: make sustained rate *physically expensive* and *locally bounded*. The honest result: flooding costs **O(rented sequential cores + K physical radios), not impossible** — a cost bound, labeled as such in-app, not a wall.

### 9.1 Mint-cost = hash-based sequential PoSW (not a VDF)
Token cost is **N sequential hash-steps** (Cohen-Pietrzak Simple Proofs of Sequential Work, Poseidon/BLAKE-friendly), verify sub-ms. Sequential ⇒ **per-chain rate-friction** (more cores/money don't parallelize *one* chain). Chosen over a class-group VDF because phones have hash hardware, **no trusted setup, no group of unknown order** — and it is the *single* mint primitive (the v0.3 per-blob VDF is gone; the contradiction is removed). **Honest limit (corrected from "per-device cap"):** this is *per-chain* sequential friction, **not** a per-device quota — one device runs **many chains in parallel**, and faster hash hardware lowers each chain's wall-clock. Douceur: a true offline serverless per-identity quota is impossible. It caps the *latency* of any single chain, never device rate in aggregate and never device **count**.

### 9.2 The token source — "Reciprocity Hourglass"
Rate-limit **relaying**, not identity. A token is a self-issued PoSW tuple `(s, …, proof)`; it is spent as a nullifier **inside the BLE handshake — never in the blob** (so the soup stays uniform). **v1 spend = audited blind-RSA / BBS show; the bespoke Fiat-Shamir ZK nullifier is DEFERRED to post-v1 (§12.7).** **Two ways to earn one token format:**
- **Reciprocity path (cheap, prosocial):** earn credit by relaying *novel* blobs to *diverse* strangers (diversity-gated via the local distinct-PHY estimate; novelty-required so recycled-blob loops earn nothing). Credit buys a token at a **steeply reduced PoSW difficulty**. Price → 0 near the percolation cliff, so relaying is rewarded exactly when relays are scarce — directly attacking the relay tragedy-of-the-commons (invariant-aligned, best R7).
- **Sweat path (always available):** any phone self-mints by paying full sequential PoSW in the background (emits **nothing** on the wire — best acquisition anonymity). Keeps the system **live in sparse crowds** with no one to relay for (patches the gate/reciprocity liveness gap).
- **Safety rule:** every token, however earned, still costs sequential wall-clock — the reciprocity discount is **floored > 0** and kept **strictly below the token's re-priced slot value** (§9.4). This single rule cancels both the relay-rebate loophole and the free-clique-credit loophole.

### 9.3 Token-anchored nullifier + gossiped seen-set (the critical red-team fix)
The v0.3 spend nullifier was anchored *per-neighbor*, so one token yielded a fresh valid nullifier against **every** neighbor → one token bought ~D relay slots (D = distinct neighbors met = hundreds in a venue), gutting the rate-limit. Fix:
- Spend reveals **`nf = H("nf" ‖ s)` — one stable marker per token, lifetime-stable** — plus a *separate* session proof-tag that binds the transcript to this handshake (anti verbatim-replay only).
- **Epidemic-gossip the seen-`nf` set** in the same uniform fixed-length flood (opaque hashes, no routing metadata → inv 2/3 hold), hosted in the §6 sliding-window filter.
- Result: "one token = D slots" becomes **"≈ one slot/token *only when* seen-`nf` gossip outpaces the serialized spend rate; → D (i.e. NO rate-limit) for a burst / co-present holder"** — the unconditional "≈ 1 venue-wide, modulo gossip delay" was an instantaneous-gossip *idealization* (P2 token-source-spec §4 measured burst slots/token → D), and the burst holder is bounded only by the §9.5 per-PHY-session quota **Q**. **Without this fix, primitive A provides essentially no rate-limit.** *(Cross-doc note: token-source-spec §4 says this residual is "carried to release-blockers", but release-blockers currently has no matching entry — that traceability gap needs a release-blocker entry, fixed there, not here.)*

### 9.4 Token TTL + re-priced discount
Tokens carry a **signed TTL (≤ 7 d)** (§6) so stockpiles age out. The discount/price is computed against **expected reachable-neighbors-per-token** (the correct denominator — not one slot), clamped by the **local distinct-PHY estimate** with **no global oracle**. Specifying the exact discount curve is an active research item (§17).

### 9.5 Eviction, density knobs, and defense-in-depth
- **Eviction (attacker-uncorrelated, flood-aware):** never least-PoSW; retain by **real age** (youngest-by-actual-creation, *not* closest-to-TTL — else a TTL=7 d flooder wins), **randomized**, with a **per-neighbor buffer-share cap**.
- **Density-adaptive auto-knobs:** cover floor, relay floor, token price are pure functions of **locally-observed density** (distinct *peer radios*, buffer pressure): dense ⇒ throttle; near the cliff ⇒ be generous. Identical rule for all nodes ⇒ no per-device tell.
- **Non-ZK secondary quota (bounds a ZK bug):** cap relay slots granted to any single observed **PHY-radio-session** to a small constant **regardless of how many valid tokens it presents**, and **fail closed** to this quota if ZK-verify exceeds a latency budget. A soundness bug in the bespoke ZK-spend wrapper (**once it ships post-v1; v1 uses the audited blind-RSA/BBS spend, §9.2/§12.7**) is then a *leaf-level* flood (uniformity tolerates it), not a venue-wide rate-limit collapse. When ZK does ship, bind the Fiat-Shamir transcript over the **full** statement + domain separators with a negative-test (Frozen-Heart-class) vector suite.

### 9.6 Honest residual
The dominant unresolved threat is funded-adversary **device count**, structurally unfixable without bending an invariant: (1) **cloud/botnet sweat-minting** (sequentiality caps per-CHAIN latency, **not** core count or aggregate device rate — many parallel chains per device, §9.1; no global difficulty oracle to raise N adaptively); (2) **spread-out farm at crowd density** (K real radios serving real strangers legitimately clears the diversity gate — the honorable O(crowd) bound). The token-anchored nullifier is what keeps this a *dent*: it forces a farm to pay sequential wall-clock **per slot** and to genuinely improve the mesh to mint cheaply.

---

## 10. Anonymity Engineering — measured, not assumed

**Reframed claim.** Per-blob uniformity is true but doesn't deliver what users imagine, and we **assume device-linkage ≈ 1.0** as the conservative posture (PHY fingerprinting empirically links ~40–50% of handsets uniquely in an open crowd, ~1.0 worst-case). Report a **measured source-estimator probability** — run an adversarial spread-tree estimator (rumor-centrality; Pinto–Thiran–Vetterli sparse-observer MLE) on simulated + field first-sighting graphs and surface *"at this density your origination is identifiable with probability p"* as the headline in-app number, **not** the flattering cover-ratio K. K is **per-session and decays** across repeated venue attendance (model the multi-session intersection adversary).

- **Probabilistic, time-bounded origination license (replaces the hard gate).** Origination probability rises with relayed/witnessed novelty but is **floored > 0 and ceiled at a max latency T** — it **never deadlocks.** (The v0.3 hard "relay ≥ k novel first" gate self-deadlocked exactly in the sparse/blackout venues invariant 1 promises — the percolation cliff biting the anonymity layer — and its "send anyway with a warning" fallback was itself a deanonymizing tell.)
- **(RETRACTED — measured NULL.)** The earlier "in sparse mode, manufacture cover — emit self-loops/dummies before releasing the real blob" mechanism **provides no origination protection** and is withdrawn: it is content-hiding, not position-hiding, and the venue-wide decoy floor is architecturally null (see originator-anonymity-limit §2 and the P2 origination-defenses spec, which removed it). Do **not** treat it as a defense. Honest posture: *originating blends into participating* (B3); the only retained always-on element is the Poisson-mixing floor immediately below.
- **Credit origination eligibility from witnessed (trial-decrypted) novelty equally with relayed**, so token-throttled phones aren't starved of the ability to send.
- **Poisson outbound mixing at a fixed venue-wide rate.** One queue {relayed, dummies, self-loops, real, deletes} popped at exponential times; **fix the rate to a constant** (or ≤ 3 public tiers with hysteresis driven by slow battery/buffer state, **not** instantaneous neighbor count) to restore Loopix's identical-rate precondition and remove the per-device/location rate fingerprint. Keep density-adaptation on the §9 token-price/retention knobs only.
- **Self-loops** (sealed to your own key): cover + active-attack detection + a reachability sensor. A returning loop triggers the **identical** local state transitions as any real inbound, and a node **keeps emitting at the normal Poisson rate when isolated** (with deliberate UX lag/hysteresis) — so an attacker jamming a target can't read "I've isolated you" off any cadence change (closes the isolation oracle).
- **PHY caveat:** MAC/payload rotation defeat only cheap passive sniffers; assume a handset is uniquely labeled. **Publish the device-linkability number from a USRP self-audit** (§16-P6).

---

## 11. Scale — airtime budget beside the storage table

Storage (≈1 KB/blob): a 1–2 GB buffer holds 1–2M live blobs. **But the binding constraint is circulation, not capacity.** The **airtime-budget table** beside the storage table — *live-blobs-that-can-circulate-per-minute* given 3 advertising channels, collision-vs-density, and chosen cadence — is **published in [`docs/airtime-budget-table.md`](../../airtime-budget-table.md)** (P0): measured operating-range circulation + the binding publish-gate verdict; the field/USRP number is still owed (release-blockers B2). Rateless reconciliation (§8) is what makes achievable circulation track the buffer instead of collapsing below it.

**The core trade, unchanged:** undirected flooding buys anonymity and caps scale. Gathering-scale works; metropolis needs bridges. Shorter TTL + size caps + reconciliation stretch feasible density.

---

## 12. Honest Limitations

1. **Percolation cliff has no clean answer.** Goal #1 (blackout) and the flooding mechanism physically collide below a critical mean degree — and it bites the anonymity layer too (the origination license + manufactured cover keep it from deadlocking, but can't conjure a crowd). Ferrying + LoRa/NAN (§14) buy **probability, not a guarantee.** The single biggest unsolved thing.
2. **Persistent sensor-net + PHY fingerprinting is made expensive, not defeated.** We assume device-linkage ≈ 1.0 (posture; ~40–50% measured in an open crowd, ~1.0 worst-case). Anonymity is reported as a **measured source-estimator probability** (§10), per-session and decaying. Simulation (slice 3) confirms naked flooding measurably exposes the *originator* (~29% exact-catch at high coverage of the **finite, in-model O(crowd) passive grid** — see §3; ~35× the random floor, though below the pre-registered 0.5 bar) while receiver + content stay hidden. **(Honesty: the §10 origination defenses measured NULL — see originator-anonymity-limit; originator exposure is conceded and bounded, not defended away.)**
3. **No true per-sender quota** (incompatible with inv 3/4). The achievable shadow (§9) bounds flooding to **O(rented sequential cores + K physical radios)**; the dominant residual is funded-adversary **device count** (cloud sweat-minting + spread farm). Labeled in-app as a cost bound, not a wall.
4. **Deletion is device-local, not durable elsewhere.** Time-ratcheted crypto-shred makes *your own copy* **computationally** unreadable (key destroyed — construction-conditional on the FS-KEM + an honest SE/TEE erase, P5 §3; **not** "w.p. 1") and protects against device seizure on the *clock*; it does **not** erase ciphertext on a hostile retainer, nor reach screenshots/backups/notifications. (The optional BFE puncture's `p` is collateral over-deletion — an availability cost — not message survival.) "Erase from the world now" is not claimed.
5. **iOS background** is foreground-favored; a real, surfaced limit on both reach and uniformity.
6. **Cold-start** is a go-to-market problem (planned gatherings, §16-P4), not solvable by physics.
7. **The ZK-spend wrapper is the largest software-correctness risk** (a soundness bug forges/re-spends tokens with no compute; ~88% of disclosed SNARK bugs break soundness; static analysis only *resolves* ~70% of cases — not "catches 70% of bugs") — bounded, not eliminated, by the §9.5 non-ZK fail-closed quota. **v1 decision: DEFER bespoke ZK to post-v1.** v1 ships a simpler *audited* spend primitive (blind-RSA / BBS show); the bespoke Fiat-Shamir ZK nullifier ships only after the §9.5 re-spec + a layered audit (Picus + fuzzing + human review).
8. **False-confidence harm** is the deadliest failure mode; the entire §13 UX layer exists to prevent it.

---

## 13. UX & Operational Security (truth-in-labeling)

Honesty in the *doc* is not honesty in the *running app* — the gap is where people get hurt. Cheap, high-impact, all-local:

- **First-run "what this protects / does NOT protect" cards**, default on. Lead with the honest bottle metaphor; drop "leave no durable trace."
- **Per-feature inline honesty** (TTL picker: *"the person you send to can keep it"*; shred: *"erases it from THIS phone — can't reach copies on other phones, screenshots, or backups"* (avoid "self-destruct/disappears" — FTC/Snapchat deceptive-labeling precedent); origination: *"identifiable here with probability p"*).
- **Honest send states:** *"Released to the soup"* / *"No peers nearby — holding"* / *"Expired before any peer saw it"* — **never a false "delivered."** (Private delivery confirmation only via the recipient's optional sealed ack — **labeled honestly: sending a read-receipt makes YOU an originator (~p localizable, §10/§12.2) and rides the §10 Poisson queue; it is a real origination, not a free/passive feature.**)
- **Mutual-presence pairing** (§4) + persistent trust badges; reserve red strictly for `Key-changed!`.
- **In-app "red-team reality" mode** stating the §12 limitations and the live anonymity/shred probabilities.

---

## 14. Reach Beyond One Island (opportunistic, blind)

Per the Design Rule (§2) — accelerators the BLE-only core never depends on:

- **Blind mobility-aware ferrying.** A phone with no new blobs for T minutes (it has saturated its island) preserves its soup more aggressively to carry max payload to the next island — needs **no position, no destination**, just "am I in a stale pocket," plus a UX nudge.
- **Wi-Fi Aware (NAN)** runs the *identical* uniform soup at ~100 m (dodges the iOS-BLE throttle); **optional LoRa** for km-range rural blackout (low-rate, long-TTL bridging only). Both offline. NAN's richer discovery metadata must be hardened to §8 and threat-modeled. Must run BLE-only when unavailable.

---

## 15. Internet Bridge (opportunistic, anonymized-only)
Tor onion-rendezvous or Loopix/Nym mixnet **only**; refuse rather than downgrade; mixed/constant-rate egress; **tested with internet disabled** so the blackout path is never silently bridge-dependent.

---

## 16. Roadmap

- **P0 — Re-scope & measure.** Ship the **airtime-budget table** (§11); reframe the public claims (airtime wall, measured-anonymity-probability, honest bottle promise + the "cost not a wall" flooding bound). Analysis + copywriting.
- **P1 — Highest-ROI, zero-tradeoff wins.** Rateless set reconciliation (§8); mutual-presence pairing + truth-in-labeling UX + honest send/trust states (§13).
- **P2 — Anti-flood + anonymity primitives.** Token source (**Reciprocity Hourglass**: hash-PoSW + nullifier, **token-anchored + gossiped seen-set**, two mint paths, token TTL, re-priced discount, non-ZK fail-closed quota). **v1 spend = audited blind-RSA / BBS show; bespoke ZK nullifier DEFERRED to post-v1** (§12.7). Poisson mixing + **probabilistic origination license** + manufactured cover + self-loops (§9/§10).
- **P3 — Lifetime/storage hardening.** Hop-energy + gossip-median clock (**expiry sanity only** — the §5 FS time-ratchet advances on a **monotonic local boot-clock**, P5 §3 FJB, not gossip time); sliding-window seen-record + seen-nullifier set; youngest-by-real-age eviction; density-adaptive auto-knobs (§6/§9).
- **P4 — Percolation + cold-start.** Blind ferrying; opportunistic NAN/LoRa; organizer "gathering kits", pair-to-activate (N=2), standby at N=0 (§14).
- **P5 — Serverless key-management.** **Time-ratcheted forward-secure decryption** + SE/TEE-wrapped keys + gated/exact-match delete-token; X-Wing hybrid + key-committing AEAD; deniable authenticator (§5/§7). Deepest correctness lift — **benchmark the v1 audited spend (blind-RSA/BBS) + key-evolution cost on low-end Android as a release gate; the bespoke ZK-spend is post-v1 (§12.7).**
- **P6 — Continuous verification.** Multi-OS transport conformance harness (incl. a **cross-type byte-uniformity assertion** — one canonical PDU size across blobs / deletes / nullifier-gossip / sketches, §8); adversarial-eviction CI gate; **USRP PHY self-audit** + **adversarial source-estimator audit** (publish the realized origination-identifiability probability); internet-disabled CI.

---

## 17. Research-Only / Open Questions (out of the shipping core)
1. **Exact discount curve** mapping diverse-novelty-served → reduced PoSW difficulty that keeps cost provably above *r × slot-value* across the density range **with no global oracle** (and is not locally manipulable).
2. **ZK-spend wrapper cost** on low-end Android (Poseidon vs Rescue vs sigma/Bulletproofs) against BLE MTU/fragmentation + battery — is it cheap enough to ship **post-v1**? (v1 ships the audited blind-RSA/BBS spend instead, §12.7.)
3. **N_sweat sizing** so cloud/botnet sweat-minting is uneconomic at 50k-phone scale **without** honest-user battery harm — the core unresolved R1/R7 tension.
4. **Byte-indistinguishability** of sweat-minted vs reciprocity-minted tokens at spend (the two mint paths must not be tellable apart).
5. Fountain/RaptorQ K-of-N shards (anti-suppression, but multiplies the airtime wall — small N, high-stakes only); RLN-on-the-social-graph (the only true quota; bends invariants); stigmergic soft-gradient delivery (would it leak interest?).

---

## 18. Prior Art
Briar/Bramble (audited analog), Bridgefy ("good crypto is not enough"), Signal sealed sender (receipts deanonymize → private ack only), FireChat (density requirement), SSB/Manyverse (bridge must be Tor-only), Berty/Wesh (anti-directory rendezvous), GNUnet Messenger (fixed-size padding + anonymous ego), Bluetooth Mesh Private Beacons, Erlay/minisketch (rateless reconciliation), Loopix (Poisson mixing + loops), Waku RLN (why a true quota needs forbidden infra), **Cohen–Pietrzak Simple PoSW** (the mint primitive), **Privacy Pass** (anonymous tokens — the issuer problem this avoids), **Coconut / KVAC** (threshold & keyed-verification anonymous credentials), **Bloom-Filter Encryption / SafetyPin** (puncturable-FS cost reality), **rumor-centrality / Pinto–Thiran–Vetterli** (source estimation → the measured anonymity number), X-Wing (hybrid KEM).

---

## 19. The Soul-Check (from the third red-team)
The seven invariants are all the right calls, and the recommended fixes preserve every one — the token-anchored nullifier + gossiped set carry opaque hashes only (inv 2/3), token TTL reuses inv 5, time-ratcheted FS + SE-wrapped keys preserve inv 1/5/6, and manufactured-cover origination only bends inv 3 in sparse mode where every root stays byte-uniform. The **token source is dented, not broken**: the architecture is right, but it survives only *with* the four §9 fixes (chiefly the token-anchored nullifier) — without them the relay-token primitive provides almost no rate-limit. **The design's defining honesty is still its best feature**, but v0.4 had to apply that honesty to two overclaims the app would otherwise have lied about: *"never decryptable again"* → clock-driven ratchet (and v0.5 sharpened this further — deletion of *your own copy* is **exact**, not "≤ p"; the real limit is that it's **device-local**, §5.2/§7); *"VDF age-floor backstops immortality"* → deleted (a floor can't expire anything; only the TTL does). The two truths to keep facing got **sharper**, not softer: the percolation cliff now visibly bites the anonymity layer (the gate's sparse-venue behavior), and device-linkage ≈ 1.0 (conservative posture; ~40–50% measured) means realized anonymity must be a **measured** source-estimator probability, not a flattering ratio. State all of it in the app, and the soul stays intact.

---

*Living document. Next: pressure-test §17 (discount curve, ZK-spend cost on low-end Android, N_sweat sizing), or `/superpowers:writing-plans` to turn the §16 P0–P2 wins into an implementation plan. We are deliberately not building yet.*
