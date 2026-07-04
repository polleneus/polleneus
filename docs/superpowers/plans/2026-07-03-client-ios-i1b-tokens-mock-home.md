# client-ios I1b — tokens, fonts, MockMeshController, Home — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The second half of milestone I1 (kickoff spec §6, pre-agreed split): the ported design
tokens with locally-bundled fonts, the Swift `MeshController` contract, `MockMeshController` with
all seven scripted scenarios, and the app shell + Home screen — closing the I1 DoD (side-by-side
Simulator screenshot review + CI green with both gates).

**Architecture:** Everything UI-facing derives from the `@MainActor` `MeshController` protocol
(spec §5, Observation framework + fan-out `AsyncStream`s); the mock is a permanent fixture that
scripts the design-system scenarios. Tokens are transcribed once from design-system §3 into Swift;
fonts are official OFL static instances registered at runtime; Home is composed from a small
instrument-component library mirroring the Android set (`Instrument`/`Radar`/`Hold`).

**Tech Stack:** SwiftUI + Observation + Swift Testing, Swift 6 strict concurrency, iOS 26 floor,
zero third-party dependencies (ID2). Xcode 26.2 / iPhone 17 Pro Simulator locally; existing
`client-ios` CI job unchanged.

**Spec anchors:** kickoff spec (`docs/superpowers/specs/2026-07-03-phase-i-ios-client-kickoff.md`)
§5 (the contract, load-bearing semantics, proposed deltas IQ2/IQ3), §6 I1 DoD, §7 (iOS honesty
addendum — the Home `WHILE CLOSED` tile), ID2 (mapping law: Observation + fan-out AsyncStream,
no replay), ID3 (spec normative, Android code reference), ID4 (tokens once, fonts bundled,
static instances preferred, OFL texts in-app). Design system §3 (tokens), §4 (component law),
§5 (Home row), §6 (copy law), §7 (motion). Rules-until-answered honored: IQ3 (mock uses
`bleUnsupported`, UI copy neutral), IQ5 (mock counts carrying while open), IQ6 (no allowlist
entries; "hardware-backed" wording — no such copy exists at I1b), IQ9 (type sizes pass through
one seam that could scale), IQ10 (`pairingMode` + `openedLocally` included, marked PROPOSED).

**Research already done (2026-07-03, this plan):** official static font instances exist and were
probed — Martian Mono v1.1.0 release zip (`MartianMono-Std{Lt,Rg,Md,Bd}.ttf`, PostScript names =
filenames, usWeightClass 300/400/500/700); Omnibus-Type Archivo statics
(`Archivo-{Regular,Medium,SemiBold,Bold}.ttf`, PostScript names = filenames, 400/500/600/700),
pinned to commit `b5d63988ce19d044d3e10362de730af00526b672`. The Martian Mono release zip carries
no license file — OFL texts are fetched from each foundry repo at the pinned ref.

**Identity rule for every step (ID6):** nothing committed may identify the machine or the person.
Two I1b-specific hazards: (1) binary font files are exempted from the hygiene gate's encoding
sweep **by explicit reviewed allowlist** (Task 1) with provenance recorded and hash-verified —
unmodified official foundry binaries carry foundry metadata, not machine metadata; (2) this
machine's username is a common English word — never write it standalone (word-bounded) in any
client-ios file; write "automatically", never the hyphenated or standalone short form (the local
runtime gate enforces this; rewording is the fix, never weakening the gate).

**Copy divergence to raise (ID3, not silently resolved):** design system §6 says honest captions
are **lowercase** mono; the Android `TFoot` uppercases every caption. The spec is normative, so
iOS captions render as authored (lowercase). Raised as a cross-team question in the PR body —
whichever way it resolves, one platform has a one-line fix.

---

### Task 1: Branch + hygiene-gate font allowlist (the reviewed decision the gate reserved)

**Files:**
- Modify: `client-ios/scripts/identity-hygiene.sh` (encoding sweep only)

The gate's encoding sweep is fail-closed by design and says: "When real binaries arrive (fonts at
I1b, …) they get an explicit extension allowlist here — a reviewed decision." This is that
decision, scoped as narrowly as possible: only `Polleneus/Fonts/*.ttf`, only `binary` encoding.
The compensating control is Task 2's provenance record (source URL + version + SHA-256 per file,
hashes computed from the foundry originals at acquisition).

- [ ] **Step 1: Create the working branch**

```bash
git checkout main && git pull
git checkout -b client-ios/i1b-tokens-mock-home
```

- [ ] **Step 2: Amend the encoding sweep in `client-ios/scripts/identity-hygiene.sh`**

Replace the existing `unscannable=$(...)` pipeline (keep the comment above it, extend it) so the
block reads:

```sh
# Non-UTF-8 files are invisible to the byte-pattern gates above (an ASCII pattern never matches
# UTF-16's interleaved-NUL encoding, and BOM-less UTF-16 classifies as plain "binary") — so this
# check is inverted, fail-closed: only known-scannable encodings pass. One reviewed exemption
# (I1b): bundled font binaries at Polleneus/Fonts/*.ttf — unmodified official foundry releases,
# provenance + SHA-256 recorded in Polleneus/Fonts/FONTS.md; their embedded metadata is foundry
# metadata, not machine metadata (recorded limit). Any other binary anywhere still fails.
rc=0
unscannable=$(git ls-files -z --cached --others --exclude-standard \
  | xargs -0 file --mime-encoding \
  | grep -v -e ': *us-ascii$' -e ': *utf-8$' \
  | grep -v -e '^Polleneus/Fonts/[A-Za-z-]*\.ttf: *binary$') || rc=$?
```

(The trailing `if/elif` handling below the pipeline is unchanged.)

- [ ] **Step 3: Prove the amended gate still BITES (both directions)**

```bash
head -c 64 /dev/urandom > client-ios/Polleneus/stray.bin
sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"   # expect exit=1 (binary outside Fonts/)
rm client-ios/Polleneus/stray.bin
mkdir -p client-ios/Polleneus/Fonts
head -c 64 /dev/urandom > client-ios/Polleneus/Fonts/../Evil.ttf   # ttf OUTSIDE Fonts/
sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"   # expect exit=1
rm client-ios/Polleneus/Evil.ttf
sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"   # expect exit=0 on the clean tree
```

- [ ] **Step 4: Commit**

```bash
git add client-ios/scripts/identity-hygiene.sh
git commit -m "client-ios: I1b — hygiene gate: reviewed font-binary allowlist (Polleneus/Fonts/*.ttf only)"
```

---

### Task 2: Fonts — acquire official statics, register at runtime, prove they resolve

**Files:**
- Create: `client-ios/Polleneus/Fonts/MartianMono-StdLt.ttf` (+ StdRg, StdMd, StdBd)
- Create: `client-ios/Polleneus/Fonts/Archivo-Regular.ttf` (+ Medium, SemiBold, Bold)
- Create: `client-ios/Polleneus/Fonts/OFL-MartianMono.txt`, `client-ios/Polleneus/Fonts/OFL-Archivo.txt`
- Create: `client-ios/Polleneus/Fonts/FONTS.md`
- Create: `client-ios/Polleneus/Theme/FontLoader.swift`
- Test: `client-ios/PolleneusTests/FontTests.swift`

Static instances, not the variable files Android bundles (ID4 prefers statics over axis plumbing;
distributing official statics also sidesteps the OFL reserved-font-name question that self-
instancing a variable font would raise). Runtime registration via CoreText instead of an
Info.plist `UIAppFonts` entry: the project generates its Info.plist (`GENERATE_INFOPLIST_FILE`)
and `UIAppFonts` has no `INFOPLIST_KEY_` build setting — a hand-maintained plist for one key is
the worse trade, and registration is directly testable.

- [ ] **Step 1: Write the failing test `client-ios/PolleneusTests/FontTests.swift`**

```swift
import Foundation
import Testing
import UIKit
@testable import Polleneus

/// ID4: a blackout app cannot fetch fonts — the two families ship in the bundle, and if they
/// ever fail to register the design system is silently broken, so registration is gated here.
struct FontTests {

    private static let faces = [
        "MartianMono-StdLt", "MartianMono-StdRg", "MartianMono-StdMd", "MartianMono-StdBd",
        "Archivo-Regular", "Archivo-Medium", "Archivo-SemiBold", "Archivo-Bold",
    ]

    @MainActor
    @Test func everyBundledFaceResolvesAfterRegistration() {
        FontLoader.registerBundledFonts()
        for face in Self.faces {
            #expect(UIFont(name: face, size: 12) != nil, "\(face) did not resolve — not bundled or not registered")
        }
    }

    @MainActor
    @Test func oflLicenseTextsShipInTheAppBundle() {
        // ID4: the OFL texts ship in-app, not just in the repo.
        for name in ["OFL-MartianMono", "OFL-Archivo"] {
            let url = Bundle.main.url(forResource: name, withExtension: "txt")
                ?? Bundle.main.url(forResource: name, withExtension: "txt", subdirectory: "Fonts")
            #expect(url != nil, "\(name).txt missing from the app bundle")
        }
    }
}
```

- [ ] **Step 2: Run it — expect FAIL (no fonts, no FontLoader)**

Run (from `client-ios/`):
```bash
xcodebuild test -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
```
Expected: build FAILS (`FontLoader` unresolved) — that is the failing state; proceed.

- [ ] **Step 3: Acquire the fonts (exact pinned sources) + OFL texts**

