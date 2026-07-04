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

    /// The §3 type scale, transcribed (ID4) — roles, not raw numbers. The named exceptions
    /// mirror sizes the shipped Android client uses that are not on the §3 scale; each is
    /// greppable here, and whether they fold into the scale is a cross-team design question
    /// raised with the I1b PR (alongside the TFoot casing divergence).
    enum Scale {
        static let foot: CGFloat = 8.5        // honest captions
        static let label: CGFloat = 9         // uppercase labels
        static let button: CGFloat = 10.5     // buttons, row titles
        static let body: CGFloat = 14.5       // key codes / body
        static let status: CGFloat = 23       // status words (21–23 band)
        static let numeral: CGFloat = 30      // data numerals
        static let sas: CGFloat = 40          // SAS code
        // named exceptions (Android-parity sizes, off the §3 scale):
        static let wordmark: CGFloat = 13     // "POLLENEUS" app row
        static let stripLabel: CGFloat = 9.5  // pause/resume strip
        static let holdTitle: CGFloat = 12    // panic strip title
        static let holdSub: CGFloat = 8       // panic strip sub-line
        static let unit: CGFloat = 10         // BigNum unit word
        static let tileProse: CGFloat = 13    // context-tile prose (§3 body is 14.5)
        // §3 in-band + Android-parity additions (I2a):
        static let statusCompact: CGFloat = 21  // ceremony result titles (§3 band is 21–23)
        static let rowTitle: CGFloat = 12.5     // contact-row title (Android 12.5sp)
        static let emptyTitle: CGFloat = 16     // empty-state headline (Android 16sp)
        static let badge: CGFloat = 8           // trust badges (Android 8sp)
        static let detailBody: CGFloat = 15.5   // message-detail body prose (Android 15.5sp)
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
