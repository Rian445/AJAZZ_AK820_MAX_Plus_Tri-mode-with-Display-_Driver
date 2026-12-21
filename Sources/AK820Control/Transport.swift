import Foundation
import IOKit.hid

enum KBError: LocalizedError {
    case notConnected
    case wirelessOnly
    case nack(UInt8)
    case io(IOReturn)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Keyboard not connected"
        case .wirelessOnly: return "Connect the keyboard with its USB cable to change settings"
        case .nack(let c): return String(format: "Keyboard rejected command 0x%02X", c)
        case .io(let r): return String(format: "USB error 0x%08x", r)
        }
    }
}

/// Low-level HID access to the AJAZZ AK820 MAX.
///
/// - Wired (0C45:8009): control on vendor page 0xFF13 via 64-byte feature reports,
///   screen uploads on 0xFF68 via 4096-byte output reports.
/// - 2.4 GHz receiver (05AC:024F): 32-byte output reports on vendor page 0xFF60 (battery only).
///
/// All blocking I/O runs on a private serial queue; device matching happens on the main run loop.
final class KeyboardTransport: @unchecked Sendable {
    static let wiredVID = 0x0C45, wiredPID = 0x8009
    static let dongleVID = 0x05AC, donglePID = 0x024F

    /// Called on the main thread whenever the set of interfaces changes.
    var onChange: (() -> Void)?

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let queue = DispatchQueue(label: "ak820.io")
    private let lock = NSLock()
    private var _control: IOHIDDevice?
    private var _screen: IOHIDDevice?
    private var _dongle: IOHIDDevice?
    private var interfaces: [IOHIDDevice] = []

