# client-ios I2a — contacts + pairing ceremony — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The first rung of milestone I2 (kickoff spec §6), split like I1 was: the trust surface —
Contacts (list + empty state), the pairing ceremony (act 1 searching/found, act 2 SAS compare,
act 3 verified + local naming, reject, transport-failure), the ceremony component kit
(buttons, trust badges, state rings), and the bottom-nav shell that hosts them. I2b (messages)
and I2c (onboarding/honesty/settings/panic screens + audits) follow as their own rungs; the I2
DoD is judged when all three have landed.

**Architecture:** Screens read the contract through `any MeshController` (observation through
the existential is test-confirmed). The ceremony's event→stage logic is extracted into a pure,
unit-tested `PairingCeremony` reducer — the anti-clobber guard (a late `peerFound` must not
knock over an advanced ceremony) is a tested property, not a view-local accident. Consent
semantics: pairing mode is ON only while the pairing screen is open.

**Tech Stack:** unchanged — SwiftUI + Observation, Swift 6 strict, iOS 26, zero deps; existing
CI job runs everything.

**Spec anchors:** design system §4 (trust badges, fail-closed buttons), §5 Pairing row (3 acts +
reject; **SAS = 6 decimal digits shown 3+3 at 40px** — settled by #82/#70; no countdown timer;
equal-size match/mismatch; confirm carries its own friction; alias named here, local-only),
§5 Contacts row (Verified/Pending sections, pending "cannot be sent to", **no presence
indicators**), §6 copy law + the allowlist mechanism, §7 motion (SAS digits stagger 120 ms,
reveals 240–300 ms ease-out, reduced-motion replaces everything). Kickoff §5 (contract),
IQ6 (allowlist entries are copy-review decisions; first one lands here), IQ10 rule
(`pairingMode` PROPOSED — the toggle state this screen needs).

**iOS deltas declared up front (each documented in code + PR):**
- **No BLE permission gate at I2a.** Android's PairingScreen fronts a runtime-permission
  screen; iOS has no radio code before I4 (Simulator + mock is the whole lab), and the
  `NSBluetoothAlwaysUsageDescription` copy routes through the gate at I4 (IQ6). The permission
  act is an I4 deliverable.
- **Copy:** "requests while off are auto-rejected" → **"requests while off are rejected
  automatically"** (meaning identical; also keeps the hyphenated word containing the dev
  machine's username out of the tree — the standing local-gate hazard).
- **SAS at 40 (spec) vs Android's 34sp** — the §3 scale says 40px; Android drifted. Spec
  followed; divergence raised in the PR.
- **SAS group stagger (motion §7) implemented** — Android currently renders the groups without
  the spec'd 120 ms stagger; spec followed here, Android delta flagged.
- **Ceremony result titles use 21 (the §3 21–23 band)** — Android uses 20/21 mixed.
- **Two tabs, not three** — MESSAGES arrives with I2b (no dead affordances; I1b precedent).

**Screenshot/review harness (all `#if DEBUG`):** `PN_MOCK_SCENARIO` gains `fresh` (no seeded
contacts/messages — also needed by I2c onboarding); new `PN_UI` (`contacts` | `pairing`) opens
a tab/screen at launch; new `PN_PAIRING_STAGE` (`found` | `sas` | `verified` | `rejected` |
`failed`) seeds the ceremony reducer so every act is capturable without tap automation.

---

### Task 1: Branch + type-scale additions + the ceremony component kit

**Files:**
- Modify: `client-ios/Polleneus/Theme/Type.swift` (Scale additions)
- Create: `client-ios/Polleneus/Components/Buttons.swift`
- Create: `client-ios/Polleneus/Components/Trust.swift`

- [ ] **Step 1: Branch**

```bash
git checkout main && git pull
git checkout -b client-ios/i2a-contacts-pairing
```

- [ ] **Step 2: Extend `PnFont.Scale`** — append inside the `Scale` enum, after the existing
named exceptions:

```swift
        // §3 in-band + Android-parity additions (I2a):
        static let statusCompact: CGFloat = 21  // ceremony result titles (§3 band is 21–23)
        static let rowTitle: CGFloat = 12.5     // contact-row title (Android 12.5sp)
        static let emptyTitle: CGFloat = 16     // empty-state headline (Android 16sp)
        static let badge: CGFloat = 8           // trust badges (Android 8sp)
```

- [ ] **Step 3: Write `client-ios/Polleneus/Components/Buttons.swift`**

```swift
import SwiftUI

/* ============ instrument buttons (design system §4) ============ */

enum BtnKind { case primary, outlineData, outlineDanger, plain }

struct PnButton: View {
    let text: String
    let kind: BtnKind
    var sub: String? = nil
    var action: () -> Void

    init(_ text: String, _ kind: BtnKind, sub: String? = nil, action: @escaping () -> Void) {
        self.text = text
        self.kind = kind
        self.sub = sub
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(text.uppercased())
                    .font(PnFont.mono(PnFont.Scale.button, .bold))
                    .tracking(PnFont.tracking(0.14, at: PnFont.Scale.button))
                    .foregroundStyle(foreground)
                if let sub {
                    Text(sub.uppercased())
                        .font(PnFont.mono(PnFont.Scale.holdSub))
                        .tracking(PnFont.tracking(0.12, at: PnFont.Scale.holdSub))
                        .foregroundStyle(kind == .primary ? Pn.bg.opacity(0.65) : Pn.inkFaint)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, sub == nil ? 14 : 11)
            .background(kind == .primary ? Pn.data : .clear)
            .border(border, width: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var border: Color {
        switch kind {
        case .primary: Pn.data
        case .outlineData: Pn.data.opacity(0.55)
        case .outlineDanger: Pn.danger.opacity(0.5)
        case .plain: Pn.lineStrong
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary: Pn.bg
        case .outlineData: Pn.data
        case .outlineDanger: Pn.dangerText
        case .plain: Pn.inkDim
        }
    }
}
```

