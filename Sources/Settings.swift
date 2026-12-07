import Foundation

enum Settings {
    private static let defaults = UserDefaults.standard

    static var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }

    /// Swap the left Option and Command keys on external keyboards (PC layout → Mac order).
    static var swapOptionCommand: Bool {
        get { defaults.bool(forKey: "swapOptionCommand") }
        set { defaults.set(newValue, forKey: "swapOptionCommand") }
    }

    /// The layout for a kind of keyboard, or nil until the user picks or teaches one.
    static func sourceID(for kind: KeyboardKind) -> String? {
        defaults.string(forKey: "source.\(kind.rawValue)")
    }

    static func setSourceID(_ id: String, for kind: KeyboardKind) {
        defaults.set(id, forKey: "source.\(kind.rawValue)")
    }
}
