import Foundation
import IOKit.hid

enum KeyboardKind: String {
    case builtIn
    case external

    var label: String { self == .builtIn ? "built-in" : "external" }
}

struct KeyboardInfo {
    let name: String
    let kind: KeyboardKind
    let transport: String
    let vendorID: Int
    let productID: Int
    /// HID country code (0 = the keyboard doesn't say).
    let countryCode: Int
    /// Set by `KeyboardMonitor` when one of the device's interfaces looks like a real keyboard.
    var looksLikeKeyboard = false

    static let builtInID = "builtin"

    /// Identifies a physical keyboard: one per model, shared by all its HID interfaces.
    var id: String {
        if kind == .builtIn { return Self.builtInID }
        if vendorID == 0, productID == 0 { return "name:\(name)" }
        return String(format: "%04x:%04x", vendorID, productID)
    }
}

/// Listens to key presses on every HID keyboard and reports which keyboard they came from.
/// Devices that only present a keyboard interface (mice and game controllers sending keys from their
/// buttons) are ignored.
/// Requires the Input Monitoring permission.
final class KeyboardMonitor {
    var onKeyDown: ((KeyboardInfo) -> Void)?
    /// A keyboard was connected (also called once for each keyboard already connected at start).
    var onKeyboardConnected: ((KeyboardInfo) -> Void)?
    /// A keyboard was disconnected.
    var onKeyboardRemoved: ((KeyboardInfo) -> Void)?

    private let manager: IOHIDManager
    private var isOpen = false
    /// Connected keyboards by `KeyboardInfo.id`, refreshed when devices come and go.
    private var keyboards: [String: KeyboardInfo] = [:]
    /// Every connected device that declares a keyboard, keyboard or not, by `KeyboardInfo.id`.
    private var devices: [String: KeyboardInfo] = [:]

    init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

        let deviceMatch: [String: Any] = [
            kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey: kHIDUsage_GD_Keyboard,
        ]
        IOHIDManagerSetDeviceMatching(manager, deviceMatch as CFDictionary)
        IOHIDManagerSetInputValueMatching(
            manager, [kIOHIDElementUsagePageKey: kHIDPage_KeyboardOrKeypad] as CFDictionary)

        IOHIDManagerRegisterInputValueCallback(manager, { context, _, _, value in
            guard let context else { return }
            Unmanaged<KeyboardMonitor>.fromOpaque(context).takeUnretainedValue().handle(value)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, _ in
            guard let context else { return }
            Unmanaged<KeyboardMonitor>.fromOpaque(context).takeUnretainedValue().devicesChanged()
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, _ in
            guard let context else { return }
            let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(context).takeUnretainedValue()
            // The device may still be listed while its removal is reported.
            DispatchQueue.main.async { monitor.devicesChanged() }
        }, Unmanaged.passUnretained(self).toOpaque())

