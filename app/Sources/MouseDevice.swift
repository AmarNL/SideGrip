import CoreGraphics
import Foundation
import IOKit
import IOKit.hid
import IOKit.hidsystem

/// Finds Evoluent mice and sets their speed. Other pointing devices are never touched.
final class MouseDevice {
    static let vendorID = 0x1a7c
    static let productIDs: Set<Int> = [0x191, 0x192, 0x195, 0x196, 0x197]   // six-button models: VerticalMouse 4, 5 and D

    private let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    private var originals: [UInt64: (pointer: Int?, scroll: Int?)] = [:]

    private static let pointerKey = "HIDMouseAcceleration" as CFString
    private static let scrollKey = "HIDMouseScrollAcceleration" as CFString

    private func services() -> [IOHIDServiceClient] {
        let all = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        return all.filter {
            IOHIDServiceClientCopyProperty($0, "VendorID" as CFString) as? Int == Self.vendorID
                && Self.productIDs.contains(IOHIDServiceClientCopyProperty($0, "ProductID" as CFString) as? Int ?? 0)
        }
    }

    struct Info: Equatable {
        var product, transport: String
        var productID, firmware: Int
    }

    var info: Info? {
        guard let s = services().first else { return nil }
        func get<T>(_ key: String, _ fallback: T) -> T { IOHIDServiceClientCopyProperty(s, key as CFString) as? T ?? fallback }
        return Info(product: get("Product", "Evoluent VerticalMouse"), transport: get("Transport", "Unknown"),
                    productID: get("ProductID", 0),
                    firmware: registryProperty((IOHIDServiceClientGetRegistryID(s) as? NSNumber)?.uint64Value ?? 0, "VersionNumber") ?? 0)
    }

    /// A quarter of the chosen speed, for precise work while a button is held.
    func setSlow(_ on: Bool, _ config: Config) {
        let value = Int(Config.levels[config.pointerLevel] * 65536) / (on ? 4 : 1)
        for s in services() { _ = set(s, Self.pointerKey, value) }
    }

    func currentSpeeds() -> (pointer: Double, scroll: Double)? {
        guard let s = services().first,
              let p = IOHIDServiceClientCopyProperty(s, Self.pointerKey) as? Int,
              let w = IOHIDServiceClientCopyProperty(s, Self.scrollKey) as? Int else { return nil }
        return (Double(p) / 65536, Double(w) / 65536)
    }

    @discardableResult
    func apply(_ config: Config) -> Bool {
        var ok = true
        for s in services() {
            let id = (IOHIDServiceClientGetRegistryID(s) as? NSNumber)?.uint64Value ?? 0
            if originals[id] == nil {
                originals[id] = (IOHIDServiceClientCopyProperty(s, Self.pointerKey) as? Int,
                                 IOHIDServiceClientCopyProperty(s, Self.scrollKey) as? Int)
            }
            ok = set(s, Self.pointerKey, Int(Config.levels[config.pointerLevel] * 65536)) && ok
            ok = set(s, Self.scrollKey, Int(Config.levels[config.scrollLevel] * 65536)) && ok
        }
        return ok
    }

    /// Puts back the speeds the mouse had before this app changed them.
    func restore() {
        for s in services() {
            let id = (IOHIDServiceClientGetRegistryID(s) as? NSNumber)?.uint64Value ?? 0
            guard let old = originals[id] else { continue }
            if let p = old.pointer { _ = set(s, Self.pointerKey, p) }
            if let w = old.scroll { _ = set(s, Self.scrollKey, w) }
        }
    }

    private func set(_ s: IOHIDServiceClient, _ key: CFString, _ value: Int) -> Bool {
        IOHIDServiceClientSetProperty(s, key, value as CFNumber)
    }
}

/// Tells whether an event came from an Evoluent mouse.
final class SenderCheck {
    private typealias CopyHID = @convention(c) (CGEvent) -> Unmanaged<CFTypeRef>?
    private typealias GetSender = @convention(c) (CFTypeRef) -> UInt64
    private let copyHID: CopyHID?
    private let getSender: GetSender?
    private var cache: [UInt64: Bool] = [:]

    init() {
        let any = UnsafeMutableRawPointer(bitPattern: -2)   // RTLD_DEFAULT
        copyHID = dlsym(any, "CGEventCopyIOHIDEvent").map { unsafeBitCast($0, to: CopyHID.self) }
        getSender = dlsym(any, "IOHIDEventGetSenderID").map { unsafeBitCast($0, to: GetSender.self) }
    }

    /// False means events can't be traced to a device on this macOS version, so nothing is remapped.
    var available: Bool { copyHID != nil && getSender != nil }

    func isEvoluent(_ event: CGEvent) -> Bool {
        guard let copyHID, let getSender, let hid = copyHID(event)?.takeRetainedValue() else { return false }
        let id = getSender(hid)
        if let known = cache[id] { return known }
        let result = Self.lookUp(id)
        cache[id] = result
        return result
    }

    private static func lookUp(_ id: UInt64) -> Bool {
        registryProperty(id, "VendorID") == MouseDevice.vendorID
            && MouseDevice.productIDs.contains(registryProperty(id, "ProductID") ?? 0)
    }
}

/// Reads a number from a device, or from the hardware it belongs to.
private func registryProperty(_ id: UInt64, _ key: String) -> Int? {
    let entry = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(id))
    guard entry != 0 else { return nil }
    defer { IOObjectRelease(entry) }
    return IORegistryEntrySearchCFProperty(entry, kIOServicePlane, key as CFString, kCFAllocatorDefault,
        IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) as? Int
}
