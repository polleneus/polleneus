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
