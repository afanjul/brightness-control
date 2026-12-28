import CoreGraphics
import Foundation
import IOKit.pwr_mgt

/// All displays off while the Mac keeps working. Saved levels live in the defaults,
/// so they survive a crash.
final class Night {
    private let key = "night"
    private var assertion: IOPMAssertionID = 0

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
    }

    func end(_ screens: [Screen]) {
        guard isOn else { return }
        isOn = false
        let levels = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        UserDefaults.standard.removeObject(forKey: key)
        if assertion != 0 { IOPMAssertionRelease(assertion) }
        assertion = 0
        CGDisplayRestoreColorSyncSettings()
        // Never come back to a level that still looks off.
        for screen in screens { screen.turnOn(level: max(0.1, levels[screen.uuid] ?? 0.5)) }
    }
}
