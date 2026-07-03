import SwiftUI

/// The liveness motif. Motion spec §7: telemetry loops are slow + linear (3.2s, three rings
/// staggered by a third of the period); they prove the machine is alive, never demand
/// attention. `sweeping=false` renders the paused/static instrument (single ghost ring).
/// Reduced motion: a static live ring + the node dots — liveness color survives, the sweep goes.
struct Radar: View {
    let nodes: Int
    let sweeping: Bool
    /// Full accessibility description, supplied by the caller — only it knows WHY a static
    /// dial is static. PAUSED is normative vocabulary ("the human chose off") and must never
    /// be spoken for a degraded radio.
    let label: String
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    // deterministic node placement (mirrors the design mockups and the Android component)
    private static let nodeSpots: [CGPoint] = [
        CGPoint(x: 0.64, y: 0.30), CGPoint(x: 0.22, y: 0.34), CGPoint(x: 0.60, y: 0.70),
        CGPoint(x: 0.36, y: 0.62), CGPoint(x: 0.72, y: 0.52),
    ]

    var body: some View {
        Group {
            if sweeping && !reducedMotion {
                TimelineView(.animation) { context in
                    dial(rings: Self.ringProgress(at: context.date))
                }
            } else {
                dial(rings: [])
            }
        }
        .accessibilityLabel(label)
    }

    private static func ringProgress(at date: Date) -> [Double] {
        let t = date.timeIntervalSinceReferenceDate
        let period = PnMotion.radarPeriod
        return [0, period / 3, 2 * period / 3].map {
            ((t + $0).truncatingRemainder(dividingBy: period)) / period
        }
    }

    private func dial(rings: [Double]) -> some View {
        Canvas { graphics, size in
            let radius = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)

            func circle(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }

            if rings.isEmpty {
                graphics.stroke(
                    circle(radius * 0.64),
                    with: .color(sweeping ? Pn.data.opacity(0.45) : Pn.lineStrong),
                    lineWidth: 1
                )
            } else {
                for progress in rings {
                    let scale = 0.12 + progress * 0.88
                    graphics.stroke(
                        circle(radius * scale),
                        with: .color(Pn.data.opacity(0.6 * (1 - progress))),
                        lineWidth: 1
                    )
                }
            }

            // core = this device
            graphics.fill(circle(3.5), with: .color(sweeping ? Pn.data : Pn.inkGhost))

            // nearby devices — radio facts, one dot each
            for spot in Self.nodeSpots.prefix(min(nodes, Self.nodeSpots.count)) {
                let dot = CGRect(x: spot.x * size.width - 2.5, y: spot.y * size.height - 2.5,
                                 width: 5, height: 5)
                graphics.fill(Path(ellipseIn: dot), with: .color(Pn.ink))
            }
        }
    }
}
