import AppKit
import Carbon

/// The physical shape macOS records for a keyboard (Keyboard Setup Assistant).
enum PhysicalShape: String {
    case ansi = "ANSI"
    case iso = "ISO"
    case jis = "JIS"
}

/// What the system knows about a keyboard's layout. macOS never knows the input source itself:
/// only the language printed on the keys (HID country code, sent by some keyboards such as Apple's)
/// or the physical shape (stored when Keyboard Setup Assistant identified it).
enum KeyboardHardware: CustomStringConvertible {
    case country(Int)
    case shape(PhysicalShape)
    case unknown

    static func read(for keyboard: KeyboardInfo) -> KeyboardHardware {
        if countryLanguages[keyboard.countryCode] != nil { return .country(keyboard.countryCode) }
        if let shape = storedShape(for: keyboard) { return .shape(shape) }
        return .unknown
    }

    var description: String {
        switch self {
        case .country(let code): "country \(code)"
        case .shape(let shape): shape.rawValue
        case .unknown: "unknown"
        }
    }

    /// The language of the layouts that fit, when the hardware says.
    var language: String? {
        switch self {
        case .country(let code): Self.countryLanguages[code]?.first
        case .shape(.ansi): "en"
        case .shape(.jis): "ja"
        case .shape(.iso), .unknown: nil
        }
    }

    /// HID country codes (HID Usage Tables, bCountryCode) → language codes of the layouts that fit.
    /// 32 (UK) and 33 (US) are told apart by `KeyboardSetup.compatible`.
    fileprivate static let countryLanguages: [Int: Set<String>] = [
        1: ["ar"], 2: ["fr", "nl"], 4: ["fr"], 5: ["cs"], 6: ["da"], 7: ["fi"], 8: ["fr"], 9: ["de"],
        10: ["el"], 11: ["he"], 12: ["hu"], 14: ["it"], 15: ["ja"], 16: ["ko"], 17: ["es"], 18: ["nl"],
        19: ["nb", "no"], 20: ["fa"], 21: ["pl"], 22: ["pt"], 23: ["ru"], 24: ["sk"], 25: ["es"],
        26: ["sv"], 27: ["fr"], 28: ["de"], 31: ["tr"], 32: ["en"], 33: ["en"], 35: ["tr"],
    ]

    /// Keyboard types are stored per keyboard model as "<product>-<vendor>-0".
    private static func storedShape(for keyboard: KeyboardInfo) -> PhysicalShape? {
        let domain = "com.apple.keyboardtype" as CFString
        CFPreferencesAppSynchronize(domain)
        let types = CFPreferencesCopyAppValue("keyboardtype" as CFString, domain) as? [String: Int]
        guard let type = types?["\(keyboard.productID)-\(keyboard.vendorID)-0"] else { return nil }
        switch Int(KBGetLayoutType(Int16(type))) {
        case kKeyboardANSI: return .ansi
        case kKeyboardISO: return .iso
        case kKeyboardJIS: return .jis
        default: return nil
        }
    }
}

/// Sets up keyboards that have no layout yet: picks the only layout that fits among the enabled
/// ones, or asks. Waits for Keyboard Setup Assistant when macOS opens it for the new keyboard.
final class KeyboardSetup: NSObject {
    /// A layout was assigned to a keyboard (already saved and enabled).
    var onAssigned: ((KeyboardInfo, InputSource) -> Void)?
    /// The user said the device isn't a keyboard (already saved as an override).
    var onNotKeyboard: ((KeyboardInfo) -> Void)?

    private enum Answer {
        case use(InputSource, swapOptionCommand: Bool)
        case later
        case notKeyboard
    }

    private static let assistantID = "com.apple.KeyboardSetupAssistant"
    /// Keyboard Setup Assistant opens a moment after the keyboard appears.
    private static let settleDelay: TimeInterval = 3

    private var queue: [KeyboardInfo] = []
    /// Keyboards the user chose to set up later: not asked again until reconnected.
    private var postponed = Set<String>()
    private var timer: Timer?
    private var busy = false

