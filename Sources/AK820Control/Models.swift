import Foundation
import SwiftUI

// MARK: - Layout

struct KeyDef: Identifiable, Hashable {
    let name: String
    let label: String
    let hid: Int        // default HID usage
    let index: Int      // key_index: slot in key-map / per-key banks
    let light: Int      // light_index: LED id
    let row: Int
    let x: Int, y: Int, w: Int, h: Int   // driver artwork coordinates (unused)
    var id: Int { index }

    /// Width in key units for a clean ANSI 75% drawing.
    var units: Double {
        switch name {
        case "Backspace": return 2
        case "Tab", "|\\": return 1.5
        case "CapsLock": return 1.75
        case "Enter": return 2.25
        case "Shift_L": return 2.25
        case "Shift_R": return 1.75
        case "Ctrl_L", "Win_L", "Alt_L": return 1.25
        case "Space": return 6.25
        default: return 1
        }
    }
}

/// Positions keys on a unit grid (x, width in units; row = y).
let keyboardGeometry: [(key: KeyDef, x: Double)] = {
    var result: [(KeyDef, Double)] = []
    for row in 0...5 {
        var x = 0.0
        for k in ak820Layout where k.row == row {
            if row == 0 && ["F1", "F5", "F9"].contains(k.name) { x += 0.25 }
            if ["Delete", "PgUp", "PgDn", "End"].contains(k.name) || (row == 5 && k.name == "→") { x = 15 }
            if k.name == "↑" { x = 14 }
            if row == 5 && k.name == "←" { x = 13 }
            if row == 5 && k.name == "↓" { x = 14 }
            result.append((k, x))
            x += k.units
        }
    }
    return result
}()

// MARK: - Colors

struct RGB: Codable, Hashable {
    var r: UInt8, g: UInt8, b: UInt8
    static let white = RGB(r: 255, g: 255, b: 255)
    static let off = RGB(r: 0, g: 0, b: 0)

    var color: Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }

    init(r: UInt8, g: UInt8, b: UInt8) { self.r = r; self.g = g; self.b = b }

    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .white
        r = UInt8(max(0, min(255, (ns.redComponent * 255).rounded())))
        g = UInt8(max(0, min(255, (ns.greenComponent * 255).rounded())))
        b = UInt8(max(0, min(255, (ns.blueComponent * 255).rounded())))
    }
}

// MARK: - Lighting

enum LightMode: Int, CaseIterable, Codable, Identifiable {
    case off = 0, staticOn, singleOn, singleOff, glittering, falling, colourful, breath, spectrum, outward,
         scrolling, rolling, rotating, explode, launch, ripples, flowing, pulsating, tilt, shuttle
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .staticOn: return "Static"
        case .singleOn: return "Single On"
        case .singleOff: return "Single Off"
        case .glittering: return "Glittering"
        case .falling: return "Falling"
        case .colourful: return "Colourful"
        case .breath: return "Breathing"
        case .spectrum: return "Spectrum"
        case .outward: return "Outward"
        case .scrolling: return "Scrolling"
        case .rolling: return "Rolling"
        case .rotating: return "Rotating"
        case .explode: return "Explode"
        case .launch: return "Launch"
        case .ripples: return "Ripples"
        case .flowing: return "Flowing"
        case .pulsating: return "Pulsating"
        case .tilt: return "Tilt"
        case .shuttle: return "Shuttle"
        }
    }

    var icon: String {
        switch self {
        case .off: return "lightbulb.slash"
        case .staticOn: return "lightbulb.fill"
        case .singleOn: return "hand.tap"
        case .singleOff: return "hand.tap.fill"
        case .glittering: return "sparkles"
        case .falling: return "cloud.rain"
        case .colourful: return "paintpalette"
        case .breath: return "wind"
        case .spectrum: return "rainbow"
        case .outward: return "dot.radiowaves.left.and.right"
        case .scrolling: return "arrow.up.and.down"
        case .rolling: return "arrow.left.and.right"
        case .rotating: return "arrow.triangle.2.circlepath"
        case .explode: return "burst"
        case .launch: return "paperplane"
        case .ripples: return "drop.circle"
        case .flowing: return "water.waves"
        case .pulsating: return "waveform.path.ecg"
        case .tilt: return "arrow.up.right"
        case .shuttle: return "arrow.left.arrow.right"
        }
    }

    /// Directions the effect understands (empty when it has no direction).
    var directions: [LightDirection] {
        switch self {
        case .scrolling: return [.up, .down]
        case .rolling, .flowing, .tilt: return [.left, .right]
        default: return []
        }
    }

    var usesColor: Bool { ![.off, .spectrum, .colourful].contains(self) }
    var usesSpeed: Bool { ![.off, .staticOn].contains(self) }
}

enum LightDirection: Int, Codable, CaseIterable {
    case left = 0, down = 1, up = 2, right = 3
    var title: String { ["Left", "Down", "Up", "Right"][rawValue] }
    var icon: String { ["arrow.left", "arrow.down", "arrow.up", "arrow.right"][rawValue] }
}

struct Lighting: Codable, Equatable {
    var mode: LightMode = .rolling
    var color: RGB = RGB(r: 0, g: 160, b: 255)
    var rainbow = true
    var brightness = 5   // 0…5
    var speed = 3        // 0…5
    var direction: LightDirection = .right
}

