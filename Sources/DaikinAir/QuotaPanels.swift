import SwiftUI

enum QuotaPanelLayout: String, CaseIterable {
    case activityFirst, quotaFirst, activityOnly, quotaOnly

    enum Section: Hashable {
        case activity, quota
        var title: String {
            switch self {
            case .activity: return L10n.t("AI 活动", "AI activity")
            case .quota: return L10n.t("额度查询", "Quota usage")
            }
        }
    }

    var order: [Section] {
        switch self {
        case .activityFirst: return [.activity, .quota]
        case .quotaFirst: return [.quota, .activity]
        case .activityOnly: return [.activity]
        case .quotaOnly: return [.quota]
        }
    }

    var swapped: Self {
        switch self {
        case .activityFirst: return .quotaFirst
        case .quotaFirst: return .activityFirst
        default: return self
        }
    }

    func toggling(_ section: Section) -> Self {
        if order.count == 2 { return section == .activity ? .quotaOnly : .activityOnly }
        if order.contains(section) { return self }
        return section == .activity ? .quotaFirst : .activityFirst
    }
}

struct CodexActivityBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            QuotaLogo(provider: .codex, size: 19)
            Text("Codex").font(.caption).foregroundStyle(.secondary)
        }.accessibilityElement(children: .combine)
    }
}

struct QuotaPanelEditor: View {
    @ObservedObject var monitor: QuotaMonitor
    let style: PopoverBackgroundStyle
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    @StateObject private var drag = ReorderDrag<QuotaPanelLayout.Section>()
    private let pitch: CGFloat = 62

    private func apply(_ layout: QuotaPanelLayout) {
        withAnimation(reduced ? nil : .easeInOut(duration: 0.2)) { monitor.arrange(layout) }
    }

    var body: some View {
        let layout = monitor.panels
        VStack(alignment: .leading, spacing: 12) {
            ForEach(layout.order, id: \.self) { section in
                HStack(spacing: 10) {
                    Button { apply(layout.toggling(section)) } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(layout.order.count > 1 ? Color.red : Color.secondary)
                            .font(.title3).frame(width: 24, height: 24)
                    }
                    .accessibilityLabel(L10n.t("隐藏", "Hide") + " " + section.title)
                    .disabled(layout.order.count == 1)
                    Text(section.title).font(.headline)
                    Spacer()
                    if layout.order.count > 1 {
                        ReorderHandle(drag: drag, item: section, items: layout.order, pitch: pitch, label: section.title) { step in
                            if (section == layout.order.first ? 1 : -1) == step { monitor.arrange(layout.swapped) }
                        }
                    }
                }
                .buttonStyle(.plain).padding(.horizontal, 12).frame(height: pitch - 12)
                .awakeCardSurface(cornerRadius: 14, style: style)
                .modifier(EditWiggle(enabled: visible && !reduced && drag.item == nil && layout.order.count > 1,
                                     direction: section == .activity ? 1 : -1))
                .offset(y: drag.offset(section, in: layout.order, pitch: pitch))
                .animation(reduced || drag.item == section ? nil : .easeOut(duration: 0.15),
                           value: drag.offset(section, in: layout.order, pitch: pitch))
                .zIndex(drag.item == section ? 1 : 0)
            }
            if layout.order.count == 1 {
                let missing: QuotaPanelLayout.Section = layout == .activityOnly ? .quota : .activity
                Button { apply(layout.toggling(missing)) } label: {
                    Label(L10n.t("添加", "Add") + " " + missing.title, systemImage: "plus.circle.fill")
                }.buttonStyle(.link)
            }
            Text(L10n.t("拖动双横线调整顺序，点减号隐藏板块。至少保留一项。隐藏不影响账号、后台刷新和灵动显示。", "Drag the handles to reorder or minus to hide. Keep at least one section. Accounts, scheduled checks and Dynamic Display are unchanged."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if layout != .activityOnly {
                Divider()
                QuotaDisplayOptions(showAll: $monitor.displayPreferences.showAll)
            }
        }
    }
}

private struct EditWiggle: ViewModifier {
    let enabled: Bool
    let direction: Double
    @MainActor private final class Model: ObservableObject { @Published var value = false }
    @StateObject private var model = Model()
    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(enabled ? direction * (model.value ? 0.38 : -0.38) : 0))
            .onAppear { animate(enabled) }
            .onChange(of: enabled) { animate($0) }
            .onDisappear { model.value = false }
    }

    private func animate(_ on: Bool) {
        withAnimation(on ? .easeInOut(duration: 0.16).repeatForever(autoreverses: true) : nil) { model.value = on }
    }
}
