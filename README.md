<img src="docs/icon.png" width="96" alt="">

# Brightness Control

[Español](README.es.md)

A very light, native macOS menu bar app that changes the brightness of the display under the pointer, external monitors included.

- **Native Swift.** AppKit and system frameworks only. No Electron, no dependencies, under 800 lines.
- **14 MB of memory** in the background, about 26 MB once you have opened the menu.
- **0 % CPU when idle.** It reacts to keys and never polls.
- **560 KB on disk**, and most of that is the icon.

Measured with `footprint` and `ps` on a MacBook Pro M5 Pro with two displays.

On external monitors it changes the real backlight over DDC/CI, the monitor's own protocol. It does not draw a dark layer on top.

<img src="docs/menu-en.png" width="352" alt="Menu with a brightness slider for each display">

## Usage

| Keys | What they do |
|---|---|
| Brightness up or down | Change the display under the pointer |
| ⇧⌥ + brightness up or down | Same, with a step four times smaller |
| Brightness down on an external monitor already at 0, 4 quick presses or held for 1.2 s | Turn off only that monitor. Brightness up with the pointer on it, or its slider in the menu, turns it back on |
| ⌘ + brightness down | Turn every display off. The Mac keeps working |
| ⇧ or brightness up, with the displays off | Turn them back on at their previous brightness, 10 % at least |

Moving the mouse also turns the displays back on, unless you disable that in the menu. A nudge is not enough, and the app ignores mouse and keyboard events posted by other programs.

The menu also sets the step size, the on-screen indicator and whether the app opens at login. It is in English, or in Spanish if your Mac is.

While the displays are off, the app stops the Mac from sleeping when idle. It does not lock the session, and closing the lid can still put the Mac to sleep.

## Compatibility

Tested only on a MacBook Pro M5 Pro with an HP Z22n G2. Nothing in the code is specific to that monitor.

| Display | Expected result |
|---|---|
| External monitor with DDC/CI | Should work. Some monitors have DDC/CI disabled in their own menu |
| Built-in panel | Works. macOS handles its brightness keys |
| Apple monitors | Should work, through the same Apple API as the built-in panel |
| TVs | Many have no DDC/CI |
| DisplayLink, and some hubs, docks and adapters | They often block DDC/CI |
| Built-in HDMI port on M1 and some M2 Macs | Known not to pass DDC/CI. Use USB-C |

Intel Macs are not supported.

**Turning a monitor off depends on the model.** Some may ignore the order, and some may stay off until you press their power button. Try it once while you are at the desk before relying on it overnight.

If you try another monitor, open an issue and say how it went.

## Install

You need an Apple Silicon Mac, macOS 15 or later, and Xcode or its Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/afanjul/brightness-control.git
cd brightness-control
./build.sh install
```

Then enable Brightness Control in System Settings > Privacy & Security > Accessibility. Without that permission the menu works, but the keys do not.

`build.sh` signs with your "Apple Development" certificate if you have one. Without it, macOS asks for the permission again after every build.

Quit MonitorControl, or any other app that captures the brightness keys, before you start.

## How it works

- `DDC.swift` talks to the monitor over I2C at address `0x37`. Brightness is code `0x10` and power is `0xD6`. It uses private IOKit functions, so a future macOS version could break it.
- `Screen.swift` represents each display. For the built-in panel it uses DisplayServices, Apple's private API.
- `Keys.swift` captures the brightness keys, plus F14 and F15, which keyboards such as the Logitech K760 send instead. To see them the app receives every key press, but it only looks at those keys and stores none. If macOS got the key press, it also gets the release. Otherwise Control Center repeats the key forever.
- `Night.swift` turns the displays off and restores their brightness, even if the app was killed in the dark.

To change the icon, edit `scripts/make-icon.swift` and run `swift scripts/make-icon.swift`.

## License

[MIT](LICENSE)
