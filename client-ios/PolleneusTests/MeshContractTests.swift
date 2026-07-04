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
        defer { c.pause() }                           // cancel the script; don't leak the loop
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

    @MainActor @Test func panicWipeEndsPairingModeAndCancelsThePendingCeremony() async {
        let c = MockMeshController(timeScale: 0.01)
        let events = c.pairing
        c.setPairingMode(on: true)                    // schedules peerFound (~30 ms compressed)
        await c.panicWipe()
        #expect(!c.pairingMode)
        let event = await firstEvent(from: events, timeout: 0.5)
        #expect(event == nil, "a ceremony event surfaced after NOTHING STORED: \(String(describing: event))")
    }

    @MainActor @Test func pairingModeOffCancelsAnInFlightExchange() async {
        let c = MockMeshController(timeScale: 0.01)
        c.setPairingMode(on: true)
        c.beginExchange(peer: "p1")          // sasReady scheduled (~12 ms compressed)
        let stream = c.pairing               // subscribed BEFORE mode-off: catches any late emit
        c.setPairingMode(on: false)          // leaving the screen
        let event = await firstEvent(from: stream, timeout: 0.5)
        #expect(event == nil, "an exchange event surfaced after pairing mode went off: \(String(describing: event))")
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
