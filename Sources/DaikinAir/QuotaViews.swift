import SwiftUI

extension QuotaProvider {
    var tint: Color {
        switch self {
        case .codex: return Color(red: 0.13, green: 0.69, blue: 0.54)
        case .antigravity: return .blue
        }
    }

    var guide: URL {
        switch self {
        case .codex: return URL(string: "https://developers.openai.com/codex/cli/")!
        case .antigravity: return URL(string: "https://antigravity.google/docs/getting-started/?tab=cli")!
        }
    }
}

extension QuotaFailure {
    func title(_ provider: QuotaProvider) -> String {
        switch self {
        case .missingTool:
            switch provider {
            case .antigravity: return L10n.t("需安装 Antigravity CLI", "Install Antigravity CLI")
            case .codex: return L10n.t("未找到 Codex 工具", "Codex tools not found")
            }
        case .untrustedTool: return L10n.t("工具签名或权限异常，已停止调用", "Tool verification failed")
        case .incompatible: return L10n.t("请更新 Antigravity CLI", "Update Antigravity CLI")
        case .signIn: return L10n.t("请先登录", "Sign in required")
        case .signInFailed: return L10n.t("登录未完成，请重试", "Sign-in incomplete. Try again.")
        case .loginBusy: return L10n.t("浏览器登录端口正忙，可用设备代码登录", "Browser sign-in is busy. Try a device code.")
        case .profileStorage: return L10n.t("账号目录不可用，请检查本机文件权限", "Check account folder permissions")
        case .timeout: return L10n.t("查询超时", "Request timed out")
        case .invalidData: return L10n.t("无法识别返回的数据", "Unrecognized report")
        case .unavailable, .cancelled: return L10n.t("暂时无法获取额度", "Quota unavailable")
        }
    }

    func help(_ provider: QuotaProvider) -> String {
        if self == .missingTool && provider == .codex {
            return L10n.t("选择一种方式安装 Codex CLI，登录后刷新额度。", "Install Codex CLI using either method, sign in and refresh.")
        }
        if self == .untrustedTool {
            return L10n.t("请从官方渠道重新安装工具，再点刷新。", "Reinstall from the official source, then refresh.")
        }
        switch provider {
        case .antigravity:
            return L10n.t("桌面版需搭配 agy 1.5.22 或更新版本。用 Google 账号登录后刷新。",
                          "Requires agy 1.5.22 or later. Sign in with Google, then refresh.")
        case .codex:
            return L10n.t("请检查网络，并确认本机 Codex 已用 ChatGPT 账号登录。",
                          "Check your connection and sign in to Codex with ChatGPT.")
        }
    }
}

enum QuotaText {
    static func stamp(_ date: Date, now: Date, short: Bool = false) -> String {
        let cal = Calendar.current
        let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "en_GB")))
        if cal.isDate(date, inSameDayAs: now) {
            return short ? time : L10n.t("今天 \(time)", "Today \(time)")
        }
        let parts = cal.dateComponents([.month, .day], from: date)
        return "\(parts.month ?? 1)/\(parts.day ?? 1) \(time)"
    }

    static func reset(_ window: QuotaWindow, now: Date) -> String {
        QuotaClock.reset(window.resetsAt, from: now)
    }

    static func lastUpdate(_ date: Date, now: Date) -> String {
        guard Calendar.current.isDate(date, inSameDayAs: now) else {
            return String(QuotaClock.absolute(date).dropFirst(5))
        }
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
    }
}

struct QuotaBar: View {
    let window: QuotaWindow
    let tint: Color
    let stale: Bool

    var body: some View {
        let value = window.remaining ?? 0
        let color: Color = stale ? .secondary : (value <= 10 ? .red : value <= 25 ? .orange : tint)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.10))
                Capsule().fill(color)
                    .frame(width: max(0, min(1, value / 100)) * proxy.size.width)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

