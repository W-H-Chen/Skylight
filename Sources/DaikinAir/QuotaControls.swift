import SwiftUI

struct QuotaActions: View {
    @ObservedObject var monitor: QuotaMonitor
    @Binding var configuring: Bool
    var body: some View {
        Button {
            monitor.refresh()
        } label: {
            if monitor.fetching {
                ProgressView().controlSize(.small).frame(width: 20, height: 20)
            } else {
                Image(systemName: "arrow.clockwise").frame(width: 20, height: 20)
            }
        }
        .buttonStyle(.plain)
        .disabled(monitor.fetching || monitor.refreshLocked)
        .accessibilityLabel(L10n.t("刷新额度", "Refresh quotas"))
        .help(L10n.t("刷新已开启的订阅", "Refresh connected subscriptions"))
        Button(configuring ? L10n.t("完成", "Done") : L10n.t("管理", "Manage")) {
            configuring.toggle()
        }
        .controlSize(.small)
        .fixedSize()
        .disabled(monitor.managing != nil)
    }
}

/// One menu model for the shared default and each individual subscription.
/// The editor lives in its parent so it can span a narrow card without clipping.
@MainActor
final class QuotaIntervalEditor: ObservableObject {
    @Published var custom = false
    @Published var minutes = ""

    func apply(_ value: Int?, to target: QuotaTarget?, in monitor: QuotaMonitor) {
        if let target {
            monitor.setInterval(value, for: target)
        } else if let value {
            monitor.changeOptions { $0.minutes = value }
        }
        custom = false
    }
}

struct QuotaIntervalChoices: View {
    @ObservedObject var monitor: QuotaMonitor
    let target: QuotaTarget?
    let editor: QuotaIntervalEditor

    var body: some View {
        let options = monitor.options
        let minimum = target?.minimumMinutes ?? 1
        let selected: Int? = target == nil ? options.minutes : target.flatMap { options.override(for: $0) }
        if let target {
            let value = QuotaOptions.title(options.defaultMinutes(for: target))
            Button {
                editor.apply(nil, to: target, in: monitor)
            } label: {
                let label = L10n.t("跟随默认 · \(value)", "Use default · \(value)")
                if selected == nil { Label(label, systemImage: "checkmark") }
                else { Text(label) }
            }
            Divider()
        }
        ForEach(QuotaOptions.choices.filter { $0 <= 0 || $0 >= minimum }, id: \.self) { count in
            if count == minimum { Divider() }
            Button { editor.apply(count, to: target, in: monitor) } label: {
                let label = QuotaOptions.title(count)
                if count == selected { Label(label, systemImage: "checkmark") }
                else { Text(label) }
            }
        }
        Divider()
        Button {
            let effective = target.map { options.effectiveMinutes(for: $0) } ?? options.minutes
            editor.minutes = String(max(minimum, effective))
            editor.custom = true
        } label: {
            let label = L10n.t("自定义…", "Custom…")
            if let selected, !QuotaOptions.choices.contains(selected) { Label(label, systemImage: "checkmark") }
            else { Text(label) }
        }
    }
}

struct QuotaIntervalField: View {
    let monitor: QuotaMonitor
    let target: QuotaTarget?
    @ObservedObject var editor: QuotaIntervalEditor
    private var minimum: Int { target?.minimumMinutes ?? 1 }
    private var valid: Bool { (minimum...1440).contains(Int(editor.minutes) ?? 0) }

    var body: some View {
        HStack(spacing: 6) {
            TextField("\(minimum)–1440", text: $editor.minutes)
                .textFieldStyle(.roundedBorder).frame(width: 70)
                .onSubmit { save() }
                .accessibilityLabel(L10n.t("刷新间隔，单位为分钟", "Refresh interval in minutes"))
            Text(L10n.t("分钟", "min")).font(.caption)
            Spacer(minLength: 2)
            Button(L10n.t("取消", "Cancel")) { editor.custom = false }
            Button(L10n.t("应用", "Apply")) { save() }.disabled(!valid)
        }
        .controlSize(.small)
    }

    private func save() {
        guard valid, let value = Int(editor.minutes) else { return }
        editor.apply(value, to: target, in: monitor)
    }
}

struct AccountIntervalMenu: View {
    @ObservedObject var monitor: QuotaMonitor
    let target: QuotaTarget
    let editor: QuotaIntervalEditor

