import Foundation
import SwiftUI

/// The sender-set lifetimes (design system §5 Compose) and the honest burn-down math.
enum Ttl {

    struct Choice: Equatable {
        let label: String
        let duration: Duration
    }

    static let choices: [Choice] = [
        Choice(label: "1h", duration: .seconds(3_600)),
        Choice(label: "12h", duration: .seconds(12 * 3_600)),
        Choice(label: "2 days", duration: .seconds(2 * 86_400)),
        Choice(label: "7 days", duration: .seconds(7 * 86_400)),
    ]

    /// 2 days is the spec default. Android reads a per-user default from settings; the
    /// settings screen is I2c — until then the spec default is pinned here.
    static let defaultIndex = 2

    /// "fades in 2d 3h" / "fades in 40 min" — compact, lowercase, honest about ephemerality.
    static func fadeLabel(now: Date, fadesAt: Date) -> String {
        let seconds = Int(fadesAt.timeIntervalSince(now))
        if seconds <= 0 { return "faded" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let mins = (seconds % 3_600) / 60
        if days > 0 { return "fades in \(days)d \(hours)h" }
        if hours > 0 { return "fades in \(hours)h \(mins)m" }
        return "fades in \(mins) min"
    }

    /// Fraction of lifetime remaining, for the burn-down bar. Clamped [0, 1].
    static func fadeFraction(receivedAt: Date, fadesAt: Date, now: Date) -> Double {
        let total = max(fadesAt.timeIntervalSince(receivedAt), 0.001)
        let left = min(max(fadesAt.timeIntervalSince(now), 0), total)
        return left / total
    }

    /// The bar goes attention-orange under ~1h remaining — design system §4 states this in
    /// ABSOLUTE time ("switches to orange under ~1h"), not a fraction of lifetime. The Android
    /// reference uses `fraction < 0.05`, which fires ~8h early on a 7-day message and never on
    /// short ones; iOS follows the spec letter. Divergence raised as CT-14.
    static func isUrgent(now: Date, fadesAt: Date) -> Bool {
        let remaining = fadesAt.timeIntervalSince(now)
        return remaining > 0 && remaining < 3_600
    }
}

/// 34×4 bordered burn-down bar (§4): fill = life remaining; urgent (≲1 h) goes attention-orange.
struct TtlBar: View {
    let fraction: Double
    let label: String
    let urgent: Bool

    var body: some View {
        let color = urgent ? Pn.accent : Pn.inkFaint
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Rectangle().strokeBorder(Pn.lineStrong, lineWidth: 1)
                Rectangle().fill(color)
                    .frame(width: 32 * min(max(fraction, 0), 1), height: 2)
                    .padding(.leading, 1)
            }
            .frame(width: 34, height: 4)
            Text(label)
                .font(PnFont.mono(PnFont.Scale.foot))
                .tracking(PnFont.tracking(0.1, at: PnFont.Scale.foot))
                .foregroundStyle(color)
        }
    }
}
