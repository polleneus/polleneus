# polleneus — Phase I kickoff: the iOS client (spec)

**Status:** SIGNED OFF — I0 gate cleared 2026-07-03 (merge of PR #69 authorized by the CTO; operative
IQ readings recorded in that PR's comments — IQ1 floor = iOS 26 for I1–I2) · **Date:** 2026-07-03 · **Track:** iOS
**Builds on:** the Android client kickoff ([phase-x-client-kickoff](2026-07-02-phase-x-client-kickoff.md) — the
template and the contract source) · design brief (#50) + design system v0.1 (#51) · [phase-v-prep](../phase-v-prep.md)
(where the Android client actually stands) · [release-blockers](../release-blockers.md).
**Gate unchanged:** **nothing installable ships before B1.** This phase produces code and local dev builds only;
the Apple developer account stays cold — no TestFlight, no distribution certificates, no App Store Connect.

---

## 1. What the iOS client is (and is not)

iOS phones **cannot** be full mesh citizens, and this spec does not pretend otherwise. The platform reality,
re-verified against primary sources (Apple documentation, DTS forum replies) in this track's first research
stop, 2026-07-03 — refinements from that verification are already folded in below:

- Two backgrounded, screen-off iPhones cannot **reliably** discover each other over any public API without
  prior user interaction. (Refinement: opportunistic discovery when a screen lights up is possible, and
  background *reconnection to already-known devices* is dependable in a way first-time discovery is not —
  which is exactly why "Android-initiated background receive" is credible future work, §3.)
- A backgrounded iOS app cannot advertise a normal BLE presence: local name stripped, service UUIDs moved to
  the overflow area, "discoverable only by an iOS device explicitly scanning for them" (Apple Core Bluetooth
  docs); the screen-state dependence of overflow delivery is empirical, not Apple-documented. Treat
  backgrounded-iOS advertisements as **unusable by Android through supported APIs — not unobservable on the
  air** (the overflow packet is Apple manufacturer-data; a hashed service bit is heuristically sniffable).
- Wi-Fi Aware (iOS 26+, iPhone 12+) requires a one-time foreground, user-confirmed pairing ceremony; paired
  devices may then connect in background **only while the app has runtime** — iOS grants no dedicated
  background mode and no radio-triggered wake, so unattended rendezvous between locked phones remains
  unreliable. No working iOS↔Android Wi-Fi Aware pairing is publicly demonstrated as of 2026-07-03 (a dated
  interop status, not a permanent guarantee).

**Therefore the iOS product is a foreground-only edge node:**

- **Sending:** compose and release while the app is open; show the honest local fact when a nearby device
  picks the sealed message up; never promise anything beyond that.
- **Receiving:** a sealed message can survive in the soup up to its TTL (≤ 7 days) **while phones carry it**;
  the user opens the app near the crowd and this phone collects whatever addressed-to-it material is still
  circulating. Expected to take seconds by inference from Android-side measurements — **UNVERIFIED on iOS;
  measured at I4/I5; the unmeasured expectation never appears in UI copy** (normative). ("Mailbox" is spec
  shorthand for this receive model and never appears in UI copy; neither does "blob" — design-system §6
  vocabulary law.)
- **Relaying:** while the app is open and foregrounded, this phone is a full relay (carrying, reconciling,
  re-sharing). While it is closed, **it carries nothing and relays nothing — and the UI says so plainly.**
  Android is the relay backbone; the asymmetry is disclosed, not hidden. Note the flip side is a wire-visible
  fact: an iOS node's radio presence is exactly correlated with app-open-on-screen (IQ8).

Anything beyond that — background BLE receive via Android-initiated connections, Wi-Fi Aware turbo-sync
between pre-paired iPhones — is **future work behind its own research stops**, out of scope here (§3).

## 2. Why now (entry criteria)

- The Android client exists, is validated on real hardware, and is heading to the B1 audit; its kickoff spec
  gives this track a proven template: the `MeshController` contract (§4), mock-first construction (§5), and a
  milestone ladder with DoD per rung (§6). This spec mirrors all three.
- Design is law and is merged: direction ("Field Instrument"), tokens, per-screen decisions, copy law, motion.
  The iOS app follows the same design system with a platform addendum (§7).
- The wire protocol and envelope crypto are **not** consumable yet (no versioned wire spec, no
  cross-implementation fixtures — see §5a holds), but I1–I2 are fully unblocked mock-first work, as X1 and the
  mock-first half of X2 were on Android (X2's second half was already a real port — the iOS analogue of that
  half waits for the §5a holds).

## 3. Scope / non-goals

**In scope:** a SwiftUI iOS client at `client-ios/` in the public repo; the Swift port of the `MeshController`
contract semantics; `MockMeshController` with the Android mock's scripted scenarios — **a permanent test
fixture, not scaffolding**; all screens against the mock; the iOS honesty addendum (§7); an iOS CI job (build +
unit tests + copy-law gate + identity-hygiene gate); crypto/transport at I3/I4 **only after** their holds
clear (§5a).

**Non-goals (v1 iOS):** background relay or carry of any kind; background BLE receive (even where the platform
might allow fragments of it); Wi-Fi Aware anything; push notifications (APNs requires Apple servers — an
infrastructure dependency and an identity surface this product refuses); widgets / Live Activities / App Intents
(all imply background state the app does not have); delivery/read receipts (normative absence, §5); FS claims
(deferred project-wide); TestFlight or any distribution artifact (B1 + cold-account rule); iPad/macOS targets;
multi-device; group chat.

## 4. Architecture decisions

- **ID1 — Public code, same repo.** `client-ios/` top-level, sibling of `client/`. B1 audits this source; open
  development matches the project posture. Local notes/harnesses stay in git-ignored `spike/`.
- **ID2 — SwiftUI + Observation + structured concurrency, mock-first.** UI in SwiftUI; the contract is a Swift
  `protocol` (state via the Observation framework, events via `AsyncStream`). Normative mapping law:
  - Kotlin `StateFlow<T>` → observable `var t: T` (current value + change tracking). The `Observable` marker on
    the protocol provides no tracking by itself: **conforming implementations MUST be classes annotated with
    the `@Observable` macro** (the macro cannot apply to a protocol). Injection note: the existential
    `any MeshController` does not self-conform to `Observable`, so environment injection uses a custom
    `EnvironmentKey` (or initializer injection) — observation tracking still works through the existential
    (verify at I1; treat as expected-but-unconfirmed until the mock compiles against it).
  - Kotlin `SharedFlow<E>` → `AsyncStream<E>` with **fan-out semantics stated normatively** (AsyncStream is
    single-consumer by default — left unstated, the I1 mock would freeze an accidental answer): each access to
    an event-stream property returns a **new, independent** stream; the implementation fans out every event to
    all live streams; no replay; events emitted with zero subscribers are dropped (SharedFlow `replay=0` parity).
  - `ByteArray` → `Data`; Kotlin `Duration` → Swift `Duration`.
  - **Isolation:** the protocol is `@MainActor`; all state reads and event deliveries occur on the main actor;
    the real controller marshals internally. The project builds in Swift 6 language mode with strict
    concurrency checking on.
  - **Dependency policy:** zero third-party dependencies (SPM or otherwise) without a recorded decision in this
    spec's ledger — no Combine, no convenience packages. (An unaudited crypto dependency is a B1 finding by
    definition, §5a.)
- **ID3 — Port semantics, not code.** The Kotlin in `client/` is **reference, not specification** (bootstrap-
  discipline; specs are normative, the other team's code is not). Contract semantics come from kickoff-spec §4
  as amended (DEGRADED, V3) — where Android code and spec disagree, that is a GitHub question, not a silent
  call. Two such divergences found on day one were raised as a question, not silently resolved: the Kotlin
  interface carries `pairingMode: StateFlow<Boolean>` and `Message.openedLocally`, neither of which appeared in
  kickoff-spec §4 (IQ10) — the UI-facing need is real (the pairing-mode toggle state and the unread marker).
  **RESOLVED 2026-07-04 (CT-7): §4 amended to accept both** (both are local + receipt-free; iOS binds to them).
- **ID4 — Design tokens ported once, from the spec.** §3 of the design system is transcribed into a single Swift
  tokens file (colors, type scale, spacing, radius 0, motion constants). Martian Mono + Archivo are **bundled
  in-app** (both SIL OFL 1.1; the OFL license texts ship in-app and in `client-ios/`, not just in the repo;
  prefer the static font instances over variable-font axis plumbing for the tokens file). A blackout app cannot
  fetch fonts; mockups are inspiration, the design-system document is law.
- **ID5 — Deployment target: decision requested at sign-off (IQ1), evidence in hand.** The CryptoKit research
  stop (2026-07-03, source-cited) settles the facts: CryptoKit ships a first-party X-Wing construction
  (`XWingMLKEM768X25519`, documented against draft-connolly-cfrg-xwing-kem-06, wire-stable through -10) and raw
  `MLKEM768` — **both iOS 26.0+**; the Swift Crypto package does NOT lower the floor on Apple platforms (it
  re-exports CryptoKit there); third-party lattice libraries lower the floor only at the price of an automatic
  B1 finding (liboqs is production-disqualified by its own README). **Recommendation: set the floor to iOS 26
  now** — one floor, no `#available` gates, matches the only first-party PQ path, and costs nothing pre-B1
  (nothing ships; the I4 test iPhone must simply be a device that runs iOS 26). The alternative (17 floor +
  negotiated classical fallback for pre-26 devices) is a protocol/product decision that would belong in the
  wire spec — surfaced, not picked silently.
- **ID6 — Identity hygiene is CI-enforced and structurally prevented.** The Xcode project is created with **no
  signing team**; organization empty or "polleneus"; bundle ID `com.polleneus.client`. A committed
  `IDETemplateMacros.plist` (neutral `FILEHEADER`) stops Xcode stamping the macOS account's full name into every
  new file. A CI grep gate fails any commit containing `DEVELOPMENT_TEAM`, a Team ID pattern, the Mac username
  **or account full name**, or absolute `/Users/` paths. (Coverage honesty, amended at I1a per review: the
  team-id and header/path/user-state **vectors** are pattern-matched in CI; the username/full-name **literals**
  cannot appear in a public gate, so they are runtime-derived — enforced on the dev machine before every push,
  structurally out of reach for the CI runner. A raw un-keyed 10-char Team ID with none of the known spellings
  is not pattern-detectable without heavy false positives — recorded limit.) `client-ios/.gitignore` (xcuserdata/ — which embeds the
  username in its directory names — DerivedData/, *.xcuserstate, build/, the local signing xcconfig) ships in
  the first PR. The CI scheme is explicitly **shared** (schemes are user-local by default and would otherwise be
  git-ignored with xcuserdata), and the Xcode version is pinned in CI and recorded in the repo. Device signing
  at I4 uses a **free-Apple-ID personal team** via the git-ignored xcconfig — stated here explicitly as the one
  accepted Apple-account interaction (7-day provisioning, no distribution capability; the cold-account rule's
  target is TestFlight/distribution/ASC, all of which remain forbidden).

## 5. The contract: Swift port of `MeshController`

The single UI-facing boundary, same as Android: everything the UI shows derives from this contract; anything
not exposed here is invisible to the UI by construction.

```swift
@MainActor
protocol MeshController: AnyObject, Observable {
    // lifecycle — see the foreground-sessions delta (IQ2)
    func start(); func pause(); func resume()
    var meshState: MeshState { get }              // .relaying | .listening | .paused | .degraded
    var degradedReason: DegradedReason? { get }   // .bluetoothOff | .permissionMissing
                                                  //  (+ .bleUnsupported /* PROPOSED — IQ3 */); nil unless degraded
    var nearbyDevices: Int { get }                // radio fact — "devices", never "people"
    var carryingCount: Int { get }                // relayed-blind blobs held for others (foreground scope: IQ5)
    var activity: AsyncStream<LocalEvent> { get } // .relayed | .pickedUp | .faded — device-local facts only

    // identity
    var deviceKey: KeyChunk { get }               // display "XXXX-XXXX-XXXX"; no account semantics

    // contacts & trust (same state machine; SAS = 6 decimal digits, shown 3+3 — see the day-one spec-fix issue)
    var contacts: [Contact] { get }               // keyChunk, localAlias?, pq, state: .pending|.verified, verifiedAt
    func setPairingMode(on: Bool)                 // OFF = inbound requests auto-rejected before surfacing
    var pairingMode: Bool { get }                 // the pairing screen's toggle state (RATIFIED — CT-7/IQ10, 2026-07-04)
    var pairing: AsyncStream<PairingEvent> { get }// .peerFound | .sasReady(code) | .verified | .rejected | .failed
    func beginExchange(peer: PeerId)
    func confirmSasMatch(); func rejectSasMismatch()  // reject discards keys; nothing persists
    func setAlias(id: ContactId, alias: String)   // local-only; never serialized into any wire message
    func forget(id: ContactId)

    // messages
    var inbox: [Message] { get }                  // sender: .verifiedContact(id) | .unproven; body; receivedAt; fadesAt
                                                  //   + openedLocally: local, receipt-free unread marker (RATIFIED — CT-7/IQ10)
    func send(to: ContactId, body: Data, ttl: Duration) async -> ReleaseResult
                                                  // fail-closed: to != .verified -> refused with reason
                                                  // async is a platform deviation, semantics unchanged (ledger #2)
    func wipeMyCopy(id: MessageId)                // this device only
    var maxPlaintextBytes: Int { get }            // read from the contract, never hardcoded (255 per V5; mock pins 255)

    // panic
    func panicWipe() async                        // wrap-key-first deletion order; ENDS pairing mode (CT-4); UI owns
                                                  // the two-step ceremony, awaits completion before the wiped state
}
```

**Load-bearing semantics (normative, inherited unchanged):**

- `RELAYING` = active with ≥1 nearby; `LISTENING` = active and alone (a working state, never an error);
  `PAUSED` = **only** "the human chose off"; `DEGRADED` carries a typed reason and recovers automatically.
- **There is NO delivery/read concept — a normative absence.** A future field cannot be added without amending
  the public spec (and it would violate brief §4). `PickedUp` is a local observed fact, never delivery proof.
- **`Message.sender = .verifiedContact(id)` ONLY when sender-auth cryptographically matched the paired
  contact's key** — this is what makes local-alias inbox labels truthful. No weaker evidence (a claimed
  sender-id, a matching alias) may ever produce `.verifiedContact`.
- Send is fail-closed to `VERIFIED` contacts only; inbound pairing requires consent; aliases are local-only,
  never serialized.
- **`pause()` intends radio-quiet** (advertising, scanning, and any GATT server down). Until measured on real
  hardware at I4/I5, iOS UI copy makes **no stealth claim** about pausing — the Android measurement (X3/Q6)
  does not transfer to Core Bluetooth.
- Panic order (wrap key first) is a contract guarantee; the UI owns the two-step ceremony.
- `maxPlaintextBytes` is read from the contract, never hardcoded in UI.

**Proposed iOS deltas (each needs sign-off; none reinterprets the contract):**

- **Foreground sessions (IQ2).** The transport exists only while the app is foregrounded. Backgrounding
  suspends the transport without changing the human's intent: it is neither `PAUSED` (the human didn't choose
  off) nor a visible state (the UI cannot be seen). Contract semantics are defined over foreground sessions;
  on return to foreground the state recomputes and recovery is automatic. The standing truth ("carries nothing
  while closed") lives in Home/onboarding copy, not in a state no one can observe.
- **`bleUnsupported` degraded reason (IQ3).** Maps 1:1 to the platform's own `CBManagerState.unsupported`
  (the iOS Simulator — the entire I1–I2 lab — has no Core Bluetooth radio; hardware without BLE is analogous,
  on Android too). Proposed so Simulator builds state the truth instead of pretending `LISTENING`. If approved,
  this is also raised as a one-line amendment proposal against the shared contract. In I1–I2 the reason appears
  only in scripted mock scenarios; the real mapping lands at I4.
- **Panic on iOS (IQ4).** Same order guarantee, honestly stated: the wrap key lives in the Keychain, Secure
  Enclave-protected where the construction allows — but (mirroring Android's H4 honesty) the Secure Enclave
  holds only its native key types, so **the X25519/ML-KEM identity keys are software-sealed; "hardware-backed"
  will describe the wrap key only**, and Keychain/SE deletion is an OS-side revoke, **not a proven flash
  erase** (the M-FS3 finding's iOS twin — assumed to hold on iOS as well until shown otherwise; treated as
  UNVERIFIED, never claimed better than Android). Exact construction is an I3 research-stop deliverable; the
  two-step ceremony and wrap-key-first order are committed now.

**Deviation ledger** (any place iOS behavior must differ from Android — platform reality, locale, API — is
documented inline and in the PR; precedent: Android's `Locale.ROOT` SAS formatting deviation). The ledger
opens with two entries:
1. **No FGS-notification surface** — iOS has no foreground-service notification; the design system's
   notification/lock-screen sections are inapplicable by construction; Home carries the status instead (§7).
2. **`send` / `panicWipe` are `async`** — a platform-API deviation only (Swift has no idiomatic brief-blocking
   call; the controller is main-actor-observed); semantics unchanged: fail-closed result, no delivery concept,
   wrap-key-first order.

### 5a. FROZEN holds (I3/I4 do not start until these clear)

**Do not implement the BLE wire protocol or the sealed-envelope crypto from the Android source.** The transport
was restructured 2026-07-02 (pairing + mesh on one GATT service); the versioned wire spec now exists (item 1
below) but the cross-impl test fixtures do not yet. Two implementations diverging silently is an invariant failure (blobs must be byte-uniform —
even sizes are fingerprints; every wire blob is exactly **1513 B** — see the wire spec below, which
supersedes the pre-freeze 1525-B figure this doc originally carried). The Android track owes, before I3/I4:

1. a **versioned wire-protocol + pairing-ceremony spec** (stamped v1) — **DELIVERED 2026-07-03:
   `2026-07-03-wire-protocol-v1.md`, authoritative over any byte count in this doc** — including the GATT
   MTU/fragmentation and reassembly rules (1513 B exceeds any negotiated ATT MTU, so fragmentation is
   load-bearing for byte-uniform interop), and
2. **conformance fixtures in-repo**: sealed-blob KATs, pairing transcripts, SAS derivation vectors — so iOS CI
   proves byte-compatibility against the same fixtures Android passes; a fixture failure on either side blocks
   merge.

**The CryptoKit research stop is DONE (2026-07-03; ID5).** Its wire-spec-relevant conclusions, queued as
questions for the wire-spec authors: (a) the spec must pin the exact X-Wing draft revision — Apple implements
draft-06, wire-stable through -10; **≤ -04 is not compatible** (seed-stretching changed at -05) — plus exact
label bytes, combiner, and sizes; (b) raw KEM vs full HPKE must be stated (if HPKE, confirm against
`XWingMLKEM768X25519_SHA256_AES_GCM_256`); (c) CryptoKit exposes **no derandomized encapsulation**, so the KAT
protocol must be keygen-from-seed + decapsulation vectors + **live round-trip interop** for encaps; (d) whether
the 32-byte X-Wing private seed is a cross-platform format (native iOS handles it; CryptoKit lacks SHAKE-256,
so a manual-composition fallback could not expand it); (e) Apple's ML-KEM is formally verified against FIPS 203
but the OS 26 corecrypto module is not yet FIPS 140-3 certified — flagged in case certification ever becomes a
requirement.

Until the holds clear, transport/crypto work is limited to **reading** the Android crypto/transport code to
prepare questions for the wire spec. Blocked threads are said out loud in PRs/issues and another thread is
worked — there is always unblocked work in I1–I2.

## 6. Milestones (each: spec'd DoD → build → adversarial review → PR)

| # | Deliverable | Definition of done |
|---|---|---|
| **I0** | This kickoff spec | CTO sign-off (the human gate this PR requests) |
| **I1** | `client-ios/` scaffold: Xcode project (Polleneus, `com.polleneus.client`, no signing, neutral file-header template), tokens ported + fonts bundled (+ OFL texts), `MockMeshController` (all 7 scripted scenarios: alone, busy mesh, pairing happy path, SAS reject, message burst, TTL fade-out, panic — permanent fixture), app shell + Home; CI job | Home matches design system in side-by-side Simulator screenshot review; CI green on every push: build + unit tests + **copy-law gate** (Swift mirror of `CopyLawTest` — same banned regexes, per-file allowlist mechanism, and the north-star single-source test) + **identity-hygiene grep** (ID6); shared scheme + pinned Xcode version; `client-ios/.gitignore` in place. (If I1 drags, the pre-agreed split point is: scaffold+CI+hygiene first, tokens+mock+Home second.) |
| **I2** | All screens against the mock: pairing ceremony (3 acts + reject), inbox/detail/compose/released, panic two-step, onboarding with the unskippable honesty gate, "what this protects" (iOS variant, §7) | Every screen state reachable from scripted scenarios; §5/§6 copy audit against the design system + signed-off §7 addendum passes; reduced-motion replaces every loop with static equivalents; screenshot review vs design system; **the SAS spec-fix issue is resolved before the ceremony screen is built** (no building against an ambiguous code shape) |
| **I3** | **[FROZEN — §5a]** Crypto, KAT-driven: sealed envelope + pairing crypto byte-compatible with the shared fixtures | iOS CI runs the same conformance fixtures Android passes, ALL-PASS; deployment floor decision (IQ1) recorded and applied; panic wrap construction (IQ4) implemented with honest posture wording |
| **I4** | **[FROZEN — §5a]** BLE transport against the versioned wire spec, on a real test iPhone (human provides), dev-signed via git-ignored xcconfig (personal team — ID6) | Wire conformance on hardware; blobs byte-uniform at 1513 B (per `2026-07-03-wire-protocol-v1.md`, which is authoritative over any byte count in this doc); `pause()` radio behavior measured (the iOS Q6 twin); mailbox sync time first measured (never in copy before this) |
| **I5** | Interop + hardening: pair and exchange with the Android client on real hardware; VoiceOver first pass, Dynamic Type decision applied (IQ9), reduced-motion audit, degraded states on real signals; exit review | Two-human SAS ceremony iPhone↔Android on-screen, no cables/debug tools; measured sync numbers recorded; exit review produces the iOS audit-prep list (phase-v-prep twin) |

I1–I2 are fully unblocked today and are weeks of real work. The Simulator covers all of I1–I2 (mock-first, no
radio); no device infrastructure before I4.

## 7. Design law application + the iOS honesty addendum

Direction, tokens, semantic triad law, motion spec, copy law: **inherited whole from the design system.** Loops
run only while foregrounded — trivially true on iOS. The copy-law CI gate is an I1 deliverable (same banned
list; the per-file allowlist carries the same "an exemption never leaks past the screen that earned it" rule).
At I4, the `NSBluetoothAlwaysUsageDescription` and any other Info.plist permission strings are user-facing copy
and route through the same gate (IQ6).

**iOS-variant honesty copy (proposed for sign-off — the platform's truth differs from Android's, so silently
reusing Android copy would overclaim). Every string below inherits the design-system voice law ("every promise
pairs with its limit in the same breath") and the no-stealth-claim rule (the Android Q6 discipline):**

- **Home, standing tile (new, iOS-only):** label `WHILE CLOSED` · datum `relays nothing` · caption
  `relays nothing for others while the app is closed — your own messages and key stay on this phone`. (The
  caption's second clause is deliberate: "carries nothing" alone invites the seized-device misreading that
  closing the app makes the phone clean. Checked against that misreading at the I2 copy audit.) The
  radar/status/carrying tiles behave per design system **while open**; there is no notification mirror because
  there is no notification surface — Home carries the whole truth instead (deviation ledger #1).
- **Onboarding, the honest deal (iOS addendum row):** "While this app is closed, this phone is not part of the
  mesh. It sends nothing, receives nothing, carries nothing for others — your own messages and key stay on
  this phone. The mesh lives only on whatever phones around you are running it — Android phones can run it in
  the background; this one can't." Same unskippable gate ("I understand the limits"). (The "for others … stay
  on this phone" clause guards the same seized-device misreading the Home tile guards — an unqualified
  "carries nothing" on the honesty gate would be the worse place to invite it.)
- **"What this protects" (iOS variant):** the canonical 3-protected / 4-not-protected rows quoted verbatim,
  plus one iOS row under not-protected/limits: "This phone participates only while the app is open — it is a
  visitor to the mesh, not a pillar of it. When it joins is visible to anyone watching the radio."
- **Post-send (iOS):** state `RELEASED TO MESH` unchanged; plain-words tile gains: "this phone can hand it off
  only while the app is open — if the app closes first, the message stays on this phone only, until it fades."
  `PickedUp` local hint labeled `not delivery proof` (allowlisted negation), as on Android.
- **Inbox empty state (iOS):** "an empty inbox is normal — nothing is archived, nothing is missing. a sealed
  message can ride the mesh for up to 7 days if phones are carrying it; open the app near other devices and
  this phone checks what they carry." (No time-to-sync number appears until I4/I5 measures one — normative, §1.)
- **Panic (iOS):** identical two-step + will-erase/cannot-do framing; the cannot-do list keeps the
  flash-residual truth with iOS wording per IQ4 (assumed no better than Android until shown otherwise).

## 8. Open-questions ledger

| # | Question | Owner | Rule until answered |
|---|---|---|---|
| IQ1 | Deployment floor: recommend **iOS 26** (ID5 evidence: only first-party PQ path; no shipping pre-B1); alternative = 17 + negotiated classical fallback (a wire-spec/product decision) | CTO | build I1–I2 at the signed-off floor; no floor-dependent claim anywhere |
| IQ2 | Foreground-session semantics for backgrounding (neither PAUSED nor a visible state; auto-recompute on return) | CTO | mock implements the proposal |
| IQ3 | Add `bleUnsupported` degraded reason (= `CBManagerState.unsupported`; Simulator truth); raise as shared-contract amendment if approved | CTO | mock uses it; UI copy neutral |
| IQ4 | Panic wrap construction + honest posture wording on iOS (SE/Keychain limits; flash-residual = M-FS3 twin) | iOS track research stop → CTO | copy claims nothing beyond Android's |
| IQ5 | Does foreground relaying count into `carryingCount` identically to Android (proposed: yes, while open) | CTO | mock: yes |
| IQ6 | Copy-law gate governance for iOS: §7 negations need allowlist entries; **"Secure Enclave" collides with the banned `\bsecure\b` regex** — per-file allowlist vs "hardware-backed"-only wording is a recorded decision at I1 entry, never an ad-hoc call mid-gate-build; Info.plist permission strings route through the gate at I4 | copy review at I2 (collision decision at I1 entry) | gate ships with Android-parity list + §7 entries; "hardware-backed" until decided |
| IQ7 | Interop test protocol for I5 (who drives, what's recorded, pass criteria) | both tracks, at I4 exit | drafted before I5 starts |
| IQ8 | **Behavioral/timing uniformity (invariant 3):** an iOS node's emissions are bursty foreground sessions — it cannot hold the fixed-rate Poisson mixing floor between sessions, is platform-classifiable by cadence, and its first-emissions map to app-open windows (an attention oracle tightening origination-time inference). Does the §5a wire spec need to specify timing/mixing behavior in addition to byte-uniformity, and what does the foreground-burst pattern concede against the §10 source-estimator? | both tracks + CTO (wire spec) | no iOS anonymity-posture copy claims parity with Android |
| IQ9 | Dynamic Type: does the token type scale scale, and to what cap? (Affects the I1 tokens file — fixed points vs scaled metrics — not just I5 polish) | design law + CTO | tokens built to allow either |
| IQ10 | ~~Spec-vs-code divergence found day one (ID3): Kotlin `MeshController` carries `pairingMode: StateFlow<Boolean>` and `Message.openedLocally`; kickoff-spec §4 has neither.~~ **RESOLVED 2026-07-04 (CT-7): §4 amended to accept both** (both local + receipt-free; consistent with the receipt-free normative absence). iOS drops the PROPOSED markers. | Android track + CTO | **amended** |

## 9. Risks & honest limits

- **The wire-spec dependency is the schedule risk.** I3/I4 are frozen on the Android track's deliverables
  (§5a). Mitigation: I1–I2 are weeks of unblocked work; the day-one research stops (platform limits,
  CryptoKit) have run, and the remaining one (panic wrap, IQ4) is scheduled at I3; blocked threads are said
  out loud in PRs/issues and another thread is worked.
- **The Simulator is not a radio.** Everything before I4 validates UI and contract semantics, not transport.
  No transport claim of any kind is made before hardware.
- **One-machine lab, no test iPhone yet.** The human provides the device at I4 (iOS 26-capable if IQ1 lands on
  26) plus an Android interop peer (CI debug APK). Until then, hardware claims are structurally impossible —
  and therefore not made.
- **Platform-limits verification is dated.** The §1 bullets were re-verified 2026-07-03; the Wi-Fi Aware
  interop status in particular is a dated observation, not a permanent guarantee — re-checked before any
  decision leans on it.
- **Everything remains untested with real users.** Same posture as Android: mechanics first, moderated
  usability owed before any pilot, B1 gates all shipping.
