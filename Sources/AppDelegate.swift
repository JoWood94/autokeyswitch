import Carbon
import Cocoa
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let monitor = KeyboardMonitor()
    private var lastKind: KeyboardKind?
    private var lastKeyboardName = "—"
    private var retryTimer: Timer?
    private var shownLabel: String?
    private var swapTimer: Timer?
    private var swapRetry: Timer?
    /// The last layout the app selected itself, so that change isn't "learned".
    private var appSelectedID: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        monitor.onKeyDown = { [weak self] info in self?.keyboardUsed(info) }
        monitor.onKeyboardConnected = { [weak self] info in self?.keyboardConnected(info) }
        ModifierSwap.apply(Settings.swapOptionCommand)
        // Keep the icon in sync with the active layout, whoever changes it.
        // A menu bar app is never the active app, so ask for immediate delivery:
        // by default these notifications are held back while the app is inactive.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(inputSourceChanged),
            name: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil,
            suspensionBehavior: .deliverImmediately)
        startMonitoring()
        updateIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The swap lives in the HID system: leave the keyboards as they were.
        if Settings.swapOptionCommand { ModifierSwap.apply(false) }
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
        guard info.kind == .external, Settings.swapOptionCommand else { return }
        // The HID service behind the device shows up a moment after it.
        swapRetry?.invalidate()
        swapRetry = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in
            ModifierSwap.apply(true)
        }
    }

    private func keyboardUsed(_ info: KeyboardInfo) {
        lastKeyboardName = info.name
        // Switch only when moving from one keyboard to the other:
        // a layout picked by hand stays until you change keyboard.
        guard info.kind != lastKind else { return }
        lastKind = info.kind
        log("\(info.kind.label) keyboard: \(info.name) [\(info.transport)]")

        guard Settings.enabled, let target = Settings.sourceID(for: info.kind) else { return }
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
        } else if Settings.enabled, monitor.isRunning, let kind = lastKind {
            if Settings.sourceID(for: kind) != current {
                Settings.setSourceID(current, for: kind)
                log("learned \(kind.label) keyboard → \(current)")
            }
        }
        updateIcon()
    }

    /// The front key shows the active layout; when it changes, the two keys swap places.
    private func updateIcon() {
        guard let button = statusItem.button else { return }
        button.appearsDisabled = !Settings.enabled
        let label = monitor.isRunning ? InputSources.shortLabel(for: InputSources.current()) : "!"
        guard label != shownLabel else { return }
        let previous = shownLabel
        shownLabel = label
        swapTimer?.invalidate()
        guard let previous, previous != "!", label != "!" else {
            button.image = MenuBarIcon.image(label: label)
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

        let sources = InputSources.enabled()
        let kinds = [KeyboardKind.builtIn, .external]
        for kind in kinds {
            let current = Settings.sourceID(for: kind)
            let title = kind == .builtIn ? "Built-in keyboard" : "External keyboard"
            let layout = current.map(InputSources.name(for:)) ?? "Not set"
            let parent = NSMenuItem(title: "\(title): \(layout)", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for source in sources {
                let entry = item(source.name, #selector(chooseSource(_:)))
                entry.representedObject = [kind.rawValue, source.id]
                entry.state = source.id == current ? .on : .off
                sub.addItem(entry)
            }
            parent.submenu = sub
            menu.addItem(parent)
        }
        if kinds.contains(where: { Settings.sourceID(for: $0) == nil }) {
            let hint = NSMenuItem(title: "Tip: switch layout once while typing on each keyboard", action: nil, keyEquivalent: "")
            hint.isEnabled = false
            menu.addItem(hint)
        }

        menu.addItem(.separator())
        let swap = item("Swap ⌥ Option and ⌘ Command on External Keyboard", #selector(toggleSwapOptionCommand))
        swap.state = Settings.swapOptionCommand ? .on : .off
        swap.toolTip = "For PC-layout keyboards (Ctrl, Win, Alt): puts Command next to the space bar, as on a Mac."
        menu.addItem(swap)
        let login = item("Open at Login", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(item("Quit AutoKeySwitch", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
    }

    private func item(_ title: String, _ action: Selector, key: String = "", target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target ?? self
        return item
    }

    @objc private func toggleEnabled() {
        Settings.enabled.toggle()
        lastKind = nil // the next key press applies the right layout again
        updateIcon()
    }

    @objc private func toggleSwapOptionCommand() {
        Settings.swapOptionCommand.toggle()
        ModifierSwap.apply(Settings.swapOptionCommand)
    }

    @objc private func chooseSource(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String],
              let kind = KeyboardKind(rawValue: pair[0]) else { return }
        Settings.setSourceID(pair[1], for: kind)
        if lastKind == kind, Settings.enabled {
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
