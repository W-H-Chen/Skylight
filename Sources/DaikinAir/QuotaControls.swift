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
        Button(configuring ? L10n.t("完成", "Done") : L10n.t("账号", "Accounts")) {
            configuring.toggle()
        }
        .controlSize(.small)
        .fixedSize()
        .disabled(monitor.managing != nil)
    }
}

/// Each account owns its menu and custom editor, even in the narrow popover.
@MainActor
final class QuotaIntervalEditor: ObservableObject {
    @Published var custom = false
    @Published var minutes = ""

    func apply(_ value: Int, to target: QuotaTarget, in monitor: QuotaMonitor) {
        monitor.setInterval(value, for: target)
        custom = false
    }
}

struct QuotaIntervalChoices: View {
    @ObservedObject var monitor: QuotaMonitor
    let target: QuotaTarget
    let editor: QuotaIntervalEditor

    var body: some View {
        let minimum = target.minimumMinutes
        let selected = monitor.options.effectiveMinutes(for: target)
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
            editor.minutes = String(max(minimum, selected))
            editor.custom = true
        } label: {
            let label = L10n.t("自定义…", "Custom…")
            if !QuotaOptions.choices.contains(selected) { Label(label, systemImage: "checkmark") }
            else { Text(label) }
        }
    }
}

struct QuotaIntervalField: View {
    let monitor: QuotaMonitor
    let target: QuotaTarget
    @ObservedObject var editor: QuotaIntervalEditor
    private var minimum: Int { target.minimumMinutes }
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
        let live = monitor.adaptsToTasks && monitor.localBusy && target == .codex
        let state = monitor.states[target]
        let seconds = Int(state?.snapshot?.busyInterval(at: Date()) ?? 60)
        let idle = QuotaOptions.title(Int(QuotaSchedule.idle[state?.schedule.level ?? 0] / 60))
        let interval = live ? L10n.t("\(seconds) 秒", "\(seconds)s") : idle
        let title = value == -1 && state?.snapshot != nil
            ? L10n.t("自适应 · \(interval)", "Adaptive · \(interval)") : QuotaOptions.title(value)
        let alias = monitor.alias(target) ?? target.provider.title
        let help = L10n.t("\(alias) 刷新频率 · \(title)", "\(alias) refresh · \(title)")
        let detail = value == -1
            ? L10n.t("仅运行任务的本机 Codex 账号会加快刷新。其他账号用量不变时从 5 分钟逐步延长到 24 小时。",
                     "Only the local Codex login speeds up for tasks. Idle checks slow from 5 minutes to 24 hours per account.")
            : L10n.t("点按可单独设置刷新频率。", "Click to change this account’s refresh interval.")
        Menu {
            QuotaIntervalChoices(monitor: monitor, target: target, editor: editor)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: live ? "waveform.path.ecg" : "clock")
                Text(title).monospacedDigit()
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(live ? QuotaProvider.codex.tint : value != 0 ? Color.accentColor : .secondary)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(help)
        .help(help + "\n" + detail)
    }
}

struct QuotaControls: View {
    @ObservedObject var monitor: QuotaMonitor
    let style: PopoverBackgroundStyle
    let compact: Bool
    @Binding var configuring: Bool
    @Binding var editingPanels: Bool
    @MainActor private final class Options: ObservableObject {
        @Published var expanded: Bool
        init(expanded: Bool) { self.expanded = expanded }
    }
    @StateObject private var ui: Options

    init(monitor: QuotaMonitor, style: PopoverBackgroundStyle, expanded: Bool = false,
         compact: Bool = false, configuring: Binding<Bool> = .constant(false),
         editingPanels: Binding<Bool> = .constant(false)) {
        _editingPanels = editingPanels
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
            HStack(spacing: compact ? 8 : 12) {
                if editingPanels {
                    Text(L10n.t("管理板块", "Edit sections")).font(.headline)
                }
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
                .help(L10n.t("额度提醒", "Quota alerts"))
                .accessibilityLabel(L10n.t("额度提醒", "Quota alerts"))
                Button(editingPanels ? L10n.t("完成", "Done") : L10n.t("管理", "Manage")) {
                    ui.expanded = false
                    configuring = false
                    editingPanels.toggle()
                }
                .disabled(monitor.managing != nil)
                .help(L10n.t("调整板块的顺序和显示", "Reorder or hide sections"))
                .controlSize(.small).fixedSize()
            }
            .frame(minHeight: 24)
            if ui.expanded {
                VStack(alignment: .leading, spacing: 9) { details }
                    .padding(12).awakeCardSurface(cornerRadius: 14, style: style)
            }
            if monitor.notificationsBlocked {
                Label(L10n.t("系统通知不可用。可在「系统设置 → 通知 → Skylight」中允许，页面仍会提示。",
                             "System notifications unavailable. Check System Settings → Notifications → Skylight. In-app warnings remain on."),
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var details: some View {
        alertRow(title: L10n.t("剩余额度 ≤", "Remaining ≤"), path: \.lowAlerts, amount: \.lowPercent, suffix: "%")
        alertRow(title: L10n.t("10 分钟降幅 ≥", "10-min drop ≥"), path: \.burnAlerts, amount: \.burnPoints,
                 suffix: L10n.t(" 个百分点", " points"))
        Text(L10n.t("提醒按各账号的刷新频率检查。需要后台提醒时，在该账号的卡片上选择自适应或固定间隔。",
                    "Alerts use each account’s schedule. For background alerts, choose Adaptive or a fixed interval on its card."))
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if !monitor.activityEnabled && monitor.enabled.contains(.codex) && options.effectiveMinutes(for: .codex) == -1 {
            Text(L10n.t("任务检测已关闭，本机账号也按空闲间隔查询。", "Task detection is off. The local login also uses idle intervals."))
                .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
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
