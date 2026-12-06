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

/// Ascolta i tasti premuti su tutte le tastiere HID e dice da quale tastiera arrivano.
/// Richiede il permesso "Monitoraggio input" (Input Monitoring).
final class KeyboardMonitor {
    var onKeyDown: ((KeyboardInfo) -> Void)?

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

        // commonModes: continua a ricevere eventi anche mentre il menu è aperto.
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
        // 0x04...0xE7 = tasti veri (lettere, numeri, simboli, modificatori).
        // Esclude i codici di stato (rollover ecc.) e i rilasci (valore 0).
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
        // "Built-In" è impostato dal kernel per la tastiera del MacBook.
        // Se manca, i trasporti interni (FIFO su Apple Silicon, SPI sui Mac Intel) la identificano.
        let builtIn = (prop(kIOHIDBuiltInKey) as Bool?) ?? ["FIFO", "SPI"].contains(transport)
        return KeyboardInfo(
            name: prop(kIOHIDProductKey) ?? "Unknown keyboard",
            kind: builtIn ? .builtIn : .external,
            transport: transport,
            vendorID: prop(kIOHIDVendorIDKey) ?? 0,
            productID: prop(kIOHIDProductIDKey) ?? 0)
    }
}
