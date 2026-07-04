import Foundation
import Testing
@testable import Polleneus

struct OnboardingGateTests {

    @MainActor @Test func freshPrefsRoutesToOnboardingAndStaysUntilDone() {
        let prefs = Prefs(defaults: UserDefaults(suiteName: "gate-\(UUID().uuidString)")!)
        #expect(prefs.onboarded == false)          // fresh → the gate shows onboarding
        prefs.onboarded = true
        #expect(prefs.onboarded == true)           // past the gate → tabs
    }

    @MainActor @Test func panicResetReturnsToOnboarding() {
        let prefs = Prefs(defaults: UserDefaults(suiteName: "gate-\(UUID().uuidString)")!)
        prefs.onboarded = true
        prefs.reset()                               // post-wipe factory-fresh
        #expect(prefs.onboarded == false)           // next launch re-onboards
    }
}