// MARK: - Key mapping

enum MediaKey: Int, Codable, CaseIterable {
    case playPause = 0xCD, stop = 0xB7, previous = 0xB6, next = 0xB5, volumeUp = 0xE9, volumeDown = 0xEA, mute = 0xE2
    var title: String {
        switch self {
        case .playPause: return "Play / Pause"
        case .stop: return "Stop"
        case .previous: return "Previous Track"
        case .next: return "Next Track"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        case .mute: return "Mute"
        }
    }
}

enum MouseAction: Int, Codable, CaseIterable {
    case left, right, middle, back, forward, scrollUp, scrollDown
    var title: String {
        ["Left Click", "Right Click", "Middle Click", "Mouse Button 4", "Mouse Button 5", "Scroll Up", "Scroll Down"][rawValue]
    }
    /// (kind, value): kind 1 = button mask, 3 = wheel.
    var wire: (UInt8, UInt8) {
        switch self {
        case .left: return (1, 0x01)
        case .right: return (1, 0x02)
        case .middle: return (1, 0x04)
        case .back: return (1, 0x08)
        case .forward: return (1, 0x10)
        case .scrollUp: return (3, 0x01)
        case .scrollDown: return (3, 0xFF)
        }
    }
}

enum MacroRepeat: Int, Codable, CaseIterable {
    case once = 0, times = 1, toggle = 2
    var title: String { ["Play once", "Repeat N times", "Until pressed again"][rawValue] }
}

enum KeyAction: Codable, Hashable {
    case disabled
    case key(hid: UInt8, modifiers: UInt8)
    case media(MediaKey)
    case mouse(MouseAction)
    case macro(slot: Int, mode: MacroRepeat, count: Int)

    /// 4-byte entry for the key-map bank.
    var wire: [UInt8] {
        switch self {
        case .disabled:
            return [0x05, 0x03, 0, 0]
        case let .key(hid, mods):
            if (0xE0...0xE7).contains(hid) && mods == 0 { return [0x02, 1 << (hid - 0xE0), 0, 0] }
            if (0xE0...0xE7).contains(hid) { return [0x02, mods | (1 << (hid - 0xE0)), 0, 0] }
            return [0x02, mods, hid, 0]
        case let .media(m):
            return [0x03, UInt8(m.rawValue), 0, 0]
        case let .mouse(m):
            let (kind, value) = m.wire
            return [0x01, kind, value, 0]
        case let .macro(slot, mode, count):
            return [0x06, UInt8(slot), UInt8(mode.rawValue), UInt8(max(1, min(255, count)))]
        }
    }

    var summary: String {
        switch self {
        case .disabled: return "Disabled"
        case let .key(hid, mods): return HIDNames.combo(hid: hid, modifiers: mods)
        case let .media(m): return m.title
        case let .mouse(m): return m.title
        case let .macro(slot, _, _): return "Macro \(slot + 1)"
        }
    }

    var shortLabel: String {
        switch self {
        case .disabled: return "⊘"
        case let .key(hid, mods): return HIDNames.combo(hid: hid, modifiers: mods, short: true)
        case .media: return "♪"
        case .mouse: return "🖱"
        case let .macro(slot, _, _): return "M\(slot + 1)"
        }
    }
}

enum KeyLayer: Int, Codable, CaseIterable, Identifiable {
    case main = 0, fn = 1
    var id: Int { rawValue }
    var title: String { self == .main ? "Main Layer" : "Fn Layer" }
    var command: UInt8 { self == .main ? 0x11 : 0x27 }
}

// MARK: - Macros

struct MacroStep: Codable, Hashable, Identifiable {
    enum Kind: String, Codable, CaseIterable { case keyDown, keyUp, mouseDown, mouseUp }
    var id = UUID()
    var kind: Kind
    var code: UInt8        // HID usage for keys, button mask for mouse (1 L, 2 R, 4 M)
    var delay: Int = 30    // ms after this step

    var title: String {
        switch kind {
        case .keyDown: return "↓ \(HIDNames.name(code))"
        case .keyUp: return "↑ \(HIDNames.name(code))"
        case .mouseDown: return "↓ \(Self.buttonName(code))"
        case .mouseUp: return "↑ \(Self.buttonName(code))"
        }
    }

    static func buttonName(_ c: UInt8) -> String { c == 2 ? "Right Button" : c == 4 ? "Middle Button" : "Left Button" }
}

struct Macro: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var steps: [MacroStep] = []
}

// MARK: - System settings

enum SleepTime: Int, Codable, CaseIterable {
    case never = 0, one, five, thirty
    var title: String { ["Never", "1 min", "5 min", "30 min"][rawValue] }
}

struct SystemSettings: Codable, Equatable {
    var sleep: SleepTime = .five
    var keyResponse = 0          // level 1…5 stored as 0…4
    var disableWinKey = false    // the ⌘ key on a Mac
    var disableAltF4 = false
    var disableAltTab = false
    var fnSwitch = false
}

// MARK: - Everything we remember (the keyboard can't be read back)

struct KeyboardConfig: Codable {
    var lighting = Lighting()
    var customColors: [Int: RGB] = [:]          // light_index → colour
    var customBrightness = 5
    var keymaps: [Int: [Int: KeyAction]] = [:]  // layer → key_index → action
    var macros: [Macro] = []
    var settings = SystemSettings()
}