```bash
cd client-ios/Polleneus && mkdir -p Fonts && cd Fonts
# Martian Mono v1.1.0 — official static TTFs (Evil Martians release)
curl -sSLO https://github.com/evilmartians/mono/releases/download/v1.1.0/martian-mono-1.1.0-ttf.zip
unzip -o -q martian-mono-1.1.0-ttf.zip 'MartianMono-Std[LRMB][tgd]*.ttf' -x '__MACOSX/*'
ls MartianMono-Std*.ttf   # expect exactly: StdBd, StdLt, StdMd, StdRg
rm martian-mono-1.1.0-ttf.zip
# Archivo — official static TTFs (Omnibus-Type), pinned commit
AC=b5d63988ce19d044d3e10362de730af00526b672
for w in Regular Medium SemiBold Bold; do
  curl -sSL -o "Archivo-$w.ttf" "https://raw.githubusercontent.com/Omnibus-Type/Archivo/$AC/fonts/ttf/Archivo-$w.ttf"
done
# OFL texts (in-repo AND bundled as resources)
curl -sSL -o OFL-MartianMono.txt "https://raw.githubusercontent.com/evilmartians/mono/v1.1.0/OFL.txt"
curl -sSL -o OFL-Archivo.txt "https://raw.githubusercontent.com/Omnibus-Type/Archivo/$AC/OFL.txt"
head -1 OFL-MartianMono.txt && head -1 OFL-Archivo.txt   # sanity: both start with a copyright line
shasum -a 256 *.ttf
```

If either OFL URL 404s, locate the license file in that repo at the pinned ref (`gh api` the tree)
— do not substitute a generic OFL text: the copyright line names the foundry.