- [ ] **Step 4: Write `client-ios/Polleneus/Components/Trust.swift`**

```swift
import SwiftUI

/* ============ trust badges (design system §4) ============ */

enum BadgeKind { case verified, pending, unverified, pq, classical }

struct TrustBadge: View {
    let kind: BadgeKind

    var body: some View {
        Text(label.uppercased())
            .font(PnFont.mono(PnFont.Scale.badge, .medium))
            .tracking(PnFont.tracking(0.14, at: PnFont.Scale.badge))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(kind == .pq ? Pn.dataDim : .clear)
            .overlay(borderOverlay)
    }

    private var label: String {
        switch kind {
        case .verified: "Verified"
        case .pending: "Pending"
        case .unverified: "Unverified"
        case .pq: "PQ"
        case .classical: "Classical"
        }
    }

    private var color: Color {
        switch kind {
        case .verified, .pq: Pn.data
        case .pending: Pn.accent
        case .unverified, .classical: Pn.inkFaint
        }
    }

    @ViewBuilder private var borderOverlay: some View {
        switch kind {
        case .pq:
            EmptyView()   // filled, not outlined
        case .classical:  // informational, not alarming — dashed
            Rectangle()
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                .foregroundStyle(Pn.lineStrong)
        case .verified:
            Rectangle().strokeBorder(Pn.data.opacity(0.45), lineWidth: 1)
        case .pending:
            Rectangle().strokeBorder(Pn.accent.opacity(0.45), lineWidth: 1)
        case .unverified:
            Rectangle().strokeBorder(Pn.lineStrong, lineWidth: 1)
        }
    }
}

/* ============ ceremony state rings (verified check / reject cross) ============ */

struct StateRing: View {
    let color: Color
    let cross: Bool

    var body: some View {
        Canvas { graphics, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let ring: CGFloat = 43     // inner ring; halo sits 8pt outside it
            func circle(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }
            graphics.stroke(circle(ring), with: .color(color.opacity(0.5)), lineWidth: 1)
            graphics.stroke(circle(ring + 8), with: .color(color.opacity(0.18)), lineWidth: 1)
            let s = ring * 0.42
            var mark = Path()
            if cross {
                mark.move(to: CGPoint(x: center.x - s, y: center.y - s))
                mark.addLine(to: CGPoint(x: center.x + s, y: center.y + s))
                mark.move(to: CGPoint(x: center.x + s, y: center.y - s))
                mark.addLine(to: CGPoint(x: center.x - s, y: center.y + s))
            } else {
                mark.move(to: CGPoint(x: center.x - s, y: center.y + s * 0.1))
                mark.addLine(to: CGPoint(x: center.x - s * 0.25, y: center.y + s * 0.75))
                mark.addLine(to: CGPoint(x: center.x + s, y: center.y - s * 0.6))
            }
            graphics.stroke(mark, with: .color(color), lineWidth: 2.2)
        }
        .frame(width: 104, height: 104)   // sized so the halo is not clipped (SwiftUI Canvas clips)
    }
}

/* ============ small chevrons ============ */

struct Chevron: View {
    var color: Color = Pn.inkGhost

    var body: some View {
        Canvas { graphics, size in
            var p = Path()
            p.move(to: CGPoint(x: size.width * 0.33, y: size.height * 0.17))
            p.addLine(to: CGPoint(x: size.width * 0.67, y: size.height * 0.5))
            p.addLine(to: CGPoint(x: size.width * 0.33, y: size.height * 0.83))
            graphics.stroke(p, with: .color(color), lineWidth: 1.8)
        }
        .frame(width: 12, height: 12)
    }
}

struct BackChevron: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Canvas { graphics, size in
                var p = Path()
                p.move(to: CGPoint(x: size.width * 0.62, y: size.height * 0.19))
                p.addLine(to: CGPoint(x: size.width * 0.31, y: size.height * 0.5))
                p.addLine(to: CGPoint(x: size.width * 0.62, y: size.height * 0.81))
                graphics.stroke(p, with: .color(Pn.ink), lineWidth: 1.8)
            }
            .frame(width: 16, height: 16)
            .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
    }
}
```

- [ ] **Step 5: Build; commit**

```bash
xcodebuild build -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO   # from client-ios/
git add client-ios/Polleneus/Theme/Type.swift client-ios/Polleneus/Components/Buttons.swift client-ios/Polleneus/Components/Trust.swift
git commit -m "client-ios: I2a — ceremony component kit (buttons, trust badges, state rings, chevrons)"
```

---

### Task 2: The ceremony reducer — pure, tested (the anti-clobber guard is a property)

