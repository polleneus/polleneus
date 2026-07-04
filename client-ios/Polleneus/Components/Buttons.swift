import SwiftUI

/* ============ instrument buttons (design system §4) ============ */

enum BtnKind { case primary, outlineData, outlineDanger, plain }

struct PnButton: View {
    let text: String
    let kind: BtnKind
    var sub: String? = nil
    var action: () -> Void

    init(_ text: String, _ kind: BtnKind, sub: String? = nil, action: @escaping () -> Void) {
        self.text = text
        self.kind = kind
        self.sub = sub
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(text.uppercased())
                    .font(PnFont.mono(PnFont.Scale.button, .bold))
                    .tracking(PnFont.tracking(0.14, at: PnFont.Scale.button))
                    .foregroundStyle(foreground)
                if let sub {
                    Text(sub.uppercased())
                        .font(PnFont.mono(PnFont.Scale.holdSub))
                        .tracking(PnFont.tracking(0.12, at: PnFont.Scale.holdSub))
                        .foregroundStyle(kind == .primary ? Pn.bg.opacity(0.65) : Pn.inkFaint)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, sub == nil ? 14 : 11)
            .background(kind == .primary ? Pn.data : .clear)
            .border(border, width: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var border: Color {
        switch kind {
        case .primary: Pn.data
        case .outlineData: Pn.data.opacity(0.55)
        case .outlineDanger: Pn.danger.opacity(0.5)
        case .plain: Pn.lineStrong
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary: Pn.bg
        case .outlineData: Pn.data
        case .outlineDanger: Pn.dangerText
        case .plain: Pn.inkDim
        }
    }
}
