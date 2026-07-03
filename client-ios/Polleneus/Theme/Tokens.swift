import SwiftUI

/// Direction C "Field Instrument" — tokens v0.1, transcribed once from the design system (§3).
///
/// Semantic triad law (normative): `accent` orange = needs-your-attention only; `data` teal =
/// verified/healthy/live only; `danger` red = destructive/reject ONLY. Introducing a fourth
/// semantic color requires amending the design-system spec. Shape: radius is 0 everywhere —
/// the faceplate aesthetic has no rounding token because nothing may round.
enum Pn {
    static let bg = Color(0x0C0E10)
    static let panel = Color(0x121517)
    static let panel2 = Color(0x161B1D)
    static let line = Color(0x1F2426)
    static let lineStrong = Color(0x2A3134)

    static let ink = Color(0xDCE3E3)
    static let inkDim = Color(0x8FA0A2)
    static let inkFaint = Color(0x5C696B)
    static let inkGhost = Color(0x414D4F)

    static let accent = Color(0xFF7A3D)
    static let data = Color(0x7FB5B5)
    static let danger = Color(0xFF4D3D)
    static let dangerText = Color(0xFF6B5A)

    static let accentDim = Color(0xFF7A3D, alpha: 0.14)
    static let dataDim = Color(0x7FB5B5, alpha: 0.12)
    static let dangerDim = Color(0xFF4D3D, alpha: 0.10)
}

/// Motion constants (design system §7): loops slow + linear; flips instant + settle;
/// destructive = 2 s hold with 2× drain-back; never bounce, never celebration.
enum PnMotion {
    static let radarPeriod: Double = 3.2
    static let blinkPeriod: Double = 1.4
    static let settle: Double = 0.12
    static let reveal: Double = 0.26          // the 240–300 ms ease-out band
    static let holdDuration: Double = 2.0
    static let drainRate: Double = 2.0        // drain-back speed relative to fill
}

private extension Color {
    init(_ hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}