    var body: some View {
        let value = monitor.options.effectiveMinutes(for: target)
        let custom = monitor.options.override(for: target) != nil
        let live = monitor.adaptsToTasks && monitor.localBusy && target == .codex
        let state = monitor.states[target]
        let seconds = Int(state?.snapshot?.busyInterval(at: Date()) ?? 60)
        let idle = QuotaOptions.title(Int(QuotaSchedule.idle[state?.schedule.level ?? 0] / 60))
        let interval = live ? L10n.t("\(seconds) 秒", "\(seconds)s") : idle
        let title = value == -1 && state?.snapshot != nil
            ? L10n.t("自适应 · \(interval)", "Adaptive · \(interval)") : QuotaOptions.title(value)
        let alias = monitor.alias(target) ?? target.provider.title
        let help = custom ? L10n.t("\(alias) 单独刷新 · \(title)", "\(alias) refresh · \(title)")
                          : L10n.t("\(alias) 跟随默认 · \(title)", "\(alias) uses the default · \(title)")
        Menu {
            QuotaIntervalChoices(monitor: monitor, target: target, editor: editor)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: live ? "waveform.path.ecg" : "clock")
                Text(title).monospacedDigit()
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(live ? QuotaProvider.codex.tint : custom ? Color.accentColor : .secondary)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(help)
        .help(help + L10n.t("。点按可单独设置刷新频率。", ". Click to change this account’s refresh interval."))
    }
}

struct QuotaControls: View {
    @ObservedObject var monitor: QuotaMonitor
    let style: PopoverBackgroundStyle
    let compact: Bool
    @Binding var configuring: Bool
    @MainActor private final class Options: ObservableObject {
        @Published var expanded: Bool
        init(expanded: Bool) { self.expanded = expanded }
    }
    @StateObject private var ui: Options
    @StateObject private var editor = QuotaIntervalEditor()

    init(monitor: QuotaMonitor, style: PopoverBackgroundStyle, expanded: Bool = false,
         compact: Bool = false, configuring: Binding<Bool> = .constant(false)) {
        self.compact = compact
        _configuring = configuring
        self.monitor = monitor
        self.style = style
        _ui = StateObject(wrappedValue: Options(expanded: expanded))
    }

