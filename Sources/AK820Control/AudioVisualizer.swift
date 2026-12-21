import Accelerate
import AudioToolbox
import CoreAudio
import SwiftUI

/// Captures the Mac's system audio and turns it into per-key colours (a spectrum across the keyboard).
///
/// Uses a Core Audio process tap, which needs only the "System Audio Recording Only" permission —
/// no screen recording, and the audio never leaves this process.
@MainActor
final class AudioVisualizer: NSObject, ObservableObject {
    enum Style: String, CaseIterable, Identifiable {
        case meter = "Green / Yellow / Red", rainbow = "Rainbow", solid = "Single colour"
        var id: String { rawValue }
    }

    @Published private(set) var running = false
    @Published private(set) var levels: [Float] = Array(repeating: 0, count: 16)
    @Published var error: String?
    @Published var style: Style = .meter
    @Published var color = Color.cyan
    @Published var sensitivity: Double = 1.0

    var onFrame: (([Int: RGB]) -> Void)?

    private let analyzer = SpectrumAnalyzer(bands: 16)
    private let sampleQueue = DispatchQueue(label: "ak820.audio")
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?

    func start() async {
        guard !running else { return }
        do {
            try startTap()
            running = true
            error = nil
        } catch {
            teardown()
            self.error = "Couldn't capture system audio. Allow AK820 Control under System Settings → Privacy & Security → Screen & System Audio Recording → System Audio Recording Only, then try again."
        }
    }

    func stop() async {
        teardown()
        running = false
        levels = Array(repeating: 0, count: 16)
    }

    private struct TapError: Error { let status: OSStatus }

    private func startTap() throws {
        // A private, unmuted tap of everything the Mac plays (excluding nothing).
        let desc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        desc.uuid = UUID()
        desc.isPrivate = true
        desc.muteBehavior = .unmuted
        var status = AudioHardwareCreateProcessTap(desc, &tapID)
        guard status == noErr else { throw TapError(status: status) }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "AK820 Control Tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: desc.uuid.uuidString]],
        ]
        status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID)
        guard status == noErr else { throw TapError(status: status) }

        let analyzer = self.analyzer
        status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, sampleQueue) { [weak self] _, input, _, _, _ in
            guard let samples = Self.monoSamples(input), let bands = analyzer.process(samples) else { return }
            Task { @MainActor in self?.update(bands) }
        }
        guard status == noErr, let procID else { throw TapError(status: status) }
        status = AudioDeviceStart(aggregateID, procID)
        guard status == noErr else { throw TapError(status: status) }
    }

    private func teardown() {
        if aggregateID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(aggregateID, procID)
                AudioDeviceDestroyIOProcID(aggregateID, procID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    /// First channel of the tap's float32 buffer (handles interleaved stereo).
    nonisolated private static func monoSamples(_ list: UnsafePointer<AudioBufferList>) -> [Float]? {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        guard let buf = buffers.first, let data = buf.mData, buf.mDataByteSize > 0 else { return nil }
        let channels = max(1, Int(buf.mNumberChannels))
        let count = Int(buf.mDataByteSize) / MemoryLayout<Float>.size
        let floats = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: count)
        return channels == 1 ? Array(floats) : stride(from: 0, to: count, by: channels).map { floats[$0] }
    }

    fileprivate func update(_ bands: [Float]) {
        let gain = Float(sensitivity)
        levels = zip(levels, bands).map { old, new in max(min(1, new * gain), old * 0.82) }   // fast attack, slow fall
        onFrame?(colors())
    }

    /// Maps the 16 band levels onto keyboard columns; each band lights rows from the bottom up.
    func colors() -> [Int: RGB] {
        var out: [Int: RGB] = [:]
        let base = RGB(color)
        for (key, x) in keyboardGeometry {
            let centre = x + key.units / 2
            let band = max(0, min(15, Int(centre / 16 * 16)))
            let level = levels[band]
            let heightFromBottom = Double(5 - key.row) / 5.0      // row 5 (bottom) = 0, row 0 = 1
            guard Double(level) > heightFromBottom * 0.95 + 0.03 else { continue }
            switch style {
            case .meter:
                out[key.light] = heightFromBottom > 0.7 ? RGB(r: 255, g: 30, b: 0)
                    : heightFromBottom > 0.35 ? RGB(r: 255, g: 200, b: 0) : RGB(r: 0, g: 255, b: 40)
            case .rainbow:
                let c = NSColor(hue: Double(band) / 16, saturation: 1, brightness: 1, alpha: 1)
                out[key.light] = RGB(Color(c))
            case .solid:
                out[key.light] = base
            }
        }
        return out
    }
}

/// Collects samples into 1024-point windows and returns log-spaced band magnitudes (0…~1).
final class SpectrumAnalyzer: @unchecked Sendable {
    private let n = 1024
    private let bands: Int
    private var pending: [Float] = []
    private let setup: vDSP_DFT_Setup
    private let window: [Float]
    private let lock = NSLock()

    init(bands: Int) {
        self.bands = bands
        setup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(n), .FORWARD)!
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: n, isHalfWindow: false)
    }

    func process(_ samples: [Float]) -> [Float]? {
        lock.lock(); defer { lock.unlock() }
        pending.append(contentsOf: samples)
        guard pending.count >= n else { return nil }
        let frame = Array(pending.suffix(n))
        pending.removeAll(keepingCapacity: true)

        let windowed = vDSP.multiply(frame, window)
        var re = windowed, im = [Float](repeating: 0, count: n)
        var outRe = [Float](repeating: 0, count: n), outIm = [Float](repeating: 0, count: n)
        vDSP_DFT_Execute(setup, &re, &im, &outRe, &outIm)
        var mags = [Float](repeating: 0, count: n / 2)
        for i in 0..<n / 2 { mags[i] = sqrt(outRe[i] * outRe[i] + outIm[i] * outIm[i]) / Float(n) }

        // Log-spaced bands from ~40 Hz to ~16 kHz at 48 kHz sample rate.
        var result = [Float](repeating: 0, count: bands)
        let lo = log(1.0), hi = log(Double(n / 2 - 1))
        for b in 0..<bands {
            let a = Int(exp(lo + (hi - lo) * Double(b) / Double(bands)))
            let z = max(a + 1, Int(exp(lo + (hi - lo) * Double(b + 1) / Double(bands))))
            let slice = mags[min(a, n / 2 - 1)..<min(z, n / 2)]
            let peak = slice.max() ?? 0
            let db = 20 * log10(max(peak, 1e-7))
            result[b] = max(0, min(1, (db + 60) / 50))
        }
        return result
    }
}
