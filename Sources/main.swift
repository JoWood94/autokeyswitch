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
    for kb in monitor.connectedKeyboards() {
        print(String(format: "  %-40@ %-9@ transport=%@ vid=0x%04X pid=0x%04X",
                     kb.name, kb.kind.label, kb.transport, kb.vendorID, kb.productID))
    }
    print("\nEnabled input sources (current: \(InputSources.currentID())):")
    for source in InputSources.enabled() {
        print("  \(source.id)  —  \(source.name)")
    }
    print("\nSettings: built-in → \(Settings.sourceID(for: .builtIn) ?? "not set"), external → \(Settings.sourceID(for: .external) ?? "not set")")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
