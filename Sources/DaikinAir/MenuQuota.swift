import SwiftUI

/// Read only the shared snapshot. Unlike opening a dashboard, drawing a
/// persistent menu item must not turn on polling or local task inspection.
enum MenuQuota {
    static let selectionKey = "menuQuotaTarget"

    static func target(_ key: String, in targets: [QuotaTarget]) -> QuotaTarget? {
        // An explicitly selected account must never silently switch on logout.
        key.isEmpty ? targets.first : targets.first { $0.preferenceKey == key }
    }

    static func lines(_ state: ProviderState?, at now: Date) -> [String] {
        guard let snapshot = state?.snapshot else {
            if state?.running == true { return ["AI …"] }
            return [state?.error == nil ? "AI —" : "AI !"]
        }
        guard let group = snapshot.groups.first, !group.windows.isEmpty else {
            return [snapshot.restricted ? "AI !" : "AI —"]
        }
        let flag = snapshot.restricted ? "!" : snapshot.isStale(at: now) ? "~" : ""
        return group.windows.prefix(2).map { window in
            let period: String
            switch window.minutes {
            case 300, 10080: period = window.shortTitle
            case 1440: period = "1d"
            case let m? where (1...10080).contains(m):
                period = m.isMultiple(of: 60) ? "\(m / 60)h" : "\(m)m"
            default: period = "AI"
            }
            let value = window.isDue(at: now) ? "—" : window.remainingText
            let compact = value.count > 6 ? ">999k" : value
            return "\(period) \(value == "—" ? "" : flag)\(compact)"
        }
    }

    // No periodic timer. Re-evaluate once when data ages and at each
    // displayed reset, even if background updates are disabled.
    static func dates(_ snapshot: QuotaSnapshot?) -> [Date] {
        guard let snapshot else { return [.distantPast] }
        let resets = snapshot.groups.first?.windows.prefix(2).compactMap(\.resetsAt) ?? []
        return ([.distantPast, snapshot.updatedAt.addingTimeInterval(601)] + resets).sorted()
    }
}

struct MenuBarQuotaStatusLabel: View {
    @ObservedObject var monitor: QuotaMonitor
    let display: DeviceDisplay
    let ribbon: Bool
    let mark: MenuMark
    @AppStorage(MenuQuota.selectionKey) private var key = ""

    var body: some View {
        let target = MenuQuota.target(key, in: monitor.targets)
        let state = target.flatMap { monitor.states[$0] }
        TimelineView(.explicit(MenuQuota.dates(state?.snapshot))) { _ in
            let lines = MenuQuota.lines(state, at: Date())
            MenuReadingImage(choice: .quota, display: display, ribbon: ribbon, mark: mark, quotaLines: lines)
                .accessibilityLabel(MenuReading.quota.title + " · " + lines.joined(separator: ", "))
        }
    }
}

struct MenuQuotaSettings: View {
    @ObservedObject var monitor: QuotaMonitor
    @AppStorage(MenuQuota.selectionKey) private var key = ""

    private func title(_ target: QuotaTarget) -> String {
        if let alias = monitor.alias(target) { return "Codex · " + alias }
        return target.provider.title
    }

    var body: some View {
        let targets = monitor.targets
        let selected = MenuQuota.target(key, in: targets)
        VStack(alignment: .leading, spacing: 8) {
            if !targets.isEmpty || !key.isEmpty {
                HStack(spacing: 8) {
                    Text(L10n.t("额度账号", "Quota Account")).fixedSize()
                    Spacer(minLength: 0)
                    LiquidGlassMenuDropdown(title: selected.map(title) ?? L10n.t("重新选择", "Choose account"),
                                            minWidth: 118, maxWidth: 196) {
                        Button { key = "" } label: {
                            let automatic = L10n.t("自动 · 优先本机 Codex", "Auto · Prefer local Codex")
                            if key.isEmpty { Label(automatic, systemImage: "checkmark") }
                            else { Text(automatic) }
                        }
                        if !targets.isEmpty { Divider() }
                        ForEach(targets) { target in
                            Button { key = target.preferenceKey } label: {
                                if key == target.preferenceKey { Label(title(target), systemImage: "checkmark") }
                                else { Text(verbatim: title(target)) }
                            }
                        }
                    }
                    .help(selected.map(title) ?? L10n.t("选择已启用的账号", "Choose an enabled account"))
                }
            }
            if let selected {
                MenuQuotaInterval(monitor: monitor, target: selected).id(selected)
                if let group = monitor.states[selected]?.snapshot?.groups.first?.name {
                    Text(verbatim: L10n.t("模型组 · ", "Model group · ") + group).lineLimit(1)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(L10n.t("显示剩余额度。~ 表示数据超过 10 分钟，— 表示待更新，! 表示受限或查询失败。",
                            "Shows remaining quota. ~ means over 10 minutes old, — pending, ! restricted or unavailable."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(targets.isEmpty ? L10n.t("请先在「额度」中启用订阅。", "Enable a subscription in Quota first.") :
                        L10n.t("所选账号已停用或移除，请重新选择。", "This account is off or removed. Choose another one."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct MenuQuotaInterval: View {
    @ObservedObject var monitor: QuotaMonitor
    let target: QuotaTarget
    @StateObject private var editor = QuotaIntervalEditor()

    var body: some View {
        HStack {
            Text(L10n.t("账号刷新频率", "Account Refresh"))
            Spacer()
            AccountIntervalMenu(monitor: monitor, target: target, editor: editor)
        }
        if editor.custom { QuotaIntervalField(monitor: monitor, target: target, editor: editor) }
        if monitor.options.effectiveMinutes(for: target) == 0 {
            Text(L10n.t("打开「额度」或灵动显示的 AI 页时刷新。需要后台更新可选「自适应」。",
                        "Open Quota or the Dynamic Display AI page to refresh. Choose Adaptive for background updates."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