    private var options: QuotaOptions { monitor.options }
    private func binding<T>(_ path: WritableKeyPath<QuotaOptions, T>) -> Binding<T> {
        Binding { monitor.options[keyPath: path] } set: { value in
            monitor.changeOptions { $0[keyPath: path] = value }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: compact ? 6 : 8) {
                ViewThatFits(in: .horizontal) {
                    Text(L10n.t("默认刷新", "Default")).font(.callout.weight(.medium)).fixedSize()
                    Image(systemName: "clock").accessibilityLabel(L10n.t("后台刷新", "Background refresh"))
                }
                LiquidGlassMenuDropdown(title: QuotaOptions.title(options.minutes), fontSize: 12, minWidth: compact ? 61 : 74) {
                    QuotaIntervalChoices(monitor: monitor, target: nil, editor: editor)
                }
                .accessibilityLabel(L10n.t("默认后台刷新频率", "Default background interval"))
                Spacer(minLength: 0)
                Button {
                    ui.expanded.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: monitor.notificationsBlocked ? "bell.slash" :
                                options.wantsNotifications ? "bell.badge.fill" : "bell")
                            .foregroundStyle(monitor.notificationsBlocked ? Color.orange :
                                                options.wantsNotifications ? Color.accentColor : .secondary)
                        if !compact { Text(L10n.t("提醒", "Alerts")).lineLimit(1).fixedSize() }
                        Image(systemName: ui.expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .medium))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(.callout)
                .help(L10n.t("刷新策略与额度提醒", "Refresh settings and quota alerts"))
                .accessibilityLabel(L10n.t("刷新策略与额度提醒", "Refresh settings and quota alerts"))
                if compact { QuotaActions(monitor: monitor, configuring: $configuring) }
            }
            if editor.custom { QuotaIntervalField(monitor: monitor, target: nil, editor: editor) }
            if monitor.targets.count > 1 || customized > 0 || options.background || (options.wantsNotifications && !ui.expanded) {
                Text(cadence)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            if ui.expanded {
                Divider()
                details
            }
            if monitor.notificationsBlocked {
                Label(L10n.t("系统通知不可用。可在「系统设置 → 通知 → Skylight」中允许，页面仍会提示。",
                             "System notifications unavailable. Check System Settings → Notifications → Skylight. In-app warnings remain on."),
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, compact ? 2 : 14).padding(.vertical, compact ? 2 : 10)
        .background {
            if !compact { Color.clear.awakeCardSurface(cornerRadius: 14, style: style) }
        }
    }

    private var customized: Int {
        monitor.targets.filter { options.override(for: $0) != nil }.count
    }

    private var cadence: String {
        let count = customized
        if count > 0 {
            return L10n.t("已为 \(count) 个账号单独设置刷新频率。点卡片上的频率可更改。",
                          "\(count) custom \(count == 1 ? "interval" : "intervals"). Click a card’s interval to change it.")
        }
        if !options.background && options.wantsNotifications {
            return L10n.t("仅查看额度时检查提醒。点账号卡片上的时钟可单独设置。", "Alerts run while open. Use the clock on each card to change its interval.")
        }
        if options.background && !options.includeOthers && !monitor.targets.contains(where: { $0.provider == .codex }) {
            return L10n.t("默认频率仅用于 Codex。点其他服务卡片上的时钟可单独设置。", "The default applies to Codex. Use each card’s clock for other providers.")
        }
        if monitor.targets.count > 1 {
            return L10n.t("点卡片上的频率可单独设置，点更新时间可只刷新这个账号。", "Click a card’s interval to customize it or its timestamp to refresh it.")
        }
        if monitor.adaptsToTasks {
            return L10n.t("本机账号运行任务时加快刷新，空闲时逐步延长至 24 小时。", "Local tasks speed up refresh. Idle checks slow to once a day.")
        }
        if options.adaptive {
            return L10n.t("额度没有变化时，查询间隔从 5 分钟逐步延长至 24 小时。", "Idle intervals grow from 5 min to 24 h when usage is unchanged.")
        }
        return L10n.t("按所选间隔查询，额度重置后提前刷新。", "Checks at the selected interval and after reset.")
    }

    @ViewBuilder private var details: some View {
        if options.adaptive || monitor.targets.contains(where: { options.effectiveMinutes(for: $0) == -1 }) {
            Text(L10n.t("自适应只为正在运行任务的本机 Codex 账号加速。通常每 60 秒查询，剩余 ≤25%、≤10%、≤1% 时分别为 30、15、5 秒。",
                        "Only the local Codex login speeds up during tasks. Adaptive checks every 60s, then every 30s, 15s and 5s at 25%, 10% and 1% left."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text(L10n.t("其他账号和空闲的本机账号各自从 5 分钟逐步延长至 1、2、5、12、24 小时。用量变化后回到 5 分钟。后台仅检测任务状态。",
                        "Idle and additional accounts check independently after 5 min, then 1, 2, 5, 12 and 24 h. Changes restart at 5 min. Background checks exclude task text."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !monitor.activityEnabled && options.effectiveMinutes(for: .codex) == -1 {
                Text(L10n.t("任务检测已关闭，本机账号也按空闲间隔查询。", "Task detection is off. The local login also uses idle intervals."))
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        } else if !monitor.targets.contains(where: { options.effectiveMinutes(for: $0) != 0 }) {
            Text(L10n.t("仅查看额度时检查。需要后台提醒，可选择「自适应」或固定间隔。",
                        "For alerts when closed, select Adaptive or a fixed interval."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        if options.background {
            Toggle(L10n.t("其他服务也跟随默认刷新", "Apply default to other providers"), isOn: binding(\.includeOthers))
                .toggleStyle(.switch).controlSize(.small)
            Text(L10n.t("默认只适用于 Codex。其他服务后台至少间隔 5 分钟，可能要求授权。单独设置的账号始终按自己的频率查询。",
                        "The default covers Codex first. Other providers use at least 5 min and may request access. Individual settings take priority."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
        }
        alertRow(title: L10n.t("剩余额度低于或等于", "Remaining at or below"), path: \.lowAlerts, amount: \.lowPercent, suffix: "%")
        alertRow(title: L10n.t("10 分钟内下降至少", "10-min drop"), path: \.burnAlerts, amount: \.burnPoints,
                 suffix: L10n.t(" 个百分点", " points"))
        Text(L10n.t("系统通知含账号别名、余量、重置时间和重置卡数量。消耗速度仅比较十分钟内的实测值。",
                    "Notifications show aliases, quota, reset times and available resets. Rapid-use alerts require readings within ten minutes."))
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func alertRow(title: String, path: WritableKeyPath<QuotaOptions, Bool>,
                          amount: WritableKeyPath<QuotaOptions, Int>, suffix: String) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.callout).lineLimit(2)
            Spacer(minLength: 0)
            let current = options[keyPath: amount]
            LiquidGlassMenuDropdown(title: "\(current)" + suffix, fontSize: 11, minWidth: 66) {
                ForEach(QuotaOptions.thresholds, id: \.self) { number in
                    Button {
                        monitor.changeOptions { $0[keyPath: amount] = number }
                    } label: {
                        let text = "\(number)" + suffix
                        if current == number { Label(text, systemImage: "checkmark") }
                        else { Text(text) }
                    }
                }
            }
            Toggle(title, isOn: binding(path)).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

struct CodexProfilesView: View {
    @ObservedObject var monitor: QuotaMonitor
    @MainActor private final class Options: ObservableObject {
        @Published var adding: Bool
        @Published var editing: UUID?
        @Published var removing: UUID?
        @Published var name = ""
        init(adding: Bool) { self.adding = adding }
    }
    @StateObject private var ui: Options

    init(monitor: QuotaMonitor, adding: Bool = false) {
        self.monitor = monitor
        _ui = StateObject(wrappedValue: Options(adding: adding))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(monitor.profiles) { account in
                profileRow(account)
                if ui.editing == account.id { editRow(account.id) }
                if ui.removing == account.id { confirmation(account) }
                if let error = monitor.profileIssues[account.id] {
                    Text(error.title(.codex)).foregroundStyle(.orange).font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if ui.adding {
                editRow(nil)
                Text(L10n.t("在浏览器确认要添加的 ChatGPT 账号。Codex 会把这个登录单独保存在系统钥匙串中，本机原账号保持登录。",
                            "Choose the ChatGPT account in your browser. Codex saves this sign-in separately in Keychain and keeps the current CLI login."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else if monitor.managing == nil && ui.editing == nil && ui.removing == nil {
                Button {
                    ui.name = ""
                    ui.adding = true
                } label: {
                    Label(L10n.t("添加 Codex 账号", "Add Codex account"), systemImage: "plus.circle")
                }
                .buttonStyle(.link)
                .font(.callout)
            }
        }
    }

    private func profileRow(_ profile: CodexProfile) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "person.crop.circle").font(.system(size: 16))
                .foregroundStyle(QuotaProvider.codex.tint).frame(width: 30)
            Text(verbatim: profile.label).font(.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            if monitor.managing == profile.id {
                ProgressView().controlSize(.small)
                if monitor.accountAction == .signIn {
                    Text(L10n.t("等待浏览器登录", "Waiting for sign-in")).font(.caption).foregroundStyle(.secondary)
                    Button(L10n.t("取消", "Cancel")) { monitor.cancelLogin() }.controlSize(.small)
                } else {
                    Text(L10n.t("正在移除…", "Removing…")).font(.caption)
                }
            } else {
                if !profile.connected || monitor.states[profile.target]?.error == .signIn {
                    Button(L10n.t("登录", "Sign in")) { monitor.manage(.signIn, id: profile.id) }
                        .controlSize(.small).disabled(monitor.managing != nil)
                }
                Menu {
                    Button(L10n.t("重命名", "Rename")) {
                        ui.adding = false
                        ui.removing = nil
                        ui.editing = profile.id
                        ui.name = profile.label
                    }
                    Button(L10n.t("重新登录", "Sign in again")) {
                        reset()
                        monitor.manage(.signIn, id: profile.id)
                    }
                    Divider()
                    Button(L10n.t("退出并移除…", "Sign out and remove…"), role: .destructive) {
                        reset()
                        ui.removing = profile.id
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 22, height: 22)
                }
                .fixedSize().menuStyle(.borderlessButton).menuIndicator(.hidden)
                .accessibilityLabel(L10n.t("管理 \(profile.label)", "Manage \(profile.label)"))
                .disabled(monitor.managing != nil)
                if profile.connected {
                    Toggle(profile.label, isOn: Binding(get: { profile.enabled }, set: { monitor.setProfile(profile.id, enabled: $0) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder private func editRow(_ id: UUID?) -> some View {
        let valid = monitor.validAlias(ui.name, except: id)
        HStack(spacing: 6) {
            TextField(L10n.t("别名，如「工作」", "Label, e.g. Work"), text: $ui.name)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if valid { save(id) } }
            Button(L10n.t("取消", "Cancel")) { reset() }
            Button(id == nil ? L10n.t("浏览器登录", "Sign in") : L10n.t("保存", "Save")) { save(id) }
                .disabled(!valid || monitor.managing != nil)
        }
        .controlSize(.small)
        if !ui.name.isEmpty && !valid {
            Text(L10n.t("请用不同的简短别名，最多 24 个字，请勿使用邮箱或密钥。",
                        "Use a unique label of up to 24 characters. Avoid email addresses and secrets."))
                .foregroundStyle(.orange).font(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func confirmation(_ account: CodexProfile) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L10n.t("只移除 Skylight 中「\(account.label)」的独立登录和本地配置，保留本机 Codex 登录。",
                        "Remove only the separate Skylight login and settings for \(account.label). The current Codex CLI stays signed in."))
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(L10n.t("取消", "Cancel")) { reset() }
                Button(L10n.t("确认移除", "Remove"), role: .destructive) {
                    reset()
                    monitor.manage(.remove, id: account.id)
                }.disabled(monitor.managing != nil)
            }.controlSize(.small)
        }
    }

    private func reset() {
        ui.adding = false
        ui.editing = nil
        ui.removing = nil
        ui.name = ""
    }

    private func save(_ id: UUID?) {
        if let id { monitor.rename(id, label: ui.name) }
        else { monitor.addProfile(label: ui.name) }
        reset()
    }
}
