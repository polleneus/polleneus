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

    @Test func sasReadyBeforeAnyPeerFoundIsIgnored() {
        // defense in depth: a stale exchange event must not open the SAS compare on a
        // ceremony that never found a peer (see the mock's cancellation guarantees too)
        var c = PairingCeremony()
        c.handle(.sasReady(code: "417 902"))
        #expect(c.stage == .searching)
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
