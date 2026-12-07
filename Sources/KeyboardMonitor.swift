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
}

/// Listens to key presses on every HID keyboard and reports which keyboard they came from.
/// Requires the Input Monitoring permission.
final class KeyboardMonitor {
    var onKeyDown: ((KeyboardInfo) -> Void)?
    /// A keyboard was connected (also called once for each keyboard already connected at start).
    var onKeyboardConnected: ((KeyboardInfo) -> Void)?

    private let manager: IOHIDManager
    private var isOpen = false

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
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            guard let context else { return }
            let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(context).takeUnretainedValue()
            monitor.onKeyboardConnected?(KeyboardMonitor.info(for: device))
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

    func connectedKeyboards() -> [KeyboardInfo] {
        guard let set = IOHIDManagerCopyDevices(manager) else { return [] }
        let devices = (set as NSSet).allObjects.map { $0 as! IOHIDDevice }
        return devices.map(Self.info(for:)).sorted { $0.name < $1.name }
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
        onKeyDown?(Self.info(for: IOHIDElementGetDevice(element)))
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
            productID: prop(kIOHIDProductIDKey) ?? 0)
    }
}