- [ ] **Step 4: Write `client-ios/Polleneus/Fonts/FONTS.md`** (fill the SHA-256 column from Step 3's output)

```markdown
# Bundled fonts — provenance (ID4 / identity-hygiene reviewed exemption)

Unmodified official foundry releases, SIL OFL 1.1 (license texts alongside, also bundled in-app).
Static instances by design: kickoff ID4 prefers statics over variable-font axis plumbing, and
shipping foundry-built statics avoids creating OFL "Modified Versions" ourselves.
The hygiene gate exempts `Polleneus/Fonts/*.ttf` from its encoding sweep on the strength of this
record: verify a re-downloaded file's SHA-256 against this table before ever replacing one.

| File | Version / source | SHA-256 |
|---|---|---|
| MartianMono-StdLt.ttf | v1.1.0 — github.com/evilmartians/mono releases, martian-mono-1.1.0-ttf.zip | `<sha256>` |
| MartianMono-StdRg.ttf | v1.1.0 — same zip | `<sha256>` |
| MartianMono-StdMd.ttf | v1.1.0 — same zip | `<sha256>` |
| MartianMono-StdBd.ttf | v1.1.0 — same zip | `<sha256>` |
| Archivo-Regular.ttf | Omnibus-Type/Archivo @ b5d63988ce19d044d3e10362de730af00526b672, fonts/ttf/ | `<sha256>` |
| Archivo-Medium.ttf | same ref | `<sha256>` |
| Archivo-SemiBold.ttf | same ref | `<sha256>` |
| Archivo-Bold.ttf | same ref | `<sha256>` |

PostScript names equal the file basenames (probed at acquisition); `Theme/Type.swift` references
them and `FontTests` fails if any face stops resolving.
```

- [ ] **Step 5: Write `client-ios/Polleneus/Theme/FontLoader.swift`**

```swift
import CoreText
import Foundation

/// Registers the bundled OFL fonts with CoreText at process scope. Idempotent — "already
/// registered" is success. Runtime registration instead of an Info.plist `UIAppFonts` entry:
/// the project generates its Info.plist and `UIAppFonts` has no INFOPLIST_KEY_ build setting;
/// registration is also directly testable (FontTests).
enum FontLoader {

    static func registerBundledFonts() {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [])
        assert(!urls.isEmpty, "no bundled .ttf found — the design system cannot render (ID4)")
        for url in urls {
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                let raised = error?.takeRetainedValue()
                if let raised, CFErrorGetCode(raised) == CTFontManagerError.alreadyRegistered.rawValue {
                    continue
                }
                // A blackout app that silently fell back to system fonts would break the design
                // system invisibly — fail loudly in debug; release builds keep running.
                assertionFailure("font registration failed: \(url.lastPathComponent) — \(String(describing: raised))")
            }
        }
    }
}
```

- [ ] **Step 6: Run the test suite — expect PASS**

Run Step 2's command. Expected: `** TEST SUCCEEDED **`, `FontTests` both green. If
`everyBundledFaceResolvesAfterRegistration` fails because the bundle carries no TTFs, the
synchronized root group did not classify them as resources — fall back to listing the eight files
in a `PBXFileSystemSynchronizedBuildFileExceptionSet`; do not move them out of `Fonts/`.

- [ ] **Step 7: Hygiene gate passes with the binaries present**

Run: `sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"`
Expected: `exit=0` (the Task 1 allowlist admits exactly these files).

- [ ] **Step 8: Commit**

```bash
git add client-ios/Polleneus/Fonts client-ios/Polleneus/Theme/FontLoader.swift client-ios/PolleneusTests/FontTests.swift
git commit -m "client-ios: I1b — bundle Martian Mono + Archivo statics (OFL, provenance-pinned), runtime registration + tests"
```

---

### Task 3: Tokens — colors, motion constants, type (with the IQ9 seam)

**Files:**
- Create: `client-ios/Polleneus/Theme/Tokens.swift`
- Create: `client-ios/Polleneus/Theme/Type.swift`

- [ ] **Step 1: Write `client-ios/Polleneus/Theme/Tokens.swift`**

```swift
import SwiftUI

/// Direction C "Field Instrument" — tokens v0.1, transcribed once from the design system (§3).
///
/// Semantic triad law (normative): `accent` orange = needs-your-attention only; `data` teal =
/// verified/healthy/live only; `danger` red = destructive/reject ONLY. Introducing a fourth
/// semantic color requires amending the design-system spec. Shape: radius is 0 everywhere —
/// the faceplate aesthetic has no rounding token because nothing may round.
enum Pn {
    static let bg = Color(0x0C0E10)
    static let panel = Color(0x121517)
    static let panel2 = Color(0x161B1D)
    static let line = Color(0x1F2426)
    static let lineStrong = Color(0x2A3134)

    static let ink = Color(0xDCE3E3)
    static let inkDim = Color(0x8FA0A2)
    static let inkFaint = Color(0x5C696B)
    static let inkGhost = Color(0x414D4F)

    static let accent = Color(0xFF7A3D)
    static let data = Color(0x7FB5B5)
    static let danger = Color(0xFF4D3D)
    static let dangerText = Color(0xFF6B5A)

    static let accentDim = Color(0xFF7A3D, alpha: 0.14)
    static let dataDim = Color(0x7FB5B5, alpha: 0.12)
    static let dangerDim = Color(0xFF4D3D, alpha: 0.10)
}

/// Motion constants (design system §7): loops slow + linear; flips instant + settle;
/// destructive = 2 s hold with 2× drain-back; never bounce, never celebration.
enum PnMotion {
    static let radarPeriod: Double = 3.2
    static let blinkPeriod: Double = 1.4
    static let settle: Double = 0.12
    static let reveal: Double = 0.26          // the 240–300 ms ease-out band
    static let holdDuration: Double = 2.0
    static let drainRate: Double = 2.0        // drain-back speed relative to fill
}

private extension Color {
    init(_ hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}
```

- [ ] **Step 2: Write `client-ios/Polleneus/Theme/Type.swift`**

```swift
import SwiftUI

/// The two bundled families (ID4). Sizes are design-system §3 px taken as points 1:1.
///
/// IQ9 seam (rule-until-answered: "tokens built to allow either"): every size passes through
/// `points(_:)` and lands in `Font.custom(_:fixedSize:)`. If the Dynamic Type decision lands on
/// scaling, this file changes in exactly one place (`fixedSize:` → `size:relativeTo:`) and no
/// call site moves.
enum PnFont {

    enum Mono: String {
        case light = "MartianMono-StdLt"     // 300 — data numerals, SAS
        case regular = "MartianMono-StdRg"   // 400 — captions, key codes
        case medium = "MartianMono-StdMd"    // 500 — labels
        case bold = "MartianMono-StdBd"      // 700 — status words
    }

    enum Body: String {
        case regular = "Archivo-Regular"
        case medium = "Archivo-Medium"
        case semibold = "Archivo-SemiBold"
        case bold = "Archivo-Bold"
    }

    static func mono(_ size: CGFloat, _ weight: Mono = .regular) -> Font {
        .custom(weight.rawValue, fixedSize: points(size))
    }

    static func body(_ size: CGFloat, _ weight: Body = .regular) -> Font {
        .custom(weight.rawValue, fixedSize: points(size))
    }

    /// Letter-spacing in em, resolved to points for SwiftUI's `.tracking(_:)`.
    static func tracking(_ em: CGFloat, at size: CGFloat) -> CGFloat { size * em }

    private static func points(_ size: CGFloat) -> CGFloat { size }   // IQ9: fixed today
}
```

- [ ] **Step 3: Build (tokens compile; nothing uses them yet)**

Run (from `client-ios/`):
```bash
xcodebuild build -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 4: Commit**

```bash
git add client-ios/Polleneus/Theme/Tokens.swift client-ios/Polleneus/Theme/Type.swift
git commit -m "client-ios: I1b — Field Instrument tokens (colors, motion) + type with the IQ9 seam"
```

---

### Task 4: The contract — Swift port of `MeshController` (spec §5, verbatim semantics)

**Files:**
- Create: `client-ios/Polleneus/Mesh/MeshController.swift`

Port semantics, not code (ID3). Wording caution: the doc comments below deliberately say
"rejected automatically" — never the hyphenated short form (see the identity rule in the header).

- [ ] **Step 1: Write `client-ios/Polleneus/Mesh/MeshController.swift`**

```swift
import Foundation
import Observation

typealias ContactId = String
typealias MessageId = String
typealias PeerId = String
/// Display form "XXXX-XXXX-XXXX". No account semantics exist.
typealias KeyChunk = String

/// RELAYING = active, ≥1 nearby · LISTENING = active, alone (a working state, never an error) ·
/// PAUSED = only "the human chose off" · DEGRADED = the human wants the mesh on but the radio
/// path is unavailable (see `DegradedReason`); recovery is automatic.
enum MeshState: Equatable, Sendable { case relaying, listening, paused, degraded }

/// Names why the mesh is DEGRADED; nil in every other state.
enum DegradedReason: Equatable, Sendable {
    case bluetoothOff
    case permissionMissing
    /// PROPOSED — IQ3: maps 1:1 to `CBManagerState.unsupported` (the Simulator — the whole
    /// I1–I2 lab — has no radio). Until answered: appears only in scripted mock scenarios,
    /// UI copy stays neutral. If approved it is also raised against the shared contract.
    case bleUnsupported
}

enum TrustState: Equatable, Sendable { case pending, verified }

struct Contact: Equatable, Sendable, Identifiable {
    let id: ContactId
    let keyChunk: KeyChunk
    /// Local-only; nil until the human names them. Never serialized into any wire message.
    var alias: String?
    /// Post-quantum exchange marker (informational, not alarming).
    let pq: Bool
    let state: TrustState
    let verifiedAt: Date?
}

/// Sender identity exists ONLY as a cryptographic match against a paired key. No weaker
/// evidence (a claimed sender id, a matching alias) may ever produce `.verifiedContact`.
enum Sender: Equatable, Sendable {
    case verifiedContact(ContactId)
    case unproven
}

struct Message: Equatable, Sendable, Identifiable {
    let id: MessageId
    let sender: Sender
    let body: String
    let receivedAt: Date
    let fadesAt: Date
    /// PROPOSED — IQ10. Local fact for the unread marker; named to stay receipt-free:
    /// nothing leaves the device.
    var openedLocally: Bool
}

/// Device-local facts only; never network-derived claims.
enum LocalEvent: Equatable, Sendable {
    case relayed(at: Date, count: Int)
    case pickedUp(at: Date, count: Int)
    case faded(at: Date, count: Int)
}

enum PairingEvent: Equatable, Sendable {
    case peerFound(peerId: PeerId, keyChunk: KeyChunk)
    /// The display-grouped SAS — 6 decimal digits shown 3+3 (e.g. "417 902"), identical on
    /// both devices (spec-fix issue #70 pinned the shape).
    case sasReady(code: String)
    case verified(Contact)
    case rejected
    case failed(reason: String)
}

enum ReleaseResult: Equatable, Sendable {
    /// The honest post-send state: released, not delivered.
    case released(at: Date)
    case refused(reason: String)
}

/// MeshController — the single UI-facing boundary (kickoff spec §5): everything the UI shows
/// derives from this contract; anything not exposed here is invisible to the UI by construction.
///
/// NORMATIVE ABSENCE: there is no delivery or read concept anywhere in this contract. That
/// absence is load-bearing (design brief §4 — flooding makes receipts impossible; showing them
/// would be a lie). Adding any delivered/seen field requires amending the public spec first.
/// `pickedUp` is a local observed fact, never delivery proof.
///
/// Mapping law (ID2): Kotlin `StateFlow` → observable properties (conforming implementations
/// MUST be classes annotated `@Observable`); Kotlin `SharedFlow` → `AsyncStream` with fan-out
/// semantics — each access to an event-stream property returns a NEW, independent stream; the
/// implementation fans every event out to all live streams; no replay; events emitted with zero
/// live streams are dropped. All state reads and event deliveries occur on the main actor.
///
/// Deviation ledger #2: `send`/`panicWipe` are `async` — a platform-API deviation only;
/// semantics unchanged (fail-closed result, no delivery concept, wrap-key-first order).
@MainActor
protocol MeshController: AnyObject, Observable {

    // lifecycle — foreground sessions (IQ2): backgrounding suspends the transport without
    // changing the human's intent; on return the state recomputes, recovery is automatic
    func start()
    /// Intends radio-quiet. Until measured on hardware (I4/I5), UI copy makes NO stealth claim.
    func pause()
    func resume()

    var meshState: MeshState { get }
    var degradedReason: DegradedReason? { get }
    /// Radio fact. Copy law: "devices", never "people".
    var nearbyDevices: Int { get }
    /// Sealed messages held for others, relayed-blind ("carrying"). IQ5 rule: counts while
    /// the app is open, same as Android.
    var carryingCount: Int { get }
    var activity: AsyncStream<LocalEvent> { get }

    // identity
    var deviceKey: KeyChunk { get }

    // contacts & trust (SAS ceremony completed by humans; fail-closed everywhere)
    var contacts: [Contact] { get }
    /// OFF = inbound requests are rejected automatically, before the user ever sees them.
    func setPairingMode(on: Bool)
    /// PROPOSED — IQ10 (in the Kotlin interface, absent from kickoff §4; the pairing screen's
    /// toggle state needs it).
    var pairingMode: Bool { get }
    var pairing: AsyncStream<PairingEvent> { get }
    func beginExchange(peer: PeerId)
    func confirmSasMatch()
    /// Discards the exchanged keys; nothing about the attempt persists.
    func rejectSasMismatch()
    /// Local-only. Never serialized into any wire message.
    func setAlias(id: ContactId, alias: String)
    func forget(id: ContactId)

    // messages
    var inbox: [Message] { get }
    /// Fail-closed: refusing an unverified recipient is the contract's job, not just the UI's.
    func send(to: ContactId, body: Data, ttl: Duration) async -> ReleaseResult
    /// This device only.
    func wipeMyCopy(id: MessageId)
    /// Read from the contract, never hardcoded in UI (V5 pins 255; wire-protocol v1 owns it).
    var maxPlaintextBytes: Int { get }

    // panic
    /// Wrap-key-first deletion order is a contract guarantee; the UI owns the two-step
    /// ceremony and awaits completion before showing the wiped state.
    func panicWipe() async
}
```

- [ ] **Step 2: Build — expect PASS**

Run Task 3 Step 3's build command. Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
git add client-ios/Polleneus/Mesh/MeshController.swift
git commit -m "client-ios: I1b — MeshController Swift contract (spec §5 port; IQ3/IQ10 marked PROPOSED)"
```

---

### Task 5: MockMeshController — the permanent fixture (7 scenarios, fan-out streams) + tests

**Files:**
- Create: `client-ios/Polleneus/Mesh/MockMeshController.swift`
- Test: `client-ios/PolleneusTests/MeshContractTests.swift`
- Test: `client-ios/PolleneusTests/StreamFanOutTests.swift`
- Test: `client-ios/PolleneusTests/ObservationTests.swift`

- [ ] **Step 1: Write the failing tests — `client-ios/PolleneusTests/MeshContractTests.swift`**

```swift
import Foundation
import Testing
@testable import Polleneus

/// Awaits the first event from a stream, bounded — a hung stream fails the test, never CI.
func firstEvent<E: Sendable>(from stream: AsyncStream<E>, timeout: Double = 2) async -> E? {
    await withTaskGroup(of: E?.self) { group in
        group.addTask { await stream.first { _ in true } }
        group.addTask { try? await Task.sleep(for: .seconds(timeout)); return nil }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}

/// The mock is a permanent fixture (kickoff §3): these tests pin the contract's load-bearing
/// semantics — fail-closed send, the panic end-state, pairing outcomes, the pinned cap.
struct MeshContractTests {

    @MainActor @Test func startsListeningAndPausesToZero() {
        let c = MockMeshController()
        #expect(c.meshState == .paused)          // before start: the human hasn't chosen on
        c.start()
        #expect(c.meshState == .listening)       // scenario 1: alone is a working state
        c.pause()
        #expect(c.meshState == .paused)
        #expect(c.nearbyDevices == 0)
        c.resume()
        #expect(c.meshState == .listening)
    }

    @MainActor @Test func scriptedArcReachesTheBusyMesh() async {
        let c = MockMeshController(timeScale: 0.01)   // scenario 2, compressed for CI
        c.start()
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !(c.meshState == .relaying && c.nearbyDevices == 3) {
            if ContinuousClock.now > deadline {
                Issue.record("script never reached the busy mesh (state \(c.meshState), nearby \(c.nearbyDevices))")
                return
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(c.carryingCount > 0)
    }

    @MainActor @Test func sendIsFailClosedToUnverifiedAndUnknown() async {
        let c = MockMeshController()
        let toPending = await c.send(to: "c4", body: Data("hi".utf8), ttl: .seconds(3600))
        #expect(toPending == .refused(reason: "recipient is not verified — pairing comes first"))
        let toUnknown = await c.send(to: "nobody", body: Data("hi".utf8), ttl: .seconds(3600))
        #expect(toUnknown == .refused(reason: "recipient is not verified — pairing comes first"))
    }

    @MainActor @Test func sendEnforcesThePinnedCap() async {
        let c = MockMeshController()
        #expect(c.maxPlaintextBytes == 255)   // V5; wire-protocol v1 owns the real value
        let over = await c.send(to: "c1", body: Data(repeating: 0x61, count: 256), ttl: .seconds(3600))
        #expect(over == .refused(reason: "message is larger than the mesh can carry"))
        let atCap = await c.send(to: "c1", body: Data(repeating: 0x61, count: 255), ttl: .seconds(3600))
        guard case .released = atCap else {
            Issue.record("255 B to a verified contact must release, got \(atCap)")
            return
        }
    }

    @MainActor @Test func pairingHappyPathVerifiesTheContact() async {
        let c = MockMeshController()                  // scenario 3
        let events = c.pairing
        c.confirmSasMatch()
        let event = await firstEvent(from: events)
        guard case .verified(let contact) = event else {
            Issue.record("expected .verified, got \(String(describing: event))")
            return
        }
        #expect(contact.state == .verified)
        #expect(c.contacts.contains { $0.keyChunk == contact.keyChunk && $0.state == .verified })
    }

    @MainActor @Test func sasRejectEmitsRejectedAndPersistsNothing() async {
        let c = MockMeshController()                  // scenario 4
        let contactsBefore = c.contacts
        let events = c.pairing
        c.rejectSasMismatch()
        let event = await firstEvent(from: events)
        #expect(event == .rejected)
        #expect(c.contacts == contactsBefore)
    }

    @MainActor @Test func seededInboxCarriesTheBurstAndTheFadingMessage() {
        let c = MockMeshController()                  // scenarios 5 + 6 (seeded)
        #expect(c.inbox.count == 4)
        // TTL fade-out material: one message under an hour from fading (the urgent band)
        #expect(c.inbox.contains { $0.fadesAt.timeIntervalSinceNow < 3600 })
        // sender-auth honesty: both verified and unproven senders are represented
        #expect(c.inbox.contains { $0.sender == .unproven })
        #expect(c.inbox.contains { if case .verifiedContact = $0.sender { true } else { false } })
    }

    @MainActor @Test func aliasIsLocalAndForgetRemoves() {
        let c = MockMeshController()
        c.setAlias(id: "c4", alias: "Sam")
        #expect(c.contacts.first { $0.id == "c4" }?.alias == "Sam")
        c.forget(id: "c4")
        #expect(!c.contacts.contains { $0.id == "c4" })
    }

    @MainActor @Test func wipeMyCopyRemovesExactlyOneMessage() {
        let c = MockMeshController()
        let before = c.inbox.count
        c.wipeMyCopy(id: "m1")
        #expect(c.inbox.count == before - 1)
        #expect(!c.inbox.contains { $0.id == "m1" })
    }

    @MainActor @Test func panicWipePresentsNothingStored() async {
        let c = MockMeshController()                  // scenario 7
        c.start()
        await c.panicWipe()
        #expect(c.meshState == .paused)
        #expect(c.contacts.isEmpty)
        #expect(c.inbox.isEmpty)
        #expect(c.carryingCount == 0)
        #expect(c.deviceKey.isEmpty)                  // the NOTHING STORED end-state
    }

    @MainActor @Test func degradedPresetStatesTheTruth() {
        let c = MockMeshController(scenario: .degraded(.bleUnsupported))   // IQ3 rule: mock uses it
        c.start()
        #expect(c.meshState == .degraded)
        #expect(c.degradedReason == .bleUnsupported)
        c.pause()
        #expect(c.degradedReason == nil)              // nil in every non-degraded state
    }
}
```

- [ ] **Step 2: Write `client-ios/PolleneusTests/StreamFanOutTests.swift`**

```swift
import Foundation
import Testing
@testable import Polleneus

/// ID2's normative AsyncStream law: each access = a new independent stream; every event fans
/// out to all live streams; no replay — zero-subscriber events are dropped. (Deviation from the
/// Android MOCK, which replays 8 activity events; the spec is normative over the reference code.)
struct StreamFanOutTests {

    @MainActor @Test func everyAccessGetsAnIndependentStreamAndBothReceive() async {
        let c = MockMeshController()
        let first = c.pairing
        let second = c.pairing
        c.rejectSasMismatch()
        #expect(await firstEvent(from: first) == .rejected)
        #expect(await firstEvent(from: second) == .rejected)
    }

    @MainActor @Test func zeroSubscriberEventsAreDroppedNotReplayed() async {
        let c = MockMeshController()
        c.rejectSasMismatch()                          // no live streams — must vanish
        let stream = c.pairing
        c.confirmSasMatch()
        let event = await firstEvent(from: stream)
        guard case .verified = event else {
            Issue.record("expected .verified first — a replayed .rejected means replay leaked in (got \(String(describing: event)))")
            return
        }
    }
}
```

- [ ] **Step 3: Write `client-ios/PolleneusTests/ObservationTests.swift`**

```swift
import Foundation
import Testing
@testable import Polleneus

/// ID2 flagged this "expected-but-unconfirmed until the mock compiles against it": the
/// existential `any MeshController` does not self-conform to `Observable`, but observation
/// TRACKING must still fire through it — SwiftUI bodies read the contract type, not the class.
struct ObservationTests {

    @MainActor @Test func observationFiresThroughTheExistential() async {
        let controller: any MeshController = MockMeshController()
        await confirmation("meshState mutation observed through `any MeshController`") { observed in
            withObservationTracking {
                _ = controller.meshState
            } onChange: {
                observed()
            }
            controller.start()   // .paused → .listening fires the tracked willSet
        }
    }
}
```

- [ ] **Step 4: Run — expect FAIL (no `MockMeshController`)**

Run the standard test command. Expected: build failure naming `MockMeshController` — proceed.

- [ ] **Step 5: Write `client-ios/Polleneus/Mesh/MockMeshController.swift`**

```swift
import Foundation
import Observation

/// Which scripted world the mock wakes into. `.script` is the default seven-scenario arc;
/// the presets pin single states for previews and the screenshot review harness.
enum MockScenario: Equatable {
    case script
    case alone                          // holds LISTENING (scenario 1, pinned)
    case paused                         // holds the pre-start world for review
    case degraded(DegradedReason)       // IQ3 rule: the reason appears in scripted scenarios

    #if DEBUG
    /// Screenshot/review harness (debug builds only): PN_MOCK_SCENARIO ∈
    /// {alone, paused, degraded-bluetooth-off, degraded-permission, degraded-unsupported}.
    static func fromLaunchEnvironment() -> MockScenario {
        switch ProcessInfo.processInfo.environment["PN_MOCK_SCENARIO"] {
        case "alone": .alone
        case "paused": .paused
        case "degraded-bluetooth-off": .degraded(.bluetoothOff)
        case "degraded-permission": .degraded(.permissionMissing)
        case "degraded-unsupported": .degraded(.bleUnsupported)
        default: .script
        }
    }
    #endif
}

/// Permanent test fixture (kickoff §3), never scaffolding: scripts the design-system scenarios
/// so every screen can be exercised without radio. The seven scripted scenarios (kickoff §6, I1)
/// and where each lives:
///   1. alone           — start(): LISTENING, nothing nearby (first beat; pinned by `.alone`)
///   2. busy mesh       — the ambient script: 3 nearby, carrying rises/falls with events
///   3. pairing happy   — setPairingMode(on:) → peerFound → beginExchange → sasReady → confirm
///   4. SAS reject      — rejectSasMismatch() → .rejected; nothing persists
///   5. message burst   — the seeded 4-message inbox + pickedUp bursts in the ambient loop
///   6. TTL fade-out    — a seeded message 40 min from fading + faded events in the loop
///   7. panic           — panicWipe() → the NOTHING STORED end-state
///
/// Deviation vs the Android MOCK (ID3 — the spec wins over reference code): the Android mock
/// replays the last 8 activity events to late subscribers; kickoff ID2 pins fan-out AsyncStreams
/// with NO replay, so screens keep their own short logs. Also: the Android mock seeds contact c1
/// with the device's own key chunk — presumed unintended; c1 gets a distinct chunk here.
@MainActor
@Observable
final class MockMeshController: MeshController {

    private(set) var meshState: MeshState = .paused
    private(set) var degradedReason: DegradedReason?
    private(set) var nearbyDevices = 0
    private(set) var carryingCount = 0
    private(set) var deviceKey: KeyChunk = "K7QD-M2XV-94RA"
    private(set) var contacts: [Contact]
    private(set) var pairingMode = false          // PROPOSED — IQ10
    private(set) var inbox: [Message]
    /// V5 pins 255 UTF-8 bytes; wire-protocol v1 owns the real value — I3 binds it.
    private(set) var maxPlaintextBytes = 255

    var activity: AsyncStream<LocalEvent> {
        AsyncStream { continuation in
            let id = UUID()
            activitySinks[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor [weak self] in self?.activitySinks[id] = nil }
            }
        }
    }

    var pairing: AsyncStream<PairingEvent> {
        AsyncStream { continuation in
            let id = UUID()
            pairingSinks[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor [weak self] in self?.pairingSinks[id] = nil }
            }
        }
    }

    @ObservationIgnored private var activitySinks: [UUID: AsyncStream<LocalEvent>.Continuation] = [:]
    @ObservationIgnored private var pairingSinks: [UUID: AsyncStream<PairingEvent>.Continuation] = [:]
    @ObservationIgnored private var script: Task<Void, Never>?
    @ObservationIgnored private var running = false
    @ObservationIgnored private let scenario: MockScenario
    @ObservationIgnored private let timeScale: Double

    /// `timeScale` compresses the script's delays (tests run the arc in milliseconds).
    init(scenario: MockScenario = .script, timeScale: Double = 1) {
        self.scenario = scenario
        self.timeScale = timeScale
        let now = Date.now
        contacts = [
            Contact(id: "c1", keyChunk: "A2FP-9QLC-X1JN", alias: "Ash", pq: true,
                    state: .verified, verifiedAt: now.addingTimeInterval(-4 * 86_400)),
            Contact(id: "c2", keyChunk: "T8VN-4KQJ-77CD", alias: "Mira", pq: true,
                    state: .verified, verifiedAt: now.addingTimeInterval(-7 * 86_400)),
            Contact(id: "c3", keyChunk: "9WXR-PL2M-K3FA", alias: "Dr. Halim", pq: false,
                    state: .verified, verifiedAt: now.addingTimeInterval(-13 * 86_400)),
            Contact(id: "c4", keyChunk: "R4TN-88KV-2Q1P", alias: nil, pq: true,
                    state: .pending, verifiedAt: nil),
        ]
        inbox = [
            Message(id: "m1", sender: .verifiedContact("c1"),
                    body: "Generator running at the library basement — charge phones tonight.",
                    receivedAt: now.addingTimeInterval(-8 * 60),
                    fadesAt: now.addingTimeInterval(51 * 3_600), openedLocally: false),
            Message(id: "m2", sender: .verifiedContact("c2"),
                    body: "North entrance moved to 9. Pass it on in person, not over the mesh.",
                    receivedAt: now.addingTimeInterval(-17 * 60),
                    fadesAt: now.addingTimeInterval(40 * 60), openedLocally: false),
            Message(id: "m3", sender: .unproven,
                    body: "Water point at the school is confirmed open until morning.",
                    receivedAt: now.addingTimeInterval(-2 * 3_600),
                    fadesAt: now.addingTimeInterval(36 * 3_600), openedLocally: true),
            Message(id: "m4", sender: .verifiedContact("c1"),
                    body: "All good here. Lights out but everyone's calm. Save your battery.",
                    receivedAt: now.addingTimeInterval(-5 * 3_600),
                    fadesAt: now.addingTimeInterval(6 * 86_400), openedLocally: true),
        ]
    }

    // MARK: lifecycle

    func start() {
        guard !running else { return }
        running = true
        switch scenario {
        case .paused:
            meshState = .paused
        case .degraded(let reason):
            // The human wants the mesh on; the radio path is unavailable. The preset holds the
            // state for review — the real controller recovers automatically (contract).
            meshState = .degraded
            degradedReason = reason
        case .alone:
            meshState = .listening
        case .script:
            meshState = .listening
            script = Task { [weak self] in await self?.runScript() }
        }
    }

    func pause() {
        script?.cancel()
        script = nil
        running = false
        meshState = .paused
        degradedReason = nil
        nearbyDevices = 0
    }

    func resume() { start() }

    /// A phone that wakes alone, finds a small mesh, then carries for others (scenarios 1→2,
    /// with the burst/fade beats of 5 and 6 in the ambient loop). Mirrors the Android mock's arc.
    private func runScript() async {
        await wait(2_500)
        if Task.isCancelled { return }
        nearbyDevices = 1
        meshState = .relaying
        await wait(1_500)
        if Task.isCancelled { return }
        nearbyDevices = 3
        carryingCount = 9
        emit(.pickedUp(at: .now, count: 2))
        while !Task.isCancelled {
            await wait(6_000)
            if Task.isCancelled { return }
            carryingCount = min(carryingCount + 1, 14)
            emit(.relayed(at: .now, count: 1))
            await wait(9_000)
            if Task.isCancelled { return }
            emit(.pickedUp(at: .now, count: 2))
            await wait(12_000)
            if Task.isCancelled { return }
            carryingCount = max(carryingCount - 1, 0)
            emit(.faded(at: .now, count: 1))
        }
    }

    private func wait(_ ms: Double) async {
        try? await Task.sleep(for: .milliseconds(ms * timeScale))
    }

    private func emit(_ event: LocalEvent) {
        for sink in activitySinks.values { sink.yield(event) }
    }

    private func emitPairing(_ event: PairingEvent) {
        for sink in pairingSinks.values { sink.yield(event) }
    }

    // MARK: contacts & trust

    func setPairingMode(on: Bool) {
        pairingMode = on
        guard on else { return }
        Task { [weak self] in
            guard let self else { return }
            await self.wait(3_000)
            guard self.pairingMode, !Task.isCancelled else { return }
            self.emitPairing(.peerFound(peerId: "p1", keyChunk: "R4TN-88KV-2Q1P"))
        }
    }

    func beginExchange(peer: PeerId) {
        Task { [weak self] in
            guard let self else { return }
            await self.wait(1_200)
            if Task.isCancelled { return }
            // SAS: 6 decimal digits shown 3+3 (design system §5; spec-fix issue #70)
            self.emitPairing(.sasReady(code: "417 902"))
        }
    }

    func confirmSasMatch() {
        let contact = Contact(id: "c5", keyChunk: "R4TN-88KV-2Q1P", alias: nil, pq: true,
                              state: .verified, verifiedAt: .now)
        contacts = contacts.filter { $0.keyChunk != contact.keyChunk } + [contact]
        emitPairing(.verified(contact))
    }

    func rejectSasMismatch() {
        // Discards the exchanged keys; nothing about the attempt persists (contract).
        emitPairing(.rejected)
    }

    func setAlias(id: ContactId, alias: String) {
        contacts = contacts.map { contact in
            var updated = contact
            if updated.id == id { updated.alias = alias }
            return updated
        }
    }

    func forget(id: ContactId) {
        contacts.removeAll { $0.id == id }
    }

    // MARK: messages

    func send(to: ContactId, body: Data, ttl: Duration) async -> ReleaseResult {
        guard let recipient = contacts.first(where: { $0.id == to }),
              recipient.state == .verified else {
            return .refused(reason: "recipient is not verified — pairing comes first")
        }
        guard body.count <= maxPlaintextBytes else {
            return .refused(reason: "message is larger than the mesh can carry")
        }
        return .released(at: .now)
    }

    func wipeMyCopy(id: MessageId) {
        inbox.removeAll { $0.id == id }
    }

    // MARK: panic

    func panicWipe() async {
        // The real controller's guarantee is ORDER (wrap key first — I3/IQ4). The mock holds
        // no keys; it presents the completed end-state the UI awaits: NOTHING STORED.
        pause()
        contacts = []
        inbox = []
        carryingCount = 0
        deviceKey = ""
    }
}
```

- [ ] **Step 6: Run the full suite — expect PASS**

Run the standard test command. Expected: `** TEST SUCCEEDED **` — all of `MeshContractTests`,
`StreamFanOutTests`, `ObservationTests`, `FontTests`, `CopyLawTests`, `ScaffoldTests` green.
(`ObservationTests` failing here means the ID2 "expected-but-unconfirmed" answer is NO — stop,
record the finding, and switch Home to concrete-type injection with a spec-note; do not paper
over it.)

- [ ] **Step 7: Commit**

```bash
git add client-ios/Polleneus/Mesh/MockMeshController.swift client-ios/PolleneusTests/MeshContractTests.swift client-ios/PolleneusTests/StreamFanOutTests.swift client-ios/PolleneusTests/ObservationTests.swift
git commit -m "client-ios: I1b — MockMeshController (7 scenarios, fan-out streams, no replay) + contract/fan-out/observation tests"
```

---

### Task 6: Instrument components — text voice, faceplate, radar, hold

**Files:**
- Create: `client-ios/Polleneus/Components/Instrument.swift`
- Create: `client-ios/Polleneus/Components/Radar.swift`
- Create: `client-ios/Polleneus/Components/Hold.swift`

- [ ] **Step 1: Write `client-ios/Polleneus/Components/Instrument.swift`**

```swift
import SwiftUI

/* ============ the instrument text voice (design system §4/§6) ============ */

/// Uppercase mono label. `live` adds the blinking attention square.
struct TLabel: View {
    let text: String
    var color: Color = Pn.inkFaint
    var live = false

    var body: some View {
        HStack(spacing: 7) {
            if live { BlinkSquare(width: 6, height: 6) }
            Text(text.uppercased())
                .font(PnFont.mono(9, .medium))
                .tracking(PnFont.tracking(0.16, at: 9))
                .foregroundStyle(color)
        }
    }
}

/// The honest micro-caption — lowercase mono (design system §3/§6: "honest captions lowercase").
/// A surfaced number without one is a review defect. NOTE: renders text as authored; the Android
/// TFoot uppercases — divergence raised with the I1b PR, spec-side wording is normative here.
struct TFoot: View {
    let text: String
    var color: Color = Pn.inkGhost

    var body: some View {
        Text(text)
            .font(PnFont.mono(8.5))
            .tracking(PnFont.tracking(0.1, at: 8.5))
            .foregroundStyle(color)
            .lineSpacing(4)
    }
}

/// 21–23px mono 700 — the state the instrument is in, readable across a room.
struct StatusWord: View {
    let text: String
    var color: Color = Pn.ink
    var size: CGFloat = 23

    var body: some View {
        Text(text.uppercased())
            .font(PnFont.mono(size, .bold))
            .tracking(PnFont.tracking(0.03, at: size))
            .foregroundStyle(color)
    }
}

/// 30px light data numeral + unit + its honest caption (component law: label → datum → caption).
struct BigNum: View {
    let value: String
    let unit: String
    let caption: String
    var valueColor: Color = Pn.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(value)
                    .font(PnFont.mono(30, .light))
                    .foregroundStyle(valueColor)
                Text(unit.uppercased())
                    .font(PnFont.mono(10))
                    .tracking(PnFont.tracking(0.1, at: 10))
                    .foregroundStyle(Pn.inkFaint)
            }
            TFoot(caption)
        }
    }
}

