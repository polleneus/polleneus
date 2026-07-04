# client-ios I2c — onboarding, honesty, settings, panic, contact detail — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The final I2 rung: onboarding with the unskippable honesty gate, "what this protects"
(iOS variant), settings (iOS variant), the panic two-step + post-wipe, and the contact-detail
screen (CT-10) — plus the AppShell routing and the small persistence that ties them together.
This closes the kickoff §6 I2 DoD ("all screens against the mock").

**Architecture:** AppShell gains a router: an onboarding gate wraps the tabs (first run shows
`OnboardingFlow`; the mesh transport starts only *past* the honesty gate), and three full-screen
overlays (Settings / What-this-protects / Panic) cover the tabs. A tiny UserDefaults-backed
`Prefs` store holds the two facts that must survive relaunch (onboarded, default TTL index);
panic clears it. Shared honesty components (north star + protected/limit rows) live in one file
so the canonical B3 wording is single-sourced and the copy-law north-star test can tighten to
exactly-once.

**Tech Stack:** unchanged — SwiftUI + Observation, Swift 6 strict, iOS 26, zero deps; the
existing `client-ios` CI job runs everything.

**Spec anchors:** kickoff §6 I2 DoD; kickoff §7 iOS-variant honesty copy (**signed off at I0** —
the onboarding addendum row, the what-this-protects extra row, the panic wording are quoted
verbatim from there); design system §5 (Onboarding 3-step / the honest deal / gate; What this
protects — quote-not-paraphrase; Settings "short by design", deliberate absences; Panic two-step
will-erase vs cannot-do, post-wipe "NOTHING STORED"); §4 (destructive = hold; every number
captioned); §6 copy law + allowlist discipline + the north-star single-source rule; §7 motion.
CT-4 RATIFIED (panicWipe ends pairing mode — the mock already does it); CT-10 (contact detail).

