import SwiftUI

/// Root shell: full-bleed instrument ground + the tab rail (Mesh · Messages · Contacts).
enum Tab: String, CaseIterable {
    case mesh = "Mesh"
    case messages = "Messages"
    case contacts = "Contacts"
}

private enum Overlay: Equatable {
    case none, settings, honesty, panic
}

struct AppShell: View {
    let controller: any MeshController
    let prefs: Prefs

    @State private var onboarded: Bool
    @State private var wiped = false
    @State private var overlay: Overlay = .none
    @State private var tab: Tab = .mesh
    @State private var pairingOpen = false
    @State private var composeOpen = false

    init(controller: any MeshController, prefs: Prefs) {
        self.controller = controller
        self.prefs = prefs
        #if DEBUG
        // DEBUG defaults to "already onboarded" so review/screenshots land on the tabs;
        // PN_ONBOARD=show forces the first-run flow. Release always honors the real flag.
        let forceOnboard = ProcessInfo.processInfo.environment["PN_ONBOARD"] == "show"
        _onboarded = State(initialValue: !forceOnboard)
        switch ProcessInfo.processInfo.environment["PN_UI"] {
        case "settings": _overlay = State(initialValue: .settings)
        case "honesty": _overlay = State(initialValue: .honesty)
        case "panic": _overlay = State(initialValue: .panic)
        case "postwipe": _wiped = State(initialValue: true)
        case "contacts", "contact-detail": _tab = State(initialValue: .contacts)
        case "pairing":
            _tab = State(initialValue: .contacts); _pairingOpen = State(initialValue: true)
        case "messages", "message-detail": _tab = State(initialValue: .messages)
        case "compose":
            _tab = State(initialValue: .messages); _composeOpen = State(initialValue: true)
        default: break
        }
        #else
        _onboarded = State(initialValue: prefs.onboarded)
        #endif
    }

    var body: some View {
        ZStack {
            Pn.bg.ignoresSafeArea()
            content
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var content: some View {
        if wiped {
            PostWipeScreen(onStartFresh: { wiped = false; onboarded = false })
        } else if !onboarded {
            OnboardingFlow(controller: controller) {
                prefs.onboarded = true
                onboarded = true
                controller.start()                  // the transport comes up only past the gate
            }
        } else {
            switch overlay {
            case .panic:
                PanicConfirmScreen(controller: controller,
                                   onCancel: { overlay = .none },
                                   onWiped: { prefs.reset(); overlay = .none; onboarded = false; wiped = true })
            case .settings:
                SettingsScreen(controller: controller, prefs: prefs,
                               onBack: { overlay = .none },
                               onOpenHonesty: { overlay = .honesty },
                               onStartOver: { overlay = .panic })
            case .honesty:
                WhatThisProtectsScreen(onBack: { overlay = .settings })
            case .none:
                tabs.task { controller.start() }     // idempotent; the onboarded path already started it
            }
        }
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    switch tab {
                    case .mesh:
                        HomeView(controller: controller,
                                 onOpenSettings: { overlay = .settings },
                                 onPanic: { overlay = .panic })
                    case .messages:
                        if composeOpen {
                            ComposeScreen(controller: controller, prefs: prefs) { composeOpen = false }
                        } else {
                            MessagesScreen(controller: controller)
                        }
                    case .contacts:
                        if pairingOpen {
                            PairingScreen(controller: controller) { pairingOpen = false }
                        } else {
                            ContactsScreen(controller: controller, onOpenPairing: { pairingOpen = true })
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if tab == .messages && !composeOpen {
                    composeFab
                }
            }
            bottomNav
        }
    }

    private var composeFab: some View {
        Button { composeOpen = true } label: {
            ZStack {
                Rectangle().fill(Pn.data)
                Canvas { graphics, size in
                    let s = min(size.width, size.height)
                    var p = Path()
                    p.move(to: CGPoint(x: s / 2, y: s * 0.2)); p.addLine(to: CGPoint(x: s / 2, y: s * 0.8))
                    p.move(to: CGPoint(x: s * 0.2, y: s / 2)); p.addLine(to: CGPoint(x: s * 0.8, y: s / 2))
                    graphics.stroke(p, with: .color(Pn.bg), lineWidth: s * 0.09)
                }
                .frame(width: 22, height: 22)
            }
            .frame(width: 52, height: 52)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Compose a sealed message")
        .padding(20)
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
                        if t != .messages { composeOpen = false }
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
            case .messages:
                var p = Path()
                p.addRect(CGRect(x: s * 0.14, y: s * 0.23, width: s * 0.72, height: s * 0.54))
                p.move(to: CGPoint(x: s * 0.14, y: s * 0.32))
                p.addLine(to: CGPoint(x: s * 0.5, y: s * 0.57))
                p.addLine(to: CGPoint(x: s * 0.86, y: s * 0.32))
                graphics.stroke(p, with: .color(tint), lineWidth: line)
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