/// Key codes, 4-4-4 ("K7QD-M2XV-94RA").
struct KeyCode: View {
    let text: String
    var color: Color = Pn.inkDim

    var body: some View {
        Text(text)
            .font(PnFont.mono(14.5))
            .tracking(PnFont.tracking(0.1, at: 14.5))
            .foregroundStyle(color)
    }
}

/* ============ faceplate grid (0 radius, 1px hairlines) ============ */

struct Faceplate<Content: View>: View {
    var borderColor: Color = Pn.line
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .border(borderColor, width: 1)
    }
}

struct HDivider: View {
    var color: Color = Pn.line
    var body: some View {
        Rectangle().fill(color).frame(height: 1)
    }
}

/* ============ shared motion: the 1.4s steps(1) blink ============ */

/// The attention square. Reduced motion (§7): blinks go solid — the marker stays, the
/// flicker goes; all information survives.
struct BlinkSquare: View {
    var width: CGFloat
    var height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        if reducedMotion {
            Rectangle().fill(Pn.accent).frame(width: width, height: height)
        } else {
            TimelineView(.periodic(from: .now, by: PnMotion.blinkPeriod / 2)) { context in
                let on = Int(context.date.timeIntervalSince1970 / (PnMotion.blinkPeriod / 2)) % 2 == 0
                Rectangle().fill(Pn.accent)
                    .frame(width: width, height: height)
                    .opacity(on ? 1 : 0.25)
            }
        }
    }
}

