import AppKit
import SwiftUI

@MainActor
final class KeyboardModel: ObservableObject {
    enum Connection: Equatable { case none, wired, wireless }

    @Published private(set) var connection: Connection = .none
    @Published private(set) var battery: Int?
    @Published private(set) var busy: String?          // non-nil while a write is running
    @Published private(set) var progress: Double?
    @Published var toast: Toast?
    @Published var config: KeyboardConfig { didSet { save() } }

    struct Toast: Equatable, Identifiable {
        let id = UUID()
        let text: String
        let isError: Bool
    }

    let io = KeyboardTransport()
    private var pollTask: Task<Void, Never>?
    private var queue: [(String, (KeyboardTransport) throws -> Void)] = []
    private var running = false

    private static var storeURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AK820 Control", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }

    init() {
        if let data = try? Data(contentsOf: Self.storeURL),
           let c = try? JSONDecoder().decode(KeyboardConfig.self, from: data) {
            config = c
        } else {
            config = KeyboardConfig()
        }
        io.onChange = { [weak self] in
            MainActor.assumeIsolated { self?.connectionChanged() }
        }
        io.start()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshBattery()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(config) else { return }
        try? data.write(to: Self.storeURL, options: [.atomic, .completeFileProtection])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.storeURL.path)
    }

    private func connectionChanged() {
        let old = connection
        connection = io.hasWired ? .wired : io.hasDongle ? .wireless : .none
        if connection == .none { battery = nil }
        if connection != old {
            Task { await refreshBattery() }
            if connection == .wired && old == .none { syncClock(silent: true) }
        }
    }

    func refreshBattery() async {
        guard io.hasDongle else { battery = nil; return }
        if let pct = try? await io.run({ try $0.dongleBattery() }) { battery = pct }
    }

    var canWrite: Bool { connection == .wired }

    var connectionTitle: String {
        switch connection {
        case .none: return "Not connected"
        case .wired: return "USB cable"
        case .wireless: return "2.4G receiver"
        }
    }

    // MARK: - Serialised writes

    /// Queues a write job; jobs run one after another and report success / failure as a toast.
    func perform(_ title: String, silent: Bool = false, _ job: @escaping (KeyboardTransport) throws -> Void) {
        guard canWrite else {
            if !silent { toast = Toast(text: KBError.wirelessOnly.localizedDescription, isError: true) }
            return
        }
        queue.append((silent ? "" : title, job))
        drain()
    }

    private func drain() {
        guard !running, !queue.isEmpty else { return }
        running = true
        let (title, job) = queue.removeFirst()
        busy = title.isEmpty ? nil : title
        Task {
            do {
                try await io.run(job)
                if !title.isEmpty { toast = Toast(text: "\(title) — saved to keyboard", isError: false) }
            } catch {
                toast = Toast(text: error.localizedDescription, isError: true)
            }
            busy = nil
            progress = nil
            running = false
            drain()
        }
    }

    // MARK: - Features

    func applyLighting() {
        let l = config.lighting
        perform("Lighting") { try AK820.applyLighting(l, io: $0) }
    }

    func applyCustomColors() {
        let colors = config.customColors, b = config.customBrightness
        perform("Custom lighting") { try AK820.applyCustomColors(colors, brightness: b, io: $0) }
    }

    func applyKeymap(_ layer: KeyLayer) {
        let map = config.keymaps[layer.rawValue] ?? [:]
        perform("\(layer.title) mapping") { try AK820.applyKeymap(map, layer: layer, io: $0) }
    }

    func applyMacros() {
        guard let image = AK820.macroImage(config.macros) else {
            toast = Toast(text: "Macros are too long to fit in the keyboard's memory", isError: true)
            return
        }
        perform("Macros") { try AK820.applyMacros(image, io: $0) }
    }

    func applySettings() {
        let s = config.settings
        perform("System settings") { try AK820.applySettings(s, io: $0) }
    }

    func syncClock(silent: Bool = false) {
        perform("Clock sync", silent: silent) { try AK820.syncClock(io: $0) }
    }

    func uploadScreen(_ anim: ScreenAnimation) {
        let image = AK820.screenImage(frames: anim.frames, delaysMs: anim.delays)
        perform("Screen animation") { [weak self] io in
            try AK820.uploadScreen(image, progress: { p in
                Task { @MainActor in self?.progress = p }
            }, io: io)
        }
    }

    /// Sends one real-time lighting frame unless the previous one is still in flight.
    private var frameInFlight = false
    func sendRealtimeFrame(_ colors: [Int: RGB]) {
        guard canWrite, !running, !frameInFlight else { return }
        frameInFlight = true
        Task {
            _ = try? await io.run { try AK820.realtimeFrame(colors, io: $0) }
            frameInFlight = false
        }
    }
}
