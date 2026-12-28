import AppKit

/// Intercepts the brightness keys. The handler returns true to swallow the key.
final class Keys {
    enum Mode {
        case normal
        /// Shift+Option, as in macOS.
        case fine
        /// Command.
        case night
    }
    /// Called on key down and on repeats; direction is +1 or -1.
    var handler: (_ direction: Double, _ mode: Mode) -> Bool = { _, _ in false }

    /// What happened to the press in progress, per key code.
    private struct Press {
        var swallowed = false
        /// macOS saw a key down, so it must also see the key up. Otherwise Control Center
        /// repeats the key forever.
        var owesKeyUp = false
    }
    private var presses: [Int: Press] = [:]
    private var tap: CFMachPort?
    var isActive: Bool { tap != nil }

    /// Fails until the user grants Accessibility. Safe to call again.
    func start() {
        guard tap == nil, AXIsProcessTrusted() else { return }
        let systemDefined = CGEventMask(1) << 14
        tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: systemDefined,
            callback: { _, type, event, context in
                let keys = Unmanaged<Keys>.fromOpaque(context!).takeUnretainedValue()
                return keys.handle(type, event) ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        // Subtype 8 is a media key; codes 2 and 3 are brightness up and down.
        guard let key = NSEvent(cgEvent: event), key.type == .systemDefined, key.subtype.rawValue == 8
        else { return false }
        let code = (key.data1 >> 16) & 0xFFFF
        guard code == 2 || code == 3 else { return false }
        guard (key.data1 >> 8) & 0xFF == 0x0A else {
            // The release follows its own press, wherever the pointer or modifiers are now.
            guard let press = presses.removeValue(forKey: code) else { return false }
            return press.swallowed && !press.owesKeyUp
        }

        var press = presses[code] ?? Press()
        let isRepeat = key.data1 & 1 == 1
        if isRepeat, press.owesKeyUp { return false }
        let handled = handleDown(code, key.modifierFlags)
        // A press that started here stays here, even if the pointer moves to another display.
        press.swallowed = handled || (isRepeat && press.swallowed)
        if !press.swallowed { press.owesKeyUp = true }
        presses[code] = press
        return press.swallowed
    }

    private func handleDown(_ code: Int, _ flags: NSEvent.ModifierFlags) -> Bool {
        let modifiers = flags.intersection([.shift, .option, .command, .control])
        let mode: Mode
        switch modifiers {
        case []: mode = .normal
        case [.shift, .option]: mode = .fine
        case .command: mode = .night
        default: return false
        }
        return handler(code == 2 ? 1 : -1, mode)
    }
}