    override init() {
        super.init()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification, object: nil)
    }

    func keyboardConnected(_ keyboard: KeyboardInfo) {
        guard keyboard.kind == .external, Settings.sourceID(for: keyboard.id) == nil,
              !postponed.contains(keyboard.id), !queue.contains(where: { $0.id == keyboard.id })
        else { return }
        if let legacy = Settings.takeLegacyExternalSourceID(),
           let source = InputSources.enabled().first(where: { $0.id == legacy }) {
            log("\(keyboard.name) → \(legacy) (kept from the previous version)")
            assign(source, to: keyboard)
            return
        }
        log("new keyboard: \(keyboard.name) [\(keyboard.id)]")
        queue.append(keyboard)
        schedule(after: Self.settleDelay)
    }

    func keyboardDisconnected(id: String) {
        postponed.remove(id)
        queue.removeAll { $0.id == id }
    }

    // MARK: - Processing

    private func schedule(after delay: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.processQueue()
        }
    }

    private var assistantRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.assistantID).isEmpty
    }

    @objc private func appTerminated(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard app?.bundleIdentifier == Self.assistantID, !queue.isEmpty else { return }
        log("Keyboard Setup Assistant closed")
        schedule(after: 1) // let it save the keyboard type
    }

    private func processQueue() {
        guard !busy else { return }
        if assistantRunning {
            log("waiting for Keyboard Setup Assistant")
            return // appTerminated resumes
        }
        busy = true
        defer { busy = false }
        while !queue.isEmpty {
            let keyboard = queue.removeFirst()
            guard Settings.sourceID(for: keyboard.id) == nil else { continue } // set from the menu meanwhile
            setUp(keyboard)
        }
    }

    private func setUp(_ keyboard: KeyboardInfo) {
        let hardware = KeyboardHardware.read(for: keyboard)
        let enabled = InputSources.enabled()
        let fitting = Self.compatible(enabled, with: hardware)
        log("\(keyboard.name): hardware \(hardware), fitting enabled layouts \(fitting.map(\.id))")
        if fitting.count == 1 {
            assign(fitting[0], to: keyboard)
            return
        }
        switch ask(keyboard, hardware: hardware, fitting: fitting, enabled: enabled) {
        case .use(let source, let swap):
            Settings.setSwapsOptionCommand(swap, for: keyboard.id)
            assign(source, to: keyboard)
        case .later:
            postponed.insert(keyboard.id)
            log("\(keyboard.name): set up later")
        case .notKeyboard:
            Settings.setKeyboardOverride(false, for: keyboard.id)
            log("\(keyboard.name): not a keyboard")
            onNotKeyboard?(keyboard)
        }
    }

    private func assign(_ source: InputSource, to keyboard: KeyboardInfo) {
        guard InputSources.enable(source) else {
            log("cannot enable \(source.id)")
            return
        }
        Settings.setSourceID(source.id, for: keyboard.id)
        log("\(keyboard.name) → \(source.id)")
        onAssigned?(keyboard, source)
    }

    /// The layouts that fit what the hardware says. Empty when it says nothing.
    static func compatible(_ sources: [InputSource], with hardware: KeyboardHardware) -> [InputSource] {
        func language(_ s: InputSource) -> String { s.languages.first ?? "" }
        // English layouts for the US key shape; British and Irish ones follow the UK keyboard.
        func isUKEnglish(_ s: InputSource) -> Bool {
            language(s) == "en" && ["British", "Irish"].contains(where: s.layoutName.hasPrefix)
        }
        func isUSEnglish(_ s: InputSource) -> Bool { language(s) == "en" && !isUKEnglish(s) }

        switch hardware {
        case .country(33), .shape(.ansi): return sources.filter(isUSEnglish)
        case .country(32): return sources.filter(isUKEnglish)
        case .country(let code):
            let languages = KeyboardHardware.countryLanguages[code] ?? []
            return sources.filter { languages.contains(language($0)) }
        case .shape(.iso): return sources.filter { !isUSEnglish($0) && language($0) != "ja" }
        case .shape(.jis): return sources.filter { language($0) == "ja" }
        case .unknown: return []
        }
    }

    // MARK: - Dialog

    private var languagePopup: NSPopUpButton!
    private var layoutPopup: NSPopUpButton!
    private var useButton: NSButton!
    private var swapCheckbox: NSButton!
    private var candidates: [InputSource] = []
    private var firstChoices: [InputSource] = []

    /// Asks which input source to use, like System Settings does: a language, then one of its layouts.
    /// Enabled layouts come first. The user can also say it isn't a keyboard at all
    /// (a game controller or a mouse declaring a keyboard for its buttons).
    private func ask(_ keyboard: KeyboardInfo, hardware: KeyboardHardware,
                     fitting: [InputSource], enabled: [InputSource]) -> Answer {
        // Enabled sources (input methods included) plus every layout that can be added.
        var seen = Set<String>()
        candidates = (enabled + InputSources.layouts()).filter { seen.insert($0.id).inserted }
        firstChoices = fitting.isEmpty ? enabled : fitting + enabled.filter { s in !fitting.contains { $0.id == s.id } }

        let alert = NSAlert()
        alert.messageText = "New keyboard: \(keyboard.name)"
        alert.informativeText = Self.explanation(for: hardware, fitting: fitting.count)
        useButton = alert.addButton(withTitle: "Use Layout")
        alert.addButton(withTitle: "Later")
        alert.addButton(withTitle: "Not a Keyboard")

        languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged)
        layoutPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        layoutPopup.target = self
        layoutPopup.action = #selector(layoutChanged)

        // With hardware info the choice is the user's: nothing is picked for them.
        // Without it, the first enabled layout is the likely one.
        let preselected = hardware.language == nil && fitting.isEmpty ? firstChoices.first : nil
        let language = fitting.first.map(Self.language) ?? hardware.language
            ?? preselected.map(Self.language) ?? firstChoices.first.map(Self.language) ?? "en"
        fillLanguages(selecting: language)
        fillLayouts(for: language, selecting: preselected?.id)

        swapCheckbox = NSButton(checkboxWithTitle: "Swap ⌥ Option and ⌘ Command", target: nil, action: nil)
        swapCheckbox.state = Settings.swapsOptionCommand(keyboard.id) ? .on : .off
        swapCheckbox.toolTip = "For PC-layout keyboards (Ctrl, Win, Alt): puts Command next to the space bar, "
            + "as on a Mac. Leave it off for keyboards that already have Mac keys or a macOS mode."

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Language:"), languagePopup],
            [NSTextField(labelWithString: "Input source:"), layoutPopup],
            [NSGridCell.emptyContentView, swapCheckbox],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        languagePopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true
        layoutPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true
        grid.frame.size = grid.fittingSize
        alert.accessoryView = grid

        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = layoutPopup
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            let id = layoutPopup.selectedItem?.representedObject as? String
            let swap = swapCheckbox.state == .on
            return candidates.first { $0.id == id }.map { Answer.use($0, swapOptionCommand: swap) } ?? .later
        case .alertThirdButtonReturn:
            return .notKeyboard
        default:
            return .later
        }
    }

    private static func explanation(for hardware: KeyboardHardware, fitting: Int) -> String {
        let known: String
        switch hardware {
        case .country(let code):
            let language = KeyboardHardware.countryLanguages[code]?.first.flatMap(languageName) ?? "a"
            known = "The keyboard reports a \(language) layout. "
        case .shape(let shape): known = "macOS identified it as an \(shape.rawValue) keyboard. "
        case .unknown: known = ""
        }
        let several = fitting > 1 ? "More than one of your input sources fits it. " : ""
        return known + several + "Choose the input source to use when typing on this keyboard: "
            + "AutoKeySwitch will switch to it whenever you do. "
            + "If it isn't one of your input sources yet, it will be added."
    }

    private func fillLanguages(selecting selected: String) {
        let menu = NSMenu()
        let mine = Self.languages(of: firstChoices)
        let others = Self.languages(of: candidates).filter { !mine.contains($0) }
            .sorted { Self.languageName($0).localizedStandardCompare(Self.languageName($1)) == .orderedAscending }
        for (index, group) in [mine, others].enumerated() where !group.isEmpty {
            if index > 0, !mine.isEmpty { menu.addItem(.separator()) }
            for code in group {
                let item = NSMenuItem(title: Self.languageName(code), action: nil, keyEquivalent: "")
                item.representedObject = code
                menu.addItem(item)
            }
        }
        languagePopup.menu = menu
        if let item = menu.items.first(where: { $0.representedObject as? String == selected }) {
            languagePopup.select(item)
        }
    }

    private func fillLayouts(for language: String, selecting selected: String?) {
        let menu = NSMenu()
        let all = candidates.filter { Self.language($0) == language }
        let mine = firstChoices.filter { Self.language($0) == language }
        let others = all.filter { s in !mine.contains { $0.id == s.id } }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if selected == nil {
            let placeholder = NSMenuItem(title: "Choose…", action: nil, keyEquivalent: "")
            menu.addItem(placeholder)
        }
        for (index, group) in [mine, others].enumerated() where !group.isEmpty {
            if index > 0, !mine.isEmpty { menu.addItem(.separator()) }
            for source in group {
                let item = NSMenuItem(title: source.name, action: nil, keyEquivalent: "")
                item.representedObject = source.id
                menu.addItem(item)
            }
        }
        layoutPopup.menu = menu
        if let selected, let item = menu.items.first(where: { $0.representedObject as? String == selected }) {
            layoutPopup.select(item)
        } else {
            layoutPopup.selectItem(at: 0)
        }
        layoutChanged()
    }

    @objc private func languageChanged() {
        guard let code = languagePopup.selectedItem?.representedObject as? String else { return }
        fillLayouts(for: code, selecting: nil)
    }

    @objc private func layoutChanged() {
        useButton.isEnabled = layoutPopup.selectedItem?.representedObject is String
    }

    private static func language(_ source: InputSource) -> String { source.languages.first ?? "" }

    /// The language codes of `sources`, in order of first appearance.
    private static func languages(of sources: [InputSource]) -> [String] {
        var seen = Set<String>()
        return sources.map(language).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// In the app's own language, like the layout names macOS gives it ("English", "Italian").
    private static func languageName(_ code: String) -> String {
        let locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        return locale.localizedString(forLanguageCode: code)?.capitalized(with: locale) ?? code
    }
}