/* ============ caution hatching (panic strip) ============ */

struct Hatch: View {
    var lineColor: Color

    var body: some View {
        Canvas { graphics, size in
            let step: CGFloat = 10
            var x = -size.height
            while x < size.width {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                graphics.stroke(path, with: .color(lineColor), lineWidth: step / 2)
                x += step * 2
            }
        }
        .allowsHitTesting(false)
    }
}
```

- [ ] **Step 2: Write `client-ios/Polleneus/Components/Radar.swift`**

```swift
import SwiftUI

/// The liveness motif. Motion spec §7: telemetry loops are slow + linear (3.2s, three rings
/// staggered by a third of the period); they prove the machine is alive, never demand
/// attention. `sweeping=false` renders the paused/static instrument (single ghost ring).
/// Reduced motion: a static live ring + the node dots — liveness color survives, the sweep goes.
struct Radar: View {
    let nodes: Int
    let sweeping: Bool
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    // deterministic node placement (mirrors the design mockups and the Android component)
    private static let nodeSpots: [CGPoint] = [
        CGPoint(x: 0.64, y: 0.30), CGPoint(x: 0.22, y: 0.34), CGPoint(x: 0.60, y: 0.70),
        CGPoint(x: 0.36, y: 0.62), CGPoint(x: 0.72, y: 0.52),
    ]

