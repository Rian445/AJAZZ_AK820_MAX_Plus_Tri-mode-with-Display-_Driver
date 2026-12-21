import SwiftUI

// MARK: - Key mapping

struct KeyMappingPage: View {
    @EnvironmentObject var kb: KeyboardModel
    @State private var layer: KeyLayer = .main
    @State private var selected: KeyDef?

    private var map: [Int: KeyAction] { kb.config.keymaps[layer.rawValue] ?? [:] }

    var body: some View {
        VStack(spacing: 16) {
            Card("Keys", icon: "keyboard") {
                KeyboardView(
                    selection: selected.map { [$0.index] } ?? [],
                    fill: { k in map[k.index] != nil ? Color.accentColor.opacity(0.35) : nil },
                    caption: { k in map[k.index]?.shortLabel },
                    onSelect: { k, _ in selected = (selected == k) ? nil : k })
            } accessory: {
                Picker("", selection: $layer) {
                    ForEach(KeyLayer.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 220)
            }

            if let key = selected {
                KeyActionEditor(key: key, layer: layer)
                    .id("\(layer.rawValue)-\(key.index)")
            } else {
                Card {
                    Label(layer == .main
                          ? "Pick a key to change what it does. Remapped keys are highlighted."
                          : "The Fn layer is what a key does while you hold Fn. Pick a key to change it.",
                          systemImage: "hand.point.up.left")
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Button("Reset \(layer.title)", role: .destructive) {
                    kb.config.keymaps[layer.rawValue] = [:]
                }
                .disabled(map.isEmpty)
                Text("Unchanged keys keep their factory function.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                ApplyButton(title: "Apply \(layer.title)") { kb.applyKeymap(layer) }
            }
        }
    }
}

struct KeyActionEditor: View {
    @EnvironmentObject var kb: KeyboardModel
    let key: KeyDef
    let layer: KeyLayer

    enum Kind: String, CaseIterable, Identifiable {
        case standard = "Default", key = "Key", media = "Media", mouse = "Mouse", macro = "Macro", disabled = "Disable"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .standard: return "arrow.uturn.backward"
            case .key: return "keyboard"
            case .media: return "playpause"
            case .mouse: return "computermouse"
            case .macro: return "list.bullet.rectangle"
            case .disabled: return "nosign"
            }
        }
    }

    @State private var kind: Kind = .standard
    @State private var hid: UInt8 = 0x04
    @State private var mods: UInt8 = 0
    @State private var media: MediaKey = .playPause
    @State private var mouse: MouseAction = .left
    @State private var macroSlot = 0
    @State private var macroMode: MacroRepeat = .once
    @State private var macroCount = 1
    @State private var capturing = false

    private var current: KeyAction? { kb.config.keymaps[layer.rawValue]?[key.index] }

    var body: some View {
        Card("\(key.name == "Space" ? "Space" : key.label) — \(layer.title)", icon: "slider.horizontal.3") {
            HStack(spacing: 8) {
                ForEach(Kind.allCases) { k in
                    ChoiceTile(title: k.rawValue, icon: k.icon, selected: kind == k) { kind = k; commit() }
                }
            }
            switch kind {
            case .standard:
                Text("This key does what it does out of the box (\(HIDNames.name(UInt8(key.hid))) on the main layer).")
                    .font(.callout).foregroundStyle(.secondary)
            case .disabled:
                Text("The key will do nothing.").font(.callout).foregroundStyle(.secondary)
            case .key:
                keyEditor
            case .media:
                Picker("Action", selection: $media) {
                    ForEach(MediaKey.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .onChange(of: media) { _, _ in commit() }
            case .mouse:
                Picker("Action", selection: $mouse) {
                    ForEach(MouseAction.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .onChange(of: mouse) { _, _ in commit() }
            case .macro:
                macroEditor
            }
        }
        .onAppear(perform: load)
    }

    private var keyEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Sends").foregroundStyle(.secondary)
                ForEach(HIDNames.modifierBits, id: \.0) { bit, name, _ in
                    Toggle(name, isOn: Binding(
                        get: { mods & bit != 0 },
                        set: { on in mods = on ? mods | bit : mods & ~bit; commit() }))
                    .toggleStyle(.button)
                }
                Text("+").foregroundStyle(.secondary)
                Menu(HIDNames.name(hid)) {
                    ForEach(HIDNames.pickerGroups, id: \.0) { group, codes in
                        Menu(group) {
                            ForEach(codes, id: \.self) { c in
                                Button(HIDNames.name(c)) { hid = c; commit() }
                            }
                        }
                    }
                }
                .frame(width: 150)
                Button(capturing ? "Press a key…" : "Record Key") { capturing.toggle() }
                    .background(KeyCapture(active: $capturing) { code, flags in
                        hid = code
                        var m: UInt8 = 0
                        if flags.contains(.control) { m |= 0x01 }
                        if flags.contains(.shift) { m |= 0x02 }
                        if flags.contains(.option) { m |= 0x04 }
                        if flags.contains(.command) { m |= 0x08 }
                        mods = (0xE0...0xE7).contains(code) ? 0 : m
                        commit()
                    })
            }
            Text("On a Mac, Win = ⌘ Command and Alt = ⌥ Option.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var macroEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            if kb.config.macros.isEmpty {
                Text("You haven't created any macros yet — add one on the Macros page.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Picker("Macro", selection: $macroSlot) {
                    ForEach(kb.config.macros.indices, id: \.self) { i in
                        Text("\(i + 1). \(kb.config.macros[i].name)").tag(i)
                    }
                }
                Picker("Playback", selection: $macroMode) {
                    ForEach(MacroRepeat.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if macroMode == .times {
                    Stepper("Repeat \(macroCount) times", value: $macroCount, in: 1...255)
                }
                Text("Remember to apply the Macros page too, so the keyboard has the macro itself.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onChange(of: macroSlot) { _, _ in commit() }
        .onChange(of: macroMode) { _, _ in commit() }
        .onChange(of: macroCount) { _, _ in commit() }
    }

    private func load() {
        switch current {
        case nil: kind = .standard
        case .disabled: kind = .disabled
        case let .key(h, m): kind = .key; hid = h; mods = m
        case let .media(m): kind = .media; media = m
        case let .mouse(m): kind = .mouse; mouse = m
        case let .macro(s, mode, count): kind = .macro; macroSlot = s; macroMode = mode; macroCount = count
        }
    }

    private func commit() {
        var map = kb.config.keymaps[layer.rawValue] ?? [:]
        switch kind {
        case .standard: map[key.index] = nil
        case .disabled: map[key.index] = .disabled
        case .key: map[key.index] = .key(hid: hid, modifiers: mods)
        case .media: map[key.index] = .media(media)
        case .mouse: map[key.index] = .mouse(mouse)
        case .macro:
            map[key.index] = kb.config.macros.isEmpty ? nil
                : .macro(slot: min(macroSlot, kb.config.macros.count - 1), mode: macroMode, count: macroCount)
        }
        kb.config.keymaps[layer.rawValue] = map
    }
}

/// Captures the next key press (including bare modifiers) while `active`.
struct KeyCapture: NSViewRepresentable {
    @Binding var active: Bool
    let onKey: (UInt8, NSEvent.ModifierFlags) -> Void

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.parent = self
        if active, context.coordinator.monitor == nil {
            context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { e in
                let c = context.coordinator
                guard let code = HIDNames.fromMac[e.keyCode] else { return nil }
                if e.type == .flagsChanged {
                    // Only a modifier being pressed (not released) counts.
                    let isDown = e.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue != 0
                    guard isDown else { return nil }
                }
                c.parent.onKey(code, e.type == .keyDown ? e.modifierFlags : [])
                c.stop()
                DispatchQueue.main.async { c.parent.active = false }
                return nil
            }
        } else if !active {
            context.coordinator.stop()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator {
        var parent: KeyCapture
        var monitor: Any?
        init(parent: KeyCapture) { self.parent = parent }
        func stop() { if let m = monitor { NSEvent.removeMonitor(m) }; monitor = nil }
        deinit { stop() }
    }
}

// MARK: - Macros

struct MacrosPage: View {
    @EnvironmentObject var kb: KeyboardModel
    @State private var selected: UUID?
    @State private var recording = false
    @State private var recorder = MacroRecorder()

    private var index: Int? { kb.config.macros.firstIndex { $0.id == selected } }

    var body: some View {
        let usage = AK820.macroImage(kb.config.macros)?.count
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                Card("Macros", icon: "list.bullet.rectangle") {
                    List(selection: $selected) {
                        ForEach(Array(kb.config.macros.enumerated()), id: \.element.id) { i, m in
                            HStack {
                                Text("\(i + 1)").monospacedDigit().foregroundStyle(.secondary).frame(width: 20)
                                Text(m.name)
                                Spacer()
                                Text("\(m.steps.count)").font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(m.id)
                        }
                    }
                    .frame(minHeight: 260)
                    HStack {
                        Button("New", systemImage: "plus") {
                            let m = Macro(name: "Macro \(kb.config.macros.count + 1)")
                            kb.config.macros.append(m)
                            selected = m.id
                        }
                        .disabled(kb.config.macros.count >= AK820.macroSlots)
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            if let i = index { kb.config.macros.remove(at: i); selected = nil }
                        }
                        .disabled(index == nil)
                    }
                    .controlSize(.small)
                }
                .frame(width: 260)

                if let i = index {
                    MacroEditor(macro: $kb.config.macros[i], recording: $recording, recorder: recorder)
                } else {
                    Card {
                        Label("Create a macro, then record keystrokes or add steps by hand. Assign it to a key on the Key Mapping page.",
                              systemImage: "info.circle").foregroundStyle(.secondary)
                    }
                }
            }

            HStack {
                if let usage {
                    Text("Memory used: \(usage) of \(AK820.macroCapacity) bytes").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Too long — remove some steps to fit the keyboard's memory.").font(.caption).foregroundStyle(.red)
                }
                Spacer()
                ApplyButton(title: "Apply Macros") { kb.applyMacros() }
            }
        }
    }
}

struct MacroEditor: View {
    @Binding var macro: Macro
    @Binding var recording: Bool
    let recorder: MacroRecorder
    @State private var recordDelays = true

    var body: some View {
        Card {
            HStack {
                TextField("Name", text: $macro.name).textFieldStyle(.roundedBorder).frame(maxWidth: 240)
                Spacer()
                Toggle("Record delays", isOn: $recordDelays).toggleStyle(.checkbox).disabled(recording)
                Button {
                    if recording {
                        recorder.stop()
                        recording = false
                    } else {
                        macro.steps = []
                        recording = true
                        recorder.start(recordDelays: recordDelays) { step, gap in
                            if !macro.steps.isEmpty { macro.steps[macro.steps.count - 1].delay = max(10, min(65_000, gap)) }
                            macro.steps.append(step)
                        }
                    }
                } label: {
                    Label(recording ? "Stop Recording" : "Record", systemImage: recording ? "stop.circle.fill" : "record.circle")
                }
                .tint(recording ? .red : nil)
                .buttonStyle(.borderedProminent)
            }
            if recording {
                Banner(icon: "record.circle", color: .red, text: "Recording — type on the keyboard while this window is in front.")
            }
            Table($macro.steps) {
                TableColumn("Action") { $s in Text(s.title) }
                TableColumn("Delay after (ms)") { $s in
                    TextField("", value: $s.delay, format: .number).textFieldStyle(.roundedBorder).frame(width: 80)
                }
                .width(130)
                TableColumn("") { $s in
                    Button { macro.steps.removeAll { $0.id == s.id } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                }
                .width(30)
            }
            .frame(minHeight: 220)
            HStack {
                Menu("Add Step", systemImage: "plus") {
                    Button("Key press (↓ then ↑)") {
                        macro.steps += [MacroStep(kind: .keyDown, code: 0x04), MacroStep(kind: .keyUp, code: 0x04)]
                    }
                    Button("Left click") {
                        macro.steps += [MacroStep(kind: .mouseDown, code: 1), MacroStep(kind: .mouseUp, code: 1)]
                    }
                    Button("Right click") {
                        macro.steps += [MacroStep(kind: .mouseDown, code: 2), MacroStep(kind: .mouseUp, code: 2)]
                    }
                }
                .fixedSize()
                Text("Tip: record, then fine-tune delays. Minimum delay is 10 ms.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Records key presses in this app's window into macro steps.
final class MacroRecorder {
    private var monitor: Any?
    private var last = Date()

    func start(recordDelays: Bool, onStep: @escaping (MacroStep, Int) -> Void) {
        stop()
        last = Date()
        var down = Set<UInt16>()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] e in
            guard let self, let code = HIDNames.fromMac[e.keyCode] else { return nil }
            var kind: MacroStep.Kind
            switch e.type {
            case .keyDown:
                if e.isARepeat { return nil }
                kind = .keyDown
            case .keyUp:
                kind = .keyUp
            default:   // modifier
                if down.contains(e.keyCode) { down.remove(e.keyCode); kind = .keyUp }
                else { down.insert(e.keyCode); kind = .keyDown }
            }
            let now = Date()
            let gap = recordDelays ? Int(now.timeIntervalSince(self.last) * 1000) : 30
            self.last = now
            onStep(MacroStep(kind: kind, code: code, delay: 30), gap)
            return nil
        }
    }

    func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
    }
}