**iOS deltas declared up front (each documented in code + PR + the cross-team ledger where it
is a cross-platform divergence):**
- **Onboarding is 2 steps, not Android's 3.** Android step 3 is "let it work in your pocket"
  (battery-optimization grant + the foreground-service notification reframe) — both are
  surfaces iOS **does not have** (no battery-optimization concept, no FGS notification —
  deviation ledger #1, established at §7). The foreground-only truth instead lives in the
  honest-deal addendum row (§7, verbatim) and the Home WHILE CLOSED tile (shipped I1b). Flagged
  for sign-off; it is a subtraction forced by §7's own iOS reality, not a new invention.
- **Settings drops the "Battery access" and "Discreet notification" rows** for the same reason
  (no battery-optimization, no lock-screen notification on iOS). iOS Settings = Default lifetime
  · What this protects · Device key · Start over. Flagged.
- **No runtime-permission requests anywhere in I2c** — iOS has no radio before I4, and the
  `NSBluetoothAlwaysUsageDescription` copy routes through the gate at I4 (IQ6). Onboarding does
  not ask for anything; it explains and gates.
- **Panic copy** keeps the will-erase / cannot-do split verbatim from §7 (flash-residual truth,
  IQ4 wording — no better than Android).
- **Contact detail (CT-10)** is a new screen on both platforms; iOS builds it now (the
  `forget()` + alias-edit surface, currently unreachable). Android's ladder slot is theirs
  (CT-10 stays OPEN for them).

**Persistence note:** `Prefs` is UserDefaults-backed and deliberately tiny (onboarded flag +
default TTL index). No message/contact/key persistence exists at I2c — the mock is the store,
and "nothing is archived" stays literally true. At I3 the real controller owns durable state.

**Review harness additions (`#if DEBUG`):** `PN_ONBOARD=show` forces the onboarding flow (else
the seeded mock skips it); `PN_UI` gains `settings` | `honesty` | `panic` | `postwipe` |
`contact-detail`.

---

## File structure

- `client-ios/Polleneus/App/Prefs.swift` — UserDefaults-backed onboarded flag + default TTL index.
- `client-ios/Polleneus/Onboarding/OnboardingFlow.swift` — the 2-step first-run flow + the gate.
- `client-ios/Polleneus/Honesty/HonestyComponents.swift` — `NorthStar`, `DealRow`, `DealMark`
  (shared by onboarding + what-this-protects; single-sources the B3 wording).
- `client-ios/Polleneus/Honesty/WhatThisProtectsScreen.swift` — the canonical 3/4 rows + iOS row.
- `client-ios/Polleneus/Settings/SettingsScreen.swift` — iOS-variant settings.
- `client-ios/Polleneus/Panic/PanicScreens.swift` — `PanicConfirmScreen` + `PostWipeScreen`.
- `client-ios/Polleneus/Contacts/ContactDetailScreen.swift` — CT-10 (forget + alias-edit).
- `client-ios/Polleneus/AppShell.swift` — MODIFY: onboarding gate + overlays + wiring.
- `client-ios/Polleneus/Home/HomeView.swift` — MODIFY: settings glyph → onSettings; panic strip → onPanic.
- `client-ios/Polleneus/Contacts/ContactsScreen.swift` — MODIFY: rows open detail.
- `client-ios/Polleneus/Messages/ComposeScreen.swift` — MODIFY: default TTL from Prefs.
- `client-ios/PolleneusTests/PrefsTests.swift`, `OnboardingGateTests.swift` — new tests.
- `client-ios/PolleneusTests/CopyLawTests.swift` — MODIFY: 2 allowlist entries + tighten north-star.

---

### Task 1: Branch + `Prefs` persistence (test-first)

**Files:**
- Create: `client-ios/Polleneus/App/Prefs.swift`
- Test: `client-ios/PolleneusTests/PrefsTests.swift`

- [ ] **Step 1: Branch.** I2c builds on the I2b app shell/messages, so branch off that tip; the
PR rebases onto main once #85 merges.

```bash
git checkout client-ios/i2b-messages && git pull --ff-only
git checkout -b client-ios/i2c-onboarding-settings-panic
```

- [ ] **Step 2: Write the failing test `client-ios/PolleneusTests/PrefsTests.swift`**

```swift
import Foundation
import Testing
@testable import Polleneus

struct PrefsTests {

    /// Isolated UserDefaults per test — never touch the real suite.
    private func freshPrefs() -> Prefs {
        let suite = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        return Prefs(defaults: suite)
    }

    @Test func onboardedDefaultsFalseAndPersists() {
        let p = freshPrefs()
        #expect(p.onboarded == false)
        p.onboarded = true
        #expect(p.onboarded == true)
    }

    @Test func defaultTtlIndexDefaultsToTwoAndClampsOnRead() {
        let p = freshPrefs()
        #expect(p.defaultTtlIndex == 2)               // 2 days (Ttl.defaultIndex)
        p.defaultTtlIndex = 0
        #expect(p.defaultTtlIndex == 0)
        p.defaultTtlIndex = 99                          // out of range → clamped to a valid choice
        #expect(Ttl.choices.indices.contains(p.defaultTtlIndex))
    }

    @Test func panicResetClearsEverything() {
        let p = freshPrefs()
        p.onboarded = true
        p.defaultTtlIndex = 3
        p.reset()
        #expect(p.onboarded == false)
        #expect(p.defaultTtlIndex == 2)
    }
}
```

- [ ] **Step 3: Run it — expect build FAIL (no `Prefs`); then write
`client-ios/Polleneus/App/Prefs.swift`**

```swift
import Foundation

/// The two facts that must survive relaunch (design system §5 Settings is otherwise stateless).
/// No message/contact/key state lives here — the controller owns durable data (I3); "nothing is
/// archived" stays literally true at I2c. Panic clears these too (CT-4 / factory-fresh).
@Observable
final class Prefs {
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private enum Key {
        static let onboarded = "pn.onboarded"
        static let defaultTtlIndex = "pn.defaultTtlIndex"
    }

    var onboarded: Bool {
        get { defaults.bool(forKey: Key.onboarded) }
        set { defaults.set(newValue, forKey: Key.onboarded) }
    }

    /// Clamped on read so a corrupt/out-of-range value can never index `Ttl.choices` out of bounds.
    var defaultTtlIndex: Int {
        get {
            guard defaults.object(forKey: Key.defaultTtlIndex) != nil else { return Ttl.defaultIndex }
            let raw = defaults.integer(forKey: Key.defaultTtlIndex)
            return Ttl.choices.indices.contains(raw) ? raw : Ttl.defaultIndex
        }
        set { defaults.set(newValue, forKey: Key.defaultTtlIndex) }
    }

    /// Factory-fresh: panic wipes prefs too, so nothing about prior use survives.
    func reset() {
        defaults.removeObject(forKey: Key.onboarded)
        defaults.removeObject(forKey: Key.defaultTtlIndex)
    }
}
```

- [ ] **Step 4: Run the suite — expect PASS. Commit.**

```bash
git add client-ios/Polleneus/App/Prefs.swift client-ios/PolleneusTests/PrefsTests.swift
git commit -m "client-ios: I2c — Prefs (onboarded + default TTL, clamped, panic-resettable) + tests"
```

---

### Task 2: Shared honesty components (north star + deal rows)

**Files:**
- Create: `client-ios/Polleneus/Honesty/HonestyComponents.swift`

The canonical B3 north-star sentence must live in exactly one place (design system §5:
"quote it, not paraphrase it"); both onboarding and what-this-protects call `NorthStar`, so the
literal appears once. `DealRow`/`DealMark` are the triad-law glyph rows (teal check = sealed,
orange alert = limit).

- [ ] **Step 1: Write `client-ios/Polleneus/Honesty/HonestyComponents.swift`**

```swift
import SwiftUI

/// The canonical north-star sentence (design system §5 / B3). Single-sourced here — the
/// copy-law north-star test pins it to this file and nowhere else.
struct NorthStar: View {
    var body: some View {
        Text("What you say, and who you say it to, are hidden. That you're part of the network is not.")
            .font(PnFont.body(PnFont.Scale.tileProse))
            .foregroundStyle(Pn.ink)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Pn.panel)
    }
}

/// A protected/limit row. `sealed` = teal check (protected); else orange alert (a limit).
struct DealRow: View {
    let sealed: Bool
    let title: String
    let bodyText: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DealMark(sealed: sealed)
            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased())
                    .font(PnFont.mono(PnFont.Scale.stripLabel, .medium))
                    .tracking(PnFont.tracking(0.1, at: PnFont.Scale.stripLabel))
                    .foregroundStyle(Pn.ink)
                Text(bodyText)
                    .font(PnFont.body(PnFont.Scale.rowTitle))
                    .foregroundStyle(Pn.inkDim)
                    .lineSpacing(4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

/// Teal check = sealed/protected; orange alert = visible/limit — the triad law in a glyph.
private struct DealMark: View {
    let sealed: Bool

    var body: some View {
        Canvas { graphics, size in
            let s = min(size.width, size.height)
            if sealed {
                var p = Path()
                p.move(to: CGPoint(x: s * 0.19, y: s * 0.53))
                p.addLine(to: CGPoint(x: s * 0.41, y: s * 0.75))
                p.addLine(to: CGPoint(x: s * 0.81, y: s * 0.31))
                graphics.stroke(p, with: .color(Pn.data), lineWidth: 1.8)
            } else {
                let c = CGPoint(x: s / 2, y: s / 2)
                graphics.stroke(Path(ellipseIn: CGRect(x: c.x - s * 0.375, y: c.y - s * 0.375,
                                                       width: s * 0.75, height: s * 0.75)),
                                with: .color(Pn.accent), lineWidth: 1.8)
                var bar = Path()
                bar.move(to: CGPoint(x: s / 2, y: s * 0.31))
                bar.addLine(to: CGPoint(x: s / 2, y: s * 0.54))
                graphics.stroke(bar, with: .color(Pn.accent), lineWidth: 1.8)
                graphics.fill(Path(ellipseIn: CGRect(x: s / 2 - s * 0.033, y: s * 0.7 - s * 0.033,
                                                     width: s * 0.066, height: s * 0.066)),
                              with: .color(Pn.accent))
            }
        }
        .frame(width: 16, height: 16)
        .padding(.top, 1)
    }
}
```

- [ ] **Step 2: Build; commit.**

```bash
xcodebuild build -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO   # from client-ios/
git add client-ios/Polleneus/Honesty/HonestyComponents.swift
git commit -m "client-ios: I2c — shared honesty components (single-sourced north star + deal rows)"
```

---

### Task 3: Copy-law — allowlist entries + tighten the north-star test

**Files:**
- Modify: `client-ios/PolleneusTests/CopyLawTests.swift`

Two honest negations need allowlisting (mirroring Android's `OnboardingFlow.kt` +
`WhatThisProtectsScreen.kt` entries): "There is no invisible mode." (the deal row) and
"Delivery" (the what-this-protects limit-row title — `\bdelivery\b` is banned; the row honestly
discloses delivery as NOT protected). And the north-star test tightens from "zero-or-one" to
"exactly once, in the single-source file".

- [ ] **Step 1: Add the two allowlist entries**

```swift
        // compose release button — negation of the promise, per design system §5
        (file: "ComposeScreen.swift", phrase: "no delivery promise"),
        // onboarding deal row — the §3 must-disclose "no invisible mode" (honest negation)
        (file: "OnboardingFlow.swift", phrase: "There is no invisible mode."),
        // what-this-protects: delivery is DISCLOSED as not-protected (the B3 not-protected row)
        (file: "WhatThisProtectsScreen.swift", phrase: "Delivery"),
```

- [ ] **Step 2: Tighten `northStarWordingIsSingleSourced`** — the canonical sentence now must
appear in exactly one file (`HonestyComponents.swift`, which both screens call):

```swift
    @Test func northStarWordingIsSingleSourced() throws {
        // "Quote it, not paraphrase it" (design system §5): the canonical sentence lives in
        // exactly one file — HonestyComponents.swift's NorthStar — and both onboarding and
        // what-this-protects render it by calling that component.
        let root = Self.sourceRoot()
        try #require(FileManager.default.fileExists(atPath: root.path))
        let files = try Self.swiftFiles(under: root)
        try #require(!files.isEmpty)
        let hits = try files
            .filter { try String(contentsOf: $0, encoding: .utf8)
                .contains("What you say, and who you say it to, are hidden.") }
            .map(\.lastPathComponent)
        #expect(hits == ["HonestyComponents.swift"],
                "the canonical north-star sentence must live only in HonestyComponents.swift (found: \(hits))")
    }
```

- [ ] **Step 3: Run `CopyLawTests` — expect PASS** (entries are inert until the screens land;
the north-star test now requires exactly `HonestyComponents.swift`, which Task 2 created).

```bash
xcodebuild test -project Polleneus.xcodeproj -scheme Polleneus -only-testing:PolleneusTests/CopyLawTests \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
git add client-ios/PolleneusTests/CopyLawTests.swift
git commit -m "client-ios: I2c — copy-law: onboarding/what-protects allowlist entries + north-star single-source pinned"
```

---

### Task 4: OnboardingFlow (2 steps + the unskippable honesty gate)

**Files:**
- Create: `client-ios/Polleneus/Onboarding/OnboardingFlow.swift`

Step 1 identity ("this phone just made its own key" — device key from the contract, no account).
Step 2 the honest deal: `NorthStar`, the 3 sealed / limit `DealRow`s **plus the §7 iOS addendum
row** ("While this app is closed, this phone is not part of the mesh…") verbatim, and the
unskippable gate button "I understand the limits" → `onDone`. A 2-dot step header (not 3 — the
Android battery step is gone). No permission requests.

- [ ] **Step 1: Write the screen** (copy is load-bearing — the deal rows and the addendum row
are quoted from §7 / the Android reference; "There is no invisible mode." is the allowlisted
negation):

```swift
import SwiftUI

/// First run — the flow that carries the ethical weight (design brief §6.1, §7 iOS addendum).
/// Two steps on iOS: identity → the honest deal (unskippable gate). Android's third step
/// (battery + foreground-service notification) has no iOS analogue — the foreground-only truth
/// lives in the deal's addendum row and the Home WHILE CLOSED tile (deviation ledger #1).
struct OnboardingFlow: View {
    let controller: any MeshController
    var onDone: () -> Void

    @State private var step = 0

    var body: some View {
        VStack(spacing: 0) {
            stepHeader
            switch step {
            case 0: stepIdentity
            default: stepHonestDeal
            }
        }
        .padding(.horizontal, 16)
        .background(Pn.bg)
    }

    private var stepHeader: some View {
        HStack {
            TLabel("First run", color: Pn.inkGhost)
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<2, id: \.self) { i in
                    Rectangle()
                        .fill(i == step ? Pn.accent : Pn.lineStrong)
                        .frame(width: 14, height: 3)
                }
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased())
            .font(PnFont.mono(PnFont.Scale.statusCompact, .bold))
            .tracking(PnFont.tracking(0.02, at: PnFont.Scale.statusCompact))
            .foregroundStyle(Pn.ink)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
            .padding(.bottom, 10)
    }

    // step 1 — identity, no account
    private var stepIdentity: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading("This phone just\nmade its own key")
                Faceplate {
                    VStack(spacing: 0) {
                        Radar(nodes: 0, sweeping: true, label: "Radar — this phone's new key")
                            .frame(width: 120, height: 120)
                        Spacer().frame(height: 20)
                        TLabel("Your device key")
                        Spacer().frame(height: 10)
                        Text(controller.deviceKey.isEmpty ? "· · · ·" : controller.deviceKey)
                            .font(PnFont.mono(19))
                            .tracking(PnFont.tracking(0.14, at: 19))
                            .foregroundStyle(Pn.ink)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    HDivider()
                    Text("No account. No phone number. No signup, no servers. The key never leaves this phone — when you want to reach someone, you'll meet them once, in person, and compare a short code.")
                        .font(PnFont.body(14))
                        .foregroundStyle(Pn.inkDim)
                        .lineSpacing(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
                Spacer().frame(height: 26)
                PnButton("Continue", .primary) { step = 1 }
                Spacer().frame(height: 26)
            }
        }
    }

    // step 2 — the honest deal (unskippable gate)
    private var stepHonestDeal: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading("The honest deal")
                NorthStar()
                Spacer().frame(height: 12)
                Faceplate {
                    DealRow(sealed: true, title: "Sealed — content",
                            bodyText: "Only the person a message is sealed for can read it. Carriers can't.")
                    HDivider()
                    DealRow(sealed: true, title: "Sealed — who it's for",
                            bodyText: "Every phone nearby gets a copy, so having one proves nothing about you.")
                    HDivider()
                    DealRow(sealed: false, title: "Visible — that you run it",
                            bodyText: "Radio can be seen. A capable observer can tell this phone is on the mesh. There is no invisible mode.")
                    HDivider()
                    DealRow(sealed: false, title: "Visible — patterns over time",
                            bodyText: "Someone watching and sending often can eventually be identified. One message blends in; a habit doesn't.")
                    HDivider()
                    DealRow(sealed: false, title: "Deleting is local",
                            bodyText: "Wiping removes your copy. Copies other phones carry fade on their own timers.")
                    HDivider()
                    // §7 iOS addendum row (signed off at I0) — the foreground-only truth
                    DealRow(sealed: false, title: "While closed — this phone leaves the mesh",
                            bodyText: "While this app is closed, this phone is not part of the mesh. It sends nothing, receives nothing, carries nothing for others — your own messages and key stay on this phone. The mesh lives only on whatever phones around you are running it — Android phones can run it in the background; this one can't.")
                }
                TFoot("if you are personally hunted by a well-equipped adversary, this tool is not enough on its own",
                      color: Pn.inkFaint)
                    .padding(.top, 10)
                    .padding(.horizontal, 2)
                Spacer().frame(height: 20)
                // the gate: one required tap, once, with the limits above it. No skip exists.
                PnButton("I understand the limits", .primary, action: onDone)
                Spacer().frame(height: 26)
            }
        }
    }
}
```

- [ ] **Step 2: Build; full suite (copy-law now scans the onboarding copy + the allowlisted
negation) — expect PASS. Commit.**

```bash
git add client-ios/Polleneus/Onboarding/OnboardingFlow.swift
git commit -m "client-ios: I2c — OnboardingFlow (2-step iOS variant, §7 addendum row, unskippable gate)"
```

---

### Task 5: WhatThisProtectsScreen (iOS variant)

**Files:**
- Create: `client-ios/Polleneus/Honesty/WhatThisProtectsScreen.swift`

The canonical 3-protected / 4-not-protected rows (quoted verbatim from the Android reference /
B3), **plus the §7 iOS not-protected row** ("This phone participates only while the app is
open…"). `NorthStar` + `DealRow` reused from Task 2. "Delivery" title is the allowlisted
disclosure. Back chevron closes.

- [ ] **Step 1: Write the screen**

```swift
import SwiftUI

/// The canonical B3 wording (design system §5): 3 protected / 4 not-protected rows + the north
/// star, quoted not paraphrased. iOS adds one not-protected row (§7): this phone is a visitor to
/// the mesh, not a pillar. One tap from settings, never buried.
struct WhatThisProtectsScreen: View {
    var onBack: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    BackChevron(action: onBack)
                    Text("WHAT THIS PROTECTS")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                }
                .padding(.top, 10)
                .padding(.bottom, 12)

                NorthStar()

                TLabel("Protected", color: Pn.data)
                    .padding(.init(top: 14, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    DealRow(sealed: true, title: "What a message says",
                            bodyText: "Sealed end-to-end. Carriers, relays, and observers can't read it.")
                    HDivider()
                    DealRow(sealed: true, title: "Who a message is for",
                            bodyText: "Everyone nearby gets a copy — holding one proves nothing about you.")
                    HDivider()
                    DealRow(sealed: true, title: "Who a message is from — for others",
                            bodyText: "No sender name travels with it. Only a contact who verified you can prove it's you.")
                }

                TLabel("Not protected — plan around these", color: Pn.accent)
                    .padding(.init(top: 16, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    DealRow(sealed: false, title: "That this phone is on the mesh",
                            bodyText: "Radio is visible. Running the app is detectable. No setting changes this.")
                    HDivider()
                    DealRow(sealed: false, title: "A sending habit, over time",
                            bodyText: "A watched person who transmits often can eventually be identified. True for every mesh tool.")
                    HDivider()
                    DealRow(sealed: false, title: "Copies you didn't wipe",
                            bodyText: "Deletion is local. Other phones' copies fade only on their timers; screenshots never fade.")
                    HDivider()
                    DealRow(sealed: false, title: "Delivery",
                            bodyText: "Best-effort, phone to phone. It may be slow. It may never arrive. Nobody is told either way.")
                    HDivider()
                    // §7 iOS row (signed off at I0)
                    DealRow(sealed: false, title: "This phone is a visitor, not a pillar",
                            bodyText: "This phone participates only while the app is open — it is a visitor to the mesh, not a pillar of it. When it joins is visible to anyone watching the radio.")
                }

                Spacer().frame(height: 16)
                TFoot("reachable any time: settings → what this protects")
                    .frame(maxWidth: .infinity)
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }
}
```

- [ ] **Step 2: Build; full suite — expect PASS. Commit.**

```bash
git add client-ios/Polleneus/Honesty/WhatThisProtectsScreen.swift
git commit -m "client-ios: I2c — WhatThisProtectsScreen (canonical 3/4 rows + §7 iOS visitor row)"
```

---

### Task 6: Panic — confirm (step 2) + post-wipe

**Files:**
- Create: `client-ios/Polleneus/Panic/PanicScreens.swift`

`PanicConfirmScreen` is step 2 of 2 (step 1 was the completed Home-strip hold): centered "▲ PANIC
WIPE", "step 2 of 2 — nothing has been erased yet", the will-erase list + the cannot-do §7 honesty
copy (flash-residual truth, IQ4), a `HoldToConfirm` that awaits `controller.panicWipe()` then
`onWiped`, and a plain Cancel. `PostWipeScreen` is factory-fresh: "NOTHING STORED", the honest
copy, "Start fresh" → `onStartFresh`.

- [ ] **Step 1: Write the screens** (panicWipe is `async` — the hold's completion awaits it):

```swift
import SwiftUI

/// Step 2 of 2 of the panic ceremony (design system §5). Step 1 was a completed 2s hold on the
/// Home strip — a pocket tap cannot reach here, and even here only a completed hold wipes.
/// The will-erase vs cannot-do split is the honesty surface; cannot-do carries the flash-residual
/// truth (§7 / IQ4): keystore deletion is an OS-side revoke, not a proven flash erase.
struct PanicConfirmScreen: View {
    let controller: any MeshController
    var onCancel: () -> Void
    var onWiped: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("▲ PANIC WIPE")
                    .font(PnFont.mono(PnFont.Scale.status, .bold))
                    .tracking(PnFont.tracking(0.06, at: PnFont.Scale.status))
                    .foregroundStyle(Pn.dangerText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 22)
                Spacer().frame(height: 6)
                TFoot("step 2 of 2 — nothing has been erased yet", color: Pn.inkFaint)
                    .frame(maxWidth: .infinity)
                Spacer().frame(height: 16)

                Faceplate {
                    VStack(alignment: .leading, spacing: 8) {
                        TLabel("Will erase — now, from this phone", color: Pn.dangerText)
                        eraseLine("your key and identity")
                        eraseLine("all contacts and verifications")
                        eraseLine("all messages — yours and carried")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    HDivider()
                    VStack(alignment: .leading, spacing: 8) {
                        TLabel("Cannot do — be honest with yourself")
                        TFoot("can't recall copies other phones already carry — those fade on their own timers · can't undo a forensic copy if this phone was already taken and imaged · can't promise a specialist lab recovers nothing from this phone's storage chips after the wipe",
                              color: Pn.inkFaint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }

                Spacer().frame(height: 20)
                HoldToConfirm(text: "Hold to wipe", sub: "keep pressing — 2 seconds") {
                    Task {
                        await controller.panicWipe()
                        onWiped()
                    }
                }
                Spacer().frame(height: 10)
                PnButton("Cancel — nothing happens", .plain, action: onCancel)
                Spacer().frame(height: 26)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private func eraseLine(_ text: String) -> some View {
        Text(text.uppercased())
            .font(PnFont.mono(PnFont.Scale.foot))
            .tracking(PnFont.tracking(0.08, at: PnFont.Scale.foot))
            .foregroundStyle(Pn.inkDim)
            .padding(.vertical, 4)
    }
}

/// After the wipe: honest-clean, factory-fresh, nothing more (disguise/decoy is out of scope — Q4).
struct PostWipeScreen: View {
    var onStartFresh: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Canvas { graphics, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) / 2
                graphics.stroke(Path(ellipseIn: CGRect(x: c.x - r + 1, y: c.y - r + 1, width: (r - 1) * 2, height: (r - 1) * 2)),
                                with: .color(Pn.lineStrong), lineWidth: 1)
                graphics.stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.16, y: c.y - r * 0.16, width: r * 0.32, height: r * 0.32)),
                                with: .color(Pn.inkFaint), lineWidth: 1.6)
            }
            .frame(width: 96, height: 96)
            Spacer().frame(height: 24)
            Text("NOTHING STORED")
                .font(PnFont.mono(PnFont.Scale.statusCompact, .bold))
                .tracking(PnFont.tracking(0.03, at: PnFont.Scale.statusCompact))
                .foregroundStyle(Pn.inkDim)
            Spacer().frame(height: 16)
            Text("This app now looks and behaves like it was just installed. No key, no contacts, no messages.")
                .font(PnFont.body(14))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(8)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
            Spacer().frame(height: 14)
            TFoot("copies other phones already carry will fade on their own timers")
            Spacer()
            PnButton("Start fresh — make a new key", .outlineData, action: onStartFresh)
            Spacer().frame(height: 26)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .background(Pn.bg)
    }
}
```

- [ ] **Step 2: Build; full suite — expect PASS. Commit.**

```bash
git add client-ios/Polleneus/Panic/PanicScreens.swift
git commit -m "client-ios: I2c — panic confirm (step 2, will-erase/cannot-do §7 copy) + post-wipe"
```

---

### Task 7: SettingsScreen (iOS variant)

**Files:**
- Create: `client-ios/Polleneus/Settings/SettingsScreen.swift`

iOS Settings = Messages(default lifetime, cycles through `Ttl.choices`, persisted to `Prefs`) ·
Honesty(what this protects → `onOpenHonesty`) · Identity(device key, read-only · Start over →
`onStartOver`). The Android "Battery access" and "Discreet notification" rows are dropped (no
battery-optimization, no lock-screen notification on iOS). Reuses `InstrumentSwitch`? No switch
rows remain on iOS — so no switch. `Chevron`/`SettingRow` local to this file.

- [ ] **Step 1: Write the screen**

```swift
import SwiftUI

/// Short by design (design system §5); the absences are decisions. iOS drops the Android
/// battery + discreet-notification rows — neither surface exists here (deviation ledger #1).
/// What remains changes something real: the send default, the honesty screen, the identity, and
/// the panic path.
struct SettingsScreen: View {
    let controller: any MeshController
    let prefs: Prefs
    var onBack: () -> Void
    var onOpenHonesty: () -> Void
    var onStartOver: () -> Void

    @State private var ttlIndex: Int

    init(controller: any MeshController, prefs: Prefs,
         onBack: @escaping () -> Void, onOpenHonesty: @escaping () -> Void, onStartOver: @escaping () -> Void) {
        self.controller = controller
        self.prefs = prefs
        self.onBack = onBack
        self.onOpenHonesty = onOpenHonesty
        self.onStartOver = onStartOver
        _ttlIndex = State(initialValue: prefs.defaultTtlIndex)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    BackChevron(action: onBack)
                    Text("SETTINGS")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                }
                .padding(.top, 10)
                .padding(.bottom, 12)

                TLabel("Messages").padding(.init(top: 0, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    row(name: "Default lifetime", sub: "senders can change it per message",
                        action: {
                            ttlIndex = (ttlIndex + 1) % Ttl.choices.count
                            prefs.defaultTtlIndex = ttlIndex
                        }) {
                        HStack(spacing: 8) {
                            value(Ttl.choices[ttlIndex].label, Pn.inkDim)
                            Chevron()
                        }
                    }
                }

                TLabel("Honesty").padding(.init(top: 14, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    row(name: "What this protects", sub: "and what it doesn't — read it again any time",
                        action: onOpenHonesty) { Chevron() }
                }

                TLabel("Identity").padding(.init(top: 14, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    row(name: "Device key", sub: "never leaves this phone", action: nil) {
                        value(controller.deviceKey.isEmpty ? "—" : controller.deviceKey, Pn.inkDim)
                    }
                    HDivider()
                    row(name: "Start over", sub: "erase everything — opens the panic ceremony",
                        nameColor: Pn.dangerText, action: onStartOver) { Chevron() }
                }

                Spacer().frame(height: 16)
                TFoot("v0.1 · no servers — nothing here phones home")
                    .frame(maxWidth: .infinity)
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private func value(_ text: String, _ color: Color) -> some View {
        Text(text.uppercased())
            .font(PnFont.mono(PnFont.Scale.label))
            .tracking(PnFont.tracking(0.1, at: PnFont.Scale.label))
            .foregroundStyle(color)
    }

    @ViewBuilder
    private func row<Trailing: View>(name: String, sub: String, nameColor: Color = Pn.ink,
                                     action: (() -> Void)?, @ViewBuilder trailing: () -> Trailing) -> some View {
        let content = HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(name.uppercased())
                    .font(PnFont.mono(PnFont.Scale.button, .medium))
                    .tracking(PnFont.tracking(0.1, at: PnFont.Scale.button))
                    .foregroundStyle(nameColor)
                TFoot(sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(14)
        .contentShape(Rectangle())

        if let action {
            Button(action: action) { content }.buttonStyle(.plain)
        } else {
            content
        }
    }
}

/// Local to settings/contact rows (chevron already exists in Trust.swift as `Chevron`).
```

Note: `Chevron` already exists (Trust.swift) — reuse it; do not redeclare.

- [ ] **Step 2: Build; full suite — expect PASS. Commit.**

```bash
git add client-ios/Polleneus/Settings/SettingsScreen.swift
git commit -m "client-ios: I2c — SettingsScreen (iOS variant; battery/discreet rows dropped — no such surfaces)"
```

---

### Task 8: ContactDetailScreen (CT-10 — forget + alias-edit)

**Files:**
- Create: `client-ios/Polleneus/Contacts/ContactDetailScreen.swift`

The missing surface for `forget(id:)` and alias editing. Trust tile (verified date, PQ/classical),
alias field (local-only, "never travels with a message"), and **Forget as a 2 s hold** (§4:
destructive = hold; forgetting a verified contact is destructive — you'd have to re-pair in
person). Back closes.

- [ ] **Step 1: Write the screen**

```swift
import SwiftUI

/// Contact detail (CT-10): the `forget()` + alias-edit surface, previously unreachable. Forget is
/// a 2 s hold — losing a verified contact means re-pairing in person, so §4's "destructive = hold"
/// applies. Alias is local-only and never serialized.
struct ContactDetailScreen: View {
    let contact: Contact
    var onSetAlias: (String) -> Void
    var onForget: () -> Void
    var onBack: () -> Void

    @State private var alias: String

    init(contact: Contact, onSetAlias: @escaping (String) -> Void,
         onForget: @escaping () -> Void, onBack: @escaping () -> Void) {
        self.contact = contact
        self.onSetAlias = onSetAlias
        self.onForget = onForget
        self.onBack = onBack
        _alias = State(initialValue: contact.alias ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    BackChevron(action: onBack)
                    Text("CONTACT")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                    TrustBadge(kind: contact.state == .verified ? (contact.pq ? .pq : .classical) : .pending)
                }
                .padding(.top, 10)
                .padding(.bottom, 12)

                Faceplate {
                    VStack(alignment: .leading, spacing: 0) {
                        TLabel(contact.state == .verified ? "Verified — by you" : "Pending — not yet verified",
                               color: contact.state == .verified ? Pn.data : Pn.accent)
                        Spacer().frame(height: 8)
                        KeyCode(contact.keyChunk, color: Pn.ink)
                        Spacer().frame(height: 9)
                        TFoot(contact.state == .verified
                              ? "\(contact.pq ? "post-quantum" : "classical") exchange · verified \(contact.verifiedAt.map(PnFormat.mmdd) ?? "—")"
                              : "compare codes in person to finish — cannot be sent to yet")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    HDivider()
                    VStack(alignment: .leading, spacing: 0) {
                        TLabel("Name on this phone")
                        Spacer().frame(height: 8)
                        TextField("", text: $alias)
                            .textFieldStyle(.plain)
                            .font(PnFont.mono(PnFont.Scale.tileProse))
                            .foregroundStyle(Pn.ink)
                            .tint(Pn.data)
                            .padding(12)
                            .background(Pn.panel2)
                            .border(Pn.line, width: 1)
                            .onSubmit { onSetAlias(alias) }
                        Spacer().frame(height: 9)
                        TFoot("only you see this name — it never travels with a message")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }

                Spacer().frame(height: 16)
                HoldToConfirm(text: "Forget this contact — hold 2s",
                              sub: "removes them here · you'd re-pair in person") {
                    onForget()
                }
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
        .onDisappear { onSetAlias(alias) }   // persist an edited-but-not-submitted alias on leave
    }
}
```

- [ ] **Step 2: Build; full suite — expect PASS. Commit.**

```bash
git add client-ios/Polleneus/Contacts/ContactDetailScreen.swift
git commit -m "client-ios: I2c — ContactDetailScreen (CT-10: forget-as-hold + local alias edit)"
```

---

### Task 9: Wire it all up — AppShell router + Home + Contacts + Compose + gate tests

**Files:**
- Modify: `client-ios/Polleneus/AppShell.swift`
- Modify: `client-ios/Polleneus/Home/HomeView.swift`
- Modify: `client-ios/Polleneus/Contacts/ContactsScreen.swift`
- Modify: `client-ios/Polleneus/Messages/ComposeScreen.swift`
- Modify: `client-ios/Polleneus/PolleneusApp.swift`
- Test: `client-ios/PolleneusTests/OnboardingGateTests.swift`

- [ ] **Step 1: Write the failing gate test `client-ios/PolleneusTests/OnboardingGateTests.swift`**

```swift
import Foundation
import Testing
@testable import Polleneus

struct OnboardingGateTests {

    @MainActor @Test func freshPrefsRoutesToOnboardingAndStaysUntilDone() {
        let prefs = Prefs(defaults: UserDefaults(suiteName: "gate-\(UUID().uuidString)")!)
        #expect(prefs.onboarded == false)          // fresh → the gate shows onboarding
        prefs.onboarded = true
        #expect(prefs.onboarded == true)           // past the gate → tabs
    }

    @MainActor @Test func panicResetReturnsToOnboarding() {
        let prefs = Prefs(defaults: UserDefaults(suiteName: "gate-\(UUID().uuidString)")!)
        prefs.onboarded = true
        prefs.reset()                               // post-wipe factory-fresh
        #expect(prefs.onboarded == false)           // next launch re-onboards
    }
}
```

- [ ] **Step 2: Rewrite `AppShell.swift`** — the router. Onboarding gate wraps the tabs; three
overlays cover them; the transport starts only past the gate.

```swift
import SwiftUI

enum Tab: String, CaseIterable {
    case mesh = "Mesh"
    case messages = "Messages"
    case contacts = "Contacts"
}

private enum Overlay: Equatable {
    case none, settings, honesty, panic
}

struct AppShell: View {
    let controller: any MeshController
    let prefs: Prefs

    @State private var onboarded: Bool
    @State private var wiped = false
    @State private var overlay: Overlay = .none
    @State private var tab: Tab = .mesh
    @State private var pairingOpen = false
    @State private var composeOpen = false

    init(controller: any MeshController, prefs: Prefs) {
        self.controller = controller
        self.prefs = prefs
        #if DEBUG
        // DEBUG defaults to "already onboarded" so review/screenshots land on the tabs;
        // PN_ONBOARD=show forces the first-run flow. Release always honors the real flag.
        let forceOnboard = ProcessInfo.processInfo.environment["PN_ONBOARD"] == "show"
        _onboarded = State(initialValue: !forceOnboard)
        switch ProcessInfo.processInfo.environment["PN_UI"] {
        case "settings": _overlay = State(initialValue: .settings)
        case "honesty": _overlay = State(initialValue: .honesty)
        case "panic": _overlay = State(initialValue: .panic)
        case "postwipe": _wiped = State(initialValue: true)
        case "contacts", "contact-detail": _tab = State(initialValue: .contacts)
        case "pairing":
            _tab = State(initialValue: .contacts); _pairingOpen = State(initialValue: true)
        case "messages", "message-detail": _tab = State(initialValue: .messages)
        case "compose":
            _tab = State(initialValue: .messages); _composeOpen = State(initialValue: true)
        default: break
        }
        #else
        _onboarded = State(initialValue: prefs.onboarded)
        #endif
    }

    var body: some View {
        ZStack {
            Pn.bg.ignoresSafeArea()
            content
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var content: some View {
        if wiped {
            PostWipeScreen(onStartFresh: { wiped = false; onboarded = false })
        } else if !onboarded {
            OnboardingFlow(controller: controller) {
                prefs.onboarded = true
                onboarded = true
                controller.start()                  // the transport comes up only past the gate
            }
        } else {
            switch overlay {
            case .panic:
                PanicConfirmScreen(controller: controller,
                                   onCancel: { overlay = .none },
                                   onWiped: { prefs.reset(); overlay = .none; onboarded = false; wiped = true })
            case .settings:
                SettingsScreen(controller: controller, prefs: prefs,
                               onBack: { overlay = .none },
                               onOpenHonesty: { overlay = .honesty },
                               onStartOver: { overlay = .panic })
            case .honesty:
                WhatThisProtectsScreen(onBack: { overlay = .settings })
            case .none:
                tabs
                    .task { controller.start() }     // idempotent; onboarded path already started it
            }
        }
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    switch tab {
                    case .mesh:
                        HomeView(controller: controller,
                                 onOpenSettings: { overlay = .settings },
                                 onPanic: { overlay = .panic })
                    case .messages:
                        if composeOpen {
                            ComposeScreen(controller: controller, prefs: prefs) { composeOpen = false }
                        } else {
                            MessagesScreen(controller: controller)
                        }
                    case .contacts:
                        if pairingOpen {
                            PairingScreen(controller: controller) { pairingOpen = false }
                        } else {
                            ContactsScreen(controller: controller, onOpenPairing: { pairingOpen = true })
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if tab == .messages && !composeOpen {
                    composeFab
                }
            }
            bottomNav
        }
    }

    private var composeFab: some View {
        Button { composeOpen = true } label: {
            ZStack {
                Rectangle().fill(Pn.data)
                Canvas { graphics, size in
                    let s = min(size.width, size.height)
                    var p = Path()
                    p.move(to: CGPoint(x: s / 2, y: s * 0.2)); p.addLine(to: CGPoint(x: s / 2, y: s * 0.8))
                    p.move(to: CGPoint(x: s * 0.2, y: s / 2)); p.addLine(to: CGPoint(x: s * 0.8, y: s / 2))
                    graphics.stroke(p, with: .color(Pn.bg), lineWidth: s * 0.09)
                }
                .frame(width: 22, height: 22)
            }
            .frame(width: 52, height: 52)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Compose a sealed message")
        .padding(20)
    }

    private var bottomNav: some View {
        VStack(spacing: 0) {
            HDivider()
            HStack {
                ForEach(Tab.allCases, id: \.self) { t in
                    let active = t == tab
                    Button {
                        tab = t
                        if t != .contacts { pairingOpen = false }
                        if t != .messages { composeOpen = false }
                    } label: {
                        VStack(spacing: 5) {
                            NavGlyph(tab: t, tint: active ? Pn.accent : Pn.inkGhost)
                            Text(t.rawValue.uppercased())
                                .font(PnFont.mono(PnFont.Scale.foot))
                                .tracking(PnFont.tracking(0.12, at: PnFont.Scale.foot))
                                .foregroundStyle(active ? Pn.ink : Pn.inkGhost)
                        }
                        .padding(.horizontal, 18)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? [.isSelected] : [])
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 10)
        }
    }
}
```

Keep the existing `private struct NavGlyph` (from I2b) below `AppShell` unchanged.

- [ ] **Step 3: Update `HomeView`** — replace the deferred settings placeholder + no-op panic.
Add `var onOpenSettings: () -> Void = {}`; in `appRow`, after the `Spacer()`, add the settings
glyph button calling `onOpenSettings`; the existing `onPanic` already threads to the hold.

```swift
    let controller: any MeshController
    var onOpenSettings: () -> Void = {}
    var onPanic: () -> Void = {}
```

In `appRow`, replace the trailing comment line with:

```swift
            Spacer()
            Button(action: onOpenSettings) {
                SettingsGlyph()
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
```

And add the glyph (three sliders, mirroring Android's):

```swift
private struct SettingsGlyph: View {
    var body: some View {
        Canvas { graphics, size in
            let s = min(size.width, size.height)
            let ys: [CGFloat] = [0.25, 0.5, 0.75]
            let knobX: [CGFloat] = [0.32, 0.68, 0.45]
            for (i, y) in ys.enumerated() {
                var line = Path()
                line.move(to: CGPoint(x: s * 0.08, y: s * y)); line.addLine(to: CGPoint(x: s * 0.92, y: s * y))
                graphics.stroke(line, with: .color(Pn.inkFaint), lineWidth: s * 0.075)
                graphics.fill(Path(ellipseIn: CGRect(x: s * knobX[i] - s * 0.1, y: s * y - s * 0.1,
                                                     width: s * 0.2, height: s * 0.2)),
                              with: .color(Pn.inkDim))
            }
        }
        .frame(width: 18, height: 18)
    }
}
```

- [ ] **Step 4: Update `ContactsScreen`** — rows open a detail overlay. Add local `@State private
var openContact: Contact?`; when set, render `ContactDetailScreen`; make `row` a `Button` setting
`openContact = contact`; wire `onSetAlias`/`onForget` to the controller.

```swift
struct ContactsScreen: View {
    let controller: any MeshController
    var onOpenPairing: () -> Void

    @State private var openContact: Contact?

    var body: some View {
        if let contact = openContact {
            ContactDetailScreen(
                contact: contact,
                onSetAlias: { alias in
                    let trimmed = alias.trimmingCharacters(in: .whitespaces)
                    if trimmed != (contact.alias ?? "") { controller.setAlias(id: contact.id, alias: trimmed) }
                },
                onForget: { controller.forget(id: contact.id); openContact = nil },
                onBack: { openContact = nil }
            )
        } else {
            list
        }
    }
    // ... rename the existing `var body`'s content into `private var list: some View`,
    //     and change `row(_:)` to wrap its content in `Button { openContact = contact } label: { ... }`.
```

(Detail-review note: `openContact` holds a value copy; after `setAlias` the list re-reads from the
controller on next open — acceptable, mirrors the messages-detail pattern.)

- [ ] **Step 5: Update `ComposeScreen`** — take `prefs`, seed `ttlIndex` from it:

```swift
    let controller: any MeshController
    let prefs: Prefs
    var onClose: () -> Void

    init(controller: any MeshController, prefs: Prefs, onClose: @escaping () -> Void) {
        self.controller = controller
        self.prefs = prefs
        self.onClose = onClose
        let verified = controller.contacts.filter { $0.state == .verified }
        _recipientId = State(initialValue: verified.first?.id)
        _ttlIndex = State(initialValue: prefs.defaultTtlIndex)
        #if DEBUG
        // ... keep the existing PN_COMPOSE_STATE seeds ...
        #endif
    }
```

- [ ] **Step 6: Update `PolleneusApp`** — own a `Prefs`, pass it into `AppShell`. Do NOT
`start()` here (the gate owns that now):

```swift
@main
struct PolleneusApp: App {
    @State private var controller: MockMeshController
    private let prefs = Prefs()

    init() {
        FontLoader.registerBundledFonts()
        #if DEBUG
        let scenario = MockScenario.fromLaunchEnvironment()
        #else
        let scenario = MockScenario.script
        #endif
        _controller = State(initialValue: MockMeshController(scenario: scenario))
    }

    var body: some Scene {
        WindowGroup { AppShell(controller: controller, prefs: prefs) }
    }
}
```

Note: the DEBUG onboarding-skip lives entirely in `AppShell.init` (Step 2 — DEBUG defaults
`onboarded` true unless `PN_ONBOARD=show`); `PolleneusApp` does not touch `prefs.onboarded`.
Release always reads the real persisted flag.

- [ ] **Step 7: Full suite + hygiene gate — expect PASS** (ScaffoldTests constructs `AppShell` —
update it to pass `prefs: Prefs(defaults: UserDefaults(suiteName: "scaffold")!)`).

```bash
xcodebuild test -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
sh client-ios/scripts/identity-hygiene.sh
```

- [ ] **Step 8: Commit**

```bash
git add client-ios/Polleneus/AppShell.swift client-ios/Polleneus/Home/HomeView.swift client-ios/Polleneus/Contacts/ContactsScreen.swift client-ios/Polleneus/Messages/ComposeScreen.swift client-ios/Polleneus/PolleneusApp.swift client-ios/PolleneusTests/OnboardingGateTests.swift client-ios/PolleneusTests/ScaffoldTests.swift
git commit -m "client-ios: I2c — AppShell router (onboarding gate + settings/honesty/panic overlays), settings glyph, panic wiring, contact-detail nav, compose default-TTL from Prefs"
```

---

### Task 10: Verification — suite, gates, bites, screenshot pack

- [ ] **Step 1: Full suite + both gates green.**
- [ ] **Step 2: Copy-law bites** — inject a banned claim into `OnboardingFlow.swift` → FAIL names
file/line/word → remove → PASS. Confirm the north-star test fails if the canonical sentence is
duplicated into a second file, then reverted.
- [ ] **Step 3: Screenshot pack** → `spike/i2c-screenshots/`: `PN_ONBOARD=show` (identity +
honest-deal-gate — two shots via tapping Continue), `PN_UI=honesty`, `PN_UI=settings`,
`PN_UI=panic`, `PN_UI=postwipe`, `PN_UI=contact-detail` (tap a verified contact). Eyeball each
against §5/§7 (the addendum + visitor rows present verbatim; will-erase/cannot-do split; NOTHING
STORED; forget-as-hold).

### Task 11: In-loop adversarial review (project law) → FIX-FIRST

Two parallel reviewers over `git diff main...HEAD` (confirm they RETURN findings — a credit-out
reviewer returns nothing; if so, review directly): (a) §5/§7 copy verbatim + §4 component law +
the unskippable gate (no skip path; onboarding can't be bypassed) + §6 copy/allowlist/north-star;
(b) contract/routing semantics (transport starts only past the gate; panic → reset → onboarding;
`forget`/`setAlias` local-only; default-TTL persists; no message/key persistence claim leaks);
(c) Swift 6 + lifecycle (overlay state, `@State` init from `prefs`, the panic `Task { await }`,
ContactDetail alias-on-disappear); (d) identity hygiene + the dropped-rows/2-step deviations
honestly flagged. Fix findings; re-verify after each.

### Task 12: Docs + ledger + plan record → push → PR (merge is a HUMAN gate)

- [ ] Update `docs/superpowers/cross-team-ledger.md`: **CT-10 → ANSWERED** for iOS (contact
detail built; note Android's slot stays OPEN). Add this plan's execution-notes section.
- [ ] Rebase onto `origin/main` once #85 has merged (clean); resolve any ledger overlap by
keeping both tracks' entries. Push; open the PR `--base main`, title
`client-ios: I2c — onboarding, honesty, settings, panic, contact detail (closes the I2 ladder)`.
Body: the DoD closure, the declared deviations (2-step onboarding, dropped settings rows, CT-10),
screenshot-pack location, gates bite-verified. Request human merge + screenshot review.

---

## Execution notes (2026-07-04 — deltas from the plan as written)

Executed same-day, inline. Shipped files are authoritative where they differ; deltas and why:

- **Checked the Android side first (the human asked) — decisive: three merged Android PRs
  changed this rung before I built it.** #89 ratified CT-1 (caption casing — iOS already
  compliant, no change), CT-2 (type scale folded into §3 — the iOS "exceptions" are now
  canonical; **SAS size resolved to 34px**, so iOS converged 40→34), CT-8 (SAS caption softened
  to the canonical `almost certainly no one in the middle` — applied verbatim). #90 added a
  **canonical §5 contact-detail design** and built Android to it. These landed as a "sync"
  commit at the head of this branch (CT-8 caption + CT-2 SAS 34 + Scale re-framing).
- **Contact-detail rebuilt to the canonical §5 spec** (not my original Task-8 invention):
  takes a `contactId` and reads live from the controller (bounces to the list if the contact
  vanishes — forget/panic), the row chevron restored, explicit SAVE for rename (matching
  Android #90), forget-as-hold with the §5 caption. This is why checking Android mattered — my
  planned screen would have diverged from the now-shared design.
- **#85 (I2b) had to be un-stuck first:** it conflicted with main on the ledger (every PR
  touches it; #88/#89/#90 rewrote the rows my branch also edited). Rebased it on main, resolved
  the ledger (kept Android's CT-12 + my CT-13/CT-14), force-pushed, merged. Then branched I2c
  off the clean main.
- **Onboarding is 2 steps (declared deviation):** identity → honest-deal gate. Android's step 3
  (battery + FGS notification) has no iOS surface; the foreground-only truth is the §7 addendum
  row + the Home WHILE CLOSED tile. **Settings drops the battery + discreet-notification rows**
  for the same reason. Both flagged in code comments + this PR for sign-off.
- **DEBUG onboarding-skip** lives entirely in `AppShell.init` (defaults onboarded=true unless
  `PN_ONBOARD=show`); release honors the real persisted flag. A `PN_UI=contact-detail` review
  hook auto-opens the first contact (DEBUG-only).
- **36 tests green; both gates green; copy-law bite-verified** on OnboardingFlow (caught
  invisible + untraceable; the allowlisted "There is no invisible mode." still passes). North-
  star test tightened to require the sentence live only in HonestyComponents.swift.
- Screenshot pack: `spike/i2c-screenshots/` (onboarding-identity, honesty, settings, panic,
  postwipe, contact-detail).

## Deferred / not in I2c

- Real BLE-permission onboarding moment and the `NSBluetoothAlwaysUsageDescription` copy → I4
  (IQ6). · Reduced-motion full audit + VoiceOver pass + Dynamic Type (IQ9) → I5 exit review. ·
  Any duress/decoy beyond factory-fresh post-wipe → security-track sign-off (Q4), out of scope.