    var body: some View {
        Group {
            if sweeping && !reducedMotion {
                TimelineView(.animation) { context in
                    dial(rings: Self.ringProgress(at: context.date))
                }
            } else {
                dial(rings: [])
            }
        }
        .accessibilityLabel(
            sweeping
                ? "Radar — \(nodes) \(nodes == 1 ? "device" : "devices") nearby"
                : "Radar — paused"
        )
    }

    private static func ringProgress(at date: Date) -> [Double] {
        let t = date.timeIntervalSinceReferenceDate
        let period = PnMotion.radarPeriod
        return [0, period / 3, 2 * period / 3].map {
            ((t + $0).truncatingRemainder(dividingBy: period)) / period
        }
    }

    private func dial(rings: [Double]) -> some View {
        Canvas { graphics, size in
            let radius = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)

            func circle(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }

            if rings.isEmpty {
                graphics.stroke(
                    circle(radius * 0.64),
                    with: .color(sweeping ? Pn.data.opacity(0.45) : Pn.lineStrong),
                    lineWidth: 1
                )
            } else {
                for progress in rings {
                    let scale = 0.12 + progress * 0.88
                    graphics.stroke(
                        circle(radius * scale),
                        with: .color(Pn.data.opacity(0.6 * (1 - progress))),
                        lineWidth: 1
                    )
                }
            }

            // core = this device
            graphics.fill(circle(3.5), with: .color(sweeping ? Pn.data : Pn.inkGhost))

            // nearby devices — radio facts, one dot each
            for spot in Self.nodeSpots.prefix(min(nodes, Self.nodeSpots.count)) {
                let dot = CGRect(x: spot.x * size.width - 2.5, y: spot.y * size.height - 2.5,
                                 width: 5, height: 5)
                graphics.fill(Path(ellipseIn: dot), with: .color(Pn.ink))
            }
        }
    }
}
```

- [ ] **Step 3: Write `client-ios/Polleneus/Components/Hold.swift`**

```swift
import SwiftUI

/// Destructive = hold (design system §4/§7): nothing destructive happens on a tap, anywhere.
/// The track fills linearly over 2s; releasing early drains it back at 2×. Completion = commit.
struct HoldToConfirm: View {
    let text: String
    let sub: String
    var onComplete: () -> Void

    @State private var pressing = false
    @State private var progress: Double = 0
    @State private var fired = false

    var body: some View {
        VStack(spacing: 0) {
            Text(text.uppercased())
                .font(PnFont.mono(12, .bold))
                .tracking(PnFont.tracking(0.15, at: 12))
                .foregroundStyle(Pn.dangerText)
            Spacer().frame(height: 6)
            Text(sub.uppercased())
                .font(PnFont.mono(8))
                .tracking(PnFont.tracking(0.12, at: 8))
                .foregroundStyle(Pn.inkFaint)
            Spacer().frame(height: 12)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Pn.danger.opacity(0.2))
                    Rectangle().fill(Pn.danger).frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .background(Hatch(lineColor: Pn.dangerDim))
        .border(Pn.danger.opacity(0.6), width: 1)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !fired { pressing = true } }
                .onEnded { _ in pressing = false }
        )
        .task(id: pressing) {
            guard pressing || progress > 0 else { return }
            var last = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let now = ContinuousClock.now
                let dt = (now - last) / .seconds(1)
                last = now
                if pressing {
                    progress = min(1, progress + dt / PnMotion.holdDuration)
                    if progress >= 1, !fired {
                        fired = true
                        onComplete()
                        return
                    }
                } else {
                    progress = max(0, progress - dt * PnMotion.drainRate / PnMotion.holdDuration)
                    if progress <= 0 { return }
                }
            }
        }
        // VoiceOver first pass: an explicit action counts as the completed hold. Same deliberate
        // a11y-vs-friction trade the Android client made (its X5 note): the ceremony's protection
        // is the TWO-step structure, not the motor difficulty of one hold. B1 revisits.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text) — \(sub)")
        .accessibilityAction(named: "Confirm") {
            if !fired {
                fired = true
                onComplete()
            }
        }
    }
}
```

- [ ] **Step 4: Build + full suite (components compile; copy-law gate scans their strings)**

Run the standard test command. Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add client-ios/Polleneus/Components
git commit -m "client-ios: I1b — instrument components (text voice, faceplate, blink, hatch, radar, hold-to-confirm)"
```

---

### Task 7: Home + app shell — the screen, wired to the mock

**Files:**
- Create: `client-ios/Polleneus/Home/HomeView.swift`
- Create: `client-ios/Polleneus/AppShell.swift`
- Modify: `client-ios/Polleneus/PolleneusApp.swift`
- Delete: `client-ios/Polleneus/ContentView.swift`
- Modify: `client-ios/PolleneusTests/ScaffoldTests.swift`

Home per design-system §5 (status word + radar; nearby/carrying tiles with captions; device key;
local-activity log; panic strip always present; zero-nearby = LISTENING styled as working) plus
the signed-off §7 iOS honesty addendum (the `WHILE CLOSED` standing tile, always present).
Deliberate I1b scoping, said out loud in the PR: no bottom nav and no settings glyph (both arrive
with their screens at I2 — a dead affordance would be a false one); the panic hold completes to a
no-op because step 2 of the ceremony (the confirm screen) is an I2 deliverable — nothing
destructive may ride a single gesture (§4). The paused tile reads one real device signal
(battery); the Simulator reports none, so the sentence is omitted rather than faked. No
Bluetooth-adapter read on iOS before I4 — radio truth arrives only via the contract's DEGRADED.

- [ ] **Step 1: Write `client-ios/Polleneus/Home/HomeView.swift`**

