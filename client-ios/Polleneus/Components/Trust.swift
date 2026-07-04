import SwiftUI

/* ============ trust badges (design system §4) ============ */

enum BadgeKind { case verified, pending, unverified, pq, classical }

struct TrustBadge: View {
    let kind: BadgeKind

    var body: some View {
        Text(label.uppercased())
            .font(PnFont.mono(PnFont.Scale.badge, .medium))
            .tracking(PnFont.tracking(0.14, at: PnFont.Scale.badge))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(kind == .pq ? Pn.dataDim : .clear)
            .overlay(borderOverlay)
    }

    private var label: String {
        switch kind {
        case .verified: "Verified"
        case .pending: "Pending"
        case .unverified: "Unverified"
        case .pq: "PQ"
        case .classical: "Classical"
        }
    }

    private var color: Color {
        switch kind {
        case .verified, .pq: Pn.data
        case .pending: Pn.accent
        case .unverified, .classical: Pn.inkFaint
        }
    }

    @ViewBuilder private var borderOverlay: some View {
        switch kind {
        case .pq:
            EmptyView()   // filled, not outlined
        case .classical:  // informational, not alarming — dashed
            Rectangle()
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                .foregroundStyle(Pn.lineStrong)
        case .verified:
            Rectangle().strokeBorder(Pn.data.opacity(0.45), lineWidth: 1)
        case .pending:
            Rectangle().strokeBorder(Pn.accent.opacity(0.45), lineWidth: 1)
        case .unverified:
            Rectangle().strokeBorder(Pn.lineStrong, lineWidth: 1)
        }
    }
}

/* ============ ceremony state rings (verified check / reject cross) ============ */

struct StateRing: View {
    let color: Color
    let cross: Bool

    var body: some View {
        Canvas { graphics, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let ring: CGFloat = 43     // inner ring; halo sits 8pt outside it
            func circle(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }
            graphics.stroke(circle(ring), with: .color(color.opacity(0.5)), lineWidth: 1)
            graphics.stroke(circle(ring + 8), with: .color(color.opacity(0.18)), lineWidth: 1)
            let s = ring * 0.42
            var mark = Path()
            if cross {
                mark.move(to: CGPoint(x: center.x - s, y: center.y - s))
                mark.addLine(to: CGPoint(x: center.x + s, y: center.y + s))
                mark.move(to: CGPoint(x: center.x + s, y: center.y - s))
                mark.addLine(to: CGPoint(x: center.x - s, y: center.y + s))
            } else {
                mark.move(to: CGPoint(x: center.x - s, y: center.y + s * 0.1))
                mark.addLine(to: CGPoint(x: center.x - s * 0.25, y: center.y + s * 0.75))
                mark.addLine(to: CGPoint(x: center.x + s, y: center.y - s * 0.6))
            }
            graphics.stroke(mark, with: .color(color), lineWidth: 2.2)
        }
        .frame(width: 104, height: 104)   // sized so the halo is not clipped (SwiftUI Canvas clips)
    }
}

/* ============ small chevrons ============ */

struct Chevron: View {
    var color: Color = Pn.inkGhost

    var body: some View {
        Canvas { graphics, size in
            var p = Path()
            p.move(to: CGPoint(x: size.width * 0.33, y: size.height * 0.17))
            p.addLine(to: CGPoint(x: size.width * 0.67, y: size.height * 0.5))
            p.addLine(to: CGPoint(x: size.width * 0.33, y: size.height * 0.83))
            graphics.stroke(p, with: .color(color), lineWidth: 1.8)
        }
        .frame(width: 12, height: 12)
    }
}

struct BackChevron: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Canvas { graphics, size in
                var p = Path()
                p.move(to: CGPoint(x: size.width * 0.62, y: size.height * 0.19))
                p.addLine(to: CGPoint(x: size.width * 0.31, y: size.height * 0.5))
                p.addLine(to: CGPoint(x: size.width * 0.62, y: size.height * 0.81))
                graphics.stroke(p, with: .color(Pn.ink), lineWidth: 1.8)
            }
            .frame(width: 16, height: 16)
            .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
    }
}