struct QuotaDashboard: View {
    @ObservedObject var monitor: QuotaMonitor
    let expanded: Bool
    let style: PopoverBackgroundStyle
    @ObservedObject private var l10n = L10n.shared
    @MainActor private final class Options: ObservableObject {
        @Published var visible = false
        @Published var configuring = false
        @Published var editingPanels = false
        @Published var filter: AccountFilter?
        @Published var showAllTasks = false
    }
    @StateObject private var ui = Options()

    private var surface: QuotaMonitor.Surface { expanded ? .window : .menu }
    var body: some View {
        let _ = l10n.language
        VStack(alignment: .leading, spacing: expanded ? 16 : 10) {
            QuotaControls(monitor: monitor, style: style, compact: !expanded, configuring: $ui.configuring,
                          editingPanels: $ui.editingPanels)
            if ui.editingPanels {
                QuotaPanelEditor(monitor: monitor, style: style, visible: ui.visible)
            } else {
                ForEach(monitor.panels.order, id: \.self) { section in
                    switch section {
                    case .activity: activityPanel
                    case .quota: queryPanel
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(VisibilityProbe(visible: $ui.visible).allowsHitTesting(false))
        .onChange(of: ui.visible) { visible in
            monitor.setVisible(surface, visible)
            if !visible { ui.editingPanels = false }
        }
        .onChange(of: monitor.managing) { if $0 != nil { ui.editingPanels = false } }
        .onChange(of: monitor.displayPreferences.showAll) { _ in ui.filter = nil }
        .onChange(of: monitor.filters) { filters in
            if let selected = ui.filter { ui.filter = filters.first(where: selected.matches) }
        }
        .onDisappear {
            ui.visible = false
            monitor.setVisible(surface, false)
        }
    }

    private var queryPanel: some View {
        VStack(alignment: .leading, spacing: expanded ? 12 : 9) {
            HStack {
                if !ui.configuring && !monitor.displayPreferences.showAll && monitor.availableProviders.count > 1 {
                    QuotaProviderPicker(monitor: monitor)
                }
                Spacer()
                if !monitor.targets.isEmpty { QuotaActions(monitor: monitor, configuring: $ui.configuring) }
            }
            if ui.configuring || monitor.targets.isEmpty || monitor.managing != nil {
                connections
            } else {
                if !monitor.profileIssues.isEmpty || monitor.profiles.contains(where: { !$0.connected }) {
                    Button { ui.configuring = true } label: {
                        Label(L10n.t("有账号未完成设置，点此管理", "An account needs attention. Open Accounts."),
                              systemImage: "person.crop.circle.badge.exclamationmark")
                    }
                    .font(.caption).buttonStyle(.link)
                }
                let all = monitor.displayPreferences.showAll
                let provider = monitor.selectedProvider(notch: false)
                let filtersAllowed = all || provider == .codex
                let targets = monitor.matching(filtersAllowed ? ui.filter : nil).filter { all || $0.provider == provider }
                if filtersAllowed && !monitor.filters.isEmpty {
                    AccountFilterMenu(monitor: monitor, selection: $ui.filter)
                }
                let columns = expanded && targets.count > 1 ? [GridItem(.adaptive(minimum: 310), spacing: 14, alignment: .top)] : [GridItem(.flexible())]
                LazyVGrid(columns: columns,
                          alignment: .leading, spacing: expanded ? 14 : 10) {
                    ForEach(targets) { target in
                        ProviderQuotaCard(monitor: monitor, target: target, style: style, compact: !expanded)
                    }
                }
            }
        }
    }

    private var connections: some View {
        VStack(alignment: .leading, spacing: 12) {
            CodexProfilesView(monitor: monitor, configuring: $ui.configuring)
            Divider()
            connectionRow(.antigravity, L10n.t("仅查看 agy 当前账号，换号后请刷新", "Uses the current agy login. Refresh after switching."))
            if let error = monitor.states[.antigravity]?.error, error == .missingTool || error == .incompatible {
                Text(error.title(.antigravity)).font(.callout.weight(.medium))
                CLIInstallOptions(provider: .antigravity, upgrade: error == .incompatible)
            }
        }
        .padding(15)
        .awakeCardSurface(cornerRadius: 16, style: style)
    }

    private func connectionRow(_ provider: QuotaProvider, _ subtitle: String?) -> some View {
        Toggle(isOn: Binding(get: { monitor.enabled.contains(provider) },
                             set: { value in
                                 ui.configuring = true
                                 monitor.setEnabled(provider, value)
                             })) {
            HStack(spacing: 10) {
                ProviderMark(provider: provider)
                VStack(alignment: .leading, spacing: 2) {
                    Text(provider.title).font(.body.weight(.medium))
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
            }
        }.toggleStyle(.switch).controlSize(.small)
    }


    private var activityPanel: some View {
        VStack(alignment: .leading, spacing: expanded ? 11 : 9) {
            HStack {
                Text(QuotaPanelLayout.Section.activity.title).font(.headline)
                Spacer(minLength: 0)
                CodexActivityBadge()
                Toggle(L10n.t("读取任务状态", "Show task status"),
                       isOn: Binding(get: { monitor.activityEnabled }, set: { monitor.setActivityEnabled($0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            if monitor.activityEnabled {
                let tasks = monitor.dashboardActivity?.tasks ?? []
                if tasks.isEmpty {
                    Text(activityMessage(monitor.dashboardActivity))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(tasks.prefix(ui.showAllTasks ? tasks.count : 2)) { task in
                        QuotaTaskRow(task: task, number: (tasks.firstIndex(of: task) ?? 0) + 1,
                                     visible: ui.visible)
                    }
                    if tasks.count > 2 {
                        Button(ui.showAllTasks ? L10n.t("收起", "Show less") : L10n.t("查看全部 \(tasks.count) 个任务", "Show all \(tasks.count) tasks")) {
                            ui.showAllTasks.toggle()
                        }.buttonStyle(.link).font(.caption)
                    }
                }
                Divider()
                Toggle(isOn: Binding(get: { monitor.showDetails }, set: { monitor.setDetails($0) })) {
                    Label(L10n.t("显示任务标题和进度原文", "Show task titles and progress"),
                          systemImage: monitor.showDetails ? "eye" : "eye.slash")
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch).controlSize(.small)
                Text(monitor.showDetails
                     ? L10n.t("共享屏幕时也可能看到这些文字。仅在本机显示，不保存副本。",
                              "These details can appear in screen shares. Displayed locally without saving a copy.")
                     : L10n.t("额度页和灵动显示均隐藏任务内容。", "Task text is hidden here and in Dynamic Display."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, expanded ? 15 : 13)
        .awakeCardSurface(cornerRadius: 16, style: style)
    }
}

func activityMessage(_ activity: ActivityRead?) -> String {
    switch activity {
    case .none: return L10n.t("正在检查本机活动…", "Checking local activity…")
    case .unavailable: return L10n.t("无法读取本机任务状态", "Local task status unavailable")
    case .ready: return L10n.t("暂无近期活动的任务", "No recently active tasks")
    }
}

struct ProviderMark: View {
    let provider: QuotaProvider
    var body: some View {
        QuotaLogo(provider: provider, size: 30)
    }
}

struct QuotaUpdateButton: View {
    @ObservedObject var monitor: QuotaMonitor
    let target: QuotaTarget
    let now: Date
    var showRefreshIcon = false

    var body: some View {
        let state = monitor.states[target] ?? ProviderState()
        let last = state.updatedAt
        let title = last.map { QuotaText.lastUpdate($0, now: now) } ?? "—"
        let stale = state.snapshot?.isStale(at: now) == true
        let label = last == nil ? L10n.t("尚未更新", "Not updated") :
            (showRefreshIcon ? title : L10n.t("更新 \(title)", "Updated \(title)"))
        let detail = last.map { L10n.t("上次成功更新", "Last successful update") + " · " + QuotaClock.absolute($0) }
            ?? L10n.t("尚未更新", "Not updated")
        let suffix = L10n.t("点按仅刷新此账号", "Click to refresh this account")
        return Button { monitor.refresh(target) } label: {
            HStack(spacing: 4) {
                if state.running {
                    Image(systemName: "arrow.triangle.2.circlepath").accessibilityLabel(L10n.t("刷新中", "Refreshing"))
                } else if state.error != nil || stale {
                    Image(systemName: state.error != nil ? "exclamationmark.circle" : "clock.badge.exclamationmark")
                        .foregroundStyle(.orange)
                        .accessibilityLabel(state.error != nil ? L10n.t("刷新失败", "Failed") : L10n.t("数据较旧", "Stale"))
                } else if last != nil {
                    Circle().fill(.green).frame(width: 5, height: 5)
                }
                Text(label).monospacedDigit()
                if showRefreshIcon && !state.running { Image(systemName: "arrow.clockwise") }
            }
            .font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(state.running)
        .accessibilityLabel(detail + " · " + suffix)
        .help([detail, stale ? L10n.t("数据较旧", "Stale") : nil, suffix].compactMap { $0 }.joined(separator: " · "))
    }
}

struct ProviderQuotaCard: View {
    @ObservedObject var monitor: QuotaMonitor
    let target: QuotaTarget
    let style: PopoverBackgroundStyle
    let compact: Bool
    private var provider: QuotaProvider { target.provider }
    private var state: ProviderState { monitor.states[target] ?? ProviderState() }
    private var alias: String? { monitor.alias(target) }
    private var duplicate: String? { monitor.sameAccount(as: target) }
    private var managed: Bool { target.profileID != nil }
    @MainActor private final class Options: ObservableObject { @Published var showAll = false }
    @StateObject private var ui = Options()
    @StateObject private var editor = QuotaIntervalEditor()

    var body: some View {
        let now = max(monitor.displayTime, Date())
        VStack(alignment: .leading, spacing: compact ? 8 : 13) {
            HStack(spacing: 9) {
                ProviderMark(provider: provider)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(provider.title).font(.headline).lineLimit(1).layoutPriority(1)
                        if let plan = state.snapshot?.plan {
                            Text(verbatim: plan)
                                .font(.caption.weight(.medium)).lineLimit(1)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.primary.opacity(0.075), in: Capsule())
                        }
                    }
                    Text(verbatim: alias ?? provider.source)
                        .font(alias == nil ? .caption : .callout.weight(.medium))
                        .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    QuotaUpdateButton(monitor: monitor, target: target, now: now)
                    AccountIntervalMenu(monitor: monitor, target: target, editor: editor)
                }
                .fixedSize()
            }
            AccountBadges(labels: monitor.labels(for: target))
            if editor.custom { QuotaIntervalField(monitor: monitor, target: target, editor: editor) }
            if let duplicate {
                Label(L10n.t("与「\(duplicate)」的额度标识相同，请核对登录账号", "Same quota identity as \(duplicate). Check sign-in."),
                      systemImage: "person.2")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if let notice = state.notice, !notice.window.isDue(at: now), now.timeIntervalSince(notice.measuredAt) < 600 {
                Label(notice.headline + " · " + notice.summary, systemImage: "exclamationmark.circle.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    .help(notice.text(at: now))
            } else if state.snapshot?.restricted == true {
                Label(L10n.t("已受限", "Restricted"), systemImage: "exclamationmark.circle")
                    .font(.caption.weight(.medium)).foregroundStyle(.orange)
            }
            if let error = state.error, !state.running {
                VStack(alignment: .leading, spacing: 5) {
                    Text(error.title(provider)).font(.callout.weight(.semibold))
                    Text(managed && error == .signIn ? L10n.t("点「账号」后在对应菜单里重新登录。", "Open Accounts and sign in again from the account menu.") : error.help(provider)).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if error == .missingTool || error == .incompatible {
                        CLIInstallOptions(provider: provider, upgrade: error == .incompatible)
                    }
                    Link(L10n.t("查看接入说明 ↗", "Setup guide ↗"), destination: provider.guide).font(.caption)
                }
            } else if let data = state.snapshot {
                if data.groups.isEmpty {
                    Text(L10n.t("服务未提供周期用量", "No usage windows reported")).font(.callout).foregroundStyle(.secondary)
                }
                let limit = compact ? 1 : 2
                ForEach(Array(data.groups.prefix(ui.showAll ? data.groups.count : limit).enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: compact ? 8 : 11) {
                        if let name = group.name {
                            Text(verbatim: name).lineLimit(1).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        ForEach(Array(group.windows.enumerated()), id: \.offset) { _, window in
                            usage(window, now: now, stale: data.isStale(at: now))
                        }
                    }
                }
                if data.groups.count > limit {
                    let more = data.groups.count - limit
                    Button { ui.showAll.toggle() } label: {
                        HStack(spacing: 4) {
                            Text(ui.showAll ? L10n.t("收起", "Show less") :
                                    L10n.t("另有 \(more) 组额度", more == 1 ? "1 more group" : "\(more) more groups"))
                            Image(systemName: ui.showAll ? "chevron.up" : "chevron.down")
                        }
                    }.font(.caption).buttonStyle(.link)
                }
                if provider == .codex {
                    Divider()
                    resets(data.resets, now: now)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 15)
        .padding(.vertical, compact ? 10 : 15)
        .awakeCardSurface(cornerRadius: 16, style: style)
    }

    private func usage(_ window: QuotaWindow, now: Date, stale: Bool) -> some View {
        let due = window.isDue(at: now)
        let remaining = due ? "—" : window.remainingText
        let left = Text(L10n.t("剩余 \(remaining)", "\(remaining) left"))
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .monospacedDigit().fixedSize()
        let title = Text(window.title).font(.callout.weight(.medium)).lineLimit(1)
        return VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                if compact && !due {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        title.fixedSize()
                        left
                        Spacer(minLength: 0)
                        Text(QuotaText.reset(window, now: now)).font(.caption).monospacedDigit()
                            .foregroundStyle(.secondary).fixedSize()
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    title.minimumScaleFactor(0.8)
                    left
                    Spacer(minLength: 0)
                    if let reset = window.resetsAt, !due {
                        let countdown = QuotaClock.remaining(reset, from: now)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(L10n.t("\(countdown) 后重置", "Resets in \(countdown)"))
                                .font(.caption.weight(.medium))
                            Text(QuotaClock.absolute(reset)).font(.caption).foregroundStyle(.secondary)
                        }
                        .monospacedDigit().lineLimit(1).fixedSize()
                    } else {
                        Text(QuotaText.reset(window, now: now))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
            }
            if window.remaining != nil && !due {
                QuotaBar(window: window, tint: provider.tint, stale: stale)
            }
        }
        .accessibilityElement(children: .combine)
        .help(window.remaining.map { value in
            let used = QuotaWindow.percentText(100 - value)
            return due ? QuotaText.reset(window, now: now) : L10n.t("已用 \(used)", "\(used) used")
        } ?? QuotaText.reset(window, now: now))
    }

    @ViewBuilder private func resets(_ summary: QuotaResets?, now: Date) -> some View {
        HStack(spacing: 7) {
            Label(L10n.t("重置卡", "Resets"), systemImage: "ticket").font(.callout.weight(.medium))
            if let summary {
                if let expiry = summary.expiries.first, expiry <= now {
                    Text(L10n.t("待更新", "Refresh due")).font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(L10n.t("\(summary.count) 张可用", "\(summary.count) available"))
                        .font(.callout.weight(.semibold)).monospacedDigit()
                    Spacer(minLength: 0)
                    if let expiry = summary.expiries.first {
                        let date = QuotaClock.absolute(expiry)
                        Text(summary.count > 1 ? L10n.t("最早 \(date) 到期", "First expiry \(date)")
                              : L10n.t("\(date) 到期", "Expires \(date)"))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                            .help(summary.expiries.map { QuotaClock.absolute($0) }.joined(separator: "\n"))
                    }
                }
            } else {
                Text(L10n.t("未提供", "Not reported")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
