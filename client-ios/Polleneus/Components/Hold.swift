import SwiftUI

/// Destructive = hold (design system §4/§7): nothing destructive happens on a tap, anywhere.
/// The track fills linearly over 2s; releasing early drains it back at 2×. Completion = commit.
struct HoldToConfirm: View {
    let text: String
    let sub: String
    var onComplete: () -> Void

    /// @GestureState, not @State: it resets itself when the gesture ends OR is cancelled (a
    /// ScrollView stealing the touch, an incoming-call overlay, the app switcher). A plain
    /// flag can be left stuck "pressing" by a cancelled gesture, and the fill loop would then
    /// complete the hold with no finger on the screen — the Android reference's
    /// `tryAwaitRelease()` already returns on cancellation; this is the SwiftUI equivalent.
    @GestureState private var pressing = false
    @State private var progress: Double = 0
    @State private var fired = false

    var body: some View {
        VStack(spacing: 0) {
            Text(text.uppercased())
                .font(PnFont.mono(PnFont.Scale.holdTitle, .bold))
                .tracking(PnFont.tracking(0.15, at: PnFont.Scale.holdTitle))
                .foregroundStyle(Pn.dangerText)
            Spacer().frame(height: 6)
            Text(sub.uppercased())
                .font(PnFont.mono(PnFont.Scale.holdSub))
                .tracking(PnFont.tracking(0.12, at: PnFont.Scale.holdSub))
                .foregroundStyle(Pn.inkFaint)
            Spacer().frame(height: 12)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Pn.danger.opacity(0.2))
                    Rectangle().fill(Pn.danger).frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .background(Hatch(lineColor: Pn.dangerDim))
        .border(Pn.danger.opacity(0.6), width: 1)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($pressing) { _, state, _ in state = true }
        )
        .task(id: pressing) {
            guard pressing || progress > 0 else { return }
            var last = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let now = ContinuousClock.now
                let dt = (now - last) / .seconds(1)
                last = now
                if pressing {
                    guard !fired else { continue }   // one fire per hold; drain re-arms below
                    progress = min(1, progress + dt / PnMotion.holdDuration)
                    if progress >= 1 {
                        fired = true
                        onComplete()
                    }
                } else {
                    progress = max(0, progress - dt * PnMotion.drainRate / PnMotion.holdDuration)
                    if progress <= 0 {
                        // Re-armed once fully drained. (Divergence from the Android reference,
                        // which latches forever after one completion — a control that renders
                        // alive while ignoring input; I2's cancel-and-return-to-Home path
                        // would trip it. Raised as a shared question with the I1b PR.)
                        fired = false
                        return
                    }
                }
            }
        }
        // VoiceOver first pass: an explicit named action counts as the completed hold — each
        // activation is itself deliberate, so no latch. Same deliberate a11y-vs-friction
        // trade the Android client made (its X5 note): the ceremony's protection is the
        // TWO-step structure, not the motor difficulty of one hold. B1 revisits.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text) — \(sub)")
        .accessibilityAction(named: "Confirm") {
            onComplete()
        }
    }
}
