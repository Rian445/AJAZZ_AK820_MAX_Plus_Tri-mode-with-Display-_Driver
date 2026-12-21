import SwiftUI

struct Card<Content: View, Accessory: View>: View {
    let title: String?
    let icon: String?
    let content: Content
    let accessory: Accessory

    init(_ title: String? = nil, icon: String? = nil,
         @ViewBuilder content: () -> Content, @ViewBuilder accessory: () -> Accessory) {
        self.title = title; self.icon = icon
        self.content = content(); self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title {
                HStack(spacing: 8) {
                    if let icon { Image(systemName: icon).foregroundStyle(.secondary) }
                    Text(title).font(.headline)
                    Spacer()
                    accessory
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
    }
}

extension Card where Accessory == EmptyView {
    init(_ title: String? = nil, icon: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, icon: icon, content: content, accessory: { EmptyView() })
    }
}

struct Banner: View {
    let icon: String
    let color: Color
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(color)
            Text(text).font(.callout)
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.12)))
    }
}

struct ValueBadge: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.callout.weight(.semibold)).monospacedDigit()
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
    }
}

struct SettingHeader<Trailing: View>: View {
    let title: String
    let detail: String?
    let trailing: Trailing

    init(_ title: String, detail: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title; self.detail = detail; self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

extension SettingHeader where Trailing == EmptyView {
    init(_ title: String, detail: String? = nil) { self.init(title, detail: detail, trailing: { EmptyView() }) }
}

struct ChoiceTile: View {
    let title: String
    var subtitle: String? = nil
    var icon: String? = nil
    let selected: Bool
    var tint: Color = .accentColor
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.title3).frame(height: 22) }
                Text(title).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? tint.opacity(0.18) : Color.primary.opacity(hovering ? 0.08 : 0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? tint : .clear, lineWidth: 1.5))
            .foregroundStyle(selected ? tint : .primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A 0…5 level picker drawn as segments.
struct LevelPicker: View {
    @Binding var value: Int
    var range: ClosedRange<Int> = 0...5
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(range), id: \.self) { v in
                Button { value = v } label: {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(v <= value ? tint : Color.primary.opacity(0.1))
                        .frame(width: 26, height: 14)
                        .overlay(Text("\(v)").font(.system(size: 9, weight: .bold)).foregroundStyle(v <= value ? .white : .secondary))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct ApplyButton: View {
    let title: String
    let action: () -> Void
    @EnvironmentObject var kb: KeyboardModel

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "square.and.arrow.down")
                .frame(minWidth: 140)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!kb.canWrite || kb.busy != nil)
    }
}
