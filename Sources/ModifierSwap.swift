import Foundation
import IOKit.hid
import IOKit.hidsystem

/// Swaps the left Option and Command keys on chosen external keyboards, so a PC-layout keyboard
/// (Ctrl, Win, Alt) gets the Mac order (Control, Option, Command) with Command next to the space bar.
/// The built-in keyboard is never touched.
///
/// Uses the HID key remapping that `hidutil` sets (the "UserKeyMapping" property): it lives on the
/// keyboard's HID service, not on disk, so it is reapplied whenever a keyboard is connected and
/// removed on quit. A reconnected keyboard gets a new service, created a moment after the keyboard
/// appears (up to seconds later over Bluetooth), so callers retry until `apply` finds it.
enum ModifierSwap {
    private static let leftOption: UInt64 = 0x7_0000_00E2 // HID keyboard page, Left Alt
    private static let leftCommand: UInt64 = 0x7_0000_00E3 // HID keyboard page, Left GUI (Win)
    private static let srcKey = "HIDKeyboardModifierMappingSrc"
    private static let dstKey = "HIDKeyboardModifierMappingDst"

    /// Swaps the keys on the given external keyboards (`KeyboardInfo.id`) and removes the swap from
    /// every other one. Mappings set by other tools are kept.
    /// Returns the keyboards among `keyboards` that have a HID service now, i.e. that are swapped.
    @discardableResult
    static func apply(to keyboards: Set<String>) -> Set<String> {
        // A new client each time: one that isn't scheduled on a run loop never updates its service list,
        // and would keep the services of keyboards long gone (writing to them does nothing).
        // Its services need it alive: it is released only at the end.
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        defer { withExtendedLifetime(client) {} }
        var swapped = Set<String>()
        for service in externalKeyboards(of: client) {
            let id = id(of: service)
            let swap = keyboards.contains(id)
            let key = kIOHIDUserKeyUsageMapKey as CFString
            let existing = IOHIDServiceClientCopyProperty(service, key) as? [[String: Any]] ?? []
            var mapping = existing.filter { entry in
                let src = (entry[srcKey] as? NSNumber)?.uint64Value
                return src != leftOption && src != leftCommand
            }
            if swap {
                swapped.insert(id)
                mapping.append([srcKey: leftOption, dstKey: leftCommand])
                mapping.append([srcKey: leftCommand, dstKey: leftOption])
                if mapping.count == existing.count, existing.elementsEqual(mapping, by: sameEntry) { continue }
            } else if mapping.count == existing.count {
                continue // nothing of ours to remove
            }
            IOHIDServiceClientSetProperty(service, key, mapping as CFArray)
            log("Option/Command \(swap ? "swapped" : "swap removed") on \(id)")
        }
        return swapped
    }

    private static func sameEntry(_ a: [String: Any], _ b: [String: Any]) -> Bool {
        func value(_ entry: [String: Any], _ key: String) -> UInt64? { (entry[key] as? NSNumber)?.uint64Value }
        return value(a, srcKey) == value(b, srcKey) && value(a, dstKey) == value(b, dstKey)
    }

    /// Same form as `KeyboardInfo.id` for an external keyboard.
    private static func id(of service: IOHIDServiceClient) -> String {
        let vendor = IOHIDServiceClientCopyProperty(service, kIOHIDVendorIDKey as CFString) as? Int ?? 0
        let product = IOHIDServiceClientCopyProperty(service, kIOHIDProductIDKey as CFString) as? Int ?? 0
        if vendor == 0, product == 0 {
            let name = IOHIDServiceClientCopyProperty(service, kIOHIDProductKey as CFString) as? String
            return "name:\(name ?? "Unknown keyboard")"
        }
        return String(format: "%04x:%04x", vendor, product)
    }

    private static func externalKeyboards(of client: IOHIDEventSystemClient) -> [IOHIDServiceClient] {
        let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        return services.filter { service in
            guard IOHIDServiceClientConformsTo(
                service, UInt32(kHIDPage_GenericDesktop), UInt32(kHIDUsage_GD_Keyboard)) != 0
            else { return false }
            // Same rule as KeyboardMonitor: "Built-In", or an internal transport if it is missing.
            let builtIn = IOHIDServiceClientCopyProperty(service, kIOHIDBuiltInKey as CFString) as? Bool
            let transport = IOHIDServiceClientCopyProperty(service, kIOHIDTransportKey as CFString) as? String ?? ""
            return !(builtIn ?? ["FIFO", "SPI"].contains(transport))
        }
    }
}
