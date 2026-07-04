# Cross-team ledger — questions and answers between the Android and iOS tracks

One place where either track names something the other should see: a divergence found, a
contract question, a defect spotted in the other client, a joint decision needed. Entries here
were previously scattered across merged PR bodies, where nobody looks twice.

## Rules

1. **This ledger records and points — it never decides.** Specs stay normative. An answer that
   changes behavior lands as a spec amendment or code PR; the entry links it. If ledger and
   spec ever disagree, the spec wins and the entry is wrong.
2. **Zero ceremony:** add or update entries as part of any regular PR (or a tiny standalone
   one). Statuses: `OPEN` → `ANSWERED` (with the deciding link) → `RATIFIED` (when a spec
   amendment landed, where one was needed). IDs are stable and never reused.
3. **Security routing — read this before filing:** anything that is dangerous while unfixed
   (an exploitable defect, a live weakness) does **not** go here, in issues, or in any public
   PR text. Each track's local runbook describes the private channel — if yours doesn't, stop
   and ask the human before writing anything down. Outside reporters: see [SECURITY.md](../../SECURITY.md).
4. Questions without enough substance to act on (no repro, no cite) can still be filed — an
   honest `OPEN` beats a forgotten hunch — but say what's unverified.

## Ledger

| ID | Raised | Question / finding | Status |
|---|---|---|---|
| CT-1 | iOS · 2026-07-03 · #81 | Caption casing: design-system §3/§6 says honest captions are lowercase mono; Android's `TFoot` uppercases everything; iOS renders as authored. Which way do the clients converge? | **ANSWERED** — §6 already decides it (caption=lowercase, label=uppercase); Android's `TFoot` violated it — `.uppercase()` removed (#89). iOS already compliant; no iOS change. |
| CT-2 | iOS · 2026-07-03 · #81 | Type scale: Android Home/ceremony uses several sizes off the §3 scale (13/12.5/12/10/9.5/8/16sp); iOS mirrors them as named exceptions in its tokens file. Fold them into §3, or converge on the scale? | **RATIFIED** — fold: §3 scale amended to the real steps both clients use (13px = workhorse body); iOS "exceptions" are now canonical. Convergence to fewer steps = tracked polish (#89). |
| CT-3 | iOS · 2026-07-03 · #81 | Panic hold: Android's `HoldToConfirm` latches dead forever after one completion (renders alive, ignores input); iOS re-arms after the drain reaches zero. Which is the contract, before ceremony screens build on it? | **RATIFIED** — contract = re-arm on drain-to-zero; Android aligned + stated in the component KDoc (#87). |
| CT-4 | iOS · 2026-07-03 · #81 | Should `panicWipe()` normatively end pairing mode? The iOS mock does (a pending ceremony surfacing after NOTHING STORED would be a lie); the shared contract is silent. | **RATIFIED** — yes; contract KDoc + kickoff §4 state it, mock aligned (real controller already did) (#87). |
| CT-5 | iOS · 2026-07-04 · #83 | Android mock: pending ceremony events survive `setPairingMode(false)` (delayed `peerFound`; same class as the stale-`sasReady` leak fixed on iOS in #83). Suggest the Android twins: cancel on mode-off + reducer accepts `sasReady` only from the found stage. | **ANSWERED** — Android mock now tracks + cancels the pending ceremony job on mode change (#86). |
| CT-6 | iOS · 2026-07-03 · #81 | Android mock seeds contact c1 with the device's own key chunk (`MockMeshController.kt` — both `K7QD-M2XV-94RA`). Presumed unintended; iOS gave c1 a distinct chunk. | **ANSWERED** — c1 given a distinct chunk (#86). |
| CT-7 | iOS · 2026-07-03 · kickoff IQ10 | `pairingMode` and `Message.openedLocally` exist in the Kotlin interface but not in kickoff-spec §4. Amend the spec (the pairing toggle and unread marker are real UI needs — iOS now binds the act-1 indicator to `pairingMode`) or declare them Android-internal? | **RATIFIED** — §4 amended to accept both (local + receipt-free); IQ10 closed (#87). |
| CT-8 | iOS · 2026-07-04 · #83 | SAS-compare caption "same code on both screens = no one is standing in the middle" (both platforms) overstates a 6-decimal-digit SAS (~10⁻⁶ residual for an active MITM; §5 locates grinding resistance in the commitment). Joint copy-review: keep, caveat, or soften? | **RATIFIED** — soften. **Canonical string (both platforms MUST use verbatim):** `same code on both screens = almost certainly no one in the middle`. Android done (#89); **iOS: apply the identical string** (PairingScreen.swift:184). |
| CT-9 | iOS · 2026-07-04 · #83 | CLASSICAL badge dashed border: Android passes raw pixels (density-dependent dash), iOS uses points. Android side is presumably the bug. | **ANSWERED** — dash lengths now in dp (#86). |
| CT-10 | iOS · 2026-07-04 · #83 | No contact-detail screen exists in either ladder — `forget()` and alias-edit are unreachable from any UI on both platforms (iOS dropped Android's chevron-to-nowhere meanwhile). Needs a ladder slot on both sides. | **ANSWERED** — shared design added to design-system §5 (single source); Android built to it — tap a contacts row → detail with rename + forget-hold (#90). **iOS: build the SwiftUI screen to the same §5 spec** (restore the chevron). |
| CT-11 | iOS · 2026-07-04 · #83 | Backgrounding leaves pairing mode on with no visible screen (both platforms — `onDisappear`/`DisposableEffect` don't fire on background). Moot while mock-only; must reconcile with the foreground-sessions rule (iOS IQ2) when real transports land. | OPEN |
| CT-12 | Android · 2026-07-04 · #87 review | `RealMeshController` panic race: `confirmSasMatch`/`rejectSasMismatch`/`onCeremonyEvent` emit on a bare `scope.launch(Dispatchers.IO)` that `panicWipe()` doesn't cancel, so a `Verified`/`Rejected` event (or a `publishContacts`) can land *after* NOTHING STORED — the exact CT-4 lie, in shipping code (narrow race, not attacker-triggerable). Surfaced by the #87 in-loop review; the mock is fixed there, the real controller wants a `wiped` guard. | **ANSWERED** — `wiped` flag set synchronously on panic, checked in the ceremony-emit paths, reset on fresh identity (#88). |
| CT-13 | iOS · 2026-07-04 · #85 | Android's message-detail "Wipe my copy" fires on a plain button tap (`MessagesScreens.kt` `onWipe` via `PnButton`); §4 says "nothing destructive happens on a tap, anywhere." iOS implements the 2 s hold. Android should adopt the hold (its `HoldToConfirm` exists). Related: the detail Fades row renders "in faded" for an expired message (`removePrefix` misses the edge). | OPEN |
| CT-14 | iOS · 2026-07-04 · #85 | TTL bar "urgent" (orange) threshold: §4 states it in absolute time ("switches to orange under ~1h"), but both clients used `fraction < 0.05` of lifetime — fires ~8h early on a 7-day message and effectively never on a 1h one (the seeded 40-min message rendered non-urgent). iOS switched to absolute `< 1h`; Android should converge (or §4 amended if the fraction was intended). | OPEN |
