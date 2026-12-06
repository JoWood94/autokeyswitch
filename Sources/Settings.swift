import Foundation

enum Settings {
    private static let defaults = UserDefaults.standard

    static let defaultSources: [KeyboardKind: String] = [
        .builtIn: "com.apple.keylayout.Italian-Pro",
        .external: "com.apple.keylayout.USInternational-PC",
    ]

    static var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }

    static func sourceID(for kind: KeyboardKind) -> String {
        defaults.string(forKey: "source.\(kind.rawValue)") ?? defaultSources[kind]!
    }

    static func setSourceID(_ id: String, for kind: KeyboardKind) {
        defaults.set(id, forKey: "source.\(kind.rawValue)")
    }
}
