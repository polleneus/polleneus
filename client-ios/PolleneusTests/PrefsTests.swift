import Foundation
import Testing
@testable import Polleneus

struct PrefsTests {

    /// Isolated UserDefaults per test — never touch the real suite.
    private func freshPrefs() -> Prefs {
        let suite = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        return Prefs(defaults: suite)
    }

    @Test func onboardedDefaultsFalseAndPersists() {
        let p = freshPrefs()
        #expect(p.onboarded == false)
        p.onboarded = true
        #expect(p.onboarded == true)
    }

    @Test func defaultTtlIndexDefaultsToTwoAndClampsOnRead() {
        let p = freshPrefs()
        #expect(p.defaultTtlIndex == 2)               // 2 days (Ttl.defaultIndex)
        p.defaultTtlIndex = 0
        #expect(p.defaultTtlIndex == 0)
        p.defaultTtlIndex = 99                          // out of range → clamped to a valid choice
        #expect(Ttl.choices.indices.contains(p.defaultTtlIndex))
    }

    @Test func panicResetClearsEverything() {
        let p = freshPrefs()
        p.onboarded = true
        p.defaultTtlIndex = 3
        p.reset()
        #expect(p.onboarded == false)
        #expect(p.defaultTtlIndex == 2)
    }
}
