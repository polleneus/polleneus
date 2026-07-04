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
        // start() lives on the shell's .task, not here: State(initialValue:) is only honored
        // on first App instantiation, and a side-effectful init would start-and-discard a
        // second mock if SwiftUI ever re-inits the struct.
        _controller = State(initialValue: MockMeshController(scenario: scenario))
    }

    var body: some Scene {
        WindowGroup {
            AppShell(controller: controller)
        }
    }
}
