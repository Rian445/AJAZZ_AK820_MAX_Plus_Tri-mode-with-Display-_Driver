import SwiftUI

/// Draws the AK820 MAX layout. Keys can be clicked (and shift/⌘-clicked or dragged across to multi-select).
struct KeyboardView: View {
    var selection: Set<Int> = []
    /// Fill colour for a key (by key definition), or nil for the default cap colour.
    var fill: (KeyDef) -> Color? = { _ in nil }
    /// Small secondary caption under the legend (e.g. the remapped action).
    var caption: (KeyDef) -> String? = { _ in nil }
    var onSelect: ((KeyDef, _ extend: Bool) -> Void)?
    var onDragSelect: ((Set<Int>) -> Void)?

    private let totalUnits = 16.6   // 16 key units + 0.3 padding each side
    private let rows = 6.75         // 6 rows + gap under the F-row + padding
    private let gap = 0.1
    @State private var dragStart: CGPoint?

    var body: some View {
        GeometryReader { geo in
            let u = geo.size.width / totalUnits
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: u * 0.35, style: .continuous)
                    .fill(Color(white: 0.12))
                    .frame(width: geo.size.width, height: u * rows)
                ForEach(keyboardGeometry, id: \.key.index) { item in
                    keyCap(item.key, u: u)
                        .frame(width: u * (item.key.units - gap), height: u * (1 - gap))
                        .position(center(item, u: u))
                }
            }
            .frame(width: geo.size.width, height: u * rows, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(dragGesture(u: u))
        }
        .aspectRatio(totalUnits / rows, contentMode: .fit)
    }

    private func center(_ item: (key: KeyDef, x: Double), u: Double) -> CGPoint {
        CGPoint(x: u * (0.3 + item.x + item.key.units / 2),
                y: u * (0.3 + Double(item.key.row) + 0.5 + (item.key.row > 0 ? 0.15 : 0)))
    }

    private func dragGesture(u: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard onDragSelect != nil else { return }
                if dragStart == nil { dragStart = v.startLocation }
                guard hypot(v.translation.width, v.translation.height) > 6 else { return }
                let rect = CGRect(x: min(v.startLocation.x, v.location.x), y: min(v.startLocation.y, v.location.y),
                                  width: abs(v.translation.width), height: abs(v.translation.height))
                let hit = keyboardGeometry.filter { rect.contains(center($0, u: u)) }.map(\.key.index)
                onDragSelect?(Set(hit))
            }
            .onEnded { v in
                defer { dragStart = nil }
                guard hypot(v.translation.width, v.translation.height) <= 6 else { return }
                let p = v.location
                if let item = keyboardGeometry.first(where: {
                    let c = center($0, u: u)
                    return abs(p.x - c.x) <= u * $0.key.units / 2 && abs(p.y - c.y) <= u / 2
                }) {
                    let mods = NSEvent.modifierFlags
                    onSelect?(item.key, mods.contains(.shift) || mods.contains(.command))
                }
            }
    }

    @ViewBuilder
    private func keyCap(_ k: KeyDef, u: Double) -> some View {
        let selected = selection.contains(k.index)
        let custom = fill(k)
        ZStack {
            RoundedRectangle(cornerRadius: u * 0.14, style: .continuous)
                .fill(custom.map { AnyShapeStyle($0.opacity(0.9)) } ?? AnyShapeStyle(Color(white: 0.24).gradient))
            RoundedRectangle(cornerRadius: u * 0.14, style: .continuous)
                .strokeBorder(selected ? Color.white : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1)
            VStack(spacing: 1) {
                Text(k.label)
                    .font(.system(size: max(8, u * 0.24), weight: .medium))
                    .foregroundStyle(custom.map { $0.isLight ? Color.black : Color.white } ?? Color.white.opacity(0.85))
                    .lineLimit(1).minimumScaleFactor(0.6)
                if let c = caption(k) {
                    Text(c)
                        .font(.system(size: max(7, u * 0.18), weight: .bold))
                        .foregroundStyle(Color.accentColor)
                        .lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            .padding(.horizontal, 2)
        }
        .shadow(color: selected ? .white.opacity(0.3) : .clear, radius: 4)
    }
}

extension Color {
    var isLight: Bool {
        let c = RGB(self)
        return (0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b)) > 150
    }
}
