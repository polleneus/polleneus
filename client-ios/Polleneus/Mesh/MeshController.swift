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
    /// Local fact for the unread marker; named to stay receipt-free: nothing leaves the
    /// device. (RATIFIED — CT-7/IQ10, kickoff §4 amended 2026-07-04.)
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
    /// The pairing screen's toggle state (RATIFIED — CT-7/IQ10, kickoff §4 amended 2026-07-04).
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
