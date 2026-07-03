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
    }
}
