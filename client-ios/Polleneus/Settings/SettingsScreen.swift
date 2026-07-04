import SwiftUI

/// Short by design (design system §5); the absences are decisions. iOS drops the Android
/// battery + discreet-notification rows — neither surface exists here (deviation ledger #1).
/// What remains changes something real: the send default, the honesty screen, the identity, and
/// the panic path.
struct SettingsScreen: View {
    let controller: any MeshController
    let prefs: Prefs
    var onBack: () -> Void
    var onOpenHonesty: () -> Void
    var onStartOver: () -> Void

    @State private var ttlIndex: Int

    init(controller: any MeshController, prefs: Prefs,
         onBack: @escaping () -> Void, onOpenHonesty: @escaping () -> Void, onStartOver: @escaping () -> Void) {
        self.controller = controller
        self.prefs = prefs
        self.onBack = onBack
        self.onOpenHonesty = onOpenHonesty
        self.onStartOver = onStartOver
        _ttlIndex = State(initialValue: prefs.defaultTtlIndex)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    BackChevron(action: onBack)
                    Text("SETTINGS")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                }
                .padding(.top, 10)
                .padding(.bottom, 12)

                TLabel("Messages").padding(.init(top: 0, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    row(name: "Default lifetime", sub: "senders can change it per message",
                        action: {
                            ttlIndex = (ttlIndex + 1) % Ttl.choices.count
                            prefs.defaultTtlIndex = ttlIndex
                        }) {
                        HStack(spacing: 8) {
                            value(Ttl.choices[ttlIndex].label, Pn.inkDim)
                            Chevron()
                        }
                    }
                }

                TLabel("Honesty").padding(.init(top: 14, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    row(name: "What this protects", sub: "and what it doesn't — read it again any time",
                        action: onOpenHonesty) { Chevron() }
                }

                TLabel("Identity").padding(.init(top: 14, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    row(name: "Device key", sub: "never leaves this phone", action: nil) {
                        value(controller.deviceKey.isEmpty ? "—" : controller.deviceKey, Pn.inkDim)
                    }
                    HDivider()
                    row(name: "Start over", sub: "erase everything — opens the panic ceremony",
                        nameColor: Pn.dangerText, action: onStartOver) { Chevron() }
                }

                Spacer().frame(height: 16)
                TFoot("v0.1 · no servers — nothing here phones home")
                    .frame(maxWidth: .infinity)
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private func value(_ text: String, _ color: Color) -> some View {
        Text(text.uppercased())
            .font(PnFont.mono(PnFont.Scale.label))
            .tracking(PnFont.tracking(0.1, at: PnFont.Scale.label))
            .foregroundStyle(color)
    }

    @ViewBuilder
    private func row<Trailing: View>(name: String, sub: String, nameColor: Color = Pn.ink,
                                     action: (() -> Void)?, @ViewBuilder trailing: () -> Trailing) -> some View {
        let content = HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(name.uppercased())
                    .font(PnFont.mono(PnFont.Scale.button, .medium))
                    .tracking(PnFont.tracking(0.1, at: PnFont.Scale.button))
                    .foregroundStyle(nameColor)
                TFoot(sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(14)
        .contentShape(Rectangle())

        if let action {
            Button(action: action) { content }.buttonStyle(.plain)
        } else {
            content
        }
    }
}
