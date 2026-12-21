import SwiftUI

// MARK: - Lighting effects

struct LightingPage: View {
    @EnvironmentObject var kb: KeyboardModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        let l = kb.config.lighting
        VStack(spacing: 16) {
            Card("Effect", icon: "sparkles") {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(LightMode.allCases) { m in
                        ChoiceTile(title: m.title, icon: m.icon, selected: l.mode == m) {
                            kb.config.lighting.mode = m
                            if let d = m.directions.first, !m.directions.contains(l.direction) {
                                kb.config.lighting.direction = d
                            }
                        }
                    }
                }
            }

            if l.mode != .off {
                Card("Look", icon: "paintbrush") {
                    if l.mode.usesColor {
                        SettingHeader("Colour", detail: "Turn on Rainbow to let the effect cycle through colours.") {
                            HStack(spacing: 14) {
                                Toggle("Rainbow", isOn: $kb.config.lighting.rainbow).toggleStyle(.switch)
                                ColorPicker("", selection: Binding(
                                    get: { l.color.color },
                                    set: { kb.config.lighting.color = RGB($0) }
                                ), supportsOpacity: false)
                                .labelsHidden()
                                .disabled(l.rainbow)
                                .opacity(l.rainbow ? 0.4 : 1)
                            }
                        }
                        if !l.rainbow { ColorSwatches(selection: $kb.config.lighting.color) }
                        Divider()
                    }
                    SettingHeader("Brightness") { LevelPicker(value: $kb.config.lighting.brightness) }
                    if l.mode.usesSpeed {
                        Divider()
                        SettingHeader("Speed") { LevelPicker(value: $kb.config.lighting.speed) }
                    }
                    if !l.mode.directions.isEmpty {
                        Divider()
                        SettingHeader("Direction") {
                            Picker("", selection: $kb.config.lighting.direction) {
                                ForEach(l.mode.directions, id: \.self) { d in
                                    Label(d.title, systemImage: d.icon).tag(d)
                                }
                            }
                            .pickerStyle(.segmented).labelsHidden().frame(width: 200)
                        }
                    }
                }
            }

            HStack {
                Text("Changes are written to the keyboard's memory when you press Apply.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                ApplyButton(title: "Apply Lighting") { kb.applyLighting() }
            }
        }
    }
}

struct ColorSwatches: View {
    @Binding var selection: RGB
    static let presets: [RGB] = [
        RGB(r: 255, g: 255, b: 255), RGB(r: 255, g: 0, b: 0), RGB(r: 255, g: 120, b: 0), RGB(r: 255, g: 220, b: 0),
        RGB(r: 0, g: 255, b: 60), RGB(r: 0, g: 220, b: 255), RGB(r: 0, g: 90, b: 255), RGB(r: 160, g: 0, b: 255),
        RGB(r: 255, g: 0, b: 160),
    ]
    var body: some View {
        HStack(spacing: 8) {
            ForEach(Self.presets, id: \.self) { c in
                Button { selection = c } label: {
                    Circle().fill(c.color).frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(selection == c ? Color.primary : Color.primary.opacity(0.15),
                                                       lineWidth: selection == c ? 2 : 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Per-key colours

struct CustomLightPage: View {
    @EnvironmentObject var kb: KeyboardModel
    @State private var selection: Set<Int> = []
    @State private var brush = RGB(r: 0, g: 200, b: 255)

    private var byIndex: [Int: KeyDef] { Dictionary(uniqueKeysWithValues: ak820Layout.map { ($0.index, $0) }) }

    var body: some View {
        VStack(spacing: 16) {
            Card("Keys", icon: "keyboard") {
                KeyboardView(
                    selection: selection,
                    fill: { k in kb.config.customColors[k.light]?.color },
                    onSelect: { k, extend in
                        if extend { selection.formSymmetricDifference([k.index]) }
                        else { selection = selection == [k.index] ? [] : [k.index] }
                    },
                    onDragSelect: { selection = $0 })
                HStack {
                    Text(selection.isEmpty ? "Click keys to select them — drag to select a group, ⇧-click to add."
                         : "\(selection.count) key\(selection.count == 1 ? "" : "s") selected")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Select All") { selection = Set(ak820Layout.map(\.index)) }
                    Button("Clear Selection") { selection = [] }.disabled(selection.isEmpty)
                }
                .controlSize(.small)
            }

            Card("Paint", icon: "paintbrush.pointed") {
                SettingHeader("Colour") {
                    ColorPicker("", selection: Binding(get: { brush.color }, set: { brush = RGB($0) }),
                                supportsOpacity: false).labelsHidden()
                }
                ColorSwatches(selection: $brush)
                HStack {
                    Button("Paint Selected", systemImage: "paintbrush.fill") { paint(brush) }
                        .disabled(selection.isEmpty)
                    Button("Turn Off Selected", systemImage: "lightbulb.slash") { paint(nil) }
                        .disabled(selection.isEmpty)
                    Spacer()
                    Button("Fill Whole Keyboard") {
                        for k in ak820Layout { kb.config.customColors[k.light] = brush }
                    }
                    Button("Clear All", role: .destructive) { kb.config.customColors = [:] }
                }
                Divider()
                SettingHeader("Brightness") { LevelPicker(value: $kb.config.customBrightness) }
            }

            HStack {
                Text("Applying switches the keyboard to custom lighting.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                ApplyButton(title: "Apply Custom Lighting") { kb.applyCustomColors() }
            }
        }
    }

    private func paint(_ c: RGB?) {
        for i in selection {
            guard let k = byIndex[i] else { continue }
            kb.config.customColors[k.light] = c
        }
    }
}

// MARK: - Audio visualiser

struct VisualizerPage: View {
    @EnvironmentObject var kb: KeyboardModel
    @StateObject private var viz = AudioVisualizer()
    @State private var preview: [Int: RGB] = [:]

    var body: some View {
        VStack(spacing: 16) {
            Card("Music Rhythm", icon: "waveform") {
                Text("Lights the keyboard in time with whatever your Mac is playing. macOS asks once for “System Audio Recording” permission. The sound is analysed in memory and never saved or sent anywhere.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                KeyboardView(fill: { k in preview[k.light]?.color })
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<viz.levels.count, id: \.self) { i in
                        Capsule().fill(Color.accentColor.gradient)
                            .frame(height: max(3, CGFloat(viz.levels[i]) * 40))
                    }
                }
                .frame(height: 40)
                if let e = viz.error { Banner(icon: "exclamationmark.triangle.fill", color: .orange, text: e) }
            }

            Card("Style", icon: "paintpalette") {
                Picker("Colours", selection: $viz.style) {
                    ForEach(AudioVisualizer.Style.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if viz.style == .solid {
                    SettingHeader("Colour") {
                        ColorPicker("", selection: $viz.color, supportsOpacity: false).labelsHidden()
                    }
                }
                SettingHeader("Sensitivity") {
                    Slider(value: $viz.sensitivity, in: 0.4...2.5).frame(width: 220)
                }
            }

            HStack {
                Text("Stopping leaves the keys on their last frame — apply a lighting effect to restore it.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { viz.running ? await viz.stop() : await viz.start() }
                } label: {
                    Label(viz.running ? "Stop" : "Start", systemImage: viz.running ? "stop.fill" : "play.fill")
                        .frame(minWidth: 120)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!kb.canWrite)
            }
        }
        .onAppear {
            viz.onFrame = { [weak kb] colors in
                preview = colors
                kb?.sendRealtimeFrame(colors)
            }
        }
        .onDisappear { Task { await viz.stop() } }
    }
}
