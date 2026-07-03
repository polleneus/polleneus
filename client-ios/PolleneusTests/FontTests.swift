import Foundation
import Testing
import UIKit
@testable import Polleneus

/// ID4: a blackout app cannot fetch fonts — the two families ship in the bundle, and if they
/// ever fail to register the design system is silently broken, so registration is gated here.
struct FontTests {

    private static let faces = [
        "MartianMono-StdLt", "MartianMono-StdRg", "MartianMono-StdMd", "MartianMono-StdBd",
        "Archivo-Regular", "Archivo-Medium", "Archivo-SemiBold", "Archivo-Bold",
    ]

    @MainActor
    @Test func everyBundledFaceResolvesAfterRegistration() {
        FontLoader.registerBundledFonts()
        for face in Self.faces {
            #expect(UIFont(name: face, size: 12) != nil, "\(face) did not resolve — not bundled or not registered")
        }
    }

    @MainActor
    @Test func oflLicenseTextsShipInTheAppBundle() {
        // ID4: the OFL texts ship in-app, not just in the repo.
        for name in ["OFL-MartianMono", "OFL-Archivo"] {
            let url = Bundle.main.url(forResource: name, withExtension: "txt")
                ?? Bundle.main.url(forResource: name, withExtension: "txt", subdirectory: "Fonts")
            #expect(url != nil, "\(name).txt missing from the app bundle")
        }
    }
}
