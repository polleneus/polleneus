import Foundation
import Observation

/// Which scripted world the mock wakes into. `.script` is the default seven-scenario arc;
/// the presets pin single states for previews and the screenshot review harness.
enum MockScenario: Equatable {
    case script
    case alone                          // holds LISTENING (scenario 1, pinned)
    case paused                         // holds the pre-start world for review
    case degraded(DegradedReason)       // IQ3 rule: the reason appears in scripted scenarios
    case fresh                          // first-run world: identity minted, nothing else yet

    #if DEBUG
    /// Screenshot/review harness (debug builds only): PN_MOCK_SCENARIO ∈
    /// {alone, paused, fresh, degraded-bluetooth-off, degraded-permission, degraded-unsupported}.
    static func fromLaunchEnvironment() -> MockScenario {
        switch ProcessInfo.processInfo.environment["PN_MOCK_SCENARIO"] {
        case "alone": .alone
        case "paused": .paused
        case "fresh": .fresh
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
    private(set) var pairingMode = false          // RATIFIED — CT-7/IQ10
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
    @ObservationIgnored private var pairingIntro: Task<Void, Never>?
    @ObservationIgnored private var exchange: Task<Void, Never>?
    @ObservationIgnored private var running = false
    @ObservationIgnored private let scenario: MockScenario
    @ObservationIgnored private let timeScale: Double

    /// `timeScale` compresses the script's delays (tests run the arc in milliseconds).
    init(scenario: MockScenario = .script, timeScale: Double = 1) {
        self.scenario = scenario
        self.timeScale = timeScale
        if scenario == .fresh {
            // first-run world: the device key exists (identity is minted before the gate);
            // no contacts, no messages — NOTHING STORED remains panic's state alone
            contacts = []
            inbox = []
            return
        }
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
        // Re-mint identity after a wipe: panic zeroes the key, and "start fresh" re-onboards —
        // the identity step's "this phone just made its own key" must show a real key. The real
        // I3 controller mints in a keystore before the gate (Android's `ensureIdentity`); the
        // mock does it here (a fixed fresh key keeps the review path deterministic).
        if deviceKey.isEmpty { deviceKey = "F3RS-H0PK-8NQ2" }
        switch scenario {
        case .paused:
            meshState = .paused
        case .degraded(let reason):
            // The human wants the mesh on; the radio path is unavailable. The preset holds the
            // state for review — the real controller recovers automatically (contract).
            meshState = .degraded
            degradedReason = reason
        case .alone, .fresh:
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

    // BOTH pending-ceremony tasks (intro and exchange) are cancelled on mode-off and on panic,
    // and both re-check pairingMode before emitting — an event scheduled while pairing was on
    // must never surface after it is off ("OFF = rejected automatically, before surfacing").
    // The Android mock lacks this cancellation (its delayed events survive
    // setPairingMode(false)) — a beneficial divergence, raised with the PR.
    func setPairingMode(on: Bool) {
        pairingMode = on
        pairingIntro?.cancel()
        pairingIntro = nil
        exchange?.cancel()
        exchange = nil
        guard on else { return }
        pairingIntro = Task { [weak self] in
            guard let self else { return }
            await self.wait(3_000)
            guard self.pairingMode, !Task.isCancelled else { return }
            self.emitPairing(.peerFound(peerId: "p1", keyChunk: "R4TN-88KV-2Q1P"))
        }
    }

    func beginExchange(peer: PeerId) {
        exchange?.cancel()
        exchange = Task { [weak self] in
            guard let self else { return }
            await self.wait(1_200)
            guard self.pairingMode, !Task.isCancelled else { return }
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
        // Pairing mode ends with the wipe: a pending ceremony surfacing after "nothing stored"
        // would be a lie (whether the REAL contract must also pin this is a shared-contract
        // question raised with the PR).
        setPairingMode(on: false)
        exchange?.cancel()
        exchange = nil
        pause()
        contacts = []
        inbox = []
        carryingCount = 0
        deviceKey = ""
    }
}
