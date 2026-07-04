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
            // Only a ceremony that has actually found a peer may reach the SAS compare —
            // defense in depth against a stale exchange event reaching a fresh ceremony.
            // (Divergence from the Android reducer, which maps sasReady unconditionally;
            // raised with the PR.)
            guard case .found = stage else { break }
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