    private let screenAck = DispatchSemaphore(value: 0)
    private let dongleReply = DispatchSemaphore(value: 0)
    private var dongleLast: [UInt8] = []
    private let screenBuf = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
    private let dongleBuf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)

    /// Pause the driver uses before every packet (device.xml cmd_delaytime).
    private let packetDelay: useconds_t = 35_000

    var hasWired: Bool { lock.withLock { _control != nil } }
    var hasDongle: Bool { lock.withLock { _dongle != nil } }

    func start() {
        let matches: [[String: Any]] = [
            [kIOHIDVendorIDKey: Self.wiredVID, kIOHIDProductIDKey: Self.wiredPID],
            [kIOHIDVendorIDKey: Self.dongleVID, kIOHIDProductIDKey: Self.donglePID],
        ]
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            Unmanaged<KeyboardTransport>.fromOpaque(ctx!).takeUnretainedValue().added(dev)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            Unmanaged<KeyboardTransport>.fromOpaque(ctx!).takeUnretainedValue().removed(dev)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        // Opening the keyboard's typing interfaces needs Input Monitoring; we only use the vendor ones,
        // so a "not permitted" result here is expected and harmless.
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private static func int(_ d: IOHIDDevice, _ key: String) -> Int {
        (IOHIDDeviceGetProperty(d, key as CFString) as? Int) ?? -1
    }

    private func added(_ dev: IOHIDDevice) {
        if !interfaces.contains(where: { $0 == dev }) { interfaces.append(dev) }
        rebuild()
    }

    private func removed(_ dev: IOHIDDevice) {
        interfaces.removeAll { $0 == dev }
        rebuild()
    }

    private func rebuild() {
        let vid = { Self.int($0, kIOHIDVendorIDKey) }
        let page = { Self.int($0, kIOHIDPrimaryUsagePageKey) }
        let control = interfaces.first { vid($0) == Self.wiredVID && page($0) == 0xFF13 }
        let screen = interfaces.first { vid($0) == Self.wiredVID && page($0) == 0xFF68 }
        let dongle = interfaces.first {
            vid($0) == Self.dongleVID && page($0) == 0xFF60 && Self.int($0, kIOHIDMaxOutputReportSizeKey) == 32
        }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        lock.withLock {
            if let screen, screen != _screen {
                IOHIDDeviceOpen(screen, IOOptionBits(kIOHIDOptionsTypeNone))
                IOHIDDeviceRegisterInputReportCallback(screen, screenBuf, 4096, { ctx, _, _, _, _, _, _ in
                    Unmanaged<KeyboardTransport>.fromOpaque(ctx!).takeUnretainedValue().screenAck.signal()
                }, ctx)
            }
            if let dongle, dongle != _dongle {
                IOHIDDeviceOpen(dongle, IOOptionBits(kIOHIDOptionsTypeNone))
                IOHIDDeviceRegisterInputReportCallback(dongle, dongleBuf, 64, { ctx, _, _, _, _, report, len in
                    let me = Unmanaged<KeyboardTransport>.fromOpaque(ctx!).takeUnretainedValue()
                    me.lock.withLock { me.dongleLast = Array(UnsafeBufferPointer(start: report, count: len)) }
                    me.dongleReply.signal()
                }, ctx)
            }
            if let control, control != _control { IOHIDDeviceOpen(control, IOOptionBits(kIOHIDOptionsTypeNone)) }
            _control = control
            _screen = screen
            _dongle = dongle
        }
        onChange?()
    }

    // MARK: - Running work off the main thread

    /// Runs a block of blocking HID calls on the I/O queue.
    func run<T>(_ body: @escaping (KeyboardTransport) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                do { cont.resume(returning: try body(self)) } catch { cont.resume(throwing: error) }
            }
        }
    }

    // MARK: - Wired control (call only inside `run`)

    private func controlDevice() throws -> IOHIDDevice {
        guard let d = lock.withLock({ _control }) else {
            throw hasDongle ? KBError.wirelessOnly : KBError.notConnected
        }
        return d
    }

    /// Sends one 64-byte command packet. When `ack` is set, reads the reply and checks byte 3 == 1.
    func command(_ bytes: [UInt8], ack: Bool = true, fast: Bool = false) throws {
        let gap: useconds_t = fast ? 5_000 : packetDelay
        let dev = try controlDevice()
        var packet = [UInt8](repeating: 0, count: 64)
        for (i, b) in bytes.prefix(64).enumerated() { packet[i] = b }
        for attempt in 0..<10 {
            usleep(gap)
            let r = IOHIDDeviceSetReport(dev, kIOHIDReportTypeFeature, 0, packet, 64)
            guard r == kIOReturnSuccess else { throw KBError.io(r) }
            guard ack else { return }
            usleep(gap)
            var reply = [UInt8](repeating: 0, count: 64)
            var len = 64
            let g = IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, 0, &reply, &len)
            guard g == kIOReturnSuccess else { throw KBError.io(g) }
            if reply[3] == 0x01 { return }
            if reply[3] != 0xFF || attempt == 9 { throw KBError.nack(packet[1]) }
            usleep(300_000)   // keyboard busy, retry like the official driver
        }
    }

    /// Sends a block of raw data as consecutive 64-byte feature reports (no per-packet ack).
    func data(_ bytes: [UInt8], fast: Bool = false) throws {
        let dev = try controlDevice()
        var offset = 0
        while offset < bytes.count {
            var packet = [UInt8](repeating: 0, count: 64)
            let chunk = bytes[offset..<min(offset + 64, bytes.count)]
            packet.replaceSubrange(0..<chunk.count, with: chunk)
            usleep(fast ? 5_000 : packetDelay)
            let r = IOHIDDeviceSetReport(dev, kIOHIDReportTypeFeature, 0, packet, 64)
            guard r == kIOReturnSuccess else { throw KBError.io(r) }
            offset += 64
        }
    }

    /// Writes one 4096-byte chunk to the screen interface and waits (≤300 ms) for its acknowledgement.
    func screenChunk(_ chunk: [UInt8]) throws {
        guard let dev = lock.withLock({ _screen }) else { throw KBError.notConnected }
        var packet = [UInt8](repeating: 0, count: 4096)
        packet.replaceSubrange(0..<min(chunk.count, 4096), with: chunk.prefix(4096))
        while screenAck.wait(timeout: .now()) == .success {}   // drain stale acks
        let r = IOHIDDeviceSetReport(dev, kIOHIDReportTypeOutput, 0, packet, 4096)
        guard r == kIOReturnSuccess else { throw KBError.io(r) }
        _ = screenAck.wait(timeout: .now() + .milliseconds(300))
    }

    func pause(_ ms: Int) { usleep(useconds_t(ms * 1000)) }

    // MARK: - 2.4 GHz receiver

    /// Battery percentage reported by the keyboard through the receiver, or nil if unavailable.
    func dongleBattery() throws -> Int? {
        guard let dev = lock.withLock({ _dongle }) else { return nil }
        var packet = [UInt8](repeating: 0, count: 32)
        packet[0] = 0x20; packet[1] = 0x01
        while dongleReply.wait(timeout: .now()) == .success {}
        let r = IOHIDDeviceSetReport(dev, kIOHIDReportTypeOutput, 0, packet, 32)
        guard r == kIOReturnSuccess else { return nil }
        let deadline = DispatchTime.now() + .milliseconds(600)
        while dongleReply.wait(timeout: deadline) == .success {
            let reply = lock.withLock { dongleLast }
            if reply.count > 3, reply[0] == 0x20 {
                let pct = Int(reply[3])
                return pct <= 100 ? pct : nil
            }
        }
        return nil
    }
}
