# Phase V prep — the verify + audit runway (X5 exit review)

**Status:** X5 exit deliverable (kickoff spec §6) · **Date:** 2026-07-02
**Purpose:** the honest list of what stands between the current client and the **B1 independent
security audit** (the gate on ALL shipping). Items are ordered by track; none are optional unless
marked. Nothing here weakens B1–B5.

## 1. What the audit gets (scope as of X5)

- `client/` — the full Android app: `mesh/crypto/Crypto.java` (X-Wing sealing, key-committing
  AEAD, commit-before-reveal pairing, PQ sender-auth; 13 JVM tests), `mesh/store/` (H4
  keystore-wrapped at-rest keys, wrap-key-first panic), `mesh/ble/PairingManager.kt` (SAS
  ceremony), `mesh/transport/` (content-addressed store-carry-forward flooding),
  `service/MeshService.kt` (FGS + keyguard-enforced discreet notification), the Compose UI with
  the honest-copy law enforced by `CopyLawTest`.
- `sim/` — the P0–P6 simulator whose gates justify the protocol parameters (upper bounds only).
- `docs/superpowers/specs/` — parent design (7 invariants, threat model) + per-phase specs.
- Known deliberate deviations from the spike port, each documented inline: `Locale.ROOT` SAS
  formatting (cross-locale glyph consistency), explicit API-28 StrongBox floor.

## 2. Engineering debts to close BEFORE handing to the auditor

