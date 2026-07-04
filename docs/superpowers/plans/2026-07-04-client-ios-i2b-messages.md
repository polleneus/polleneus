# client-ios I2b — messages (inbox · detail · compose · released) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The second I2 rung: the whole message surface against the mock — inbox with trust-state
rows + TTL burn-down, message detail with the honest trust tile and hold-to-wipe, compose with the
fail-closed verified-only picker + byte counter + lifetime chips, and the RELEASED TO MESH state.
The Messages tab (+ compose entry) joins the shell.

**Architecture:** pure TTL math (`Ttl.swift`) and shared time formats extracted and unit-tested;
screens read `any MeshController`; sender labels resolve strictly through the trust store (never a
wire-supplied name). Send is `async` per the contract (deviation ledger #2).

**Spec anchors:** design system §5 Inbox / Message detail / Compose / Post-send rows (trust-state
labels; unread = orange edge; TTL bar per row; "no read receipts exist — senders never know";
trust tile "signature matched the key you verified in person on 06-28"; fades + route-unknown
rows; wipe-my-copy "this phone only"; verified-recipient-only picker fail-closed with inline
reason; TTL chips 1h/12h/**2d default**/7d; byte counter from the contract; released = never
sent/delivered; "you won't be told when — or if — it arrives" plain-words tile), §4 (fail-closed
buttons hatched with reason inline; **destructive = hold**), §6 copy law + two new allowlist
entries mirroring Android's, §7 motion. Kickoff §5 (`maxPlaintextBytes` never hardcoded; send
fail-closed at the contract).

**iOS deltas declared up front:**
- **Wipe-my-copy is a 2 s hold, not a tap.** Android wipes on a button tap — §4's "nothing
  destructive happens on a tap, anywhere" says otherwise. Spec over reference; filed as **CT-12**
  in the cross-team ledger (rides along in this PR).
- **`send` is async** (contract): the release button awaits and then shows RELEASED/refusal.
- **Default lifetime is pinned to index 2 (2 days)** — Android reads it from Prefs; the settings
  screen is I2c, the constant notes it.
- **"faded" edge in the detail Fades row rendered correctly** (Android shows "in faded" — its
  `removePrefix` transform misses the edge; flagged, not copied).
- **Unread never clears on either platform** — `openedLocally` has no setter in the contract
  (part of open CT-7/IQ10); mirrored honestly, noted in the ledger entry.

**Review harness additions (`#if DEBUG`):** `PN_UI` gains `messages` | `message-detail` (opens the
first inbox message) | `compose`; new `PN_COMPOSE_STATE` ∈ `overcap` (body seeded past the cap) |
`released` (post-send state seeded).

---

### Task 1: Branch + TTL math + shared formats (pure, test-first)

**Files:**
- Create: `client-ios/Polleneus/Messages/Ttl.swift`
- Create: `client-ios/Polleneus/Components/Format.swift`
- Modify: `client-ios/Polleneus/Home/HomeView.swift` (use `PnFormat.hhmm`, drop the private copy)
- Modify: `client-ios/Polleneus/Contacts/ContactsScreen.swift` (use `PnFormat.mmdd`, drop the private copy)
- Test: `client-ios/PolleneusTests/TtlTests.swift`

- [ ] **Step 1: Branch** — `git checkout main && git pull && git checkout -b client-ios/i2b-messages`

- [ ] **Step 2: Write the failing tests `client-ios/PolleneusTests/TtlTests.swift`**

