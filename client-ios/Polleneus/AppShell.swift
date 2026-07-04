import SwiftUI

/// The root container: full-bleed instrument ground, Home as the only screen at I1b.
/// The I2 screens (inbox, contacts/pairing, settings, onboarding, panic ceremony) arrive with
/// their navigation — no dead tabs before then.
struct AppShell: View {
    let controller: any MeshController

    var body: some View {
        ZStack {
            Pn.bg.ignoresSafeArea()
            HomeView(controller: controller)
        }
        .preferredColorScheme(.dark)
        // I1–I2 are mock-first: the scripted transport starts with the shell (idempotent —
        // the mock guards re-entry). The real gate (radio only past the onboarding honesty
        // gate) arrives with I2's screens and replaces this.
        .task { controller.start() }
    }
}
