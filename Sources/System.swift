import AppKit
import IOKit
import IOKit.pwr_mgt

@discardableResult
func run(_ path: String, _ args: [String]) -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return false }
    process.waitUntilExit()
    return process.terminationStatus == 0
}

/// Reads and commands the Mac. The lid, battery and lock calls come from Awake,
/// the brightness calls from Agent No Sleep (see NOTICES).
enum System {
    static var sleepDisabled: Bool { property("IOPMrootDomain", "SleepDisabled") as? Bool ?? false }
    static var lidClosed: Bool { property("IOPMrootDomain", "AppleClamshellState") as? Bool ?? false }

    static func conditions(closed: Bool) -> Conditions {
        let battery = "AppleSmartBattery"
        return Conditions(
            percent: property(battery, "CurrentCapacity") as? Int,
            onAC: property(battery, "ExternalConnected") as? Bool ?? true,
            tempC: temperature.map { $0 / 100 },
            thermalPressure: ProcessInfo.processInfo.thermalState != .nominal,
            closed: closed
        )
    }

    /// In hundredths of a degree. macOS 27 reports it on the battery pack, earlier versions on the battery.
    private static var temperature: Int? {
        let data = property("AppleSmartBatteryPack", "BatteryData") as? [String: Any]
        return data?["Temperature"] as? Int ?? property("AppleSmartBattery", "Temperature") as? Int
    }

    @discardableResult
    static func sleep() -> Bool { run("/usr/bin/pmset", ["sleepnow"]) }

    // MARK: Displays

    private static var displays: [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// macOS can create a placeholder display when no screen is left. It has no known vendor.
    static var hasExternalDisplay: Bool {
        displays.contains {
            let vendor = CGDisplayVendorNumber($0)
            return CGDisplayIsBuiltin($0) == 0 && vendor != 0 && vendor != UInt32(kDisplayVendorIDUnknown)
        }
    }

    private typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let displayServices = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private static let getter = symbol(displayServices, "DisplayServicesGetBrightness", as: Getter.self)
    private static let setter = symbol(displayServices, "DisplayServicesSetBrightness", as: Setter.self)

    static var brightness: Float? {
        guard let id = displays.first(where: { CGDisplayIsBuiltin($0) != 0 }), let getter else { return nil }
        var value: Float = 0
        return getter(id, &value) == 0 ? value : nil
    }

    static func setBrightness(_ value: Float) -> Bool {
        guard let id = displays.first(where: { CGDisplayIsBuiltin($0) != 0 }), let setter else { return false }
        return setter(id, value) == 0
    }

    // MARK: Lock

    private static let lock = symbol(
        "/System/Library/PrivateFrameworks/login.framework/login", "SACLockScreenImmediate",
        as: (@convention(c) () -> Void).self
    )
    static var canLock: Bool { lock != nil }
    static func lockScreen() { lock?() }

    // MARK: Private helpers

    private static func symbol<T>(_ library: String, _ name: String, as type: T.Type) -> T? {
        guard let handle = dlopen(library, RTLD_LAZY), let address = dlsym(handle, name) else { return nil }
        return unsafeBitCast(address, to: type)
    }

    private static func property(_ service: String, _ key: String) -> Any? {
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(service))
        guard entry != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(entry) }
        return IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}

/// Keeps one kind of idle sleep away while it is on.
final class Assertion {
    private let type: String
    private var id: IOPMAssertionID?

    init(_ type: String) { self.type = type }

    func set(_ on: Bool) {
        if on, id == nil {
            var new: IOPMAssertionID = 0
            let level = IOPMAssertionLevel(kIOPMAssertionLevelOn)
            if IOPMAssertionCreateWithName(type as CFString, level, "KeepAwake" as CFString, &new) == kIOReturnSuccess {
                id = new
            }
        } else if !on, let old = id {
            IOPMAssertionRelease(old)
            id = nil
        }
    }
}