```swift
import Foundation
import Testing
@testable import Polleneus

struct TtlTests {

    @Test func fadeLabelShapesMatchTheAndroidReference() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        #expect(Ttl.fadeLabel(now: now, fadesAt: now.addingTimeInterval(51 * 3600)) == "fades in 2d 3h")
        #expect(Ttl.fadeLabel(now: now, fadesAt: now.addingTimeInterval(2 * 3600 + 30 * 60)) == "fades in 2h 30m")
        #expect(Ttl.fadeLabel(now: now, fadesAt: now.addingTimeInterval(40 * 60)) == "fades in 40 min")
        #expect(Ttl.fadeLabel(now: now, fadesAt: now) == "faded")
        #expect(Ttl.fadeLabel(now: now, fadesAt: now.addingTimeInterval(-60)) == "faded")
    }

    @Test func fadeFractionIsClampedLifetimeRemaining() {
        let received = Date(timeIntervalSinceReferenceDate: 0)
        let fades = received.addingTimeInterval(100)
        #expect(Ttl.fadeFraction(receivedAt: received, fadesAt: fades, now: received) == 1)
        #expect(abs(Ttl.fadeFraction(receivedAt: received, fadesAt: fades, now: received.addingTimeInterval(50)) - 0.5) < 0.001)
        #expect(Ttl.fadeFraction(receivedAt: received, fadesAt: fades, now: fades.addingTimeInterval(10)) == 0)
        #expect(Ttl.fadeFraction(receivedAt: received, fadesAt: fades, now: received.addingTimeInterval(-10)) == 1)
    }

    @Test func choicesMatchTheSpecWithTwoDaysDefault() {
        #expect(Ttl.choices.map(\.label) == ["1h", "12h", "2 days", "7 days"])
        #expect(Ttl.choices[Ttl.defaultIndex].label == "2 days")
        #expect(Ttl.choices[Ttl.defaultIndex].duration == .seconds(2 * 86_400))
    }
}
```

- [ ] **Step 3: Write `client-ios/Polleneus/Messages/Ttl.swift`**

```swift
import Foundation
import SwiftUI

/// The sender-set lifetimes (design system §5 Compose) and the honest burn-down math.
enum Ttl {

    struct Choice: Equatable {
        let label: String
        let duration: Duration
    }

    static let choices: [Choice] = [
        Choice(label: "1h", duration: .seconds(3_600)),
        Choice(label: "12h", duration: .seconds(12 * 3_600)),
        Choice(label: "2 days", duration: .seconds(2 * 86_400)),
        Choice(label: "7 days", duration: .seconds(7 * 86_400)),
    ]

    /// 2 days is the spec default. Android reads a per-user default from settings; the
    /// settings screen is I2c — until then the spec default is pinned here.
    static let defaultIndex = 2

    /// "fades in 2d 3h" / "fades in 40 min" — compact, lowercase, honest about ephemerality.
    static func fadeLabel(now: Date, fadesAt: Date) -> String {
        let seconds = Int(fadesAt.timeIntervalSince(now))
        if seconds <= 0 { return "faded" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let mins = (seconds % 3_600) / 60
        if days > 0 { return "fades in \(days)d \(hours)h" }
        if hours > 0 { return "fades in \(hours)h \(mins)m" }
        return "fades in \(mins) min"
    }

    /// Fraction of lifetime remaining, for the burn-down bar. Clamped [0, 1].
    static func fadeFraction(receivedAt: Date, fadesAt: Date, now: Date) -> Double {
        let total = max(fadesAt.timeIntervalSince(receivedAt), 0.001)
        let left = min(max(fadesAt.timeIntervalSince(now), 0), total)
        return left / total
    }
}

/// 34×4 bordered burn-down bar (§4): fill = life remaining; urgent (≲1 h) goes attention-orange.
struct TtlBar: View {
    let fraction: Double
    let label: String
    let urgent: Bool

    var body: some View {
        let color = urgent ? Pn.accent : Pn.inkFaint
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Rectangle().strokeBorder(Pn.lineStrong, lineWidth: 1)
                Rectangle().fill(color)
                    .frame(width: 32 * min(max(fraction, 0), 1), height: 2)
                    .padding(.leading, 1)
            }
            .frame(width: 34, height: 4)
            Text(label)
                .font(PnFont.mono(PnFont.Scale.foot))
                .tracking(PnFont.tracking(0.1, at: PnFont.Scale.foot))
                .foregroundStyle(color)
        }
    }
}
```

- [ ] **Step 4: Write `client-ios/Polleneus/Components/Format.swift`** and point HomeView's log
line at `PnFormat.hhmm` / ContactsScreen's row at `PnFormat.mmdd` (delete their private copies):

