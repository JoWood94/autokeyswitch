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

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        monitor.onKeyDown = { [weak self] info in self?.keyboardUsed(info) }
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

    // MARK: - Monitoraggio

    private func startMonitoring() {
        if monitor.start() {
            log("monitoring started")
            return
        }
        log("Input Monitoring permission missing, requesting it")
        KeyboardMonitor.requestAccess()
        // Appena l'utente concede il permesso, parte da solo.
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self, self.monitor.start() else { return }
            timer.invalidate()
            self.retryTimer = nil
            log("permission granted, monitoring started")
            self.updateIcon()
        }
    }

    private func keyboardUsed(_ info: KeyboardInfo) {
        lastKeyboardName = info.name
        // Cambia solo quando passi da una tastiera all'altra:
        // se cambi lingua a mano, la tua scelta resta finché non cambi tastiera.
        guard info.kind != lastKind else { return }
        lastKind = info.kind
        log("\(info.kind.label) keyboard: \(info.name) [\(info.transport)]")

        guard Settings.enabled else { return }
        let target = Settings.sourceID(for: info.kind)
        guard InputSources.currentID() != target else { return }
        let ok = InputSources.select(id: target)
        log(ok ? "→ \(target)" : "cannot select \(target): is it enabled in System Settings > Keyboard?")
        updateIcon()
    }

    // MARK: - Icona

    @objc private func inputSourceChanged() {
        updateIcon()
    }

    /// The front key shows the active layout; when it changes, the two keys swap places.
    private func updateIcon() {
        guard let button = statusItem.button else { return }
        button.appearsDisabled = !Settings.enabled
        let label = monitor.isRunning ? InputSources.shortLabel(for: InputSources.currentID()) : "!"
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
        for kind in [KeyboardKind.builtIn, .external] {
            let current = Settings.sourceID(for: kind)
            let title = kind == .builtIn ? "Built-in keyboard" : "External keyboard"
            let parent = NSMenuItem(title: "\(title): \(InputSources.name(for: current))", action: nil, keyEquivalent: "")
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

        menu.addItem(.separator())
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
        lastKind = nil // al prossimo tasto riapplica subito la lingua giusta
        updateIcon()
    }

    @objc private func chooseSource(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String],
              let kind = KeyboardKind(rawValue: pair[0]) else { return }
        Settings.setSourceID(pair[1], for: kind)
        if lastKind == kind, Settings.enabled { InputSources.select(id: pair[1]) }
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
