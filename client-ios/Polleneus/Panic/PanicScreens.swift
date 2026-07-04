import SwiftUI

/// Step 2 of 2 of the panic ceremony (design system §5). Step 1 was a completed 2s hold on the
/// Home strip — a pocket tap cannot reach here, and even here only a completed hold wipes.
/// The will-erase vs cannot-do split is the honesty surface; cannot-do carries the flash-residual
/// truth (§7 / IQ4): keystore deletion is an OS-side revoke, not a proven flash erase.
struct PanicConfirmScreen: View {
    let controller: any MeshController
    var onCancel: () -> Void
    var onWiped: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("▲ PANIC WIPE")
                    .font(PnFont.mono(PnFont.Scale.status, .bold))
                    .tracking(PnFont.tracking(0.06, at: PnFont.Scale.status))
                    .foregroundStyle(Pn.dangerText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 22)
                Spacer().frame(height: 6)
                TFoot("step 2 of 2 — nothing has been erased yet", color: Pn.inkFaint)
                    .frame(maxWidth: .infinity)
                Spacer().frame(height: 16)

                Faceplate {
                    VStack(alignment: .leading, spacing: 8) {
                        TLabel("Will erase — now, from this phone", color: Pn.dangerText)
                        eraseLine("your key and identity")
                        eraseLine("all contacts and verifications")
                        eraseLine("all messages — yours and carried")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    HDivider()
                    VStack(alignment: .leading, spacing: 8) {
                        TLabel("Cannot do — be honest with yourself")
                        TFoot("can't recall copies other phones already carry — those fade on their own timers · can't undo a forensic copy if this phone was already taken and imaged · can't promise a specialist lab recovers nothing from this phone's storage chips after the wipe",
                              color: Pn.inkFaint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }

                Spacer().frame(height: 20)
                HoldToConfirm(text: "Hold to wipe", sub: "keep pressing — 2 seconds") {
                    Task {
                        await controller.panicWipe()
                        onWiped()
                    }
                }
                Spacer().frame(height: 10)
                PnButton("Cancel — nothing happens", .plain, action: onCancel)
                Spacer().frame(height: 26)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private func eraseLine(_ text: String) -> some View {
        Text(text.uppercased())
            .font(PnFont.mono(PnFont.Scale.foot))
            .tracking(PnFont.tracking(0.08, at: PnFont.Scale.foot))
            .foregroundStyle(Pn.inkDim)
            .padding(.vertical, 4)
    }
}

/// After the wipe: honest-clean, factory-fresh, nothing more (disguise/decoy is out of scope — Q4).
struct PostWipeScreen: View {
    var onStartFresh: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Canvas { graphics, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) / 2
                graphics.stroke(Path(ellipseIn: CGRect(x: c.x - r + 1, y: c.y - r + 1, width: (r - 1) * 2, height: (r - 1) * 2)),
                                with: .color(Pn.lineStrong), lineWidth: 1)
                graphics.stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.16, y: c.y - r * 0.16, width: r * 0.32, height: r * 0.32)),
                                with: .color(Pn.inkFaint), lineWidth: 1.6)
            }
            .frame(width: 96, height: 96)
            Spacer().frame(height: 24)
            Text("NOTHING STORED")
                .font(PnFont.mono(PnFont.Scale.statusCompact, .bold))
                .tracking(PnFont.tracking(0.03, at: PnFont.Scale.statusCompact))
                .foregroundStyle(Pn.inkDim)
            Spacer().frame(height: 16)
            Text("This app now looks and behaves like it was just installed. No key, no contacts, no messages.")
                .font(PnFont.body(14))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(8)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
            Spacer().frame(height: 14)
            TFoot("copies other phones already carry will fade on their own timers")
            Spacer()
            PnButton("Start fresh — make a new key", .outlineData, action: onStartFresh)
            Spacer().frame(height: 26)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .background(Pn.bg)
    }
}
