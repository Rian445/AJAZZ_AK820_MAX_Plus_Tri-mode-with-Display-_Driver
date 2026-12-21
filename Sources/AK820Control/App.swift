import ServiceManagement
import SwiftUI

@main
struct AK820ControlApp: App {
    @StateObject private var kb = KeyboardModel()

    var body: some Scene {
        Window("AK820 Control", id: "main") {
            ContentView()
                .environmentObject(kb)
                .frame(minWidth: 980, minHeight: 700)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1100, height: 820)

        MenuBarExtra {
            MenuContent().environmentObject(kb)
        } label: {
            MenuBarLabel(kb: kb)
        }
    }
}

struct MenuBarLabel: View {
    @ObservedObject var kb: KeyboardModel
    var body: some View {
        Image(systemName: kb.connection == .none ? "keyboard.badge.ellipsis" : "keyboard")
        if let b = kb.battery { Text("\(b)%") }
    }
}

struct MenuContent: View {
    @EnvironmentObject var kb: KeyboardModel
    @Environment(\.openWindow) private var openWindow
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Text("AK820 MAX · \(kb.connectionTitle)" + (kb.battery.map { " · \($0)%" } ?? ""))
        Divider()
        Button("Sync Clock") { kb.syncClock() }.disabled(!kb.canWrite)
        Picker("Lighting", selection: Binding(
            get: { kb.config.lighting.mode },
            set: { kb.config.lighting.mode = $0; kb.applyLighting() })) {
            ForEach(LightMode.allCases) { Text($0.title).tag($0) }
        }
        .disabled(!kb.canWrite)
        Divider()
        Button("Open AK820 Control…") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Toggle("Launch at Login", isOn: $launchAtLogin)
            .onChange(of: launchAtLogin) { _, on in
                do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
            }
        Divider()
        Button("Quit AK820 Control") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

enum Page: String, CaseIterable, Identifiable {
    case lighting, custom, music, keys, macros, screen, system
    var id: Self { self }
    var title: String {
        switch self {
        case .lighting: return "Lighting"
        case .custom: return "Per-Key Colours"
        case .music: return "Music Rhythm"
        case .keys: return "Key Mapping"
        case .macros: return "Macros"
        case .screen: return "Screen"
        case .system: return "System"
        }
    }
    var icon: String {
        switch self {
        case .lighting: return "sparkles"
        case .custom: return "paintbrush.pointed"
        case .music: return "waveform"
        case .keys: return "keyboard"
        case .macros: return "list.bullet.rectangle"
        case .screen: return "display"
        case .system: return "gearshape"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var kb: KeyboardModel
    @State private var page: Page? = .lighting

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                DeviceCard().padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 4)
                List(Page.allCases, selection: $page) { p in
                    Label(p.title, systemImage: p.icon).tag(p)
                }
                .listStyle(.sidebar)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 236, max: 280)
        } detail: {
            ScrollView {
                VStack(spacing: 16) {
                    if kb.connection == .none {
                        Banner(icon: "cable.connector", color: .orange,
                               text: "Keyboard not found. Connect it with the USB cable to change settings — you can still edit and apply later.")
                    } else if kb.connection == .wireless {
                        Banner(icon: "wifi", color: .blue,
                               text: "Connected through the 2.4G receiver: battery is shown, but settings can only be written over the USB cable.")
                    }
                    switch page ?? .lighting {
                    case .lighting: LightingPage()
                    case .custom: CustomLightPage()
                    case .music: VisualizerPage()
                    case .keys: KeyMappingPage()
                    case .macros: MacrosPage()
                    case .screen: ScreenPage()
                    case .system: SystemPage()
                    }
                }
                .padding(24)
                .frame(maxWidth: 1000)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle((page ?? .lighting).title)
            .toolbar {
                ToolbarItem {
                    if let busy = kb.busy {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(busy).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) { ToastView() }
        }
    }
}

struct ToastView: View {
    @EnvironmentObject var kb: KeyboardModel

    var body: some View {
        if let t = kb.toast {
            Label(t.text, systemImage: t.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.callout.weight(.medium))
                .foregroundStyle(t.isError ? Color.orange : Color.green)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .shadow(radius: 8, y: 2)
                .padding(.bottom, 20)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: t.id) {
                    try? await Task.sleep(for: .seconds(t.isError ? 5 : 2.5))
                    withAnimation { if kb.toast?.id == t.id { kb.toast = nil } }
                }
        }
    }
}

struct DeviceCard: View {
    @EnvironmentObject var kb: KeyboardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "keyboard.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.95, green: 0.5, blue: 0.1), Color(red: 0.75, green: 0.3, blue: 0.0)],
                                             startPoint: .top, endPoint: .bottom)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("AK820 MAX").font(.headline)
                    HStack(spacing: 5) {
                        Circle().fill(kb.connection == .none ? Color.gray : kb.connection == .wired ? .green : .blue)
                            .frame(width: 6, height: 6)
                        Text(kb.connectionTitle)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let b = kb.battery {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Battery").foregroundStyle(.secondary)
                        Spacer()
                        Text("\(b)%").fontWeight(.semibold).monospacedDigit()
                    }
                    .font(.caption)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.1))
                            Capsule().fill((b < 20 ? Color.red : Color.green).gradient)
                                .frame(width: max(6, geo.size.width * CGFloat(b) / 100))
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
    }
}