```swift
import SwiftUI

struct HomeView: View {
    let controller: any MeshController
    /// I1b: completing the panic hold intentionally goes nowhere — step 2 of the ceremony
    /// (the confirm screen) is an I2 deliverable; nothing destructive rides a single gesture.
    var onPanic: () -> Void = {}

    private struct LogEntry: Identifiable {
        let id = UUID()
        let event: LocalEvent
    }

    @State private var log: [LogEntry] = []
    @State private var batteryPercent: Int?

    var body: some View {
        let state = controller.meshState
        let paused = state == .paused
        let degraded = state == .degraded
        let inactive = paused || degraded   // mesh is not carrying/relaying either way

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                appRow
                mainFaceplate(state: state, paused: paused, degraded: degraded)
                Spacer().frame(height: 12)
                pauseStrip(paused: paused, degraded: degraded, inactive: inactive)
                Spacer().frame(height: 12)
                activityFaceplate
                Spacer().frame(height: 16)
                HoldToConfirm(
                    text: "▲ Panic wipe — hold 2s",
                    sub: "local erase only · other phones keep what they carry",
                    onComplete: onPanic
                )
                Spacer().frame(height: 8)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
        .task {
            for await event in controller.activity {
                log.insert(LogEntry(event: event), at: 0)
                if log.count > 3 { log.removeLast(log.count - 3) }
            }
        }
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            let level = UIDevice.current.batteryLevel
            batteryPercent = level >= 0 ? Int(level * 100) : nil
        }
    }

    // MARK: rows

    private var appRow: some View {
        HStack(spacing: 5) {
            Text("POLLENEUS")
                .font(PnFont.mono(13, .medium))
                .tracking(PnFont.tracking(0.14, at: 13))
                .foregroundStyle(Pn.ink)
            BlinkSquare(width: 8, height: 13)
            Spacer()
            // settings glyph arrives with the Settings screen (I2) — no dead affordances
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func mainFaceplate(state: MeshState, paused: Bool, degraded: Bool) -> some View {
        Faceplate(borderColor: paused ? Pn.accentDim : Pn.line) {
            // mesh tile
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 0) {
                    TLabel(paused ? "Mesh · Paused" : "Mesh · Relay",
                           color: paused ? Pn.accent : Pn.inkFaint, live: true)
                    Spacer()
                    StatusWord(statusText(state), color: (paused || degraded) ? Pn.accent : Pn.ink)
                    Spacer().frame(height: 8)
                    TFoot(footText(state), color: Pn.inkFaint)
                }
                .padding(.init(top: 14, leading: 14, bottom: 12, trailing: 14))

                Radar(
                    // DEGRADED = no radio: don't sweep or imply scanning (V3 honesty).
                    nodes: (paused || degraded) ? 0 : controller.nearbyDevices,
                    sweeping: !paused && !degraded
                )
                .frame(width: 112, height: 112)
                .padding(.top, 12)
                .padding(.trailing, 14)
            }
            .frame(height: 150)
            HDivider()

            // nearby / carrying
            HStack(spacing: 0) {
                BigNum(
                    value: paused ? "—" : "\(controller.nearbyDevices)",
                    unit: paused ? "" : "devices",
                    caption: nearbyCaption(paused: paused),
                    valueColor: paused ? Pn.inkGhost : Pn.ink
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                Rectangle().fill(Pn.line).frame(width: 1)
                BigNum(
                    value: "\(controller.carryingCount)",
                    unit: "sealed",
                    caption: carryingCaption(paused: paused)
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
            .fixedSize(horizontal: false, vertical: true)
            HDivider()

            // device key
            VStack(alignment: .leading, spacing: 8) {
                TLabel("Device key · no account")
                KeyCode(controller.deviceKey.isEmpty ? "— nothing stored —" : controller.deviceKey,
                        color: controller.deviceKey.isEmpty ? Pn.inkGhost : Pn.inkDim)
            }
            .padding(14)
            HDivider()

            // iOS standing tile (§7 addendum) — the foreground-only truth, always present
            VStack(alignment: .leading, spacing: 8) {
                TLabel("While closed")
                Text("relays nothing")
                    .font(PnFont.mono(14.5))
                    .tracking(PnFont.tracking(0.1, at: 14.5))
                    .foregroundStyle(Pn.ink)
                TFoot("relays nothing for others while the app is closed — your own messages and key stay on this phone")
            }
            .padding(14)

            // honest context tile: alone and paused are states the instrument explains,
            // never error-styles (design system §5)
            if paused {
                HDivider()
                pausedTile
            } else if !degraded && controller.nearbyDevices == 0 {
                HDivider()
                aloneTile
            }
        }
    }

    private func statusText(_ state: MeshState) -> String {
        switch state {
        case .relaying: "Relaying"
        case .listening: "Listening"
        case .paused: "Paused"
        case .degraded:
            switch controller.degradedReason {
            case .permissionMissing: "Permission needed"
            case .bleUnsupported: "Bluetooth unavailable"   // IQ3: neutral copy, Simulator truth
            default: "Bluetooth off"
            }
        }
    }

    private func footText(_ state: MeshState) -> String {
        switch state {
        case .relaying: "store·carry·forward / no servers"
        case .listening: "no servers to reach — only other phones"
        case .paused, .degraded: "not carrying · not receiving · not relaying"
        }
    }

    private func nearbyCaption(paused: Bool) -> String {
        if paused { return "not looking while paused" }
        if controller.nearbyDevices == 0 { return "the mesh starts with two" }
        return "varies as phones move"
    }

    private func carryingCaption(paused: Bool) -> String {
        if paused { return "held — not forwarded while paused" }
        if controller.carryingCount == 0 { return "you'll carry for others as they appear" }
        return "unreadable by this phone"
    }

    /// Zero-nearby is the app working, not failing. iOS-variant copy: no pocket promise —
    /// Android's alone tile says "it listens from your pocket", which would overclaim here.
    private var aloneTile: some View {
        VStack(alignment: .leading, spacing: 6) {
            TLabel("Nothing nearby right now")
            (Text("That's normal. The mesh starts with two — keep the app open near other phones and it joins the moment one appears. ")
                + Text("To send your first message, pair with someone in person.")
                    .font(PnFont.body(13, .semibold))
                    .foregroundStyle(Pn.ink))
                .font(PnFont.body(13))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
        }
        .padding(14)
    }

    /// Paused names its social cost (design system §5) and reads one REAL device signal —
    /// battery (the Simulator reports none; the sentence is omitted, never faked). No stealth
    /// claim anywhere (Q6 wording rule); no Bluetooth-adapter read before I4 — radio truth
    /// arrives only via the contract's DEGRADED.
    private var pausedTile: some View {
        let carrying = controller.carryingCount
        let held = carrying > 0
            ? ", and the \(carrying) you're holding \(carrying == 1 ? "waits" : "wait")"
            : ""
        return VStack(alignment: .leading, spacing: 6) {
            TLabel("What paused means")
            (Text("Messages for you can't arrive\(held). People counting on this phone as a relay lose it.")
                + Text(batteryPercent.map { " Good for saving battery — \($0)% left." } ?? "")
                    .font(PnFont.body(13, .semibold))
                    .foregroundStyle(Pn.ink))
                .font(PnFont.body(13))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
        }
        .padding(14)
    }

    private func pauseStrip(paused: Bool, degraded: Bool, inactive: Bool) -> some View {
        Button {
            if inactive { controller.resume() } else { controller.pause() }
        } label: {
            HStack(spacing: 10) {
                ZStack(alignment: inactive ? .leading : .trailing) {
                    Rectangle().strokeBorder(inactive ? Pn.inkGhost : Pn.data, lineWidth: 1)
                    Rectangle().fill(inactive ? Pn.inkGhost : Pn.data)
                        .frame(width: 12, height: 10)
                        .padding(2)
                }
                .frame(width: 30, height: 16)
                Text(stripText(paused: paused, degraded: degraded).uppercased())
                    .font(PnFont.mono(9.5))
                    .tracking(PnFont.tracking(0.14, at: 9.5))
                    .foregroundStyle(inactive ? Pn.accent : Pn.inkFaint)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .border(inactive ? Pn.accent.opacity(0.45) : Pn.line, width: 1)
        .accessibilityValue(paused ? "Mesh paused" : degraded ? "Mesh unavailable" : "Mesh active")
    }

    /// DEGRADED must never render as "Mesh active" (the radio is actually down) — it reads as
    /// an "off" toggle whose tap retries, distinct from the human-chosen PAUSED (V3 honesty).
    private func stripText(paused: Bool, degraded: Bool) -> String {
        if paused { return "Mesh paused — tap to resume" }
        if degraded { return "Mesh unavailable — tap to retry" }
        return "Mesh active — tap to pause"
    }

    private var activityFaceplate: some View {
        Faceplate {
            VStack(alignment: .leading, spacing: 8) {
                TLabel("Local activity")
                if log.isEmpty {
                    TFoot("nothing yet — events appear as the mesh works")
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(log) { entry in
                            logLine(entry.event)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
        }
    }

    private func logLine(_ event: LocalEvent) -> some View {
        let (at, text): (Date, String) = switch event {
        case .relayed(let at, let count):
            (at, "relayed \(count) sealed message\(count == 1 ? "" : "s") onward")
        case .pickedUp(let at, let count):
            (at, "picked up \(count) sealed message\(count == 1 ? "" : "s") nearby")
        case .faded(let at, let count):
            (at, "\(count) message\(count == 1 ? "" : "s") faded (lifetime over)")
        }
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(Self.hhmm(at))
                .font(PnFont.mono(8.5))
                .tracking(PnFont.tracking(0.08, at: 8.5))
                .foregroundStyle(Pn.inkDim)
            TFoot(text, color: Pn.inkFaint)
        }
        .padding(.vertical, 3)
    }

    /// 24h device-clock time (§6 formats) — computed, not DateFormatter (not Sendable under
    /// strict concurrency), and locale-independent by construction.
    private static func hhmm(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
```

- [ ] **Step 2: Write `client-ios/Polleneus/AppShell.swift`**

```swift
import SwiftUI

/// The root container: full-bleed instrument ground, Home as the only screen at I1b.
/// The I2 screens (inbox, contacts/pairing, settings, onboarding, panic ceremony) arrive with
/// their navigation — no dead tabs before then.
struct AppShell: View {
    let controller: any MeshController

    var body: some View {
        ZStack {
            Pn.bg.ignoresSafeArea()
            HomeView(controller: controller)
        }
        .preferredColorScheme(.dark)
    }
}
```

- [ ] **Step 3: Replace `client-ios/Polleneus/PolleneusApp.swift` and delete the placeholder**

```swift
import SwiftUI

@main
struct PolleneusApp: App {

    @State private var controller: MockMeshController

    init() {
        FontLoader.registerBundledFonts()
        #if DEBUG
        let scenario = MockScenario.fromLaunchEnvironment()
        #else
        let scenario = MockScenario.script
        #endif
        let mock = MockMeshController(scenario: scenario)
        // I1–I2 are mock-first: the transport is scripted, so it starts with the app. The
        // real gate (radio only past the onboarding honesty gate) arrives with I2's screens.
        mock.start()
        _controller = State(initialValue: mock)
    }

    var body: some Scene {
        WindowGroup {
            AppShell(controller: controller)
        }
    }
}
```

```bash
rm client-ios/Polleneus/ContentView.swift
```

- [ ] **Step 4: Update `client-ios/PolleneusTests/ScaffoldTests.swift`**

```swift
import Foundation
import Testing
@testable import Polleneus

struct ScaffoldTests {
    /// The scaffold's one load-bearing identity fact (kickoff ID6): the app builds as
    /// com.polleneus.client — the Android appId mirror — and the shell constructs against
    /// the contract type (not the concrete mock).
    @MainActor
    @Test func appShellConstructsUnderTheRightIdentity() {
        _ = AppShell(controller: MockMeshController())
        #expect(Bundle.main.bundleIdentifier == "com.polleneus.client")
    }
}
```

- [ ] **Step 5: Full suite + both gates — expect PASS**

