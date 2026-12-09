import Carbon
import Cocoa
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let monitor = KeyboardMonitor()
    private let setup = KeyboardSetup()
    /// The keyboard typed on last (`KeyboardInfo.id`).
    private var lastKeyboardID: String?
    private var lastKeyboardName = "—"
    private var retryTimer: Timer?
    private var shownLabel: String?
    private var shownSingle = false
    private var swapTimer: Timer?
    private var swapRetry: Timer?
    private var swapAttempts = 0
    /// The last layout the app selected itself, so that change isn't "learned".
    private var appSelectedID: String?
    /// Quits normally on SIGTERM (pkill, install script), so the cleanup below runs.
    private var terminationSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        monitor.onKeyDown = { [weak self] info in self?.keyboardUsed(info) }
        monitor.onKeyboardConnected = { [weak self] info in self?.keyboardConnected(info) }
        monitor.onKeyboardRemoved = { [weak self] info in self?.keyboardRemoved(info) }
        setup.onAssigned = { [weak self] keyboard, source in self?.layoutAssigned(source, to: keyboard) }
        setup.onNotKeyboard = { [weak self] _ in self?.keyboardOverrideChanged() }
        signal(SIGTERM, SIG_IGN)
        terminationSignal = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        terminationSignal?.setEventHandler { NSApp.terminate(nil) }
        terminationSignal?.resume()
        // Keep the icon in sync with the active layout, whoever changes it.
        // A menu bar app is never the active app, so ask for immediate delivery:
        // by default these notifications are held back while the app is inactive.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(inputSourceChanged),
            name: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil,
            suspensionBehavior: .deliverImmediately)
        Settings.migrateLegacySwap()
        startMonitoring()
        // The system may list the keyboards before the callbacks are set: catch up.
        monitor.connectedKeyboards().forEach(keyboardConnected)
        applySwap()
        updateIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The swap lives in the HID system: leave the keyboards as they were.
        swapRetry?.invalidate()
        ModifierSwap.apply(to: [])
    }

    // MARK: - Monitoring

    private func startMonitoring() {
        if monitor.start() {
            log("monitoring started")
            return
        }
        log("Input Monitoring permission missing, requesting it")
        KeyboardMonitor.requestAccess()
        // Starts on its own as soon as the user grants the permission.
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self, self.monitor.start() else { return }
            timer.invalidate()
            self.retryTimer = nil
            log("permission granted, monitoring started")
            self.updateIcon()
        }
    }

    private func keyboardConnected(_ info: KeyboardInfo) {
        updateIcon()
        guard info.kind == .external else { return }
        setup.keyboardConnected(info)
        applySwap()
    }

    /// Swaps Option and Command on the keyboards that have it on (`Settings.swapOptionCommandKeyboards`).
    /// A reconnected keyboard gets a new HID service, which may show up a moment after the keyboard:
    /// until each connected one has its service, try again.
    private func applySwap() {
        swapRetry?.invalidate()
        swapAttempts = 0
        trySwap()
    }

    private func trySwap() {
        let wanted = Settings.swapOptionCommandKeyboards
        let connected = Set(monitor.connectedKeyboards().map(\.id))
        let missing = wanted.intersection(connected).subtracting(ModifierSwap.apply(to: wanted))
        guard !missing.isEmpty else { return }
        swapAttempts += 1
        guard swapAttempts <= 40 else {
            log("no HID service for \(missing.sorted()) after 10 s: Option/Command not swapped")
            return
        }
        swapRetry = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: false) { [weak self] _ in
            self?.trySwap()
        }
    }

    private func keyboardRemoved(_ info: KeyboardInfo) {
        log("keyboard removed: \(info.name)")
        setup.keyboardDisconnected(id: info.id)
        if lastKeyboardID == info.id { lastKeyboardID = nil }
        updateIcon()
    }

    private func layoutAssigned(_ source: InputSource, to keyboard: KeyboardInfo) {
        applySwap() // the setup dialog may have turned the swap on
        guard Settings.enabled, lastKeyboardID == keyboard.id else { return }
        appSelectedID = source.id
        InputSources.select(source)
        updateIcon()
    }

    private func keyboardUsed(_ info: KeyboardInfo) {
        lastKeyboardName = info.name
        // Switch only when moving from one keyboard to the other:
        // a layout picked by hand stays until you change keyboard.
        guard info.id != lastKeyboardID else { return }
        lastKeyboardID = info.id
        log("\(info.kind.label) keyboard: \(info.name) [\(info.id), \(info.transport)]")

        guard Settings.enabled else { return }
        guard let target = Settings.sourceID(for: info.id) else {
            // The built-in keyboard is never left without a layout: it keeps the one in use.
            // External keyboards are set up when connected (KeyboardSetup).
            if info.kind == .builtIn {
                let current = InputSources.currentID()
                Settings.setSourceID(current, for: info.id)
                log("built-in keyboard → \(current)")
            }
            return
        }
        guard InputSources.currentID() != target else { return }
        appSelectedID = target
        let ok = InputSources.select(id: target)
        log(ok ? "→ \(target)" : "cannot select \(target): is it enabled in System Settings > Keyboard?")
        updateIcon()
    }

    // MARK: - Icon

    @objc private func inputSourceChanged() {
        // Learn: a layout the user picks while typing on a keyboard becomes that keyboard's layout.
        let current = InputSources.currentID()
        if current == appSelectedID {
            appSelectedID = nil
        } else if Settings.enabled, monitor.isRunning, let keyboard = lastKeyboardID {
            if Settings.sourceID(for: keyboard) != current {
                Settings.setSourceID(current, for: keyboard)
                log("learned \(lastKeyboardName) → \(current)")
            }
        }
        updateIcon()
    }

    /// The front key shows the active layout; when it changes, the two keys swap places.
    /// With a single keyboard connected the icon is a single key.
    private func updateIcon() {
        guard let button = statusItem.button else { return }
        button.appearsDisabled = !Settings.enabled
        let label = monitor.isRunning ? InputSources.shortLabel(for: InputSources.current()) : "!"
        let single = monitor.isRunning && monitor.connectedKeyboards().count <= 1
        guard label != shownLabel || single != shownSingle else { return }
        let previous = shownLabel
        let modeChanged = single != shownSingle
        shownLabel = label
        shownSingle = single
        swapTimer?.invalidate()
        guard let previous, previous != "!", label != "!", !single, !modeChanged else {
            button.image = MenuBarIcon.image(label: label, single: single)
            return
        }
        let start = ProcessInfo.processInfo.systemUptime
        let duration = 0.3
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            let progress = (ProcessInfo.processInfo.systemUptime - start) / duration
            self?.statusItem.button?.image = MenuBarIcon.swapFrame(from: previous, to: label, progress: progress)
            if progress >= 1 { timer.invalidate() }
        }
        RunLoop.main.add(timer, forMode: .common)
        swapTimer = timer
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !monitor.isRunning {
            menu.addItem(item("⚠︎ Grant Input Monitoring Permission…", #selector(openInputMonitoringSettings)))
            menu.addItem(.separator())
        }

        let last = NSMenuItem(title: "Last keyboard: \(lastKeyboardName)", action: nil, keyEquivalent: "")
        last.isEnabled = false
        menu.addItem(last)

        let toggle = item("Enabled", #selector(toggleEnabled))
        toggle.state = Settings.enabled ? .on : .off
        menu.addItem(toggle)
        menu.addItem(.separator())

        // The built-in keyboard, then each connected external keyboard.
        let sources = InputSources.enabled()
        let connected = monitor.connectedKeyboards()
        let externals = connected.filter { $0.kind == .external }
        var rows = [(id: KeyboardInfo.builtInID, title: "Built-in keyboard")]
        rows += externals.map { (id: $0.id, title: $0.name) }
        for row in rows {
            let current = Settings.sourceID(for: row.id)
            let layout = current.map(InputSources.name(for:)) ?? "Not set"
            let parent = NSMenuItem(title: "\(row.title): \(layout)", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for source in sources {
                let entry = item(source.name, #selector(chooseSource(_:)))
                entry.representedObject = [row.id, source.id]
                entry.state = source.id == current ? .on : .off
                sub.addItem(entry)
            }
            if row.id != KeyboardInfo.builtInID {
                sub.addItem(.separator())
                let swap = item("Swap ⌥ Option and ⌘ Command", #selector(toggleSwapOptionCommand(_:)))
                swap.representedObject = row.id
                swap.state = Settings.swapsOptionCommand(row.id) ? .on : .off
                swap.toolTip = "For PC-layout keyboards (Ctrl, Win, Alt): puts Command next to the space bar, "
                    + "as on a Mac. Leave it off for keyboards that already have Mac keys or a macOS mode."
                sub.addItem(swap)
            }
            parent.submenu = sub
            menu.addItem(parent)
        }

        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        settings.submenu = settingsMenu()
        menu.addItem(settings)
        menu.addItem(item("Quit AutoKeySwitch", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
    }

    private func settingsMenu() -> NSMenu {
        let menu = NSMenu()

        // Every connected device that declares a keyboard. Mice and game controllers do too, for their
        // buttons: they're unchecked unless marked; a real keyboard that doesn't look like one can be checked.
        let header = NSMenuItem(title: "Use as Keyboard", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        let devices = monitor.externalDevices()
        if devices.isEmpty {
            let none = NSMenuItem(title: "No external devices connected", action: nil, keyEquivalent: "")
            none.isEnabled = false
            none.indentationLevel = 1
            menu.addItem(none)
        }
        for device in devices {
            let entry = item(device.name, #selector(toggleKeyboardOverride(_:)))
            entry.representedObject = device.id
            entry.state = KeyboardMonitor.isKeyboard(device) ? .on : .off
            entry.indentationLevel = 1
            menu.addItem(entry)
        }

        menu.addItem(.separator())
        let login = item("Open at Login", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        return menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "", target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target ?? self
        return item
    }

    @objc private func toggleEnabled() {
        Settings.enabled.toggle()
        lastKeyboardID = nil // the next key press applies the right layout again
        updateIcon()
    }

    @objc private func toggleKeyboardOverride(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let device = monitor.externalDevices().first(where: { $0.id == id }) else { return }
        let isKeyboard = !KeyboardMonitor.isKeyboard(device)
        // Store an override only when it differs from what the hardware says.
        Settings.setKeyboardOverride(isKeyboard == device.looksLikeKeyboard ? nil : isKeyboard, for: id)
        log("\(device.name): \(isKeyboard ? "used" : "not used") as a keyboard")
        keyboardOverrideChanged()
    }

    private func keyboardOverrideChanged() {
        monitor.refresh() // reports the device as connected (and sets it up) or removed
        applySwap()
    }

    @objc private func toggleSwapOptionCommand(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        Settings.setSwapsOptionCommand(!Settings.swapsOptionCommand(id), for: id)
        applySwap()
    }

    @objc private func chooseSource(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String] else { return }
        Settings.setSourceID(pair[1], for: pair[0])
        if lastKeyboardID == pair[0], Settings.enabled {
            appSelectedID = pair[1]
            InputSources.select(id: pair[1])
        }
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change the Open at Login setting"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func openInputMonitoringSettings() {
        KeyboardMonitor.requestAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }
}
