import Foundation
import Testing
@testable import Polleneus

/// ID2 flagged this "expected-but-unconfirmed until the mock compiles against it": the
/// existential `any MeshController` does not self-conform to `Observable`, but observation
/// TRACKING must still fire through it — SwiftUI bodies read the contract type, not the class.
struct ObservationTests {

    @MainActor @Test func observationFiresThroughTheExistential() async {
        let controller: any MeshController = MockMeshController()
        await confirmation("meshState mutation observed through `any MeshController`") { observed in
            withObservationTracking {
                _ = controller.meshState
            } onChange: {
                observed()
            }
            controller.start()   // .paused → .listening fires the tracked willSet
        }
    }
}
