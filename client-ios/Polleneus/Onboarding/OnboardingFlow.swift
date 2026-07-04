import SwiftUI

/// First run — the flow that carries the ethical weight (design brief §6.1, §7 iOS addendum).
/// Two steps on iOS: identity → the honest deal (unskippable gate). Android's third step
/// (battery + foreground-service notification) has no iOS analogue — the foreground-only truth
/// lives in the deal's addendum row and the Home WHILE CLOSED tile (deviation ledger #1).
struct OnboardingFlow: View {
    let controller: any MeshController
    var onDone: () -> Void

    @State private var step = 0

    var body: some View {
        VStack(spacing: 0) {
            stepHeader
            switch step {
            case 0: stepIdentity
            default: stepHonestDeal
            }
        }
        .padding(.horizontal, 16)
        .background(Pn.bg)
    }

    private var stepHeader: some View {
        HStack {
            TLabel("First run", color: Pn.inkGhost)
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<2, id: \.self) { i in
                    Rectangle()
                        .fill(i == step ? Pn.accent : Pn.lineStrong)
                        .frame(width: 14, height: 3)
                }
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased())
            .font(PnFont.mono(PnFont.Scale.statusCompact, .bold))
            .tracking(PnFont.tracking(0.02, at: PnFont.Scale.statusCompact))
            .foregroundStyle(Pn.ink)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
            .padding(.bottom, 10)
    }

    // step 1 — identity, no account
    private var stepIdentity: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading("This phone just\nmade its own key")
                Faceplate {
                    VStack(spacing: 0) {
                        Radar(nodes: 0, sweeping: true, label: "Radar — this phone's new key")
                            .frame(width: 120, height: 120)
                        Spacer().frame(height: 20)
                        TLabel("Your device key")
                        Spacer().frame(height: 10)
                        Text(controller.deviceKey.isEmpty ? "· · · ·" : controller.deviceKey)
                            .font(PnFont.mono(19))
                            .tracking(PnFont.tracking(0.14, at: 19))
                            .foregroundStyle(Pn.ink)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    HDivider()
                    Text("No account. No phone number. No signup, no servers. The key never leaves this phone — when you want to reach someone, you'll meet them once, in person, and compare a short code.")
                        .font(PnFont.body(14))
                        .foregroundStyle(Pn.inkDim)
                        .lineSpacing(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
                Spacer().frame(height: 26)
                PnButton("Continue", .primary) { step = 1 }
                Spacer().frame(height: 26)
            }
        }
    }

    // step 2 — the honest deal (unskippable gate)
    private var stepHonestDeal: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading("The honest deal")
                NorthStar()
                Spacer().frame(height: 12)
                Faceplate {
                    DealRow(sealed: true, title: "Sealed — content",
                            bodyText: "Only the person a message is sealed for can read it. Carriers can't.")
                    HDivider()
                    DealRow(sealed: true, title: "Sealed — who it's for",
                            bodyText: "Every phone nearby gets a copy, so having one proves nothing about you.")
                    HDivider()
                    DealRow(sealed: false, title: "Visible — that you run it",
                            bodyText: "Radio can be seen. A capable observer can tell this phone is on the mesh. There is no invisible mode.")
                    HDivider()
                    DealRow(sealed: false, title: "Visible — patterns over time",
                            bodyText: "Someone watching and sending often can eventually be identified. One message blends in; a habit doesn't.")
                    HDivider()
                    DealRow(sealed: false, title: "Deleting is local",
                            bodyText: "Wiping removes your copy. Copies other phones carry fade on their own timers.")
                    HDivider()
                    // §7 iOS addendum row (signed off at I0) — the foreground-only truth
                    DealRow(sealed: false, title: "While closed — this phone leaves the mesh",
                            bodyText: "While this app is closed, this phone is not part of the mesh. It sends nothing, receives nothing, carries nothing for others — your own messages and key stay on this phone. The mesh lives only on whatever phones around you are running it — Android phones can run it in the background; this one can't.")
                }
                TFoot("if you are personally hunted by a well-equipped adversary, this tool is not enough on its own",
                      color: Pn.inkFaint)
                    .padding(.top, 10)
                    .padding(.horizontal, 2)
                Spacer().frame(height: 20)
                // the gate: one required tap, once, with the limits above it. No skip exists.
                PnButton("I understand the limits", .primary, action: onDone)
                Spacer().frame(height: 26)
            }
        }
    }
}