**Files:**
- Create: `client-ios/Polleneus/Pairing/PairingCeremony.swift`
- Test: `client-ios/PolleneusTests/PairingCeremonyTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
import Foundation
import Testing
@testable import Polleneus

struct PairingCeremonyTests {

    @Test func peerFoundAdvancesFromSearchingAndUpdatesWhileFound() {
        var c = PairingCeremony()
        c.handle(.peerFound(peerId: "p1", keyChunk: "AAAA-AAAA-AAAA"))
        #expect(c.stage == .found(peerId: "p1", keyChunk: "AAAA-AAAA-AAAA"))
        c.handle(.peerFound(peerId: "p2", keyChunk: "BBBB-BBBB-BBBB"))
        #expect(c.stage == .found(peerId: "p2", keyChunk: "BBBB-BBBB-BBBB"))
    }

    @Test func lateArrivingPeerFoundNeverClobbersAnAdvancedCeremony() {
        // continued scanning keeps emitting peerFound; it must NOT knock over the SAS /
        // verified / rejected screens (ported Android guard, here as a tested property)
        var c = PairingCeremony()
        c.handle(.peerFound(peerId: "p1", keyChunk: "AAAA-AAAA-AAAA"))
        c.handle(.sasReady(code: "417 902"))
        let atSas = c.stage
        c.handle(.peerFound(peerId: "p9", keyChunk: "ZZZZ-ZZZZ-ZZZZ"))
        #expect(c.stage == atSas)
        c.handle(.rejected)
        c.handle(.peerFound(peerId: "p9", keyChunk: "ZZZZ-ZZZZ-ZZZZ"))
        #expect(c.stage == .rejected)
    }

    @Test func sasCarriesThePeerKeyItWasFoundWith() {
        var c = PairingCeremony()
        c.handle(.peerFound(peerId: "p1", keyChunk: "R4TN-88KV-2Q1P"))
        c.handle(.sasReady(code: "417 902"))
        #expect(c.stage == .sas(code: "417 902", peerKey: "R4TN-88KV-2Q1P"))
    }

    @Test func verifiedRejectedAndFailedMapDirectly() {
        var c = PairingCeremony()
        let contact = Contact(id: "c9", keyChunk: "R4TN-88KV-2Q1P", alias: nil, pq: true,
                              state: .verified, verifiedAt: .now)
        c.handle(.verified(contact))
        #expect(c.stage == .done(contact))
        c.handle(.rejected)
        #expect(c.stage == .rejected)
        c.handle(.failed(reason: "link dropped"))
        #expect(c.stage == .failed(reason: "link dropped"))
    }
}
```

- [ ] **Step 2: Run — expect build FAIL (no `PairingCeremony`); then write
`client-ios/Polleneus/Pairing/PairingCeremony.swift`**

```swift
import Foundation

/// The ceremony's screen states (design system §5 pairing row: 3 acts + reject; `failed` is
/// a transport hiccup — NOT an interception alarm; `rejected` is the security event).
enum PairingStage: Equatable {
    case searching
    case found(peerId: PeerId, keyChunk: KeyChunk)
    case sas(code: String, peerKey: KeyChunk)
    case done(Contact)
    case rejected
    case failed(reason: String)
}

/// Pure event→stage reducer, kept out of the view so its one load-bearing rule is testable:
/// continued scanning keeps emitting `peerFound`, and a late one must never clobber a
/// ceremony that has advanced past the found screen.
struct PairingCeremony: Equatable {
    private(set) var stage: PairingStage = .searching
    private(set) var lastPeerKey: KeyChunk = ""

    mutating func handle(_ event: PairingEvent) {
        switch event {
        case .peerFound(let peerId, let keyChunk):
            lastPeerKey = keyChunk
            switch stage {
            case .searching, .found:
                stage = .found(peerId: peerId, keyChunk: keyChunk)
            default:
                break   // the guard: SAS/done/rejected/failed screens stay put
            }
        case .sasReady(let code):
            stage = .sas(code: code, peerKey: lastPeerKey)
        case .verified(let contact):
            stage = .done(contact)
        case .rejected:
            stage = .rejected
        case .failed(let reason):
            stage = .failed(reason: reason)
        }
    }

    #if DEBUG
    /// Screenshot/review harness: seed a stage directly (PN_PAIRING_STAGE).
    init(seededStage: PairingStage) {
        self.stage = seededStage
        if case .found(_, let key) = seededStage { lastPeerKey = key }
        if case .sas(_, let key) = seededStage { lastPeerKey = key }
    }
    #endif

    init() {}
}
```

- [ ] **Step 3: Run the suite — expect PASS; commit**

```bash
git add client-ios/Polleneus/Pairing/PairingCeremony.swift client-ios/PolleneusTests/PairingCeremonyTests.swift
git commit -m "client-ios: I2a — PairingCeremony reducer (anti-clobber guard as a tested property)"
```

---

### Task 3: The first copy-law allowlist entry (IQ6 mechanism, exercised)

**Files:**
- Modify: `client-ios/PolleneusTests/CopyLawTests.swift`

The contacts footer is design-system §5's own required line — "no online/offline dots —
presence doesn't exist here" — an honest negation containing two banned words. Android
allowlists exactly `("ContactsScreen.kt", "no online/offline dots")`; this mirrors it.

- [ ] **Step 1: Replace the empty allowlist**

```swift
    /// Honest negations / required disclosures, allowed by exact phrase AND file — an
    /// exemption never leaks past the screen that earned it. Adding here is a copy-review
    /// decision, not a convenience. (Mirrors the Android list entry-for-entry; the remaining
    /// Android entries arrive with their screens at I2b/I2c.)
    private static let allowedPhrases: [(file: String, phrase: String)] = [
        // contacts empty-state footer — "presence doesn't exist here" (design system §5)
        (file: "ContactsScreen.swift", phrase: "no online/offline dots"),
    ]
```

