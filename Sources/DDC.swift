import Foundation
import IOKit

/// Brightness (MCCS feature 0x10) and power (0xD6) over DDC/CI. All bus traffic runs on one serial queue.
final class DDC {
    private static let chip: UInt32 = 0x37
    private static let host: UInt8 = 0x51
    private static let luminance: UInt8 = 0x10
    private static let power: UInt8 = 0xD6
    /// Monitors need a pause between messages.
    private static let gap: UInt32 = 50_000

    private let service: CFTypeRef
    private let queue = DispatchQueue(label: "ddc", qos: .userInitiated)
    private let lock = NSLock()
    private var pending: UInt16?
    private var draining = false

    private init(service: CFTypeRef) { self.service = service }

    /// Finds the I2C service that belongs to a display. Both registry paths carry the
    /// same "dispextN" token, which keeps the match right with several monitors.
    static func open(display: CGDirectDisplayID) -> DDC? {
        guard let info = CoreDisplay_DisplayCreateInfoDictionary(display) as? [String: Any],
              let location = info["IODisplayLocation"] as? String,
              let token = location.split(separator: "/").first(where: { $0.hasPrefix("dispext") })?
                .split(separator: "@").first
        else { return nil }

        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }

        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let path = IORegistryEntryCopyPath(entry, kIOServicePlane)?.takeRetainedValue() as String?,
                  path.contains("/\(token):"),
                  let service = IOAVServiceCreateWithService(nil, entry) else { continue }
            return DDC(service: service)
        }
        return nil
    }

    struct State {
        let current: UInt16
        let max: UInt16
        /// Nil if not asked for, or if the monitor has no power control.
        let isOff: Bool?
    }

    /// Reads the monitor and calls back on the main queue, with nil if it does not answer.
    func read(power: Bool, _ completion: @escaping (State?) -> Void) {
        queue.async {
            let state = self.readNow(Self.luminance).map { value in
                State(current: value.current, max: value.max,
                      isOff: power ? self.readNow(Self.power).map { $0.current != 1 } : nil)
            }
            DispatchQueue.main.async { completion(state) }
        }
    }

    /// Queues a write. Only the newest value is sent, so key repeat and dragging never lag.
    func write(_ value: UInt16) {
        lock.lock()
        defer { lock.unlock() }
        pending = value
        guard !draining else { return }
        draining = true
        queue.async(execute: drain)
    }

    /// Turns the monitor off or on and calls back on the main queue with whether it obeyed.
    /// In the "off" state the monitor still answers DDC and macOS still sees it as connected.
    func setPower(_ on: Bool, _ completion: @escaping (Bool) -> Void) {
        queue.async {
            let ok = self.setPowerNow(on)
            DispatchQueue.main.async { completion(ok) }
        }
    }

    /// Blocks until all queued traffic has been sent.
    func flush() { queue.sync {} }

    private func setPowerNow(_ on: Bool) -> Bool {
        let target: UInt16 = on ? 1 : 4
        // While it switches, a monitor may ignore an order or answer late, so ask again.
        // Staying dark is the worse failure: turning on gets more attempts.
        for _ in 0..<(on ? 10 : 6) {
            _ = send([0x03, Self.power, 0, UInt8(target)])
            usleep(200_000)
            if readNow(Self.power)?.current == target { return true }
        }
        return false
    }

    private func drain() {
        while let value = nextPending() {
            for _ in 0..<3 {
                let ok = send([0x03, Self.luminance, UInt8(value >> 8), UInt8(value & 0xFF)])
                usleep(Self.gap)
                if ok { break }
            }
        }
    }

    private func nextPending() -> UInt16? {
        lock.lock()
        defer { lock.unlock() }
        defer { pending = nil }
        if pending == nil { draining = false }
        return pending
    }

    private func readNow(_ code: UInt8) -> (current: UInt16, max: UInt16)? {
        for _ in 0..<4 {
            defer { usleep(Self.gap) }
            guard send([0x01, code]) else { continue }
            usleep(Self.gap)
            var r = [UInt8](repeating: 0, count: 11)
            guard IOAVServiceReadI2C(service, Self.chip, 0, &r, 11) == KERN_SUCCESS,
                  // The first byte sometimes arrives corrupt with a valid reply behind it, so the
                  // checksum uses the value the standard fixes for it, 0x6E.
                  r[1..<10].reduce(0x50 ^ 0x6E, ^) == r[10],
                  r[2] == 0x02, r[3] == 0, r[4] == code else { continue }
            let max = UInt16(r[6]) << 8 | UInt16(r[7])
            if max > 0 { return (UInt16(r[8]) << 8 | UInt16(r[9]), max) }
        }
        return nil
    }

    private func send(_ payload: [UInt8]) -> Bool {
        var packet = [0x80 | UInt8(payload.count)] + payload
        packet.append(packet.reduce(0x6E ^ Self.host, ^))
        return IOAVServiceWriteI2C(service, Self.chip, UInt32(Self.host), &packet,
                                   UInt32(packet.count)) == KERN_SUCCESS
    }
}
