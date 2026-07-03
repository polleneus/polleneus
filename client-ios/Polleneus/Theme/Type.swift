import SwiftUI

/// The two bundled families (ID4). Sizes are design-system §3 px taken as points 1:1.
///
/// IQ9 seam (rule-until-answered: "tokens built to allow either"): every size passes through
/// `points(_:)` and lands in `Font.custom(_:fixedSize:)`. If the Dynamic Type decision lands on
/// scaling, this file changes in exactly one place (`fixedSize:` → `size:relativeTo:`) and no
/// call site moves.
enum PnFont {

    enum Mono: String {
        case light = "MartianMono-StdLt"     // 300 — data numerals, SAS
        case regular = "MartianMono-StdRg"   // 400 — captions, key codes
        case medium = "MartianMono-StdMd"    // 500 — labels
        case bold = "MartianMono-StdBd"      // 700 — status words
    }

    enum Body: String {
        case regular = "Archivo-Regular"
        case medium = "Archivo-Medium"
        case semibold = "Archivo-SemiBold"
        case bold = "Archivo-Bold"
    }

    static func mono(_ size: CGFloat, _ weight: Mono = .regular) -> Font {
        .custom(weight.rawValue, fixedSize: points(size))
    }

    static func body(_ size: CGFloat, _ weight: Body = .regular) -> Font {
        .custom(weight.rawValue, fixedSize: points(size))
    }

    /// Letter-spacing in em, resolved to points for SwiftUI's `.tracking(_:)`.
    static func tracking(_ em: CGFloat, at size: CGFloat) -> CGFloat { size * em }

    private static func points(_ size: CGFloat) -> CGFloat { size }   // IQ9: fixed today
}