| # | Debt | Why it blocks a clean audit |
|---|---|---|
| ~~V1~~ | ~~Unify pairing + mesh onto one GATT service~~ | **DONE (PR #64):** ceremony moved verbatim onto the one service; 5/5 DoD proven on the fleet (SAS match + VERIFIED, relay-during-pairing, **0 advertiser churn** → root-fixes V9, mission test, gates). Two boundary fixes found: consent gate + lazy COMMIT binding. **Reject path since PROVEN (PR #65):** a staged tampered reveal → honest peer SECURITY-ABORTS + reject screen + nothing persisted; honest control (same phones) completes with matching SAS. Owed: 3-node relay-while-pairing; ~~a fuller identity-swap MITM harness~~ **identity-swap MITM harness landed (debug-gated `pn_mitm`): commit-CONSISTENT decoy identity at every pairing-crypto site (COMMIT/REVEAL/KEM/K_pair/SAS, both roles) → ceremony completes cleanly, SAS diverges from honest (selection is pure + JVM-tested, `PairHarnessTest`); on-fleet human-reject demo owed to Phase B (D4).** |
| ~~V2~~ | ~~Port the duty cycler (pocket operation)~~ | **DONE (PR #62):** spike RS#5 duty cycler ported; screen-off receive proven on the lab fleet (Tab received a sealed message with mScreenState=OFF); dark-sender windowed scan/discover/reconcile proven. Remaining: a new-blob both-dark window hop in one shot, and a client deep-Doze soak. |
| ~~V3~~ | ~~Contract amendment for a DEGRADED state~~ | **DONE:** `MeshState.DEGRADED` + typed `DegradedReason { BLUETOOTH_OFF, PERMISSION_MISSING }` added to the contract **and** the kickoff spec §4 (normative amendment). BT-off / perms-missing no longer collapse into PAUSED (which now means only "the human chose off"); a live `ACTION_STATE_CHANGED` receiver auto-recovers when the adapter returns. Home strip + FGS notification name the reason; radar stops sweeping when degraded. Compiler-enforced exhaustive coverage; copy-law clean. Hardware verify of the live transition owed to the Phase-B session. |
| ~~V4~~ | ~~Pairing retry-slot robustness~~ | **DONE (code); DoD in Phase B:** root cause traced — the slot could wedge at stage 3 (KC queued, initiator's final read lost) and the V1 always-alive GATT link means no disconnect clears it. Fix = a pure, JVM-tested `pairSlotAction` (`PairSlotTest`): a COMMIT (re)binds ONLY when **no ceremony is actively running** (free slot, or a wedge already cleared by the ceremony timeout) — a running ceremony is never disrupted, by a third device **or** the bound peer. A completed ceremony nulls `serverState`, so re-pair after success never reaches the arbiter. Also fixed a latent stale-timer bug (ceremony-generation guard). **In-loop review corrected the first cut:** the earlier `stage>=3` rebind let any device abort a completing pairing — replaced with the strict "never disrupt a running ceremony" rule (safety over re-pair latency). On-fleet re-pair-without-restart demo owed to Phase B. |
| ~~V5~~ | ~~Q2: pin the real payload cap~~ | **DONE:** cap pinned at 255 UTF-8 bytes (design §2 non-goal beyond); inner plaintext padded to a constant 289 B inside the seal → every wire blob byte-uniform (closes the message-length-leak / byte-uniformity gap; **1525 B at V5, now 1513 B** after the Q7/Q10 pre-freeze hardening — the authoritative layout is `specs/2026-07-03-wire-protocol-v1.md`); `validateWire` now enforces uniform length **and** the ≤7 d design TTL cap (the spike's 30 d wire-accept range was 4× spec — found + closed here). JVM tests `CryptoTest` (+4) / `WireBoundsTest`. |
| V6 | **Multi-hop re-demo on the client** (proven on the spike ferry; same store-carry-forward, not re-demonstrated in `client/`) | "Same code path" is a claim; the audit wants the demonstration |
| ~~V7~~ | ~~Adversarial-eviction test~~ | **DONE:** `MeshStore` eviction moved from insertion-order FIFO to the **modeled policy** (soup-sim §5 / parent §9.5): oldest-by-creation cohort, randomized tie-break (injectable RNG), accept-then-evict-to-fit, evicted-id no-resurrection. A forged-**old** flood now self-evicts and can't displace younger legit traffic (4 JVM tests, `MeshStoreEvictionTest`). **In-loop review fix:** a capacity eviction no longer marks the id in the seen-set — doing so would OOM the relay at flood rate and permanently blackhole a still-live message from the OFFER path (only genuine TTL expiry marks a seen id; a bounded, sim-style eviction-anti-resurrection window is DEFERRED). **Two disclosed residuals → B1, not silent gaps:** (1) a forged-**young** flood displaces oldest-first exactly as the model allows — the designed counter is P2 mint-cost/tokens, absent in the v1 client; (2) there is **no per-neighbor share cap** anywhere (the sim never implemented one; the spec §5 mention is aspirational). |
| ~~V8~~ | ~~Nearby-count decay~~ | **DONE (PR #62):** the count now derives from scan sightings that expire after 150s (pruned on window-close + a 20s tick); departed peers and rotated MACs age out. |
| ~~V9~~ | ~~Advertiser lifecycle~~ | **DONE (root-fixed by V1, PR #64):** unification removed the pairing→mesh advertiser churn; measured **0 `adv FAIL`** across 3 pairing cycles. The PR #62 retry+soft-restart stays as belt-and-suspenders. |

## 3. Verification work owed (not code)

- **Usability pass with outsiders** — X2–X5 validated mechanics with insiders (n=2). A moderated
  pass with people who have never seen the app is a **pre-pilot requirement** (kickoff §8): the
  SAS compare, the honesty gate, and panic must survive first contact.
- **TalkBack full audit** — X5 delivered the first pass (roles, states, labels on every custom
  control; screen-reader activation of destructive holds is a documented a11y-vs-friction
  decision for the auditor to revisit). Owed: full traversal-order review, contrast audit against
  final rendering, font-scaling behavior.
- **Battery A/B + M3/M5 characterization** (Phase T leftovers) — run in parallel; numbers feed
  the honest battery copy.
- **B2 field anonymity numbers** — USRP PHY device-linkability + real source-estimator; sim
  numbers are upper bounds and are labeled as such everywhere.
- **B3 copy review** — store text and any distribution copy quote the "what this protects"
  canonical wording; `CopyLawTest` is the floor, the human pass is the gate.

## 4. Standing constraints (unchanged)

- **B1 gates all shipping.** CI builds debug APKs only; no release artifacts exist anywhere.
- A persistent, device-fingerprinted author is **not protected** (architecturally final).
- Deletion is device-local; running the app is a detectable membership signal.
- All simulator numbers are upper bounds (RWP-optimistic).
