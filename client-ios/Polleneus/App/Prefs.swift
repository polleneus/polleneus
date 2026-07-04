import Foundation

/// The two facts that must survive relaunch (design system §5 Settings is otherwise stateless).
/// No message/contact/key state lives here — the controller owns durable data (I3); "nothing is
/// archived" stays literally true at I2c. Panic clears these too (CT-4 / factory-fresh).
@Observable
final class Prefs {
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private enum Key {
        static let onboarded = "pn.onboarded"
        static let defaultTtlIndex = "pn.defaultTtlIndex"
    }

    var onboarded: Bool {
        get { defaults.bool(forKey: Key.onboarded) }
        set { defaults.set(newValue, forKey: Key.onboarded) }
    }

    /// Clamped on read so a corrupt/out-of-range value can never index `Ttl.choices` out of bounds.
    var defaultTtlIndex: Int {
        get {
            guard defaults.object(forKey: Key.defaultTtlIndex) != nil else { return Ttl.defaultIndex }
            let raw = defaults.integer(forKey: Key.defaultTtlIndex)
            return Ttl.choices.indices.contains(raw) ? raw : Ttl.defaultIndex
        }
        set { defaults.set(newValue, forKey: Key.defaultTtlIndex) }
    }

    /// Factory-fresh: panic wipes prefs too, so nothing about prior use survives.
    func reset() {
        defaults.removeObject(forKey: Key.onboarded)
        defaults.removeObject(forKey: Key.defaultTtlIndex)
    }
}
