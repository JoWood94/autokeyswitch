import Foundation

enum Settings {
    private static let defaults = UserDefaults.standard

    static var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }

    /// External keyboards (`KeyboardInfo.id`) whose left Option and Command keys are swapped
    /// (PC layout → Mac order), minus those the user said aren't keyboards.
    static var swapOptionCommandKeyboards: Set<String> {
        Set(defaults.stringArray(forKey: "swapOptionCommand.keyboards") ?? [])
            .filter { keyboardOverride(for: $0) != false }
    }

    static func swapsOptionCommand(_ keyboard: String) -> Bool {
        swapOptionCommandKeyboards.contains(keyboard)
    }

    static func setSwapsOptionCommand(_ on: Bool, for keyboard: String) {
        var ids = Set(defaults.stringArray(forKey: "swapOptionCommand.keyboards") ?? [])
        if on { ids.insert(keyboard) } else { ids.remove(keyboard) }
        defaults.set(ids.sorted(), forKey: "swapOptionCommand.keyboards")
    }

    /// Older versions had a single switch for every external keyboard. Turned on, it becomes
    /// the setting of each keyboard set up so far; either way it is then forgotten.
    static func migrateLegacySwap() {
        guard let on = defaults.object(forKey: "swapOptionCommand") as? Bool else { return }
        defaults.removeObject(forKey: "swapOptionCommand")
        guard on else { return }
        let prefix = "source.keyboard."
        let keyboards = defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        keyboards.forEach { setSwapsOptionCommand(true, for: $0) }
        log("Option/Command swap kept for \(keyboards.sorted())")
    }

    /// Whether the user said a device (`KeyboardInfo.id`) is a keyboard or not, whatever it looks like:
    /// a keyboard with a built-in touchpad and no Caps Lock LED, a game controller that looks like one.
    /// nil = decide from the hardware.
    static func keyboardOverride(for device: String) -> Bool? {
        (defaults.dictionary(forKey: "keyboardOverrides") as? [String: Bool])?[device]
    }

    static func setKeyboardOverride(_ isKeyboard: Bool?, for device: String) {
        var overrides = defaults.dictionary(forKey: "keyboardOverrides") as? [String: Bool] ?? [:]
        overrides[device] = isKeyboard
        defaults.set(overrides, forKey: "keyboardOverrides")
    }

    /// The layout for a keyboard (`KeyboardInfo.id`), or nil until it is set up.
    static func sourceID(for keyboard: String) -> String? {
        defaults.string(forKey: key(for: keyboard))
    }

    static func setSourceID(_ id: String, for keyboard: String) {
        defaults.set(id, forKey: key(for: keyboard))
    }

    /// The layout older versions kept for every external keyboard. Read once, then forgotten:
    /// it goes to the first external keyboard that has no layout of its own.
    static func takeLegacyExternalSourceID() -> String? {
        guard let id = defaults.string(forKey: "source.external") else { return nil }
        defaults.removeObject(forKey: "source.external")
        return id
    }

    private static func key(for keyboard: String) -> String {
        // The built-in keyboard keeps the key older versions used.
        keyboard == KeyboardInfo.builtInID ? "source.builtIn" : "source.keyboard.\(keyboard)"
    }
}
