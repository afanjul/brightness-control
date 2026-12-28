import AppKit
import Carbon.HIToolbox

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
    var handler: (_ direction: Double, _ mode: Mode, _ isRepeat: Bool) -> Bool = { _, _, _ in false }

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
        // Media keys arrive as system-defined events (14). Some keyboards, such as the Logitech
        // K760, send F14 and F15 instead, so ordinary keys have to pass through here too.
        let events: [UInt32] = [14, CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue]
        tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: events.reduce(0) { $0 | CGEventMask(1) << $1 },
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
        guard let key = Self.brightnessKey(type, event) else { return false }
        let code = key.code
        guard key.isDown else {
            // The release follows its own press, wherever the pointer or modifiers are now.
            guard let press = presses.removeValue(forKey: code) else { return false }
            return press.swallowed && !press.owesKeyUp
        }

        var press = presses[code] ?? Press()
        if key.isRepeat, press.owesKeyUp { return false }
        let handled = handleDown(key, NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue)))
        // A press that started here stays here, even if the pointer moves to another display.
        press.swallowed = handled || (key.isRepeat && press.swallowed)
        if !press.swallowed { press.owesKeyUp = true }
        presses[code] = press
        return press.swallowed
    }

    private struct Key {
        /// Media codes are 2 and 3, F14 and F15 are 107 and 113, so they never clash.
        let code: Int
        let direction: Double
        let isDown: Bool
        let isRepeat: Bool
    }

    /// Nil for anything that is not a brightness key. Other keys are neither kept nor changed.
    private static func brightnessKey(_ type: CGEventType, _ event: CGEvent) -> Key? {
        if type == .keyDown || type == .keyUp {
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            guard code == kVK_F14 || code == kVK_F15 else { return nil }
            return Key(code: code, direction: code == kVK_F15 ? 1 : -1, isDown: type == .keyDown,
                       isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        }
        // Subtype 8 is a media key; codes 2 and 3 are brightness up and down.
        guard let key = NSEvent(cgEvent: event), key.type == .systemDefined, key.subtype.rawValue == 8
        else { return nil }
        let code = (key.data1 >> 16) & 0xFFFF
        guard code == 2 || code == 3 else { return nil }
        return Key(code: code, direction: code == 2 ? 1 : -1, isDown: (key.data1 >> 8) & 0xFF == 0x0A,
                   isRepeat: key.data1 & 1 == 1)
    }

    private func handleDown(_ key: Key, _ flags: NSEvent.ModifierFlags) -> Bool {
        let modifiers = flags.intersection([.shift, .option, .command, .control])
        let mode: Mode
        switch modifiers {
        case []: mode = .normal
        case [.shift, .option]: mode = .fine
        case .command: mode = .night
        default: return false
        }
        return handler(key.direction, mode, key.isRepeat)
    }
}
