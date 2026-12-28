import AppKit
import Carbon.HIToolbox
import IOKit.pwr_mgt

/// All displays off while the Mac keeps working. Saved levels live in the defaults,
/// so they survive a crash.
final class Night {
    private let key = "night"
    private var assertion: IOPMAssertionID = 0
    private var monitor: Any?
    private var ignoreMouseUntil = Date.distantPast
    private var lastMove = Date.distantPast
    private var travel = 0.0

    /// Someone is back: Shift, or the pointer if the user allows it.
    var onActivity: (() -> Void)?

    private(set) var isOn: Bool

    init() { isOn = UserDefaults.standard.dictionary(forKey: key) != nil }

    func begin(_ screens: [Screen]) {
        guard !isOn else { return }
        isOn = true
        let ready = screens.filter(\.isReady)
        // The built-in level may have been changed by macOS since it was last read.
        let levels = ready.map { ($0.uuid, $0.isNative ? Native.get($0.id) ?? $0.level : $0.level) }
        UserDefaults.standard.set(Dictionary(levels, uniquingKeysWith: { a, _ in a }), forKey: key)
        IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString,
                                    IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                    "Brightness Control: displays off" as CFString, &assertion)
        screens.forEach { $0.turnOff() }
        // The hand may still be on the mouse.
        ignoreMouseUntil = Date().addingTimeInterval(2)
        travel = 0
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .flagsChanged]) { [weak self] event in
            guard let self, isOn, isActivity(event) else { return }
            onActivity?()
        }
    }

    func end(_ screens: [Screen]) {
        guard isOn else { return }
        isOn = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        let levels = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        UserDefaults.standard.removeObject(forKey: key)
        if assertion != 0 { IOPMAssertionRelease(assertion) }
        assertion = 0
        CGDisplayRestoreColorSyncSettings()
        // Never come back to a level that still looks off.
        for screen in screens { screen.turnOn(level: max(0.1, levels[screen.uuid] ?? 0.5)) }
    }

    private func isActivity(_ event: NSEvent) -> Bool {
        // Events posted by a program, such as an AI agent, carry its process id. Hardware has none.
        guard event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) == 0 else { return false }
        if event.type == .flagsChanged {
            return [kVK_Shift, kVK_RightShift].contains(Int(event.keyCode)) && event.modifierFlags.contains(.shift)
        }
        let now = Date()
        guard UserDefaults.standard.bool(forKey: "wakeOnMouse"), now > ignoreMouseUntil else { return false }
        // A knock on the desk moves the pointer a few points; a hand keeps going.
        if now.timeIntervalSince(lastMove) > 0.5 { travel = 0 }
        lastMove = now
        travel += hypot(event.deltaX, event.deltaY)
        return travel > 60
    }
}
