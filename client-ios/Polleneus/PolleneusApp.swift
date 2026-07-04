import SwiftUI

@main
struct PolleneusApp: App {

    @State private var controller: MockMeshController
    private let prefs = Prefs()

    init() {
        FontLoader.registerBundledFonts()
        #if DEBUG
        let scenario = MockScenario.fromLaunchEnvironment()
        #else
        let scenario = MockScenario.script
        #endif
        // start() lives on the shell (past the onboarding gate, or on the tabs' .task):
        // State(initialValue:) is only honored on first App instantiation, and a
        // side-effectful init would start-and-discard a second mock on any re-init.
        _controller = State(initialValue: MockMeshController(scenario: scenario))
    }

    var body: some Scene {
        WindowGroup {
            AppShell(controller: controller, prefs: prefs)
        }
    }
}
