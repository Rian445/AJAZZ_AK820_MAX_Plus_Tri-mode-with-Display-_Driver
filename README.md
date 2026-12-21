# AK820 Control

A native macOS app for the **AJAZZ AK820 MAX** keyboard (tri-mode, RGB, 128×128 screen). AJAZZ only ships a Windows driver, so this app talks to the keyboard directly over USB.

This is an unofficial project, not affiliated with AJAZZ.

## Features

- **Lighting:** 19 built-in effects or off, single colour or rainbow, brightness, speed and direction
- **Per-key colours:** paint single keys or groups
- **Music Rhythm:** the keys react to the audio your Mac is playing
- **Key mapping:** main and Fn layers, with key combinations, media keys, mouse buttons, scrolling, macros or disabled keys
- **Macros:** record or build by hand, with a delay for each step (100 slots, 3.5 KB on the keyboard)
- **Screen:** upload a GIF or image (up to 255 frames, scaled to 128×128) and sync the clock
- **System:** sleep timer, key response (debounce) level, Fn switch, and disabling ⌘/Win, Alt+F4 or Alt+Tab
- **Battery and menu bar:** battery level over the 2.4G receiver, quick lighting switch, clock sync and Launch at Login

## Status

| Feature | Tested on a real keyboard |
| --- | --- |
| Lighting and per-key colours | Yes |
| Screen upload (USB cable) | Yes |
| Battery level (2.4G receiver) | Yes |
| Clock sync | Command accepted by the keyboard |
| Key mapping | Not yet |
| Macros | Not yet |
| Music Rhythm | Not yet |
| System settings | Not yet |

Try key mapping on one key first, for example Caps Lock to Esc. The app assumes that an empty slot keeps the key's factory function. If a key misbehaves, press **Reset Main Layer** (or **Reset Fn Layer**), then **Apply**.

## Requirements

- macOS 14.2 Sonoma or later
- Swift 5.10 or later (`xcode-select --install` installs the command line tools)
- A USB cable for changing settings

## Install

### Homebrew

```bash
# 1. Add the tap
brew tap rian445/ak820 https://github.com/Rian445/AJAZZ_AK820_MAX_Plus_Tri-mode-with-Display-_Driver.git

# 2. Trust this app (Homebrew requires it for third-party taps)
brew trust --formula rian445/ak820/ak820-control

# 3. Build and install
brew install rian445/ak820/ak820-control

# 4. Copy it into Applications and open it
ditto "$(brew --prefix ak820-control)/AK820 Control.app" "/Applications/AK820 Control.app"
open -a "AK820 Control"
```

Homebrew builds the app from this source code on your Mac, so macOS Gatekeeper does not block it even though it isn't notarized.

To update, then copy the new build into Applications:

```bash
brew update && brew upgrade ak820-control
ditto "$(brew --prefix ak820-control)/AK820 Control.app" "/Applications/AK820 Control.app"
```

To remove it:

```bash
brew uninstall ak820-control
brew untap rian445/ak820
rm -rf "/Applications/AK820 Control.app"
```

### From source

```bash
git clone https://github.com/Rian445/AJAZZ_AK820_MAX_Plus_Tri-mode-with-Display-_Driver.git ak820-control
cd ak820-control
./build.sh --install
```

This builds the app and copies it to `/Applications/AK820 Control.app`. Run `./build.sh` without `--install` to build into `build/` only.

The app is signed locally and not notarized by Apple. A copy you build yourself opens normally. If you send that copy to another Mac, macOS will block the first launch; allow it under **System Settings → Privacy & Security**.

## Using the app

1. Connect the keyboard with the USB cable.
2. Open **AK820 Control** and pick a page in the sidebar.
3. Make your changes, then press the page's **Apply** or **Upload** button.

| Connection | What works |
| --- | --- |
| USB cable | All settings and screen uploads |
| 2.4G receiver | Battery level only |

The keyboard can't report its settings back, so the app shows what you last applied from this Mac. The clock syncs automatically when you plug in the cable.

Music Rhythm asks for **System Audio Recording Only** permission the first time you start it.

## Privacy

- **No internet.** The app has no networking code, and it runs in the macOS App Sandbox without network access.
- **No keystroke logging.** It never asks for Input Monitoring. It reads keys only inside its own window, while you record a macro or choose a key.
- **Local settings.** They are stored in the app's sandbox container, in an owner-only `config.json`.
- **Audio stays in memory.** Music Rhythm analyses system audio and discards it.

Don't put passwords in macros. They are stored unencrypted, both on your Mac and on the keyboard.

## Project layout

| Path | What it does |
| --- | --- |
| `Sources/AK820Control/Transport.swift` | IOKit HID: feature reports, screen uploads, receiver queries |
| `Sources/AK820Control/Protocol.swift` | Command encoders for every feature |
| `Sources/AK820Control/Models.swift` | Lighting modes, key actions, macros, settings |
| `Sources/AK820Control/KeyboardModel.swift` | App state, persistence, write queue |
| `Sources/AK820Control/Layout.swift` | Key positions and LED indexes (from the AJAZZ driver) |
| `Sources/AK820Control/AudioVisualizer.swift` | Core Audio system-audio tap and FFT for Music Rhythm |
| `Sources/AK820Control/*Pages.swift`, `KeyboardView.swift`, `Components.swift` | SwiftUI screens |
| `Resources/AK820Control.entitlements` | Sandbox permissions: USB, audio input, files you pick |
| `scripts/make_icon.swift` | Redraws the app icon |
| `Formula/ak820-control.rb` | Homebrew formula; raise its `version` when you release changes |

## Protocol notes

Decoded from the official Windows driver (`DeviceDriver.exe`, AJAZZ AK820MAX V1.01). Not every command has been confirmed on hardware; see [Status](#status).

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

Not affiliated with or endorsed by AJAZZ. Use at your own risk.
