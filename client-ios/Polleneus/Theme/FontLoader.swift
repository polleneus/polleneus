import CoreText
import Foundation

/// Registers the bundled OFL fonts with CoreText at process scope. Idempotent — "already
/// registered" is success. Runtime registration instead of an Info.plist `UIAppFonts` entry:
/// the project generates its Info.plist and `UIAppFonts` has no INFOPLIST_KEY_ build setting;
/// registration is also directly testable (FontTests).
enum FontLoader {

    static func registerBundledFonts() {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [])
        assert(!urls.isEmpty, "no bundled .ttf found — the design system cannot render (ID4)")
        for url in urls {
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                let raised = error?.takeRetainedValue()
                if let raised,
                   CFErrorGetDomain(raised) as String? == kCTFontManagerErrorDomain as String,
                   CFErrorGetCode(raised) == CTFontManagerError.alreadyRegistered.rawValue {
                    continue
                }
                // A blackout app that silently fell back to system fonts would break the design
                // system invisibly — fail loudly in debug; release builds keep running.
                assertionFailure("font registration failed: \(url.lastPathComponent) — \(String(describing: raised))")
            }
        }
    }
}
