import Foundation

/// Command sequences for the AK820 MAX, as sent by the official Windows driver.
///
/// Every command packet is 64 bytes starting with `04 <cmd>`; byte 8 often carries a value
/// (e.g. how many data packets follow). Data packets end with `AA 55` at their last two bytes.
enum AK820 {
    static func header(_ cmd: UInt8, value: UInt16 = 0, sub: UInt8 = 0) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: 64)
        p[0] = 0x04; p[1] = cmd; p[2] = sub
        p[8] = UInt8(value & 0xFF); p[9] = UInt8(value >> 8)
        return p
    }

    static let start: UInt8 = 0x18, commit: UInt8 = 0x02, finish: UInt8 = 0xF0

    // MARK: Lighting

    static func applyLighting(_ l: Lighting, io: KeyboardTransport) throws {
        var d = [UInt8](repeating: 0, count: 64)
        d[0] = UInt8(l.mode.rawValue)
        if l.mode != .off {
            d[1] = l.color.r; d[2] = l.color.g; d[3] = l.color.b
            d[8] = l.rainbow ? 1 : 0
            d[9] = UInt8(max(0, min(5, l.brightness)))
            d[10] = UInt8(max(0, min(5, l.speed)))
            d[11] = UInt8(l.direction.rawValue)
        }
        d[14] = 0xAA; d[15] = 0x55
        try io.command(header(start))
        try io.command(header(0x13, value: 1))
        try io.command(d, ack: false)
        try io.command(header(commit))
        try io.command(header(finish), ack: false)
    }

    // MARK: Per-key colours

    static func applyCustomColors(_ colors: [Int: RGB], brightness: Int, io: KeyboardTransport) throws {
        // 1. Switch the lighting mode to "custom" (0x80).
        var sel = [UInt8](repeating: 0, count: 64)
        sel[0] = 0x80
        sel[9] = UInt8(max(0, min(5, brightness)))
        sel[14] = 0xAA; sel[15] = 0x55
        try io.command(header(start))
        try io.command(header(0x13, value: 1))
        try io.command(sel, ack: false)
        try io.command(header(commit))
        try io.command(header(finish), ack: false)

        // 2. Upload the colour bank: 576 bytes, [led, R, G, B] at led*4.
        var bank = [UInt8](repeating: 0, count: 576)
        for k in ak820Layout {
            let c = colors[k.light] ?? .off
            let o = k.light * 4
            guard o + 3 < 574 else { continue }
            bank[o] = UInt8(k.light); bank[o + 1] = c.r; bank[o + 2] = c.g; bank[o + 3] = c.b
        }
        bank[574] = 0xAA; bank[575] = 0x55
        try io.command(header(start))
        try io.command(header(0x23, value: 9))
        try io.data(bank)
        try io.command(header(commit))
        try io.command(header(finish), ack: false)
    }

    // MARK: Key mapping

    static func applyKeymap(_ map: [Int: KeyAction], layer: KeyLayer, io: KeyboardTransport) throws {
        var bank = [UInt8](repeating: 0, count: 576)   // all-zero entry = key keeps its default
        for (index, action) in map {
            let o = index * 4
            guard o + 3 < 574 else { continue }
            bank.replaceSubrange(o..<o + 4, with: action.wire)
        }
        bank[574] = 0xAA; bank[575] = 0x55
        try io.command(header(start))
        try io.command(header(layer.command, value: 9))
        try io.data(bank)
        try io.command(header(commit))
        try io.command(header(finish), ack: false)
    }

    // MARK: Macros

    static let macroCapacity = 3584
    static let macroSlots = 100

    /// Encodes all macros into the keyboard's macro memory image. Returns nil if they don't fit.
    static func macroImage(_ macros: [Macro]) -> [UInt8]? {
        var buf = [UInt8](repeating: 0, count: macroCapacity)
        var offset = 400   // 100 slots × 4-byte index
        for slot in 0..<macroSlots {
            guard slot < macros.count, !macros[slot].steps.isEmpty else {
                buf.replaceSubrange(slot * 4..<slot * 4 + 4, with: [0xFF, 0xFF, 0xFF, 0xFF])
                continue
            }
            let steps = macros[slot].steps
            let records = steps.count * 2
            guard offset + 8 + records * 4 + 2 <= macroCapacity else { return nil }
            buf[slot * 4] = UInt8(offset & 0xFF); buf[slot * 4 + 1] = UInt8(offset >> 8)
            buf[offset] = UInt8(records & 0xFF); buf[offset + 1] = UInt8(records >> 8)
            var p = offset + 8
            for s in steps {
                let flag: UInt8
                switch s.kind {
                case .keyDown: flag = 0xB0
                case .keyUp: flag = 0x30
                case .mouseDown: flag = 0x90
                case .mouseUp: flag = 0x10
                }
                buf[p + 2] = s.code; buf[p + 3] = flag
                p += 4
                let delay = max(10, min(65535, s.delay))
                buf[p] = UInt8(delay & 0xFF); buf[p + 1] = UInt8(delay >> 8); buf[p + 3] = 0x50
                p += 4
            }
            offset = p
        }
        let packets = offset / 64 + (offset % 64 == 0 ? 1 : 2)
        let length = packets * 64
        guard length <= macroCapacity else { return nil }
        var image = Array(buf.prefix(length))
        image[length - 2] = 0xAA; image[length - 1] = 0x55
        return image
    }

    static func applyMacros(_ image: [UInt8], io: KeyboardTransport) throws {
        try io.command(header(0x19))
        try io.command(header(0x15, value: UInt16(image.count / 64)))
        io.pause(30)
        try io.data(image)
        io.pause(30)
        try io.command(header(commit))
    }

    // MARK: System settings

    static func applySettings(_ s: SystemSettings, io: KeyboardTransport) throws {
        var d = [UInt8](repeating: 0, count: 64)
        d[0] = 0x00; d[1] = 0x01
        d[2] = s.disableWinKey ? 1 : 0
        d[3] = s.disableAltF4 ? 1 : 0
        d[4] = s.disableAltTab ? 1 : 0
        d[5] = s.fnSwitch ? 1 : 0
        d[6] = UInt8(s.sleep.rawValue)
        d[8] = UInt8(max(0, min(4, s.keyResponse)))
        d[62] = 0xAA; d[63] = 0x55
        try io.command(header(start))
        try io.command(header(0x17, value: 1, sub: 1))
        try io.command(d, ack: false)
        try io.command(header(commit))
    }

    // MARK: Clock

    static func syncClock(_ date: Date = Date(), io: KeyboardTransport) throws {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: date)
        var d = [UInt8](repeating: 0, count: 64)
        d[1] = 1; d[2] = 0x5A
        d[3] = UInt8((c.year ?? 2000) % 100)
        d[4] = UInt8(c.month ?? 1); d[5] = UInt8(c.day ?? 1)
        d[6] = UInt8(c.hour ?? 0); d[7] = UInt8(c.minute ?? 0); d[8] = UInt8(c.second ?? 0)
        d[10] = UInt8(((c.weekday ?? 1) - 1) % 7)   // Sunday = 0
        d[62] = 0xAA; d[63] = 0x55
        try io.command(header(start))
        try io.command(header(0x28, value: 1))
        try io.command(d, ack: false)
        try io.command(header(commit))
    }

    // MARK: Screen animation

    static let screenSize = 128
    static let screenHeader = 256
    static let maxFrames = 255

    /// Builds the upload image: 256-byte header (frame count, then per-frame delay in 2 ms units)
    /// followed by 128×128 RGB565 little-endian frames, padded with 0xFF to a 4 KB boundary.
    static func screenImage(frames: [[UInt16]], delaysMs: [Int]) -> [UInt8] {
        let n = min(frames.count, maxFrames)
        let frameBytes = screenSize * screenSize * 2
        let raw = screenHeader + n * frameBytes
        let total = (raw + 4095) / 4096 * 4096
        var img = [UInt8](repeating: 0xFF, count: total)
        img[0] = UInt8(n)
        for i in 0..<n {
            img[1 + i] = UInt8(max(1, min(255, delaysMs[i] / 2)))
        }
        if n < 255 { img[1 + n] = 0 }
        var o = screenHeader
        for f in frames.prefix(n) {
            for px in f {
                img[o] = UInt8(px & 0xFF); img[o + 1] = UInt8(px >> 8)
                o += 2
            }
        }
        return img
    }

    static func uploadScreen(_ image: [UInt8], slot: UInt8 = 1, progress: @escaping (Double) -> Void,
                             io: KeyboardTransport) throws {
        let chunks = image.count / 4096
        try io.command(header(start))
        try io.command(header(0x72, value: UInt16(chunks), sub: slot))
        for i in 0..<chunks {
            try io.screenChunk(Array(image[i * 4096..<(i + 1) * 4096]))
            progress(Double(i + 1) / Double(chunks))
        }
        try io.command(header(commit))
    }

    // MARK: Real-time per-key colour (used by the audio visualiser)

    static func realtimeFrame(_ colors: [Int: RGB], io: KeyboardTransport) throws {
        var bank = [UInt8](repeating: 0, count: 512)
        var o = 0
        for k in ak820Layout where o + 3 < 512 {
            let c = colors[k.light] ?? .off
            bank[o] = UInt8(k.light); bank[o + 1] = c.r; bank[o + 2] = c.g; bank[o + 3] = c.b
            o += 4
        }
        try io.command(header(0x20, value: 8), fast: true)
        try io.data(bank, fast: true)
        try io.command(header(commit), fast: true)
    }
}