        // commonModes: keep receiving events while the menu is open.
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    static var accessGranted: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    static func requestAccess() {
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    var isRunning: Bool { isOpen }

    @discardableResult
    func start() -> Bool {
        if isOpen { return true }
        guard Self.accessGranted else { return false }
        isOpen = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess
        return isOpen
    }

    /// Every HID interface that declares itself a keyboard, with whether it looks like a real one.
    /// A keyboard may appear more than once (one entry per interface).
    func connectedDevices() -> [(info: KeyboardInfo, typing: Bool)] {
        guard let set = IOHIDManagerCopyDevices(manager) else { return [] }
        let devices = (set as NSSet).allObjects.map { $0 as! IOHIDDevice }
        return devices.map { (Self.info(for: $0), Self.looksLikeKeyboard($0)) }.sorted { $0.info.name < $1.info.name }
    }

    /// Connected keyboards, one per physical keyboard, built-in first.
    func connectedKeyboards() -> [KeyboardInfo] {
        keyboards.values.sorted { ($0.kind == .builtIn ? "" : $0.name) < ($1.kind == .builtIn ? "" : $1.name) }
    }

    /// Every connected external device that declares a keyboard, real keyboards and not, by name.
    func externalDevices() -> [KeyboardInfo] {
        devices.values.filter { $0.kind == .external }.sorted { $0.name < $1.name }
    }

    /// Treated as a keyboard: what the user said (`Settings.keyboardOverride`), else what it looks like.
    static func isKeyboard(_ device: KeyboardInfo) -> Bool {
        device.kind == .builtIn || (Settings.keyboardOverride(for: device.id) ?? device.looksLikeKeyboard)
    }

    /// Re-reads the devices, e.g. after a keyboard override changed.
    func refresh() { devicesChanged() }

    /// Updates the keyboard list and reports the keyboards that came or went.
    private func devicesChanged() {
        var all: [String: KeyboardInfo] = [:]
        var typing = Set<String>()
        for device in connectedDevices() {
            if all[device.info.id] == nil { all[device.info.id] = device.info }
            if device.typing { typing.insert(device.info.id) }
        }
        for id in all.keys where typing.contains(id) { all[id]?.looksLikeKeyboard = true }
        devices = all
        let now = all.filter { Self.isKeyboard($0.value) }
        let added = now.filter { keyboards[$0.key] == nil }.values
        let removed = keyboards.filter { now[$0.key] == nil }.values
        keyboards = now
        removed.forEach { onKeyboardRemoved?($0) }
        added.forEach { onKeyboardConnected?($0) }
    }

    /// Real keyboards have Caps Lock and other LEDs, or at least an interface that is nothing but a keyboard.
    /// Mice (Logitech MX series) and game controllers (Xbox) also declare a keyboard for some buttons,
    /// next to what they really are: a mouse, pointer, joystick or gamepad.
    private static func looksLikeKeyboard(_ device: IOHIDDevice) -> Bool {
        let leds = [kIOHIDElementUsagePageKey: kHIDPage_LEDs] as CFDictionary
        if let found = IOHIDDeviceCopyMatchingElements(device, leds, 0) as? [IOHIDElement], !found.isEmpty {
            return true
        }
        let notKeyboards = [kHIDUsage_GD_Pointer, kHIDUsage_GD_Mouse, kHIDUsage_GD_Joystick,
                            kHIDUsage_GD_GamePad, kHIDUsage_GD_MultiAxisController]
        let pairs = IOHIDDeviceGetProperty(device, kIOHIDDeviceUsagePairsKey as CFString) as? [[String: Int]] ?? []
        return !pairs.contains { pair in
            pair[kIOHIDDeviceUsagePageKey] == kHIDPage_GenericDesktop
                && notKeyboards.contains(pair[kIOHIDDeviceUsageKey] ?? 0)
        }
    }

    private func handle(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let usage = IOHIDElementGetUsage(element)
        // 0x04...0xE7 = real keys (letters, digits, symbols, modifiers).
        // Skips status codes (rollover etc.) and key releases (value 0).
        guard IOHIDElementGetUsagePage(element) == UInt32(kHIDPage_KeyboardOrKeypad),
              (0x04...0xE7).contains(usage),
              IOHIDValueGetIntegerValue(value) != 0
        else { return }
        let info = Self.info(for: IOHIDElementGetDevice(element))
        guard keyboards[info.id] != nil else { return } // a mouse button, not typing
        onKeyDown?(info)
    }

    static func info(for device: IOHIDDevice) -> KeyboardInfo {
        func prop<T>(_ key: String) -> T? {
            IOHIDDeviceGetProperty(device, key as CFString) as? T
        }
        let transport: String = prop(kIOHIDTransportKey) ?? ""
        // The kernel sets "Built-In" on the MacBook keyboard.
        // If it is missing, the internal transports (FIFO on Apple silicon, SPI on Intel Macs) identify it.
        let builtIn = (prop(kIOHIDBuiltInKey) as Bool?) ?? ["FIFO", "SPI"].contains(transport)
        return KeyboardInfo(
            name: prop(kIOHIDProductKey) ?? "Unknown keyboard",
            kind: builtIn ? .builtIn : .external,
            transport: transport,
            vendorID: prop(kIOHIDVendorIDKey) ?? 0,
            productID: prop(kIOHIDProductIDKey) ?? 0,
            countryCode: prop(kIOHIDCountryCodeKey) ?? 0)
    }
}
