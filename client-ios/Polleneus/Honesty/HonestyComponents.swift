import SwiftUI

/// The canonical north-star sentence (design system §5 / B3). Single-sourced here — the
/// copy-law north-star test pins it to this file and nowhere else.
struct NorthStar: View {
    var body: some View {
        Text("What you say, and who you say it to, are hidden. That you're part of the network is not.")
            .font(PnFont.body(PnFont.Scale.tileProse))
            .foregroundStyle(Pn.ink)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Pn.panel)
    }
}

/// A protected/limit row. `sealed` = teal check (protected); else orange alert (a limit).
struct DealRow: View {
    let sealed: Bool
    let title: String
    let bodyText: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DealMark(sealed: sealed)
            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased())
                    .font(PnFont.mono(PnFont.Scale.stripLabel, .medium))
                    .tracking(PnFont.tracking(0.1, at: PnFont.Scale.stripLabel))
                    .foregroundStyle(Pn.ink)
                Text(bodyText)
                    .font(PnFont.body(PnFont.Scale.rowTitle))
                    .foregroundStyle(Pn.inkDim)
                    .lineSpacing(4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

/// Teal check = sealed/protected; orange alert = visible/limit — the triad law in a glyph.
private struct DealMark: View {
    let sealed: Bool

    var body: some View {
        Canvas { graphics, size in
            let s = min(size.width, size.height)
            if sealed {
                var p = Path()
                p.move(to: CGPoint(x: s * 0.19, y: s * 0.53))
                p.addLine(to: CGPoint(x: s * 0.41, y: s * 0.75))
                p.addLine(to: CGPoint(x: s * 0.81, y: s * 0.31))
                graphics.stroke(p, with: .color(Pn.data), lineWidth: 1.8)
            } else {
                let c = CGPoint(x: s / 2, y: s / 2)
                graphics.stroke(Path(ellipseIn: CGRect(x: c.x - s * 0.375, y: c.y - s * 0.375,
                                                       width: s * 0.75, height: s * 0.75)),
                                with: .color(Pn.accent), lineWidth: 1.8)
                var bar = Path()
                bar.move(to: CGPoint(x: s / 2, y: s * 0.31))
                bar.addLine(to: CGPoint(x: s / 2, y: s * 0.54))
                graphics.stroke(bar, with: .color(Pn.accent), lineWidth: 1.8)
                graphics.fill(Path(ellipseIn: CGRect(x: s / 2 - s * 0.033, y: s * 0.7 - s * 0.033,
                                                     width: s * 0.066, height: s * 0.066)),
                              with: .color(Pn.accent))
            }
        }
        .frame(width: 16, height: 16)
        .padding(.top, 1)
    }
}
