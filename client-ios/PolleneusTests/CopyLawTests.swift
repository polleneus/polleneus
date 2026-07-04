import Foundation
import Testing

/// The copy-law gate (I1 DoD) — Swift mirror of the Android `CopyLawTest`: design-system §6's
/// banned list, enforced over every string literal in the app source tree (UI copy, log lines —
/// copy is copy). The two gates must not drift: changing either banned list is a copy-review
/// decision made on both, never a local convenience.
///
/// A hit is either a defect or a deliberate honest NEGATION ("There is no invisible mode."),
/// which must be allowlisted here explicitly, with the burden on the reviewer. This test is a
/// floor, not the audit: the human §5/§6 pass still runs on every PR.
struct CopyLawTests {

    /// Banned everywhere (brief §3, design system §6). Case-insensitive.
    /// (Patterns stored as strings — `Regex` is not Sendable, so under Swift 6 strict
    /// concurrency the compiled forms are built per test run, not shared statically.)
    private static let bannedPatterns: [String] = [
        #"\banonymous\b"#,
        #"\banonymously\b"#,
        #"\banonymity\b"#,
        #"\buntraceable\b"#,
        #"\bundetectable\b"#,
        #"\binvisible\b"#,
        #"can'?not? be tracked"#,
        #"military[- ]grade"#,
        #"\bunbreakable\b"#,
        #"nsa[- ]proof"#,
        #"\bsecure\b"#,       // unqualified "secure" is a claim; IQ6: say "hardware-backed"
        #"\bguaranteed?\b"#,
        #"\bdelivered\b"#,
        #"\bdelivery\b"#,     // only honest negations may pass
        #"\bonline\b"#,       // presence doesn't exist here
        #"\boffline\b"#,
        #"forward[- ]secre"#, // FS is DEFERRED; no implication
    ]

    private static func bannedRegexes() -> [Regex<AnyRegexOutput>] {
        // .simple word boundaries: Swift Regex defaults \b to Unicode UAX #29, under which
        // e.g. "state:online" and "delivery's" would NOT match — Kotlin/Java's \b would.
        // Parity with the Android gate requires the simple (\w/\W) semantics.
        bannedPatterns.map { try! Regex($0).ignoresCase().wordBoundaryKind(.simple) }
    }

    /// Honest negations / required disclosures, allowed by exact phrase AND file — an
    /// exemption never leaks past the screen that earned it. Adding here is a copy-review
    /// decision, not a convenience. (Mirrors the Android list entry-for-entry; the remaining
    /// Android entries arrive with their screens at I2b/I2c.)
    private static let allowedPhrases: [(file: String, phrase: String)] = [
        // contacts footer — "presence doesn't exist here" (design system §5, required line)
        (file: "ContactsScreen.swift", phrase: "no online/offline dots"),
        // compose release button — negation of the promise, per design system §5
        (file: "ComposeScreen.swift", phrase: "no delivery promise"),
        // onboarding deal row — the §3 must-disclose "no invisible mode" (honest negation)
        (file: "OnboardingFlow.swift", phrase: "There is no invisible mode."),
        // what-this-protects: delivery is DISCLOSED as not-protected (the B3 not-protected row)
        (file: "WhatThisProtectsScreen.swift", phrase: "Delivery"),
        // ("not delivery proof" for the local pickup-hint label lands with that hint — I4/real
        //  transport; an allowlist entry never precedes the copy that earns it.)
    ]

    @Test func clientCopyContainsNoBannedClaims() throws {
        let root = Self.sourceRoot()
        try #require(FileManager.default.fileExists(atPath: root.path),
                     "app source root not found — the gate must fail loudly, never skip silently")

        let files = try Self.swiftFiles(under: root)
        try #require(!files.isEmpty,
                     "no Swift files found under the app source root — the gate scanned nothing")

        let banned = Self.bannedRegexes()
        var violations: [String] = []
        for file in files {
            let allowedHere = Self.allowedPhrases.filter { $0.file == file.lastPathComponent }.map(\.phrase)
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() {
                for literal in Self.stringLiterals(in: line) {
                    let cleaned = allowedHere.reduce(literal) { $0.replacingOccurrences(of: $1, with: "") }
                    for rx in banned {
                        if let m = cleaned.firstMatch(of: rx) {
                            violations.append("\(file.lastPathComponent):\(i + 1) banned \"\(cleaned[m.range])\" in: \(literal)")
                        }
                    }
                }
            }
        }
        #expect(violations.isEmpty,
                "Copy-law violations (design system §6). Fix the copy or — for an honest negation only — allowlist the exact phrase:\n\(violations.joined(separator: "\n"))")
    }

    @Test func northStarWordingIsSingleSourced() throws {
        // "Quote it, not paraphrase it" (design system §5): the canonical sentence lives in
        // exactly one file — HonestyComponents.swift's NorthStar — and both onboarding and
        // what-this-protects render it by calling that component (I2c tightening).
        let root = Self.sourceRoot()
        try #require(FileManager.default.fileExists(atPath: root.path))
        let files = try Self.swiftFiles(under: root)
        try #require(!files.isEmpty,
                     "no Swift files found under the app source root — the gate scanned nothing")
        let hits = try files
            .filter { try String(contentsOf: $0, encoding: .utf8)
                .contains("What you say, and who you say it to, are hidden.") }
            .map(\.lastPathComponent)
        #expect(hits == ["HonestyComponents.swift"],
                "the canonical north-star sentence must live only in HonestyComponents.swift (found: \(hits))")
    }

    // MARK: - mechanics (mirrors the Kotlin gate's line-based scan, limitations and all)

    /// String literals on one line; ignores line/doc/block-comment lines (comments may quote
    /// banned words while explaining why they're banned). Deliberate parity with the Kotlin
    /// scanner: multi-line ("""…""") literal bodies are not parsed (raw #"…"# bodies are caught
    /// incidentally by the quote regex), and text after "//" is dropped even inside a literal —
    /// app copy therefore lives in plain one-line literals; a style change here is a gate change
    /// on BOTH platforms, reviewed together.
    private static func stringLiterals(in line: String) -> [String] {
        let t = line.drop(while: { $0 == " " || $0 == "\t" })
        if t.hasPrefix("//") || t.hasPrefix("*") || t.hasPrefix("/*") { return [] }
        let code = line.components(separatedBy: "//").first ?? line
        let rx = #/"((?:[^"\\]|\\.)*)"/#
        return code.matches(of: rx).map { String($0.1) }
    }

    private static func swiftFiles(under root: URL) throws -> [URL] {
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        return e.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// …/client-ios/PolleneusTests/CopyLawTests.swift → …/client-ios/Polleneus
    /// (#filePath is compile-time: on CI this is the checkout path, readable from the
    /// Simulator-hosted test process — same pattern as fixture-loading tests.)
    private static func sourceRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // PolleneusTests/
            .deletingLastPathComponent()   // client-ios/
            .appendingPathComponent("Polleneus")
    }
}
