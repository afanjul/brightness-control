import AppKit

/// Apple's own brightness API, for the built-in panel and Apple monitors.
enum Native {
    private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static func symbol<T>(_ name: String, _: T.Type) -> T? {
        dlsym(handle, name).map { unsafeBitCast($0, to: T.self) }
    }
    private static let canChange = symbol("DisplayServicesCanChangeBrightness",
        (@convention(c) (CGDirectDisplayID) -> Bool).self)
    private static let getter = symbol("DisplayServicesGetBrightness",
        (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
    private static let setter = symbol("DisplayServicesSetBrightness",
        (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)

    static func supports(_ id: CGDirectDisplayID) -> Bool { canChange?(id) ?? false }
    static func get(_ id: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        return getter?(id, &value) == 0 ? Double(value) : nil
    }
    static func set(_ id: CGDirectDisplayID, _ value: Double) { _ = setter?(id, Float(value)) }
}

/// One connected display. `level` is 0...1. Main thread only.
final class Screen {
    let id: CGDirectDisplayID
    let name: String
    /// Stable across reconnections, unlike `id`.
    let uuid: String
    let isNative: Bool
    private(set) var level = 0.5
    /// False until a DDC monitor has answered at least once.
    private(set) var isReady = false
    /// Turned off on its own by insisting on "brightness down" at zero.
    private(set) var isOff = false
    var onChange: (() -> Void)?

    /// Monitors that have ever answered. Right after waking one may stay silent for a few
    /// seconds, and its keys must not leak to macOS meanwhile.
    private static var known: Set<String> = []
    var takesKeys: Bool { !isNative && ddc != nil && (isReady || Self.known.contains(uuid)) }

    private var ddc: DDC?
    private var maximum: UInt16 = 100
    private var lastUse = Date.distantPast
    private var refreshing = false
    private var queuedDelta = 0.0
    private var poweringOn = false
    private var pressesAtZero = 0
    private var lastPressAtZero = Date.distantPast
    private var heldAtZeroSince: Date?

    init?(_ screen: NSScreen) {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return nil }
        id = number.uint32Value
        name = screen.localizedName
        uuid = CGDisplayCreateUUIDFromDisplayID(id).map {
            CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
        } ?? name
        isNative = Native.supports(id)
        ddc = isNative ? nil : DDC.open(display: id)
        refresh()
    }

    func refresh() {
        if isNative {
            level = Native.get(id) ?? level
            isReady = true
            onChange?()
            return
        }
        guard let ddc, !refreshing else { return }
        refreshing = true
        ddc.read(power: !isReady || isOff) { [weak self] value in
            guard let self else { return }
            refreshing = false
            if let value {
                maximum = value.max
                if !poweringOn {
                    level = min(1, Double(value.current) / Double(value.max))
                    isOff = value.isOff ?? isOff
                }
                isReady = true
                Self.known.insert(uuid)
                lastUse = Date()
            } else {
                // The bus handle may be stale after sleep; the next key press retries with a new one.
                self.ddc = DDC.open(display: id) ?? self.ddc
            }
            let delta = queuedDelta
            queuedDelta = 0
            if delta != 0, isReady, !isOff { set(level + delta) } else { onChange?() }
        }
    }

    func set(_ value: Double) {
        if isOff { return turnOn(level: value) }
        level = min(1, max(0, value))
        lastUse = Date()
        if isNative {
            Native.set(id, level)
        } else {
            ddc?.write(UInt16((level * Double(maximum)).rounded()))
        }
        onChange?()
    }

    /// Real darkness: backlight off where the display allows it, plus a black colour table.
    /// The table leaves screenshots intact, and macOS drops it if the app dies.
    func turnOff() {
        CGSetDisplayTransferByFormula(id, 0, 0, 1, 0, 0, 1, 0, 0, 1)
        if isNative {
            Native.set(id, 0)
        } else {
            ddc?.setPower(false) { [ddc] obeyed in if !obeyed { ddc?.write(0) } }
        }
    }

    /// Undoes `turnOff`. The caller restores the colour tables, which are global.
    func turnOn(level: Double) {
        guard let ddc else { return set(level) }
        isOff = false
        poweringOn = true
        self.level = level
        onChange?()
        ddc.setPower(true) { [weak self] _ in
            guard let self else { return }
            poweringOn = false
            // Later key presses may have moved it meanwhile.
            if !isOff { set(self.level) }
        }
    }

    func flush() { ddc?.flush() }

    /// Relative change. After a pause it re-reads first, since the monitor's own buttons may have moved it.
    func nudge(_ delta: Double, isRepeat: Bool) {
        if isOff {
            if delta > 0 { turnOn(level: delta) }
            return
        }
        if delta < 0, insistsAtZero(isRepeat) { return turnOffAlone() }
        if refreshing || !isReady || (!isNative && Date().timeIntervalSince(lastUse) > 10) {
            queuedDelta += delta
            refresh()
        } else {
            set(level + delta)
        }
    }

    /// True on the fourth quick press at zero, or after holding the key there for a while.
    private func insistsAtZero(_ isRepeat: Bool) -> Bool {
        guard !isNative, isReady, !poweringOn, (level * Double(maximum)).rounded() == 0 else {
            pressesAtZero = 0
            heldAtZeroSince = nil
            return false
        }
        let now = Date()
        if isRepeat {
            let start = heldAtZeroSince ?? now
            heldAtZeroSince = start
            return now.timeIntervalSince(start) > 1.2
        }
        if now.timeIntervalSince(lastPressAtZero) > 1.5 { pressesAtZero = 0 }
        lastPressAtZero = now
        heldAtZeroSince = now
        pressesAtZero += 1
        return pressesAtZero >= 4
    }

    private func turnOffAlone() {
        isOff = true
        onChange?()
        ddc?.setPower(false) { [weak self] obeyed in
            guard let self, !obeyed else { return }
            isOff = false
            onChange?()
        }
    }
}
