import AppKit
import ServiceManagement

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let keys = Keys()
    private lazy var hud = HUD()
    private var screens: [Screen] = []
    private var reload: DispatchWorkItem?
    private let night = Night()
    private var wakeUp = false
    private let steps: [(title: String, value: Double)] = [
        ("2 %", 0.02), ("5 %", 0.05), (String(localized: "6.25 % (like macOS)"), 0.0625), ("10 %", 0.10),
    ]

    func applicationDidFinishLaunching(_: Notification) {
        UserDefaults.standard.register(defaults: ["step": 0.0625, "hud": true, "wakeOnMouse": true])
        item.button?.image = NSImage(systemSymbolName: "sun.max", accessibilityDescription: "Brightness Control")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu

        keys.handler = { [weak self] in self?.keyPressed($0, mode: $1, isRepeat: $2) ?? false }
        night.onActivity = { [weak self] in
            guard let self else { return }
            night.end(screens)
        }
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        keys.start()
        loadScreens()
        // Left over if the app was killed while the displays were off.
        if night.isOn { night.end(screens) }

        // Sent by macOS when Accessibility permissions change; it lands slightly before they apply.
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.keys.start() }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleReload(after: 1)
        }
        // Waking may land on the lock screen, where the keys never reach this app: always light up.
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in
                guard let self else { return }
                wakeUp = night.isOn
                scheduleReload(after: wakeUp ? 1 : 3)
            }
        }
    }

    func applicationWillTerminate(_: Notification) {
        if night.isOn {
            night.end(screens)
        } else {
            // Without the app there is no key left to turn it back on.
            for screen in screens where screen.isOff { screen.turnOn(level: max(0.1, screen.level)) }
        }
        screens.forEach { $0.flush() }
    }

    private func scheduleReload(after delay: Double) {
        reload?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.loadScreens() }
        reload = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func loadScreens() {
        screens = NSScreen.screens.compactMap(Screen.init)
        if wakeUp {
            wakeUp = false
            night.end(screens)
        } else if night.isOn {
            screens.forEach { $0.turnOff() }
        }
    }

    /// Takes over only when the pointer is on a DDC monitor. Elsewhere macOS handles the key itself.
    private func keyPressed(_ direction: Double, mode: Keys.Mode, isRepeat: Bool) -> Bool {
        // In the dark any "brightness up" brings everything back, with or without Command.
        if night.isOn {
            if direction > 0 { night.end(screens) }
            return true
        }
        if mode == .night {
            if direction < 0 { night.begin(screens) }
            return true
        }
        guard let point = CGEvent(source: nil)?.location else { return false }
        var id: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(point, 1, &id, &count) == .success, count > 0,
              let screen = screens.first(where: { $0.id == id }), screen.takesKeys
        else { return false }
        // While the menu is open its slider already shows the change.
        if screen.onChange == nil {
            screen.onChange = { [weak self, weak screen] in
                guard let self, let screen, screen.isReady, !screen.isOff, UserDefaults.standard.bool(forKey: "hud")
                else { return }
                hud.show(screen.level, on: screen.id)
            }
        }
        let step = UserDefaults.standard.double(forKey: "step")
        screen.nudge(direction * (mode == .fine ? step / 4 : step), isRepeat: isRepeat)
        return true
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        keys.start()
        menu.removeAllItems()
        for screen in screens { menu.addItem(sliderItem(for: screen)) }
        menu.addItem(.separator())

        if !keys.isActive {
            add(String(localized: "Allow brightness keys…"), #selector(openAccessibility), to: menu)
            menu.addItem(.separator())
        }
        // Without the keys there would be no way back from a black screen.
        if keys.isActive {
            add(String(localized: "Turn displays off"), #selector(turnOff), to: menu).subtitle =
                String(localized: "⌘ + brightness down. ⇧ turns them back on")
            menu.addItem(.separator())
        }
        let stepMenu = NSMenu()
        for step in steps {
            let entry = add(step.title, #selector(chooseStep), to: stepMenu)
            entry.representedObject = step.value
            entry.state = UserDefaults.standard.double(forKey: "step") == step.value ? .on : .off
        }
        let stepItem = NSMenuItem(title: String(localized: "Step per key press"), action: nil, keyEquivalent: "")
        stepItem.submenu = stepMenu
        menu.addItem(stepItem)
        add(String(localized: "Turn on when the mouse moves"), #selector(toggleWakeOnMouse), to: menu).state =
            UserDefaults.standard.bool(forKey: "wakeOnMouse") ? .on : .off
        add(String(localized: "Show indicator"), #selector(toggleHUD), to: menu).state =
            UserDefaults.standard.bool(forKey: "hud") ? .on : .off
        add(String(localized: "Open at login"), #selector(toggleLogin), to: menu).state =
            SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    func menuDidClose(_: NSMenu) { screens.forEach { $0.onChange = nil } }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }

    private func sliderItem(for screen: Screen) -> NSMenuItem {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 50))
        let label = NSTextField(labelWithString: "")
        label.frame = NSRect(x: 14, y: 28, width: 232, height: 17)
        label.font = .menuFont(ofSize: 12)
        let slider = ScreenSlider(value: screen.level, minValue: 0, maxValue: 1,
                                  target: self, action: #selector(slide))
        slider.frame = NSRect(x: 14, y: 6, width: 232, height: 20)
        slider.screen = screen
        view.addSubview(label)
        view.addSubview(slider)

        let update = { [weak screen, weak label, weak slider] in
            guard let screen else { return }
            slider?.isEnabled = screen.isReady
            slider?.doubleValue = screen.level
            let state = !screen.isReady ? String(localized: "no DDC/CI reply")
                : screen.isOff ? String(localized: "off") : "\(Int((screen.level * 100).rounded())) %"
            label?.stringValue = "\(screen.name): \(state)"
        }
        update()
        screen.onChange = update
        screen.refresh()

        let entry = NSMenuItem()
        entry.view = view
        return entry
    }

    @objc private func slide(_ sender: ScreenSlider) { sender.screen?.set(sender.doubleValue) }
    @objc private func chooseStep(_ sender: NSMenuItem) {
        UserDefaults.standard.set(sender.representedObject, forKey: "step")
    }
    @objc private func turnOff() { night.begin(screens) }
    @objc private func toggleHUD() {
        UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "hud"), forKey: "hud")
    }
    @objc private func toggleWakeOnMouse() {
        UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "wakeOnMouse"), forKey: "wakeOnMouse")
    }
    @objc private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
    @objc private func openAccessibility() {
        NSWorkspace.shared.open(URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

final class ScreenSlider: NSSlider {
    weak var screen: Screen?
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
