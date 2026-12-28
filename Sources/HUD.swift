import AppKit

/// Small brightness overlay shown on the display being changed.
final class HUD {
    private let panel: NSPanel
    private let track = CALayer()
    private let fill = CALayer()
    private var hide: DispatchWorkItem?

    init() {
        let size = NSSize(width: 220, height: 44)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = size.height / 2
        background.layer?.masksToBounds = true

        let icon = NSImageView(frame: NSRect(x: 14, y: 11, width: 22, height: 22))
        icon.image = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: nil)
        track.frame = NSRect(x: 46, y: 19, width: 156, height: 6)
        track.cornerRadius = 3
        track.masksToBounds = true
        track.backgroundColor = NSColor.gray.withAlphaComponent(0.4).cgColor
        fill.backgroundColor = NSColor.controlAccentColor.cgColor
        track.addSublayer(fill)
        background.addSubview(icon)
        background.layer?.addSublayer(track)
        panel.contentView = background
    }

    func show(_ level: Double, on display: CGDirectDisplayID) {
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display
        }) else { return }
        // No implicit animation: the bar has to match the key press, not chase it.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = CGRect(x: 0, y: 0, width: track.bounds.width * level, height: track.bounds.height)
        CATransaction.commit()
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.minY + 80))
        panel.orderFrontRegardless()

        hide?.cancel()
        let work = DispatchWorkItem { [panel] in panel.orderOut(nil) }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }
}
