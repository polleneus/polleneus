import SwiftUI

/// Root shell: full-bleed instrument ground + the tab rail. Two tabs at I2a — MESSAGES
/// arrives with I2b (no dead affordances; a tab that opens nothing would be one).
enum Tab: String, CaseIterable {
    case mesh = "Mesh"
    case contacts = "Contacts"
}

struct AppShell: View {
    let controller: any MeshController

    @State private var tab: Tab = .mesh
    @State private var pairingOpen = false

    init(controller: any MeshController) {
        self.controller = controller
        #if DEBUG
        // Screenshot/review harness: PN_UI ∈ {contacts, pairing} opens there at launch.
        switch ProcessInfo.processInfo.environment["PN_UI"] {
        case "contacts":
            _tab = State(initialValue: .contacts)
        case "pairing":
            _tab = State(initialValue: .contacts)
            _pairingOpen = State(initialValue: true)
        default:
            break
        }
        #endif
    }

    var body: some View {
        ZStack {
            Pn.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                Group {
                    switch tab {
                    case .mesh:
                        HomeView(controller: controller)
                    case .contacts:
                        if pairingOpen {
                            PairingScreen(controller: controller) { pairingOpen = false }
                        } else {
                            ContactsScreen(controller: controller) { pairingOpen = true }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomNav
            }
        }
        .preferredColorScheme(.dark)
        // I1–I2 are mock-first: the scripted transport starts with the shell (idempotent —
        // the mock guards re-entry). The real gate (radio only past the onboarding honesty
        // gate) arrives with I2c's screens and replaces this.
        .task { controller.start() }
    }

    private var bottomNav: some View {
        VStack(spacing: 0) {
            HDivider()
            HStack {
                ForEach(Tab.allCases, id: \.self) { t in
                    let active = t == tab
                    Button {
                        tab = t
                        if t != .contacts { pairingOpen = false }
                    } label: {
                        VStack(spacing: 5) {
                            NavGlyph(tab: t, tint: active ? Pn.accent : Pn.inkGhost)
                            Text(t.rawValue.uppercased())
                                .font(PnFont.mono(PnFont.Scale.foot))
                                .tracking(PnFont.tracking(0.12, at: PnFont.Scale.foot))
                                .foregroundStyle(active ? Pn.ink : Pn.inkGhost)
                        }
                        .padding(.horizontal, 18)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? [.isSelected] : [])
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 10)
        }
    }
}

private struct NavGlyph: View {
    let tab: Tab
    let tint: Color

    var body: some View {
        Canvas { graphics, size in
            let s = min(size.width, size.height)
            let line = s * 0.068
            switch tab {
            case .mesh:
                let top = CGPoint(x: s * 0.5, y: s * 0.23)
                let left = CGPoint(x: s * 0.23, y: s * 0.73)
                let right = CGPoint(x: s * 0.77, y: s * 0.73)
                var p = Path()
                p.move(to: top); p.addLine(to: left)
                p.move(to: top); p.addLine(to: right)
                p.move(to: left); p.addLine(to: right)
                graphics.stroke(p, with: .color(tint), lineWidth: line)
                for c in [top, left, right] {
                    graphics.fill(
                        Path(ellipseIn: CGRect(x: c.x - s * 0.11, y: c.y - s * 0.11,
                                               width: s * 0.22, height: s * 0.22)),
                        with: .color(tint)
                    )
                }
            case .contacts:
                var p = Path()
                p.addEllipse(in: CGRect(x: s * 0.22, y: s * 0.22, width: s * 0.28, height: s * 0.28))
                p.move(to: CGPoint(x: s * 0.11, y: s * 0.82))
                p.addCurve(to: CGPoint(x: s * 0.61, y: s * 0.82),
                           control1: CGPoint(x: s * 0.16, y: s * 0.6),
                           control2: CGPoint(x: s * 0.56, y: s * 0.6))
                p.addEllipse(in: CGRect(x: s * 0.59, y: s * 0.3, width: s * 0.22, height: s * 0.22))
                p.move(to: CGPoint(x: s * 0.68, y: s * 0.62))
                p.addCurve(to: CGPoint(x: s * 0.9, y: s * 0.82),
                           control1: CGPoint(x: s * 0.8, y: s * 0.64),
                           control2: CGPoint(x: s * 0.88, y: s * 0.72))
                graphics.stroke(p, with: .color(tint), lineWidth: line)
            }
        }
        .frame(width: 22, height: 22)
    }
}