- [ ] **Step 2: Prove scoping BITES** — temporarily put the phrase `"no online/offline dots"`
in a string in `HomeView.swift`, run `CopyLawTests` → must FAIL (the exemption is file-scoped);
remove it, re-run → PASS. Commit.

```bash
git add client-ios/PolleneusTests/CopyLawTests.swift
git commit -m "client-ios: I2a — first copy-law allowlist entry (contacts presence negation; file-scoped, bite-verified)"
```

---

### Task 4: ContactsScreen

**Files:**
- Create: `client-ios/Polleneus/Contacts/ContactsScreen.swift`

- [ ] **Step 1: Write the screen**

```swift
import SwiftUI

/// Contacts are made in person, never found in a list (design system §5): Verified /
/// Pending sections, pending "cannot be sent to", and NO presence indicators anywhere.
struct ContactsScreen: View {
    let controller: any MeshController
    var onOpenPairing: () -> Void

    var body: some View {
        let verified = controller.contacts.filter { $0.state == .verified }
        let pending = controller.contacts.filter { $0.state == .pending }

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if controller.contacts.isEmpty {
                    emptyState
                } else {
                    if !verified.isEmpty {
                        TLabel("Verified — \(verified.count)")
                            .padding(.init(top: 4, leading: 2, bottom: 8, trailing: 0))
                        Faceplate {
                            ForEach(Array(verified.enumerated()), id: \.element.id) { i, contact in
                                if i > 0 { HDivider() }
                                row(contact)
                            }
                        }
                    }
                    if !pending.isEmpty {
                        Spacer().frame(height: 16)
                        TLabel("Pending — \(pending.count) · cannot be sent to", color: Pn.accent)
                            .padding(.init(top: 0, leading: 2, bottom: 8, trailing: 0))
                        Faceplate(borderColor: Pn.accent.opacity(0.25)) {
                            ForEach(Array(pending.enumerated()), id: \.element.id) { i, contact in
                                if i > 0 { HDivider() }
                                row(contact)
                            }
                        }
                    }
                    Spacer().frame(height: 12)
                    TFoot("no online/offline dots — presence doesn't exist here", color: Pn.inkGhost)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private var header: some View {
        HStack {
            Text("CONTACTS")
                .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                .foregroundStyle(Pn.ink)
            Spacer()
            Button(action: onOpenPairing) {
                Text("+ PAIR NEW")
                    .font(PnFont.mono(PnFont.Scale.foot, .medium))
                    .tracking(PnFont.tracking(0.14, at: PnFont.Scale.foot))
                    .foregroundStyle(Pn.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .border(Pn.accent.opacity(0.45), width: 1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func row(_ contact: Contact) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text((contact.alias ?? contact.keyChunk).uppercased())
                    .font(PnFont.mono(PnFont.Scale.rowTitle, .medium))
                    .tracking(PnFont.tracking(0.08, at: PnFont.Scale.rowTitle))
                    .foregroundStyle(contact.alias != nil ? Pn.ink : Pn.inkFaint)
                if contact.state == .verified {
                    TFoot("\(contact.keyChunk) · verified \(contact.verifiedAt.map(Self.mmdd) ?? "—")")
                } else {
                    TFoot("compare codes in person to finish", color: Pn.accent)
                }
            }
            Spacer(minLength: 10)
            switch (contact.state, contact.pq) {
            case (.pending, _): TrustBadge(kind: .pending)
            case (.verified, true): TrustBadge(kind: .pq)
            case (.verified, false): TrustBadge(kind: .classical)
            }
            Spacer().frame(width: 12)
            Chevron()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 15)
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 110)
            Text("NO CONTACTS YET")
                .font(PnFont.mono(PnFont.Scale.emptyTitle, .bold))
                .tracking(PnFont.tracking(0.1, at: PnFont.Scale.emptyTitle))
                .foregroundStyle(Pn.inkDim)
            Spacer().frame(height: 14)
            Text("Contacts aren't found in a list — they're made in person. Meet, both turn on pairing, and compare a short code out loud.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkFaint)
                .lineSpacing(6)
            Spacer().frame(height: 10)
            Text("Nobody can add you remotely. While pairing is off, requests are rejected before you ever see them.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkFaint)
                .lineSpacing(6)
            Spacer().frame(height: 26)
            PnButton("Open pairing", .primary, action: onOpenPairing)
            Spacer().frame(height: 30)
            TFoot("sending stays locked until a contact is verified — by you")
        }
    }

    /// "06-28"-style date (§6 formats), computed like Home's hhmm — no DateFormatter.
    private static func mmdd(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.month, .day], from: date)
        return String(format: "%02d-%02d", parts.month ?? 0, parts.day ?? 0)
    }
}
```

- [ ] **Step 2: Build + full suite (copy gate scans the new strings, incl. the allowlisted
footer) — expect PASS. Commit.**

```bash
git add client-ios/Polleneus/Contacts/ContactsScreen.swift
git commit -m "client-ios: I2a — ContactsScreen (verified/pending sections, no presence, empty state)"
```

---

### Task 5: PairingScreen — the ceremony

**Files:**
- Create: `client-ios/Polleneus/Pairing/PairingScreen.swift`

