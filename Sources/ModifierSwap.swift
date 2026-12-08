import Foundation
import IOKit.hid
import IOKit.hidsystem

/// Swaps the left Option and Command keys on external keyboards, so a PC-layout keyboard
/// (Ctrl, Win, Alt) gets the Mac order (Control, Option, Command) with Command next to the space bar.
/// The built-in keyboard is never touched, nor are mice that present a keyboard interface for their buttons.
///
/// Uses the HID key remapping that `hidutil` sets (the "UserKeyMapping" property): it lives in the
/// HID system, not on disk, so it is reapplied whenever a keyboard is connected and removed on quit.
enum ModifierSwap {
    private static let leftOption: UInt64 = 0x7_0000_00E2 // HID keyboard page, Left Alt
    private static let leftCommand: UInt64 = 0x7_0000_00E3 // HID keyboard page, Left GUI (Win)
    private static let srcKey = "HIDKeyboardModifierMappingSrc"
    private static let dstKey = "HIDKeyboardModifierMappingDst"

    private static let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)

    /// Adds (on) or removes (off) the swap on the given external keyboards (`KeyboardInfo.id`),
    /// and removes it from every other one. Mappings set by other tools are kept.
    static func apply(_ on: Bool, to keyboards: Set<String> = []) {
        for service in externalKeyboards() {
            let swap = on && keyboards.contains(id(of: service))
            let key = kIOHIDUserKeyUsageMapKey as CFString
            let existing = IOHIDServiceClientCopyProperty(service, key) as? [[String: Any]] ?? []
            var mapping = existing.filter { entry in
                let src = (entry[srcKey] as? NSNumber)?.uint64Value
                return src != leftOption && src != leftCommand
            }
            if swap {
                mapping.append([srcKey: leftOption, dstKey: leftCommand])
                mapping.append([srcKey: leftCommand, dstKey: leftOption])
            }
            if mapping.count == existing.count, !swap { continue } // nothing of ours to remove
            IOHIDServiceClientSetProperty(service, key, mapping as CFArray)
        }
        log(on ? "Option/Command swapped on external keyboards" : "Option/Command swap removed")
    }

    /// Same form as `KeyboardInfo.id` for an external keyboard.
    private static func id(of service: IOHIDServiceClient) -> String {
        let vendor = IOHIDServiceClientCopyProperty(service, kIOHIDVendorIDKey as CFString) as? Int ?? 0
        let product = IOHIDServiceClientCopyProperty(service, kIOHIDProductIDKey as CFString) as? Int ?? 0
        return String(format: "%04x:%04x", vendor, product)
    }

    private static func externalKeyboards() -> [IOHIDServiceClient] {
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
