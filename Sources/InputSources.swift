import Carbon

struct InputSource {
    let id: String
    let name: String
    let languages: [String]
    fileprivate let ref: TISInputSource
}

/// Sorgenti di input da tastiera (layout) abilitate in Impostazioni di Sistema.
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

    static func currentID() -> String {
        make(TISCopyCurrentKeyboardInputSource().takeRetainedValue()).id
    }

    @discardableResult
    static func select(id: String) -> Bool {
        guard let source = enabled().first(where: { $0.id == id }) else { return false }
        return TISSelectInputSource(source.ref) == noErr
    }

    static func name(for id: String) -> String {
        enabled().first(where: { $0.id == id })?.name ?? id
    }

    /// Two-letter tag for the menu bar key: "US", "IT", "DE"…
    static func shortLabel(for id: String) -> String {
        let layout = id.components(separatedBy: ".").last ?? id
        if layout.hasPrefix("US") || layout.hasPrefix("ABC") { return "US" }
        if layout.hasPrefix("British") { return "UK" }
        if let language = enabled().first(where: { $0.id == id })?.languages.first {
            return String(language.prefix(2)).uppercased()
        }
        return String(layout.prefix(2)).uppercased()
    }

    private static func make(_ ref: TISInputSource) -> InputSource {
        InputSource(
            id: string(ref, kTISPropertyInputSourceID),
            name: string(ref, kTISPropertyLocalizedName),
            languages: strings(ref, kTISPropertyInputSourceLanguages),
            ref: ref)
    }

    private static func string(_ ref: TISInputSource, _ key: CFString) -> String {
        guard let ptr = TISGetInputSourceProperty(ref, key) else { return "" }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    private static func strings(_ ref: TISInputSource, _ key: CFString) -> [String] {
        guard let ptr = TISGetInputSourceProperty(ref, key) else { return [] }
        return Unmanaged<CFArray>.fromOpaque(ptr).takeUnretainedValue() as? [String] ?? []
    }
}