Load-bearing rules carried from the design system and the Android reference: **no countdown
timer anywhere** (time pressure = rushed compares) · equal-size match/mismatch · confirm
carries its own friction line · reject discards keys, nothing persists, serious-not-siren ·
`failed` is a hiccup, not an alarm · pairing mode is ON only while this screen is open ·
SAS shown 3+3 at `Scale.sas` (40) with the §7 120 ms group stagger (reduced motion: instant).

- [ ] **Step 1: Write the screen**

```swift
import SwiftUI

struct PairingScreen: View {
    let controller: any MeshController
    var onClose: () -> Void

    @State private var ceremony: PairingCeremony
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    init(controller: any MeshController, onClose: @escaping () -> Void) {
        self.controller = controller
        self.onClose = onClose
        #if DEBUG
        _ceremony = State(initialValue: Self.seededFromLaunchEnvironment() ?? PairingCeremony())
        #else
        _ceremony = State(initialValue: PairingCeremony())
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                switch ceremony.stage {
                case .searching:
                    searchFound(found: nil)
                case .found(let peerId, let keyChunk):
                    searchFound(found: (peerId, keyChunk))
                case .sas(let code, let peerKey):
                    sasCompare(code: code, peerKey: peerKey)
                case .done(let contact):
                    VerifiedResult(contact: contact) { alias in
                        if !alias.trimmingCharacters(in: .whitespaces).isEmpty {
                            controller.setAlias(id: contact.id, alias: alias.trimmingCharacters(in: .whitespaces))
                        }
                        onClose()
                    }
                case .rejected:
                    rejectedResult
                case .failed(let reason):
                    failedResult(reason: reason)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
        .task {
            // consent semantics: broadcasting ONLY while this screen is open
            controller.setPairingMode(on: true)
            for await event in controller.pairing {
                ceremony.handle(event)
            }
        }
        .onDisappear {
            controller.setPairingMode(on: false)
        }
    }

    private var title: String {
        switch ceremony.stage {
        case .sas: "CONFIRM CODES"
        case .done: "VERIFIED"
        case .rejected: "NOT VERIFIED"
        default: "PAIRING"
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            BackChevron(action: onClose)
            Text(title)
                .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                .foregroundStyle(Pn.ink)
            Spacer()
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func restartCeremony() {
        controller.setPairingMode(on: false)
        controller.setPairingMode(on: true)
        ceremony = PairingCeremony()
    }

    // MARK: act 1 — broadcasting + peer found

    private func searchFound(found: (peerId: PeerId, keyChunk: KeyChunk)?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Faceplate {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 10) {
                        ZStack(alignment: .trailing) {
                            Rectangle().strokeBorder(Pn.data, lineWidth: 1)
                            Rectangle().fill(Pn.data).frame(width: 12, height: 10).padding(2)
                        }
                        .frame(width: 30, height: 16)
                        TLabel("Pairing mode — on", color: Pn.data)
                    }
                    TFoot("broadcasting only while this screen is open · requests while off are rejected automatically")
                }
                .padding(14)
            }

            VStack(spacing: 20) {
                Radar(
                    nodes: found != nil ? 1 : 0,
                    sweeping: true,
                    label: found != nil ? "Radar — one device in pairing range"
                                        : "Radar — listening for a nearby device"
                )
                .frame(width: 170, height: 170)
                .padding(.top, 26)
                TLabel(found != nil ? "One device in pairing range" : "Listening for a nearby device…",
                       live: found != nil)
            }
            .frame(maxWidth: .infinity)

            Spacer().frame(height: 18)

            if let found {
                Faceplate {
                    VStack(alignment: .leading, spacing: 0) {
                        TLabel("Device found")
                        Spacer().frame(height: 6)
                        KeyCode(found.keyChunk, color: Pn.ink)
                        Spacer().frame(height: 9)
                        TFoot("stand within a few meters — pairing is a two-person, in-person act")
                    }
                    .padding(14)
                }
                Spacer().frame(height: 14)
                PnButton("Begin key exchange", .primary) {
                    controller.beginExchange(peer: found.peerId)
                }
            }

            Spacer().frame(height: 26)
            TFoot("next: both screens show a code — you'll compare them out loud")
                .frame(maxWidth: .infinity)
                .padding(.bottom, 14)
        }
    }

    // MARK: act 2 — the SAS compare

    private func sasCompare(code: String, peerKey: KeyChunk) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Both screens now show a code. Read it aloud to each other. Confirm only if both codes are exactly the same.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
                .padding(.top, 4)
                .padding(.bottom, 14)

            Faceplate {
                VStack(spacing: 0) {
                    TLabel("This code · \(peerKey) sees the same one")
                    HStack(spacing: 14) {
                        ForEach(Array(code.split(separator: " ").enumerated()), id: \.offset) { i, group in
                            SasGroup(text: String(group), order: i, reducedMotion: reducedMotion)
                        }
                    }
                    .padding(.top, 22)
                    .padding(.bottom, 16)
                    TFoot("same code on both screens = no one is standing in the middle")
                }
                .frame(maxWidth: .infinity)
                .padding(.init(top: 16, leading: 14, bottom: 22, trailing: 14))
            }

            Spacer().frame(height: 22)
            // equal-size match/mismatch is a design-system rule
            HStack(spacing: 10) {
                PnButton("✕ Doesn't match", .outlineDanger, sub: "stop — someone may be interfering") {
                    controller.rejectSasMismatch()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                PnButton("✓ It matches", .primary, sub: "only after reading it aloud") {
                    controller.confirmSasMatch()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)

            Spacer().frame(height: 20)
            TFoot("no time limit — this check is the whole protection. take your time.")
                .frame(maxWidth: .infinity)
                .padding(.bottom, 14)
        }
    }

    // MARK: act 3a — verified + local naming (own struct: it holds the alias field state)

    // MARK: act 3b — codes didn't match (serious, not siren)

    private var rejectedResult: some View {
        VStack(alignment: .leading, spacing: 0) {
            Faceplate {
                VStack(spacing: 0) {
                    StateRing(color: Pn.dangerText, cross: true)
                    Spacer().frame(height: 12)
                    StatusWord("Codes didn't match", color: Pn.dangerText, size: PnFont.Scale.statusCompact)
                    Spacer().frame(height: 10)
                    TFoot("the keys were thrown away · nothing was saved", color: Pn.inkFaint)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                HDivider()
                infoTile(label: "What this can mean",
                         prose: "Sometimes it's a radio glitch. But it is also exactly what an interception looks like — someone standing between your two phones.")
                HDivider()
                infoTile(label: "What to do",
                         prose: "Move somewhere else and try again. If it fails twice, take it seriously — talk in person, not over the mesh.")
            }
            Spacer().frame(height: 16)
            HStack(spacing: 10) {
                PnButton("Done", .plain, action: onClose)
                PnButton("Try again", .outlineData, action: restartCeremony)
            }
            Spacer().frame(height: 14)
        }
    }

    // MARK: transport failure — a hiccup, not an alarm

    private func failedResult(reason: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Faceplate {
                VStack(spacing: 0) {
                    StateRing(color: Pn.inkFaint, cross: true)
                    Spacer().frame(height: 12)
                    StatusWord("Couldn't connect", color: Pn.inkDim, size: PnFont.Scale.statusCompact)
                    Spacer().frame(height: 10)
                    TFoot("a bluetooth hiccup — not a security problem", color: Pn.inkFaint)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                HDivider()
                infoTile(label: "What happened",
                         prose: reason.prefix(1).uppercased() + reason.dropFirst() + ". Keep both phones close, Bluetooth on, and try again.")
            }
            Spacer().frame(height: 16)
            HStack(spacing: 10) {
                PnButton("Done", .plain, action: onClose)
                PnButton("Try again", .outlineData, action: restartCeremony)
            }
            Spacer().frame(height: 14)
        }
    }

    private func infoTile(label: String, prose: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TLabel(label)
            Text(prose)
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }

    #if DEBUG
    /// Screenshot/review harness: PN_PAIRING_STAGE ∈ {found, sas, verified, rejected, failed}.
    private static func seededFromLaunchEnvironment() -> PairingCeremony? {
        switch ProcessInfo.processInfo.environment["PN_PAIRING_STAGE"] {
        case "found":
            PairingCeremony(seededStage: .found(peerId: "p1", keyChunk: "R4TN-88KV-2Q1P"))
        case "sas":
            PairingCeremony(seededStage: .sas(code: "417 902", peerKey: "R4TN-88KV-2Q1P"))
        case "verified":
            PairingCeremony(seededStage: .done(Contact(
                id: "c5", keyChunk: "R4TN-88KV-2Q1P", alias: nil, pq: true,
                state: .verified, verifiedAt: .now)))
        case "rejected":
            PairingCeremony(seededStage: .rejected)
        case "failed":
            PairingCeremony(seededStage: .failed(reason: "link dropped mid-exchange"))
        default:
            nil
        }
    }
    #endif
}

/// One SAS digit group with the §7 stagger: groups reveal 120 ms apart, one ease-out, so both
/// people read in the same grouped rhythm. Reduced motion: everything appears instantly.
private struct SasGroup: View {
    let text: String
    let order: Int
    let reducedMotion: Bool

    @State private var revealed = false

    var body: some View {
        VStack(spacing: 9) {
            Text(text)
                .font(PnFont.mono(PnFont.Scale.sas, .light))
                .tracking(PnFont.tracking(0.06, at: PnFont.Scale.sas))
                .foregroundStyle(Pn.ink)
                .lineLimit(1)
                .fixedSize()
            Rectangle().fill(Pn.data).frame(width: 76, height: 2)
        }
        .opacity(revealed ? 1 : 0)
        .onAppear {
            if reducedMotion {
                revealed = true
            } else {
                withAnimation(.easeOut(duration: PnMotion.reveal).delay(Double(order) * PnMotion.settle)) {
                    revealed = true
                }
            }
        }
    }
}

/// Act 3a as its own view — it owns the alias field state.
private struct VerifiedResult: View {
    let contact: Contact
    var onDone: (String) -> Void

    @State private var alias = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Faceplate {
                VStack(spacing: 0) {
                    StateRing(color: Pn.data, cross: false)
                    Spacer().frame(height: 12)
                    StatusWord("Verified — by you", color: Pn.data, size: PnFont.Scale.statusCompact)
                    Spacer().frame(height: 10)
                    TFoot("\(contact.keyChunk) · \(contact.pq ? "post-quantum exchange" : "classical exchange")",
                          color: Pn.inkFaint)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                HDivider()
                VStack(alignment: .leading, spacing: 6) {
                    TLabel("What \"verified\" means")
                    Text("You compared the codes in person. The app can't do that check for you — this mark means you did it.")
                        .font(PnFont.body(PnFont.Scale.tileProse))
                        .foregroundStyle(Pn.inkDim)
                        .lineSpacing(6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                HDivider()
                VStack(alignment: .leading, spacing: 0) {
                    TLabel("Name them on this phone")
                    Spacer().frame(height: 8)
                    TextField("", text: $alias)
                        .textFieldStyle(.plain)
                        .font(PnFont.mono(PnFont.Scale.tileProse))
                        .foregroundStyle(Pn.ink)
                        .tint(Pn.data)
                        .padding(12)
                        .background(Pn.panel2)
                        .border(Pn.line, width: 1)
                    Spacer().frame(height: 9)
                    TFoot("only you see this name — it never travels with a message")
                }
                .padding(14)
            }
            Spacer().frame(height: 16)
            PnButton("Done — sending unlocked", .primary) { onDone(alias) }
            Spacer().frame(height: 14)
        }
    }
}
```

