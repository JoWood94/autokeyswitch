import Cocoa

let verbose = CommandLine.arguments.contains("--verbose")

func log(_ message: String) {
    guard verbose else { return }
    print("[AutoKeySwitch] \(message)")
    fflush(stdout)
}

// --list: print the connected keyboards and how they are classified, then exit.
if CommandLine.arguments.contains("--list") {
    let monitor = KeyboardMonitor()
    print("Input Monitoring permission: \(KeyboardMonitor.accessGranted ? "granted" : "NOT granted")")
    print("\nKeyboards:")
    for (kb, typing) in monitor.connectedDevices() {
        print(String(format: "  %-40@ %-9@ transport=%@ id=%@ keyboard=%@ country=%d hardware=%@ layout=%@",
                     kb.name, kb.kind.label, kb.transport, kb.id, typing ? "yes" : "no", kb.countryCode,
                     "\(KeyboardHardware.read(for: kb))", Settings.sourceID(for: kb.id) ?? "not set"))
    }
    print("\nEnabled input sources (current: \(InputSources.currentID())):")
    for source in InputSources.enabled() {
        print("  \(source.id)  —  \(source.name)")
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