```bash
xcodebuild test -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"
```
Expected: `** TEST SUCCEEDED **` (copy-law gate now scans real Home copy) and `exit=0`.

- [ ] **Step 6: Commit**

```bash
git add client-ios/Polleneus/Home/HomeView.swift client-ios/Polleneus/AppShell.swift client-ios/Polleneus/PolleneusApp.swift client-ios/PolleneusTests/ScaffoldTests.swift
git rm client-ios/Polleneus/ContentView.swift
git commit -m "client-ios: I1b — Home (design-system §5 + §7 WHILE CLOSED tile) and app shell against the mock"
```

---

### Task 8: Screenshot review pack (the I1 DoD's human gate) + copy-law bite re-check

- [ ] **Step 1: Capture the four Home states from the Simulator**

```bash
cd client-ios
xcrun simctl boot "iPhone 17 Pro" 2>/dev/null || true
xcodebuild build -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO -derivedDataPath build/dd
APP=build/dd/Build/Products/Debug-iphonesimulator/Polleneus.app
xcrun simctl install booted "$APP"
mkdir -p ../spike/i1b-screenshots
# busy mesh (default script; wait past the 4s arc)
xcrun simctl launch booted com.polleneus.client && sleep 8
xcrun simctl io booted screenshot ../spike/i1b-screenshots/home-relaying.png
xcrun simctl terminate booted com.polleneus.client
# alone / listening
SIMCTL_CHILD_PN_MOCK_SCENARIO=alone xcrun simctl launch booted com.polleneus.client && sleep 3
xcrun simctl io booted screenshot ../spike/i1b-screenshots/home-listening.png
xcrun simctl terminate booted com.polleneus.client
# paused
SIMCTL_CHILD_PN_MOCK_SCENARIO=paused xcrun simctl launch booted com.polleneus.client && sleep 3
xcrun simctl io booted screenshot ../spike/i1b-screenshots/home-paused.png
xcrun simctl terminate booted com.polleneus.client
# degraded (IQ3 preset — the Simulator's own truth)
SIMCTL_CHILD_PN_MOCK_SCENARIO=degraded-unsupported xcrun simctl launch booted com.polleneus.client && sleep 3
xcrun simctl io booted screenshot ../spike/i1b-screenshots/home-degraded.png
xcrun simctl terminate booted com.polleneus.client
```

Eyeball each capture against design-system §3–§5 before calling this step done (fonts actually
rendering as Martian Mono/Archivo — not a silent system-font fallback; triad colors; 0 radius;
captions present under every number). The pack stays in `spike/` (git-ignored) for the human's
side-by-side review — screenshots are not committed to the repo.

- [ ] **Step 2: Re-verify the copy-law gate BITES on the new surface**

Temporarily append to `HomeView.swift` (inside the struct):
```swift
private let bite = Text("messages are delivered invisibly")
```
Run the test suite → expect `** TEST FAILED **` naming HomeView.swift, the line, and both words.
Remove the line, re-run → `** TEST SUCCEEDED **`, and `git diff --stat` shows only intended files.

---

### Task 9: In-loop adversarial review (project law: runs before every PR)

- [ ] **Step 1: Dispatch two parallel reviewers over `git diff main...HEAD`** with lenses:
  (a) **spec fidelity** — contract exactness vs kickoff §5 (names, types, semantics, PROPOSED
  markers), ID2 mapping law (fan-out/no-replay actually implemented), ID4, IQ3/IQ5/IQ6/IQ9/IQ10
  rules-until-answered; (b) **design law + honesty** — tokens vs §3, component law §4 (captions
  under every number), Home vs §5, copy law §6 (banned words, iOS-variant truth, no overclaim in
  code comments or strings), motion §7 (reduced-motion coverage); (c) **identity hygiene beyond
  the grep** — font-binary provenance, no machine-specific strings, the standalone-username-word
  hazard; (d) **Swift 6 correctness** — actor isolation, stream lifecycle leaks, task
  cancellation, the hold gesture's edge cases.

- [ ] **Step 2: FIX-FIRST** — fix findings, re-run the full suite + both gates after every fix.
  Verify reviewer-suggested fixes empirically before adopting them (I1a precedent: one reviewer
  fix was itself wrong).

---

### Task 10: Plan doc → push → PR (merge is a HUMAN gate)

- [ ] **Step 1: Add this plan document**

```bash
git add docs/superpowers/plans/2026-07-03-client-ios-i1b-tokens-mock-home.md
git commit -m "docs: I1b implementation plan (client-ios tokens, fonts, mock, Home)"
```

- [ ] **Step 2: Push and open the PR (always --base main; identity via the wrapper)**

```bash
git push -u origin client-ios/i1b-tokens-mock-home
# then via the project's GitHub identity wrapper (mechanics live in the local runbook, never
# in this repo): pr create --base main --head client-ios/i1b-tokens-mock-home
#   title: "client-ios: I1b — tokens, fonts, MockMeshController, Home (closes the I1 ladder rung)"
#   body: iOS track; what's in vs deferred-to-I2; I1 DoD coverage (screenshot pack ready for the
#   human side-by-side — states: relaying/listening/paused/degraded); gates re-bite-verified;
#   deviations disclosed (no-replay vs Android mock, async send/panicWipe, lowercase TFoot
#   question, no BT-adapter read, alone-tile iOS copy, c1 key-chunk fix, settings glyph + nav
#   deferred to I2, panic hold no-op pending the I2 confirm screen); IQ3/IQ10 items marked
#   PROPOSED pending sign-off. Request: human screenshot review + merge.
```

- [ ] **Step 3: Watch CI to green; iterate if the macos-26 image disagrees**

Watch checks via the identity wrapper (`pr checks <PR#> --watch`). Expected: all jobs green.
Merging is a HUMAN gate — request it in the PR; do not self-merge.

---

## Execution notes (2026-07-03 — deltas from the plan as written)

Executed same-day, inline. Where the shipped files differ from the snippets above, the shipped
files are authoritative; deltas and why:

- **Adversarial review (Task 9) ran with two parallel reviewers → FIX-FIRST; all findings
  fixed before the PR** (no blockers; 5 MAJORs, several MINORs — all addressed):
  - *DEGRADED honesty leak (the V3 class):* Home showed "MESH · RELAY" + live-styled counts
    with working captions while the radio was down. Fixed: label "Mesh · No radio", em-dash
    datum, "not looking — no radio" / "held — not forwarded — no radio" captions, attention
    border — DEGRADED never renders as a working state anywhere on Home.
  - *Panic-hold cancellation hole:* the plan's `@State pressing` could be left stuck by a
    cancelled gesture (ScrollView steals the touch) and the fill loop would complete with no
    finger down — the Android `tryAwaitRelease()` property was lost in the port. Fixed with
    `@GestureState` (resets on end AND cancel). The hold also re-arms after the drain
    reaches zero (divergence from Android's permanent one-shot latch — raised as a shared
    question; I2's cancel-and-return path would trip a dead-but-alive-looking strip).
  - *Radar a11y label said "paused" for a degraded radio* — PAUSED is normative vocabulary
    ("the human chose off"). The label is now caller-supplied.
  - *Copy:* "it joins the moment one appears" (unmeasured instant-join promise) → "it joins
    when one appears"; the Android paused-tile battery sentence dropped entirely (a surfaced
    number without an honest caption is a §4 defect, and "good for saving battery" is
    unmeasured on this platform); "sealed message" restored in the faded log line.
  - *Type scale tokenized (ID4):* §3 scale + named Android-parity exceptions now live in
    `PnFont.Scale`; every call site routes through it. Whether the exceptions fold into the
    scale is a cross-team question raised with the PR.
  - *Mock:* `panicWipe()` now ends pairing mode and cancels the pending ceremony tasks (a
    scheduled `peerFound` must not surface after NOTHING STORED); the pending-intro task is
    stored and cancelled on mode-off — both beneficial divergences from the Android mock,
    raised with the PR. Tests added: activity-stream fan-out (the law is per property),
    panic-ends-pairing.
  - *Hygiene gate:* the name-scoped `.ttf` exemption is now content-pinned — an in-gate
    SHA-256 manifest (mirroring FONTS.md) fails closed on any added, renamed, or tampered
    font binary. Bite-verified in both directions.
  - *Smaller:* 120 ms color settle applied to Home's state flips (§7 "instant swap +
    settle"; `PnMotion.settle` is no longer a dead token); `FontLoader` checks the CFError
    domain, not just code 105; `mock.start()` moved out of `App.init` onto the shell's
    `.task` (no side effects in `State(initialValue:)`); scripted-arc test pauses its mock.
- **The runtime identity gate bit during the fixes** — a new comment's hyphenated compound
  word contained this machine's username as a standalone word token. Reworded ("resets
  itself"); the gate stays strict. (The standing IOS-LAB hazard, confirmed live.)
- Components gained explicit unlabeled-first-argument initializers (`TLabel("…")` call
  style, Android parity) — cosmetic delta from the plan snippets.
- The ID2 "expected-but-unconfirmed" item is **CONFIRMED YES**: observation tracking fires
  through `any MeshController` (ObservationTests) — protocol-typed injection is safe.
- Transient-state gotcha: running the hygiene gate between `rm` of a tracked file and the
  commit fails on the ghost index entry — settle the index first, then gate.

## Deferred to I2 (tracked, not forgotten)

All remaining screens (inbox/detail/compose/released, pairing ceremony 3 acts + reject, panic
two-step + post-wipe, onboarding + honesty gate, what-this-protects iOS variant, settings) ·
bottom nav + settings glyph · north-star test tightened to exactly-once · §7-addendum copy-law
allowlist entries land with their screens · IQ6 "Secure Enclave" collision decision at I2 copy
review · reduced-motion full audit (I2 DoD) · Dynamic Type decision (IQ9) applied at I5.
