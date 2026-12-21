# AK820 Control

A native macOS app for the **AJAZZ AK820 MAX** (tri-mode, RGB, with the 128×128 screen). AJAZZ only ships a Windows driver; this app talks to the keyboard directly over USB.

## Features

- **Lighting** – all 19 built-in effects, colour or rainbow, brightness, speed and direction
- **Per-key colours** – paint individual keys or groups (click, ⇧-click, drag)
- **Music Rhythm** – the keyboard dances to whatever your Mac is playing (system audio, real-time)
- **Key mapping** – main layer and Fn layer: any key/shortcut with modifiers, media keys, mouse buttons and scrolling, macros, or disable
- **Macros** – record from the keyboard or build by hand, with per-step delays (100 slots, 3.5 KB onboard)
- **Screen** – upload a GIF or image (up to 255 frames, auto-scaled to 128×128), sync the clock
- **System** – sleep timer, key response (debounce) level, disable ⌘/Win, Alt+F4, Alt+Tab, Fn switch
- **Battery** – shown in the sidebar and menu bar when connected through the 2.4G receiver
- Menu bar item with quick lighting switch and clock sync; the clock syncs automatically when you plug in the cable

Settings are saved in the keyboard. The keyboard can't report its settings back, so the app remembers what you last applied.

## Privacy

- **No internet.** The app runs in the macOS App Sandbox without the network entitlement, so the OS blocks every connection. There is no networking code.
- **No keystroke logging.** It never asks for Input Monitoring and has no global key monitors. Keys are only read inside its own window, and only while you record a macro or pick a key to remap.
- **Private storage.** Settings live in the app's sandbox container (`~/Library/Containers/local.peripherals.ak820control/…/config.json`, owner-only permissions). macOS asks for your approval before another app can read it.
- **Audio-only permission.** Music Rhythm uses a Core Audio system-audio tap (“System Audio Recording Only”), not screen recording. Audio is analysed in memory and discarded.

## Requirements

- macOS 14.2 Sonoma or later, Swift 5.10+ command line tools
- USB cable for changing settings (the 2.4G receiver only reports battery)

## Build & install

```bash
./build.sh            # builds build/AK820 Control.app
./build.sh --install  # also copies it to /Applications
```

Music Rhythm asks for *System Audio Recording Only* permission the first time.

To redraw the icon: `swift scripts/make_icon.swift`.

## Project layout

| Path | What it does |
| --- | --- |
| `Sources/AK820Control/Transport.swift` | IOKit HID: feature reports, screen uploads, receiver queries |
| `Sources/AK820Control/Protocol.swift` | Command encoders for every feature |
| `Sources/AK820Control/Models.swift` | Lighting modes, key actions, macros, settings |
| `Sources/AK820Control/KeyboardModel.swift` | App state, persistence, write queue |
| `Sources/AK820Control/Layout.swift` | Key positions and LED indexes (from the AJAZZ driver) |
| `Sources/AK820Control/AudioVisualizer.swift` | Core Audio system-audio tap + FFT for Music Rhythm |
| `Resources/AK820Control.entitlements` | Sandbox: USB + audio input + user-picked files, no network |
| `Sources/AK820Control/*Pages.swift`, `KeyboardView.swift`, `Components.swift` | SwiftUI screens |

## Protocol notes

Decoded from the official Windows driver (`DeviceDriver.exe`, AJAZZ AK820MAX V1.01) and verified on a real keyboard.

**Interfaces** (wired `0C45:8009`): control on vendor page `0xFF13` with 64-byte feature reports (report ID 0); screen on `0xFF68` with 4096-byte output reports. The 2.4G receiver (`05AC:024F`) has a 32-byte vendor interface on `0xFF60`.

**Framing.** Command packets are `04 <cmd> <sub> 00 00 00 00 00 <value lo> <value hi> …`. After a command the host reads a feature report; byte 3 is `01` for OK, `FF` for busy (retry). The driver waits 35 ms before each packet (5 ms for real-time frames). Data packets are sent without acks and end with `AA 55`.

| Command | Meaning |
| --- | --- |
| `04 18` | begin transaction |
| `04 02` | commit (save) |
| `04 F0` | end transaction |
| `04 13`, value 1 | lighting mode, then one data packet |
| `04 23`, value 9 | per-key colour bank (9 packets) |
| `04 11` / `04 27`, value 9 | key map, main / Fn layer (9 packets) |
| `04 19`, `04 15` value = packets | macro memory upload |
| `04 17`, sub 1, value 1 | system settings, then one data packet |
| `04 28`, value 1 | clock, then one data packet |
| `04 72`, sub = slot, value = chunks | screen upload, 4 KB chunks on the screen interface |
| `04 20`, value 8 | real-time per-key colours (8 packets) |

**Lighting data:** `[mode, R, G, B, 0,0,0,0, rainbow, brightness 0–5, speed 0–5, direction, 0, 0, AA, 55]`. Modes 0 = off, 1 = static … 19 = shuttle, `0x80` = per-key custom. Direction 0 left, 1 down, 2 up, 3 right.

**Per-key / real-time banks:** `[led, R, G, B]` per LED (at `led×4` for the saved bank, sequential for real-time).

**Key map bank:** 4 bytes per key at `key_index×4`; all-zero keeps the default. `02 mods hid 00` key (mods: 1 Ctrl, 2 Shift, 4 Alt, 8 Win), `03 usage 00 00` media, `01 1 mask 00` mouse button, `01 3 ±1 00` wheel, `06 slot mode count` macro, `05 03 00 00` disabled.

**Macro memory:** 100 × 4-byte index (offset LE, `FF FF FF FF` = empty) from byte 0; each macro is an 8-byte header (record count) then pairs of records `00 00 key flags` (`B0` key down, `30` key up, `90`/`10` mouse) and `delayLo delayHi 00 50`.

**System settings data:** `[00, 01, disable Win, disable Alt+F4, disable Alt+Tab, Fn switch, sleep (0 never, 1 = 1 min, 2 = 5 min, 3 = 30 min), 0, key response level 0–4, …, AA 55]`.

**Clock data:** `[00, 01, 5A, YY, MM, DD, hh, mm, ss, 00, weekday]`, `AA 55` at the end.

**Screen image:** 256-byte header (frame count, then each frame's delay in 2 ms units), then 128×128 RGB565 little-endian frames, padded with `FF` to a 4 KB boundary.

**Battery (receiver):** output report `20 01`; the reply's byte 3 is the percentage.

## Disclaimer

Not affiliated with AJAZZ. Use at your own risk.
