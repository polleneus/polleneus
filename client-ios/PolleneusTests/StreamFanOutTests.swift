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

    @MainActor @Test func activityStreamFansOutToo() async {
        // The law is per event-stream property — proving it on `pairing` alone would let a
        // future refactor of `activity` drift. The compressed script's first beat is the
        // pickedUp burst (~40 ms at this time scale).
        let c = MockMeshController(timeScale: 0.01)
        let first = c.activity
        let second = c.activity
        c.start()
        defer { c.pause() }
        let e1 = await firstEvent(from: first)
        let e2 = await firstEvent(from: second)
        #expect(e1 != nil)
        #expect(e2 != nil)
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
