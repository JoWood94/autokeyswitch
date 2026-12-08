import Carbon

struct InputSource {
    let id: String
    let name: String
    let languages: [String]
    let isEnabled: Bool
    fileprivate let ref: TISInputSource

    /// Last part of the ID: "Italian-Pro", "USInternational-PC"…
    var layoutName: String { id.components(separatedBy: ".").last ?? id }
}

/// Keyboard input sources (layouts) enabled in System Settings.
enum InputSources {
    static func enabled() -> [InputSource] {
        let filter = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource!,
            kTISPropertyInputSourceIsSelectCapable: true,
        ] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource]
        else { return [] }
        return list.map(make)
    }

    /// Every keyboard layout installed on this Mac, enabled or not.
    static func installed() -> [InputSource] {
        let filter = [kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource!] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        else { return [] }
        return list.map(make)
    }

    /// Every keyboard layout that can be added in System Settings, enabled or not.
    static func layouts() -> [InputSource] {
        let filter = [
            kTISPropertyInputSourceType: kTISTypeKeyboardLayout!,
            kTISPropertyInputSourceIsEnableCapable: true,
        ] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        else { return [] }
        return list.map(make)
    }

    /// Adds a layout to the input sources, as System Settings → Keyboard → Text Input does.
    @discardableResult
    static func enable(_ source: InputSource) -> Bool {
        source.isEnabled || TISEnableInputSource(source.ref) == noErr
    }

    static func current() -> InputSource {
        make(TISCopyCurrentKeyboardInputSource().takeRetainedValue())
    }

    static func currentID() -> String {
        current().id
    }

    @discardableResult
    static func select(id: String) -> Bool {
        guard let source = enabled().first(where: { $0.id == id }) else { return false }
        return select(source)
    }

    @discardableResult
    static func select(_ source: InputSource) -> Bool {
        TISSelectInputSource(source.ref) == noErr
    }

    static func name(for id: String) -> String {
        enabled().first(where: { $0.id == id })?.name ?? id
    }

    /// Two-letter tag for the menu bar key: "US", "IT", "DE"…
    /// Read from the source itself, so it works for any layout.
    static func shortLabel(for source: InputSource) -> String {
        let layout = source.layoutName
        let language = source.languages.first ?? ""
        // Layouts whose language code alone would be ambiguous.
        let byLayout = ["US": "US", "British": "UK", "Brazilian": "BR", "Australian": "AU", "Irish": "IE"]
        if let tag = byLayout.first(where: { layout.hasPrefix($0.key) })?.value { return tag }
        if layout.hasPrefix("ABC"), language == "en" { return "US" }
        // Ukrainian's language code ("uk") would read as United Kingdom.
        if language == "uk" { return "UA" }
        if language.count >= 2 { return String(language.prefix(2)).uppercased() }
        return String(layout.filter(\.isLetter).prefix(2)).uppercased()
    }

    private static func make(_ ref: TISInputSource) -> InputSource {
        InputSource(
            id: string(ref, kTISPropertyInputSourceID),
            name: string(ref, kTISPropertyLocalizedName),
            languages: strings(ref, kTISPropertyInputSourceLanguages),
            isEnabled: bool(ref, kTISPropertyInputSourceIsEnabled),
            ref: ref)
    }

    private static func string(_ ref: TISInputSource, _ key: CFString) -> String {
        guard let ptr = TISGetInputSourceProperty(ref, key) else { return "" }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    private static func bool(_ ref: TISInputSource, _ key: CFString) -> Bool {
        guard let ptr = TISGetInputSourceProperty(ref, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue())
    }

    private static func strings(_ ref: TISInputSource, _ key: CFString) -> [String] {
        guard let ptr = TISGetInputSourceProperty(ref, key) else { return [] }
        return Unmanaged<CFArray>.fromOpaque(ptr).takeUnretainedValue() as? [String] ?? []
    }
}
