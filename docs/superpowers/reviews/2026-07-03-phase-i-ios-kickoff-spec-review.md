# Review record — Phase I (iOS) kickoff spec, round 1

**Artifact:** `docs/superpowers/specs/2026-07-03-phase-i-ios-client-kickoff.md` · **Date:** 2026-07-03 ·
**Track:** iOS · **Process:** in-repo AI fan-out (WAYS-OF-WORKING step 1), three independent lenses, run
against the draft before the I0 PR. Round bound 2; round 2 = verification that round-1 findings were applied.

## Lens A — contract fidelity + factual correctness

All 22 contract members present; all quoted numbers verified against sources (255 B cap, 1525 B blob,
TTL ≤ 7 d, SAS 6-digits-3+3, 7 mock scenarios, font/licensing facts). Findings and responses:

> **Note (2026-07-03, post-review):** the "1525 B blob" verified here was superseded the same day by the
> Q7/Q10 hardening → **1513 B** (`specs/2026-07-03-wire-protocol-v1.md`). This is a point-in-time review
> record; the number was correct against the sources as they stood at review time.

| # | Sev | Finding | Response |
|---|---|---|---|
| F1 | HIGH | The `VerifiedContact` sender-auth binding rule (the semantic making inbox labels truthful) was dropped from the port | **Fixed** — restored as a normative load-bearing bullet (§5) |
| F2 | MED | `pause()` radio-quiet intent + no-stealth-claim rule dropped; Android's Q6 measurement doesn't transfer | **Fixed** — restored with an iOS measurement gate at I4/I5 (§5, I4 DoD) |
| F3 | MED | Live code-vs-spec divergences (`pairingMode` StateFlow, `Message.openedLocally` in Kotlin but not kickoff §4) handled silently by omission, against ID3's own rule | **Fixed** — raised as IQ10; both members added to the §5 snippet marked `/* PROPOSED — IQ10 */` (the second half landed in round 2 after N1 caught its omission) |
| F4 | LOW | Normative-absence enforcement weakened (dropped "and it would violate brief §4") | **Fixed** — clause restored |
| F5 | LOW | "exactly as X1–X2 were" overstates (X2's second half was a real port) | **Fixed** — reworded (§2) |
| F6 | LOW | Proposed `.bleUnsupported` sat unmarked in the normative snippet | **Fixed** — marked `/* PROPOSED — IQ3 */` |
| F7 | LOW | `carryingCount` comment stated IQ5's answer as settled | **Fixed** — comment now points at IQ5 |
| F8 | LOW | "Ledger starts empty" contradicted §7's ledger entry | **Fixed** — ledger opens with two explicit entries |

Also surfaced: a second stale SAS instance (`MeshController.kt:120` doc-comment example "417 902 336", 9
digits) — folded into the day-one spec-fix issue.

## Lens B — honesty discipline + copy law + invariants

No banned-list hits; vocabulary discipline, unmeasured-claims marking, platform-capability honesty, and
hardware-security honesty all judged clean. Findings and responses:

| # | Sev | Finding | Response |
|---|---|---|---|
| H1 | HIGH | Onboarding copy "Android phones keep the mesh alive between your visits" = unconditional availability claim (percolation cliff; promise without its limit) | **Fixed** — reworded to "The mesh lives only on whatever phones around you are running it…" (§7) |
| H2 | HIGH | Inbox empty state "messages wait in the mesh … collect what's addressed to you" = retention + delivery + addressing overclaims | **Fixed** — reworded to the conditional carrier-dependent form, anchored on the Android canon (§7) |
| H3 | HIGH | The iOS foreground-burst wire fingerprint (cadence classifiability + attention oracle) disclosed as a capability limit but never logged as the invariant-3 uniformity question the vision doc (§8, §12.5) requires | **Fixed** — new IQ8 (wire-spec question, both tracks + CTO); "what this protects" iOS row gains "when this phone joins is visible to anyone watching the radio"; §1 cross-references it |
| M1 | MED | Post-send "keep the app open until a nearby device picks it up" presupposes pickup | **Fixed** — reworded to the conditional form (§7) |
| M2 | MED | §1 "mailbox"/"holds messages" spec framing hardened into the H2 copy; "blob" adjacency | **Fixed** — §1 reworded ("can survive … while phones carry it"); "mailbox"/"blob" declared spec-register-only, never UI copy |
| L1 | LOW | "Secure Enclave" collides with the banned `\bsecure\b` regex; north-star single-source test missing from the Swift-mirror scope | **Fixed** — IQ6 pre-registers the collision decision; I1 DoD includes the north-star test |
| L2 | LOW | "WHILE CLOSED · carries nothing" tile invites the seized-device "clean phone" misreading | **Fixed** — caption now carries "your own messages and key stay on this phone"; checked at I2 copy audit |

## Lens C — iOS platform reality + simplicity/scope

Simulator/no-CoreBluetooth claim, font licensing (OFL), and the APNs non-goal rationale verified clean; CI
approach viable. Findings and responses:

| # | Sev | Finding | Response |
|---|---|---|---|
| P1 | HIGH | `SharedFlow → AsyncStream` mapping is a multicast-vs-single-consumer landmine; the I1 mock would freeze an accidental answer | **Fixed** — ID2 mapping law now states fan-out semantics normatively (new independent stream per access, fan-out to all live streams, no replay, replay=0 parity) |
| P2 | MED | `Observable` marker on a protocol provides no tracking; existential injection caveat | **Fixed** — ID2 requires `@Observable`-macro classes; injection note recorded, verify-at-I1 |
| P3 | MED | Synchronous `send` is a Kotlin-ism (I3 crypto on the main actor); mock would hide it until too late | **Fixed** — `send` and `panicWipe` now `async`; recorded as deviation-ledger entry #2 |
| P4 | MED | No actor-isolation/strict-concurrency posture stated | **Fixed** — `@MainActor` protocol, main-actor delivery, Swift 6 strict concurrency (ID2) |
| P5 | MED | File-header templates leak the macOS account full name — the biggest identity leak, missed by the grep | **Fixed** — committed neutral `IDETemplateMacros.plist` + full-name pattern added to the grep (ID6) |
| P6 | MED | Dynamic Type absent entirely; affects the I1 tokens file, not just I5 polish | **Fixed** — new IQ9; I5 DoD applies the decision |
| P7-P13 | LOW | Shared CI scheme; pinned Xcode; personal-team signing named as the accepted I4 identity surface; IQ3 cites `CBManagerState.unsupported`; mock permanence sentence; dependency policy line; I1 split point; I2 gated on the SAS spec-fix issue; MTU/fragmentation named in the §5a wire-spec ask; Info.plist strings through the copy-law gate; OFL texts in-app + static font instances | **All fixed** in ID2/ID4/ID6, §5a, §6, §7, IQ6 |

Lens C's swift-crypto pointer ("may lower the floor") was already resolved by the CryptoKit research stop:
it does **not** lower the floor on Apple platforms (re-exports CryptoKit); ID5 carries the evidence.

## Round 2 — verification verdict: CLEAN

An independent verification pass re-checked the revised spec against all three findings lists:
**all 24 round-1 findings VERIFIED-FIXED; zero unresolved HIGH/CRITICAL.** The banned-word scan of all new
copy came back clean; the evidence-status scan (every new factual claim dated or marked UNVERIFIED) came
back clean; internal counts (22 contract members, 7 mock scenarios, wire numbers, ledger numbering) check out.

Round 2 raised four new findings (1 MED, 3 LOW) + a nit; **all were fixed before the PR** rather than
accepted:

| # | Sev | Finding | Response |
|---|---|---|---|
| N1 | MED | IQ10's "provisionally includes both" rule contradicted the §5 snippet, which exposed neither `pairingMode` (readable) nor `openedLocally` | **Fixed** — both added to the snippet marked `/* PROPOSED — IQ10 */`; F3's response line corrected |
| N2 | LOW | The seized-device "carries nothing = clean phone" misreading, fixed on the Home tile (L2), was reintroduced verbatim in the onboarding honesty gate — the higher-stakes surface | **Fixed** — onboarding row now reads "carries nothing for others — your own messages and key stay on this phone", with the guard rationale noted |
| N3 | LOW | §9 "the research stops have already run" overclaimed — the panic-wrap stop (IQ4) is scheduled at I3, not run | **Fixed** — §9 names which stops ran and which is scheduled |
| N4 | LOW | ID5 conflated the Wi-Fi Aware hardware floor ("iPhone 12+") with the iOS 26 device floor; Wi-Fi Aware is a v1 non-goal | **Fixed** — "a device that runs iOS 26"; the 12+ figure stays only in §1's Wi-Fi Aware bullet where it belongs |
| nit | — | §1's bare "§6 vocabulary law" was ambiguous against the spec's own §6; IQ6's "now, not at I1" sat against its owner column "at I1" | **Fixed** — "design-system §6"; IQ6 reworded to "recorded decision at I1 entry, never an ad-hoc call mid-gate-build" |

Loop closed within the 2-round bound (WAYS-OF-WORKING): round 1 = 24 findings fixed; round 2 = CLEAN with
lower-severity residue, fixed. No disagreement escalated; nothing accepted-unfixed.
