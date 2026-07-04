import Foundation
import Testing
@testable import Polleneus

struct ScaffoldTests {
    /// The scaffold's one load-bearing identity fact (kickoff ID6): the app builds as
    /// com.polleneus.client — the Android appId mirror — and the shell constructs against
    /// the contract type (not the concrete mock).
    @MainActor
    @Test func appShellConstructsUnderTheRightIdentity() {
        let prefs = Prefs(defaults: UserDefaults(suiteName: "scaffold-\(UUID().uuidString)")!)
        _ = AppShell(controller: MockMeshController(), prefs: prefs)
        #expect(Bundle.main.bundleIdentifier == "com.polleneus.client")
    }
}