- [ ] **Step 2: Build + full suite — expect PASS. Commit.**

```bash
git add client-ios/Polleneus/Pairing/PairingScreen.swift
git commit -m "client-ios: I2a — pairing ceremony (3 acts + reject + failed; SAS 40pt 3+3 with §7 stagger; consent-scoped pairing mode)"
```

---

### Task 6: The tabbed shell (Mesh · Contacts) + review harness hooks

**Files:**
- Modify: `client-ios/Polleneus/AppShell.swift` (rewrite)
- Modify: `client-ios/Polleneus/Mesh/MockMeshController.swift` (`fresh` preset)

- [ ] **Step 1: Add `fresh` to `MockScenario`** — a `case fresh` (no seeded contacts or
messages; state machine otherwise `.script`-like but staying LISTENING). In
`fromLaunchEnvironment()`, map `"fresh"`. In `init`, when scenario is `.fresh`, set
`contacts = []` and `inbox = []` (keep the device key — first-run identity exists; the
NOTHING STORED state remains panic's alone). In `start()`, treat `.fresh` like `.alone`.

- [ ] **Step 2: Rewrite `client-ios/Polleneus/AppShell.swift`**

```swift
import SwiftUI

/// Root shell: full-bleed instrument ground + the tab rail. Two tabs at I2a — MESSAGES
/// arrives with I2b (no dead affordances; a tab that opens nothing would be one).
enum Tab: String, CaseIterable {
    case mesh = "Mesh"
    case contacts = "Contacts"
}

struct AppShell: View {
    let controller: any MeshController

    @State private var tab: Tab = .mesh
    @State private var pairingOpen = false

    init(controller: any MeshController) {
        self.controller = controller
        #if DEBUG
        // Screenshot/review harness: PN_UI ∈ {contacts, pairing} opens there at launch.
        switch ProcessInfo.processInfo.environment["PN_UI"] {
        case "contacts": _tab = State(initialValue: .contacts)
        case "pairing":
            _tab = State(initialValue: .contacts)
            _pairingOpen = State(initialValue: true)
        default: break
        }
        #endif
    }

    var body: some View {
        ZStack {
            Pn.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                Group {
                    switch tab {
                    case .mesh:
                        HomeView(controller: controller)
                    case .contacts:
                        if pairingOpen {
                            PairingScreen(controller: controller) { pairingOpen = false }
                        } else {
                            ContactsScreen(controller: controller) { pairingOpen = true }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomNav
            }
        }
        .preferredColorScheme(.dark)
        // I1–I2 are mock-first: the scripted transport starts with the shell (idempotent —
        // the mock guards re-entry). The real gate (radio only past the onboarding honesty
        // gate) arrives with I2c's screens and replaces this.
        .task { controller.start() }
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

private struct NavGlyph: View {
    let tab: Tab
    let tint: Color

    var body: some View {
        Canvas { graphics, size in
            let s = min(size.width, size.height)
            let line = s * 0.068
            switch tab {
            case .mesh:
                let top = CGPoint(x: s * 0.5, y: s * 0.23)
                let left = CGPoint(x: s * 0.23, y: s * 0.73)
                let right = CGPoint(x: s * 0.77, y: s * 0.73)
                var p = Path()
                p.move(to: top); p.addLine(to: left)
                p.move(to: top); p.addLine(to: right)
                p.move(to: left); p.addLine(to: right)
                graphics.stroke(p, with: .color(tint), lineWidth: line)
                for c in [top, left, right] {
                    graphics.fill(
                        Path(ellipseIn: CGRect(x: c.x - s * 0.11, y: c.y - s * 0.11,
                                               width: s * 0.22, height: s * 0.22)),
                        with: .color(tint)
                    )
                }
            case .contacts:
                var p = Path()
                p.addEllipse(in: CGRect(x: s * 0.22, y: s * 0.22, width: s * 0.28, height: s * 0.28))
                p.move(to: CGPoint(x: s * 0.11, y: s * 0.82))
                p.addCurve(to: CGPoint(x: s * 0.61, y: s * 0.82),
                           control1: CGPoint(x: s * 0.16, y: s * 0.6),
                           control2: CGPoint(x: s * 0.56, y: s * 0.6))
                p.addEllipse(in: CGRect(x: s * 0.59, y: s * 0.3, width: s * 0.22, height: s * 0.22))
                p.move(to: CGPoint(x: s * 0.68, y: s * 0.62))
                p.addCurve(to: CGPoint(x: s * 0.9, y: s * 0.82),
                           control1: CGPoint(x: s * 0.8, y: s * 0.64),
                           control2: CGPoint(x: s * 0.88, y: s * 0.72))
                graphics.stroke(p, with: .color(tint), lineWidth: line)
            }
        }
        .frame(width: 22, height: 22)
    }
}
```

- [ ] **Step 3: Full suite + hygiene gate — expect PASS (ScaffoldTests still constructs the
shell). Commit.**

```bash
git add client-ios/Polleneus/AppShell.swift client-ios/Polleneus/Mesh/MockMeshController.swift
git commit -m "client-ios: I2a — tabbed shell (Mesh/Contacts), nav glyphs, fresh mock preset + PN_UI review hook"
```

---

### Task 7: Verification — suite, gates, screenshot pack

- [ ] **Step 1: Full suite + both gates** (standard commands) — expect all green.
- [ ] **Step 2: Screenshot pack** — build once, install, then capture with the harness:
`PN_UI=contacts` (seeded list) · `PN_UI=contacts PN_MOCK_SCENARIO=fresh` (empty state) ·
`PN_UI=pairing` (searching) · `PN_UI=pairing PN_PAIRING_STAGE=found|sas|verified|rejected|failed`
— eight captures into `spike/i2a-screenshots/` (git-ignored). Eyeball each against §4/§5
before calling it done (SAS 40pt 3+3 with teal underlines; equal-size match/mismatch; badges;
pending section styling; no presence anywhere).
- [ ] **Step 3: Copy-law bite re-check on the new surface** — inject a banned claim into
`PairingScreen.swift`, expect FAIL naming file/line/word; remove; re-run to PASS.

---

### Task 8: In-loop adversarial review (project law) → FIX-FIRST

Two parallel reviewers over `git diff main...HEAD`, lenses: (a) design-system §4/§5 pairing +
contacts rows, motion §7 (stagger, reduced-motion), SAS shape; (b) copy law §6 + honesty
(allowlist scoping, no overclaims, serious-not-siren reject); (c) contract/consent semantics
(pairing mode strictly screen-scoped; reducer guard; alias local-only); (d) Swift 6 +
identity hygiene. Fix findings; re-run suite + gates after every fix; verify reviewer fixes
empirically (I1a/I1b precedent: reviewers are sometimes wrong).

## Execution notes (2026-07-04 — deltas from the plan as written)

Executed same-day, inline. Where the shipped files differ from the snippets above, the shipped
files are authoritative; deltas and why:

- **Adversarial review (Task 8) ran with two parallel reviewers → FIX-FIRST; no blockers,
  one MAJOR found by both (one reviewer REPRODUCED it with a compiled harness):** a stale
  `beginExchange` task survived `setPairingMode(false)` — leave the found-screen inside the
  1.2 s window, re-open pairing, and the old `.sasReady` lands in the fresh ceremony, opening
  the SAS compare with an empty peer key; the mock's comment claimed both tasks were cancelled
  on mode-off (only one was). Fixed at three layers, each tested: `exchange` cancelled on
  mode-off; the emit re-checks `pairingMode`; the reducer accepts `.sasReady` only from
  `.found` (documented divergence from Android's unconditional mapping). Regression tests:
  `pairingModeOffCancelsAnInFlightExchange`, `sasReadyBeforeAnyPeerFoundIsIgnored`.
- **Act-1 indicator bound to `controller.pairingMode`** instead of hardcoding ON — the IQ10
  rationale ("the pairing screen's toggle state needs it") is now actually true in code.
- **Contact rows drop Android's chevron** — it navigates nowhere on both platforms and no
  detail screen exists in the I2 ladder; dead affordances are false ones (the shell's own
  rule). Returns with the contact-detail (forget/alias) screen; raised cross-team.
- **Carried as ledger notes / cross-team questions, not fixed:** backgrounding leaves pairing
  mode on with no visible screen (Android identical; reconciled at I4 with IQ2); the contacts
  footer is not viewport-pinned (Android pins it; cosmetic); "same code on both screens = no
  one is standing in the middle" slightly overclaims the 6-digit SAS on BOTH platforms —
  joint copy-review question; CLASSICAL badge dash units differ (Android uses raw pixels —
  arguably the Android bug); PnButton is intrinsically full-width (visible at the
  empty-contacts button); the verified-section count has no §4 caption (Android identical).
- **27 tests green; both gates green; copy-law bite-verified on PairingScreen** (caught
  "untraceable" + "secure" with file/line). zsh gotcha recorded in the lab notes: unquoted
  `$2` does not word-split, so multi-env screenshot captures silently collapsed into one
  malformed variable — env assignments must be separate argv words.

### Task 9: Plan doc → push → PR (merge is a HUMAN gate)

```bash
git add docs/superpowers/plans/2026-07-04-client-ios-i2a-contacts-pairing.md
git commit -m "docs: I2a implementation plan (contacts + pairing ceremony)"
git push -u origin client-ios/i2a-contacts-pairing
# PR via the identity wrapper: --base main, title "client-ios: I2a — contacts + pairing ceremony",
# body: iOS track; deltas list (permission gate deferred to I4, SAS 40 vs Android 34, stagger
# implemented, reworded auto-* copy, 2 tabs); screenshot pack location; request human merge.
```
