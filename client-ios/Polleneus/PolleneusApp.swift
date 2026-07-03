import SwiftUI

@main
struct PolleneusApp: App {

    @State private var controller: MockMeshController

    init() {
        FontLoader.registerBundledFonts()
        #if DEBUG
        let scenario = MockScenario.fromLaunchEnvironment()
        #else
        let scenario = MockScenario.script
        #endif
        let mock = MockMeshController(scenario: scenario)
        // I1–I2 are mock-first: the transport is scripted, so it starts with the app. The
        // real gate (radio only past the onboarding honesty gate) arrives with I2's screens.
        mock.start()
        _controller = State(initialValue: mock)
    }

    var body: some Scene {
        WindowGroup {
            AppShell(controller: controller)
        }
    }
}