```swift
import Foundation

/// §6 formats, computed (DateFormatter is not Sendable under strict concurrency) and
/// locale-independent by construction: 24h device-clock times ("02:14"), dates "06-28".
enum PnFormat {
    static func hhmm(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    static func mmdd(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.month, .day], from: date)
        return String(format: "%02d-%02d", parts.month ?? 0, parts.day ?? 0)
    }
}
```

- [ ] **Step 5: Suite green → commit** (`client-ios: I2b — TTL math + burn-down bar + shared §6 formats (tested)`)

---

### Task 2: Copy-law allowlist entries for the message surface

**Files:**
- Modify: `client-ios/PolleneusTests/CopyLawTests.swift`

Mirror Android's two message-surface entries (its list also carries onboarding/what-this-protects
entries — those arrive at I2c):

```swift
        // compose release button — negation of the promise, per design system §5
        (file: "ComposeScreen.swift", phrase: "no delivery promise"),
        // post-send/local-hint label — "not delivery proof" is the §4-permitted phrasing
        (file: "MessagesScreens.swift", phrase: "not delivery proof"),
```

- [ ] Add both; run `CopyLawTests` (still passes — the files don't exist yet, entries are inert);
bite-check file scoping once the screens exist (Task 6). Commit.

---

### Task 3: Inbox + message detail (`client-ios/Polleneus/Messages/MessagesScreens.swift`)

Sender labels resolve THROUGH the trust store (never a wire-supplied name): verified →
alias/keyChunk + VERIFIED badge; unproven → "sender unproven" + UNVERIFIED badge. Inbox: "N new"
accent counter; foot "sealed for you · no read receipts exist — senders never know"; rows with
the unread orange edge, 2-line preview, TtlBar (urgent < 0.05); empty state per §5; footer
"messages fade — nothing is archived here". Detail: From tile ("signature matched the key you
verified in person on MM-dd" / "no key you verified matches — treat with caution", PQ badge for
PQ contacts), body at 15.5 Archivo, meta tile (Received "HH:mm · this device's clock" · Fades +
TtlBar with the corrected "faded" edge · Route "unknown — by design" · foot "when it fades, it
fades on every phone it reached"), **hold-to-wipe** (`HoldToConfirm`, sub "this phone only" —
CT-12). Full code lands in the file; structure mirrors the Android reference line-for-line
except the declared deltas.

- [ ] Write the file; suite green; commit.

---

### Task 4: Compose + released (`client-ios/Polleneus/Messages/ComposeScreen.swift`)

Recipient picker: verified-only chips (first preselected), foot "only contacts you verified in
person can be chosen"; body field (min 120pt, placeholder, Archivo 14.5) with live byte counter
`"\(bytes) / \(controller.maxPlaintextBytes) bytes"` (accent when over — never hardcode the cap);
lifetime chips from `Ttl.choices` (default `Ttl.defaultIndex`), foot "after this it fades on
every phone it reached — yours and theirs"; refusal box (accent) for contract refusals; release
button when sendable: PRIMARY "Seal & release to mesh" sub "no delivery promise — it spreads
phone to phone", action `Task { await controller.send(...) }` → `.released` shows
ReleasedScreen (sweeping radar, RELEASED TO MESH, "sealed for X · fades in LABEL", the §5
plain-words tile: "It spreads phone to phone toward your contact. You won't be told when — or
if — it arrives. Nobody is. That's the design, not a failure."), else the §4 fail-closed hatched
tile with the inline reason (no recipient → "verify a contact in person first — pairing"; blank →
"write a message"; over-cap → "message is larger than the mesh can carry"). DEBUG seeds:
`PN_COMPOSE_STATE` = `overcap` | `released`.

- [ ] Write the file; suite green; commit.

---

### Task 5: Shell — Messages tab + compose entry + ledger entry

**Files:**
- Modify: `client-ios/Polleneus/AppShell.swift` (third tab, envelope glyph, compose FAB, `PN_UI` values)
- Modify: `docs/superpowers/cross-team-ledger.md` (CT-12)

Tab order Mesh · Messages · Contacts (Android parity). Compose FAB: 52pt teal square with a plus,
bottom-trailing over the (non-compose) Messages tab, a11y label "Compose a sealed message".
Switching tabs closes compose (and pairing, as today). CT-12: Android's wipe-my-copy fires on a
tap — §4 says destructive = hold, anywhere; iOS implements the hold.

- [ ] Write; suite + hygiene gate green; commit.

---

### Task 6: Verification — suite, gates, bites, screenshots

- [ ] Full suite + both gates green. Copy-law bite on the new surface (inject a banned claim into
`ComposeScreen.swift` → FAIL names file/line/word → remove → PASS) + allowlist file-scoping bite
("no delivery promise" in `HomeView.swift` must FAIL).
- [ ] Screenshot pack → `spike/i2b-screenshots/`: `messages` (seeded inbox, unread edges, TTL
bars), `message-detail` (verified sender), `compose` (ready state), compose `overcap`
(fail-closed tile + accent counter), compose `released`, `messages`+`fresh` (empty inbox).
Eyeball each against §4/§5 before calling it done.

### Task 7: In-loop adversarial review (project law) → FIX-FIRST

Two parallel reviewers over `git diff main...HEAD`: (a) §5 rows + §4 component law + §6 copy
(esp. the no-receipts language, released-never-sent, allowlist scoping); (b) contract semantics
(sender resolution through the trust store only; cap from the contract; async send; fail-closed
rendering); (c) Swift 6 + lifecycle (Task-in-button, state across tab switches); (d) identity
hygiene. Fix findings; re-verify after every fix.

### Task 8: Plan doc → push → PR (merge is a HUMAN gate)

Title `client-ios: I2b — messages (inbox, detail, compose, released)`. Body: deltas above,
CT-12 filed, screenshot pack location, DoD coverage. Request human merge + screenshot review.

---

## Execution notes (2026-07-04 — deltas from the plan as written)

Executed same-day, inline. Shipped files are authoritative where they differ; deltas and why:

- **Adversarial review (Task 7): the two dispatched reviewers returned no findings — both hit
  the Fable-5 usage-credit limit mid-run — so the review was done directly (on Opus) against
  the specific sharp questions the review prompts posed.** Three real issues found and fixed:
  - **CT-13 (both platforms):** the TTL "urgent" (orange) trigger was `fraction < 0.05` of
    lifetime, but design-system §4 states it in absolute time ("under ~1h"). The fraction fires
    ~8h early on a 7-day message and effectively never on a short one — the seeded 40-min
    message rendered *non*-urgent. Switched iOS to `Ttl.isUrgent` (< 1h remaining, tested);
    the 40-min row now correctly reads orange. Raised as CT-13 (Android uses the fraction too).
  - **Inert allowlist entry removed:** `(MessagesScreens.swift, "not delivery proof")` pointed
    at copy that doesn't exist until the real-transport pickup hint — an allowlist entry must
    never precede the copy that earns it. Kept only the live `ComposeScreen` "no delivery
    promise" entry.
  - **Off-scale literal named:** the detail body's raw `15.5` became `PnFont.Scale.detailBody`
    (the I1b type-scale discipline — off-scale sizes are greppable named exceptions).
- **Self-verified the sharp contract questions and found them clean:** UI byte count
  (`body_.utf8.count`) equals the mock's post-`Data` `body.count` (multibyte-safe); `canSend`
  and the mock's fail-closed refusal agree on the cap; send is fail-closed at both layers;
  sender labels resolve only through the trust store (no wire-name path); no delivery/read
  concept leaks. Noted-not-fixed (Android parity, non-blocking): the compose FAB renders over
  the message-detail view (no hit-area overlap with the wipe strip — verified in the
  screenshot); `recipientId` can go stale if the verified list changes mid-compose (latent —
  the mock can't change it under compose).
- **31 tests green; both gates green; copy-law bite-verified on ComposeScreen** (caught
  "delivery"/"guaranteed"/"anonymous") and allowlist file-scoping bite-verified ("no delivery
  promise" in HomeView fails).
- zsh screenshot-helper gotcha (again): passing an empty env-var arg to `env` errors
  (`env: : No such file`); use a `shift`-based variadic helper so absent vars simply aren't passed.
