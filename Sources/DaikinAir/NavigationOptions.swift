import SwiftUI

struct TabLayout: Equatable {
    static let defaults: [AppTab] = [.quota, .awake, .air, .traffic]
    private(set) var order: [AppTab] = []
    private(set) var hidden: Set<AppTab> = []
    var visible: [AppTab] { order.filter { !hidden.contains($0) } }
    var encoded: [Int] { order.map { (hidden.contains($0) ? -1 : 1) * ($0.rawValue + 1) } }

    init(_ values: [Int] = []) {
        // The signed identifiers are persisted. 4 belongs to Settings and is never a dashboard tab.
        for value in values where value != Int.min {
            guard let tab = AppTab(rawValue: abs(value) - 1), Self.defaults.contains(tab),
                  !order.contains(tab) else { continue }
            order.append(tab)
            if value < 0 { hidden.insert(tab) }
        }
        // Repair an invalid legacy layout before adding Quota. An upgrade should
        // never unexpectedly leave Quota as the only visible dashboard.
        if !order.contains(.quota), hidden.isSuperset(of: [.air, .awake, .traffic]) { hidden.remove(.air) }
        let missing: [AppTab] = order.isEmpty ? Self.defaults : [.air, .awake, .traffic, .quota]
        for tab in missing where !order.contains(tab) { order.append(tab) }
        if visible.isEmpty { hidden.remove(.air) }
    }

    mutating func toggle(_ tab: AppTab) {
        guard order.contains(tab) else { return }
        if hidden.contains(tab) { hidden.remove(tab) }
        else if visible.count > 1 { hidden.insert(tab) }
    }

    mutating func move(_ tab: AppTab, by step: Int) {
        guard let i = order.firstIndex(of: tab), step >= -i, step < order.count - i else { return }
        order.remove(at: i)
        order.insert(tab, at: i + step)
    }
}

@MainActor
final class ReorderDrag<Item: Hashable>: ObservableObject {
    @Published var item: Item?
    @Published var delta: CGFloat = 0

    func reset() {
        item = nil
        delta = 0
    }

    func offset(_ row: Item, in items: [Item], pitch: CGFloat) -> CGFloat {
        guard let item, let start = items.firstIndex(of: item), let index = items.firstIndex(of: row) else { return 0 }
        if item == row { return delta }
        let end = start + Int((delta / pitch).rounded())
        if index > start && index <= end { return -pitch }
        if index < start && index >= end { return pitch }
        return 0
    }
}

struct ReorderHandle<Item: Hashable>: View {
    @ObservedObject var drag: ReorderDrag<Item>
    let item: Item
    let items: [Item]
    let pitch: CGFloat
    let label: String
    let move: (Int) -> Void
    @GestureState private var isDragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Image(systemName: "equal")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(drag.item == item ? Color.accentColor : Color.secondary)
            .frame(width: 42, height: 32).contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .updating($isDragging) { _, state, _ in state = true }
                .onChanged { event in
                    guard let from = items.firstIndex(of: item) else { return }
                    drag.item = item
                    drag.delta = min(CGFloat(items.count - 1 - from) * pitch,
                                     max(-CGFloat(from) * pitch, event.translation.height))
                }
                .onEnded { _ in
                    guard drag.item == item else { return }
                    let step = Int((drag.delta / pitch).rounded())
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        if step != 0 { move(step) }
                        drag.reset()
                    }
                })
            .onChange(of: isDragging) { active in
                if !active && drag.item == item { drag.reset() }
            }
            .onDisappear { if drag.item == item { drag.reset() } }
            .help(L10n.t("上下拖动排序", "Drag to reorder"))
            .accessibilityLabel(label)
            .accessibilityAdjustableAction { direction in move(direction == .increment ? -1 : 1) }
    }
}

struct TabArrangement: View {
    @Binding var layout: TabLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var drag = ReorderDrag<AppTab>()
    private let pitch: CGFloat = 36
    private func offset(_ tab: AppTab) -> CGFloat { drag.offset(tab, in: layout.order, pitch: pitch) }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(L10n.t("顶部标签页", "Top Tabs")).font(.system(size: 13, weight: .medium))
                Spacer()
                Button(L10n.t("恢复默认", "Reset")) { layout = TabLayout() }
                    .buttonStyle(.link).font(.caption).disabled(layout == TabLayout())
            }
            VStack(spacing: 0) {
                ForEach(layout.order) { tab in
                    let shown = !layout.hidden.contains(tab)
                    let last = shown && layout.visible.count == 1
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbol)
                            .frame(width: 20).foregroundStyle(shown ? Color.accentColor : .secondary)
                        Text(tab.title).foregroundStyle(shown ? Color.primary : .secondary)
                        Spacer()
                        ReorderHandle(drag: drag, item: tab, items: layout.order, pitch: pitch, label: tab.title) {
                            layout.move(tab, by: $0)
                        }
                        Divider().frame(height: 14).padding(.horizontal, 4)
                        Toggle(tab.title, isOn: Binding(get: { !layout.hidden.contains(tab) },
                            set: { if $0 == layout.hidden.contains(tab) { layout.toggle(tab) } }))
                            .labelsHidden().toggleStyle(.switch).controlSize(.small).disabled(last)
                    }
                    .frame(height: pitch)
                    .background {
                        if drag.item == tab {
                            RoundedRectangle(cornerRadius: 9).fill(.regularMaterial)
                                .shadow(color: .black.opacity(0.13), radius: 5, y: 2)
                        }
                    }
                    .offset(y: offset(tab))
                    .animation(reduceMotion || drag.item == tab ? nil : .easeOut(duration: 0.15), value: offset(tab))
                    .zIndex(drag.item == tab ? 1 : 0)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 3)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
            if layout.visible.count == 1 {
                Label(L10n.t("至少保留一个标签页，请先开启其他标签。", "Show another tab before hiding the last one."), systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
