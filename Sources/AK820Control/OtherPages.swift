import SwiftUI
import UniformTypeIdentifiers

// MARK: - Screen

struct ScreenPage: View {
    @EnvironmentObject var kb: KeyboardModel
    @State private var url: URL?
    @State private var anim: ScreenAnimation?
    @State private var fit: ScreenAnimation.Fit = .fill
    @State private var frame = 0
    @State private var importing = false
    @State private var dropTargeted = false
    @State private var overrideDelay = false
    @State private var delay = 100.0

    private let timer = Timer.publish(every: 0.02, on: .main, in: .common).autoconnect()
    @State private var elapsed = 0

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                Card("Preview", icon: "display") {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12).fill(Color.black)
                        if let anim, frame < anim.previews.count {
                            Image(decorative: anim.previews[frame], scale: 1)
                                .resizable().interpolation(.none)
                                .aspectRatio(1, contentMode: .fit)
                                .padding(10)
                        } else {
                            VStack(spacing: 6) {
                                Image(systemName: "photo.on.rectangle.angled").font(.largeTitle)
                                Text("Drop a GIF or image here").font(.callout)
                            }
                            .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 256, height: 256)
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(dropTargeted ? Color.accentColor : .clear, lineWidth: 2))
                    .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
                        _ = providers.first?.loadObject(ofClass: URL.self) { u, _ in
                            if let u { DispatchQueue.main.async { load(u) } }
                        }
                        return true
                    }
                    if let anim {
                        Text("\(anim.frames.count) frame\(anim.frames.count == 1 ? "" : "s") · 128 × 128")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 292)

                VStack(spacing: 16) {
                    Card("Animation", icon: "film") {
                        HStack {
                            Button("Choose GIF or Image…", systemImage: "folder") { importing = true }
                            if let url { Text(url.lastPathComponent).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        SettingHeader("Scaling", detail: "Fill crops to a square; Fit shows the whole image with black bars.") {
                            Picker("", selection: $fit) {
                                ForEach(ScreenAnimation.Fit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.segmented).labelsHidden().frame(width: 120)
                        }
                        .onChange(of: fit) { _, _ in if let url { load(url) } }
                        Divider()
                        SettingHeader("Frame delay", detail: "Use the GIF's own timing, or set one speed for every frame.") {
                            Toggle("Custom", isOn: $overrideDelay).toggleStyle(.switch)
                        }
                        if overrideDelay {
                            HStack {
                                Slider(value: $delay, in: 30...500, step: 10)
                                ValueBadge(text: "\(Int(delay)) ms")
                            }
                        }
                    }
                    Card("Clock", icon: "clock") {
                        SettingHeader("Sync time", detail: "Sets the screen's clock to your Mac's time. Happens automatically when the cable is plugged in.") {
                            Button("Sync Now") { kb.syncClock() }.disabled(!kb.canWrite || kb.busy != nil)
                        }
                    }
                }
            }

            HStack {
                if let p = kb.progress {
                    ProgressView(value: p).frame(width: 200)
                    Text("Uploading \(Int(p * 100))%").font(.caption).monospacedDigit()
                } else {
                    Text("Up to 255 frames. Needs the USB cable — the keyboard doesn’t accept screen uploads over 2.4G.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                ApplyButton(title: "Upload to Keyboard") {
                    guard var a = anim else { return }
                    if overrideDelay { a.delays = Array(repeating: Int(delay), count: a.frames.count) }
                    kb.uploadScreen(a)
                }
                .disabled(anim == nil)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.gif, .png, .jpeg, .image]) { result in
            if case let .success(u) = result { load(u) }
        }
        .onReceive(timer) { _ in advance() }
    }

    private func load(_ u: URL) {
        let access = u.startAccessingSecurityScopedResource()
        defer { if access { u.stopAccessingSecurityScopedResource() } }
        if let a = ScreenAnimation.load(url: u, fit: fit) {
            anim = a; url = u; frame = 0; elapsed = 0
        } else {
            kb.toast = .init(text: "Couldn't read that image", isError: true)
        }
    }

    private func advance() {
        guard let anim, anim.frames.count > 1 else { return }
        elapsed += 20
        let d = overrideDelay ? Int(delay) : anim.delays[frame]
        if elapsed >= d { elapsed = 0; frame = (frame + 1) % anim.frames.count }
    }
}

// MARK: - System settings

struct SystemPage: View {
    @EnvironmentObject var kb: KeyboardModel

    var body: some View {
        let s = kb.config.settings
        VStack(spacing: 16) {
            Card("Power", icon: "moon") {
                SettingHeader("Sleep after", detail: "Idle time before the keyboard sleeps in wireless mode.") {
                    Picker("", selection: $kb.config.settings.sleep) {
                        ForEach(SleepTime.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 280)
                }
            }

            Card("Responsiveness", icon: "bolt") {
                SettingHeader("Key response time",
                              detail: "Debounce level. Level 1 is fastest (about 2–3 ms wired); raise it if keys chatter or double-type.") {
                    Picker("", selection: $kb.config.settings.keyResponse) {
                        ForEach(0..<5) { Text("Level \($0 + 1)").tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 330)
                }
                Text(responseDetail(s.keyResponse)).font(.caption).foregroundStyle(.secondary)
            }

            Card("Lock keys", icon: "lock") {
                SettingHeader("Disable Win / ⌘ key", detail: "Stops the Command key from doing anything — handy for gaming.") {
                    Toggle("", isOn: $kb.config.settings.disableWinKey).toggleStyle(.switch).labelsHidden()
                }
                Divider()
                SettingHeader("Disable Alt + F4", detail: "Mostly matters on Windows.") {
                    Toggle("", isOn: $kb.config.settings.disableAltF4).toggleStyle(.switch).labelsHidden()
                }
                Divider()
                SettingHeader("Disable Alt + Tab", detail: "Mostly matters on Windows.") {
                    Toggle("", isOn: $kb.config.settings.disableAltTab).toggleStyle(.switch).labelsHidden()
                }
                Divider()
                SettingHeader("Fn switch", detail: "Swaps the F-row: media functions without holding Fn.") {
                    Toggle("", isOn: $kb.config.settings.fnSwitch).toggleStyle(.switch).labelsHidden()
                }
            }

            HStack {
                Text("The keyboard can't report these back, so the app remembers what you last applied.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                ApplyButton(title: "Apply Settings") { kb.applySettings() }
            }
        }
    }

    private func responseDetail(_ level: Int) -> String {
        [
            "Wired ≈ 2–3 ms · 2.4G ≈ 5–6 ms · Bluetooth ≈ 12–13 ms",
            "Wired ≈ 5–6 ms · 2.4G ≈ 7–9 ms · Bluetooth ≈ 15–16 ms",
            "Wired ≈ 8–9 ms · 2.4G ≈ 10–12 ms · Bluetooth ≈ 18–19 ms",
            "Wired ≈ 13–14 ms · 2.4G ≈ 15–17 ms · Bluetooth ≈ 23–24 ms",
            "Wired ≈ 17–18 ms · 2.4G ≈ 19–21 ms · Bluetooth ≈ 27–28 ms",
        ][max(0, min(4, level))]
    }
}
