import SwiftUI

/// Destructive = hold (design system §4/§7): nothing destructive happens on a tap, anywhere.
/// The track fills linearly over 2s; releasing early drains it back at 2×. Completion = commit.
struct HoldToConfirm: View {
    let text: String
    let sub: String
    var onComplete: () -> Void

    @State private var pressing = false
    @State private var progress: Double = 0
    @State private var fired = false

    var body: some View {
        VStack(spacing: 0) {
            Text(text.uppercased())
                .font(PnFont.mono(12, .bold))
                .tracking(PnFont.tracking(0.15, at: 12))
                .foregroundStyle(Pn.dangerText)
            Spacer().frame(height: 6)
            Text(sub.uppercased())
                .font(PnFont.mono(8))
                .tracking(PnFont.tracking(0.12, at: 8))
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
                .onChanged { _ in if !fired { pressing = true } }
                .onEnded { _ in pressing = false }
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
                    progress = min(1, progress + dt / PnMotion.holdDuration)
                    if progress >= 1, !fired {
                        fired = true
                        onComplete()
                        return
                    }
                } else {
                    progress = max(0, progress - dt * PnMotion.drainRate / PnMotion.holdDuration)
                    if progress <= 0 { return }
                }
            }
        }
        // VoiceOver first pass: an explicit action counts as the completed hold. Same deliberate
        // a11y-vs-friction trade the Android client made (its X5 note): the ceremony's protection
        // is the TWO-step structure, not the motor difficulty of one hold. B1 revisits.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text) — \(sub)")
        .accessibilityAction(named: "Confirm") {
            if !fired {
                fired = true
                onComplete()
            }
        }
    }
}
