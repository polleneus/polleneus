import SwiftUI

/* ============ the instrument text voice (design system §4/§6) ============ */

/// Uppercase mono label. `live` adds the blinking attention square.
struct TLabel: View {
    let text: String
    var color: Color = Pn.inkFaint
    var live = false

    init(_ text: String, color: Color = Pn.inkFaint, live: Bool = false) {
        self.text = text
        self.color = color
        self.live = live
    }

    var body: some View {
        HStack(spacing: 7) {
            if live { BlinkSquare(width: 6, height: 6) }
            Text(text.uppercased())
                .font(PnFont.mono(PnFont.Scale.label, .medium))
                .tracking(PnFont.tracking(0.16, at: PnFont.Scale.label))
                .foregroundStyle(color)
        }
    }
}

/// The honest micro-caption — lowercase mono (design system §3/§6: "honest captions lowercase").
/// A surfaced number without one is a review defect. NOTE: renders text as authored; the Android
/// TFoot uppercases — divergence raised with the I1b PR, spec-side wording is normative here.
struct TFoot: View {
    let text: String
    var color: Color = Pn.inkGhost

    init(_ text: String, color: Color = Pn.inkGhost) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(PnFont.mono(PnFont.Scale.foot))
            .tracking(PnFont.tracking(0.1, at: PnFont.Scale.foot))
            .foregroundStyle(color)
            .lineSpacing(4)
    }
}

/// 21–23px mono 700 — the state the instrument is in, readable across a room.
struct StatusWord: View {
    let text: String
    var color: Color = Pn.ink
    var size: CGFloat = PnFont.Scale.status

    init(_ text: String, color: Color = Pn.ink, size: CGFloat = PnFont.Scale.status) {
        self.text = text
        self.color = color
        self.size = size
    }

    var body: some View {
        Text(text.uppercased())
            .font(PnFont.mono(size, .bold))
            .tracking(PnFont.tracking(0.03, at: size))
            .foregroundStyle(color)
    }
}

/// 30px light data numeral + unit + its honest caption (component law: label → datum → caption).
struct BigNum: View {
    let value: String
    let unit: String
    let caption: String
    var valueColor: Color = Pn.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(value)
                    .font(PnFont.mono(PnFont.Scale.numeral, .light))
                    .foregroundStyle(valueColor)
                Text(unit.uppercased())
                    .font(PnFont.mono(PnFont.Scale.unit))
                    .tracking(PnFont.tracking(0.1, at: PnFont.Scale.unit))
                    .foregroundStyle(Pn.inkFaint)
            }
            TFoot(caption)
        }
    }
}

/// Key codes, 4-4-4 ("K7QD-M2XV-94RA").
struct KeyCode: View {
    let text: String
    var color: Color = Pn.inkDim

    init(_ text: String, color: Color = Pn.inkDim) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(PnFont.mono(PnFont.Scale.body))
            .tracking(PnFont.tracking(0.1, at: PnFont.Scale.body))
            .foregroundStyle(color)
    }
}

/* ============ faceplate grid (0 radius, 1px hairlines) ============ */

struct Faceplate<Content: View>: View {
    var borderColor: Color = Pn.line
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .border(borderColor, width: 1)
    }
}

struct HDivider: View {
    var color: Color = Pn.line

    var body: some View {
        Rectangle().fill(color).frame(height: 1)
    }
}

/* ============ shared motion: the 1.4s blink ============ */

/// The attention square. Reduced motion (§7): blinks go solid — the marker stays, the
/// flicker goes; all information survives.
struct BlinkSquare: View {
    var width: CGFloat
    var height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        if reducedMotion {
            Rectangle().fill(Pn.accent).frame(width: width, height: height)
        } else {
            TimelineView(.periodic(from: .now, by: PnMotion.blinkPeriod / 2)) { context in
                let on = Int(context.date.timeIntervalSince1970 / (PnMotion.blinkPeriod / 2)) % 2 == 0
                Rectangle().fill(Pn.accent)
                    .frame(width: width, height: height)
                    .opacity(on ? 1 : 0.25)
            }
        }
    }
}

/* ============ caution hatching (panic strip) ============ */

struct Hatch: View {
    var lineColor: Color

    var body: some View {
        Canvas { graphics, size in
            let step: CGFloat = 10
            var x = -size.height
            while x < size.width {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                graphics.stroke(path, with: .color(lineColor), lineWidth: step / 2)
                x += step * 2
            }
        }
        .allowsHitTesting(false)
    }
}
