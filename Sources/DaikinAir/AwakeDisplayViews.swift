import SwiftUI

@MainActor
private final class DiagnosticsUI: ObservableObject {
    @Published var showAll: Bool
    @Published var visible = false
    let owner = UUID()
    init(showAll: Bool) { self.showAll = showAll }
}

struct SleepDiagnosticsView: View {
    @ObservedObject var awake: AwakeManager
    @ObservedObject var diagnostics: SleepDiagnostics
    @ObservedObject var display: ExternalDisplayController
    @StateObject private var ui: DiagnosticsUI

    init(awake: AwakeManager, diagnostics: SleepDiagnostics, display: ExternalDisplayController, showAll: Bool = false) {
        self.awake = awake
        self.diagnostics = diagnostics
        self.display = display
        _ui = StateObject(wrappedValue: DiagnosticsUI(showAll: showAll))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L10n.t("实际状态", "Status")).fontWeight(.semibold)
                if let check = diagnostics.check {
                    Text(check.date.shortClock).monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button {
                    ui.showAll.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text(ui.showAll ? L10n.t("收起", "Less") : L10n.t("影响与增强", "Details & Repair"))
                        Image(systemName: ui.showAll ? "chevron.up" : "chevron.down").font(.caption2)
                    }
                }.buttonStyle(.link)
                Button { diagnostics.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless)
                    .help(L10n.t("状态约每 10 秒更新。休眠记录每分钟可手动刷新一次。", "Status updates about every 10 seconds. Sleep history can be refreshed once a minute."))
                    .accessibilityLabel(L10n.t("刷新运行状态", "Refresh status"))
            }
            if awake.externalSleepWarning {
                Label(L10n.t("系统已禁止休眠，来源未确认。关闭常醒也无法撤销，请确认休眠后再收纳。", "Sleep disabled by an unknown source. Stopping Awake cannot clear it. Check before packing."),
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            if awake.panelProblem == .restore {
                fact("exclamationmark.triangle.fill", L10n.t("内建屏亮度恢复未确认，请尝试亮度键。", "Panel restore unconfirmed. Try the brightness keys."), .red)
            } else if awake.panelProblem == .dim && awake.isActive && !display.phase.holdsPanel
                        && (awake.isLidClosed || awake.idleDimBuiltInEnabled) {
                fact("exclamationmark.circle", L10n.t("未能调暗内建屏，稍后自动重试。", "Could not dim the panel. Retrying shortly."), .orange)
            }
            if awake.keepingAwake {
                requests
                if awake.isActive {
                    GatewayLine(monitor: awake.hotspot, enabled: awake.keepHotspotEnabled, details: ui.showAll)
                }
            }
            if diagnostics.check?.lowPower == true {
                fact("battery.25", L10n.t("低电量模式已开启", "Low Power Mode on"), .secondary)
            }
            RecentSleeps(history: diagnostics.history, expanded: ui.showAll)
            Divider().opacity(0.42)
            otherRequests
            if ui.showAll && awake.keepingAwake {
                Divider().opacity(0.42)
                options
            } else if diagnostics.guarding || awake.countThroughVideo {
                Text([diagnostics.guarding ? L10n.t("正在核对并修复", "Auto-repair on") : nil,
                      awake.countThroughVideo ? L10n.t("视频播放时照常计时", "Video pause disabled") : nil]
                    .compactMap { $0 }.joined(separator: " · ")).foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(VisibilityProbe(visible: $ui.visible).allowsHitTesting(false))
        .onChange(of: ui.visible) { value in
            diagnostics.show(ui.owner, visible: value)
            if value { display.refresh() }
        }
        .onAppear {
            diagnostics.show(ui.owner, visible: ui.visible)
            display.refresh()
        }
        .onDisappear { diagnostics.show(ui.owner, visible: false) }
    }

    private func fact(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol).frame(width: 15).foregroundStyle(color)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var requests: some View {
        if let check = diagnostics.check {
            if let active = check.own {
                let missing = awake.requestedAssertions.subtracting(active)
                if missing.isEmpty {
                    fact("checkmark.circle.fill", awake.displayHeld
                         ? L10n.t("已确认防空闲休眠、防熄屏请求", "Idle and display sleep requests verified")
                         : L10n.t("已确认防空闲休眠请求", "Idle sleep request verified"), .green)
                } else {
                    let names = [missing.contains(.system) ? L10n.t("防空闲休眠", "idle sleep") : nil,
                                 missing.contains(.display) ? L10n.t("防熄屏", "display sleep") : nil]
                        .compactMap { $0 }.joined(separator: L10n.t("、", " & "))
                    fact("exclamationmark.triangle.fill", L10n.t("未检测到\(names)请求", "Missing request for \(names)"), .orange)
                }
            } else {
                fact("questionmark.circle", L10n.t("无法核对常醒请求", "Awake requests unverified"), .orange)
            }
            if awake.isActive && awake.closedLidEnabled && !awake.stopOnClose {
                if !awake.helperAuthorized {
                    fact("lock.trianglebadge.exclamationmark", L10n.t("合盖常醒未获授权", "Lid helper not authorized"), .orange)
                } else if !awake.ownsSleepSetting || check.disabled != true {
                    fact("exclamationmark.circle", L10n.t("合盖常醒未由 Skylight 确认接管", "Skylight lid protection unconfirmed"), .orange)
                } else if ui.showAll {
                    fact("checkmark.circle", L10n.t("已确认合盖常醒设置", "Lid sleep setting verified"), .green)
                }
            }
        } else {
            fact("clock", L10n.t("正在核对常醒请求…", "Checking Awake requests…"), .secondary)
        }
        if awake.lockUnconfirmed {
            fact("exclamationmark.triangle", L10n.t("未确认锁屏，请按 ⌃⌘Q", "Lock unconfirmed. Press ⌃⌘Q."), .red)
        } else if awake.shouldPauseAutoLock {
            if awake.activityAccepted == true {
                fact("lock.open", L10n.t("防自动锁屏 · 已发送活动信号", "Idle lock · activity signal sent"), .green)
            } else {
                fact("lock", L10n.t("暂停自动锁屏未确认", "Idle lock prevention unconfirmed"), .orange)
            }
        }
    }

    @ViewBuilder private var otherRequests: some View {
        HStack {
            Text(L10n.t("其他应用", "Other Apps")).fontWeight(.semibold)
            AwakeInfo(message: L10n.t("这些应用正在请求 macOS 保持屏幕点亮或阻止 Mac 空闲休眠。即使关闭 Skylight 常醒，这些请求也可能继续生效。", "These apps are asking macOS to keep the screen on or prevent idle sleep. Their requests can remain active even when Skylight Awake is off."))
            if !diagnostics.apps.isEmpty {
                Text("\(diagnostics.apps.count)").monospacedDigit().foregroundStyle(.secondary)
            }
            if diagnostics.unavailable {
                Text(L10n.t("暂时无法读取", "Unavailable")).foregroundStyle(.secondary)
            } else if diagnostics.apps.isEmpty {
                Text(diagnostics.sampled ? L10n.t("暂未发现相关请求", "No requests detected") : L10n.t("正在检查…", "Checking…"))
                    .foregroundStyle(.secondary)
            }
        }
        ForEach(diagnostics.apps.prefix(ui.showAll ? diagnostics.apps.count : 2)) { app in
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if let icon = app.icon {
                        Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                    } else {
                        Image(systemName: "app.dashed").frame(width: 16, height: 16).foregroundStyle(.secondary)
                    }
                    Text(app.name).lineLimit(1).truncationMode(.middle)
                        .help("\(app.name) · PID \(app.id)")
                    Spacer(minLength: 0)
                    Text(app.request.effects.label).foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 155, alignment: .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if ui.showAll {
                    let impacts = SleepImpact.evaluate(app.request.effects, holdingDisplay: awake.displayHeld,
                        videoLock: awake.videoMayPauseLock, videoDim: awake.videoMayPauseDim)
                    Text(impacts.isEmpty
                        ? L10n.t("与当前常亮设置一致，关闭后仍可能不熄屏。", "Also keeps the display on, even after Awake stops.")
                        : impacts.map(\.text).joined(separator: L10n.t("", " ")))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.leading, 22)
                }
            }
        }
        if ui.showAll && !diagnostics.apps.isEmpty {
            Text(L10n.t("当前请求只能说明可能的影响，无法据此认定上次休眠的发起者。", "Current requests alone cannot identify who started the last sleep."))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        if !ui.showAll && diagnostics.apps.count > 2 {
            Button(L10n.t("另有 \(diagnostics.apps.count - 2) 个应用", "\(diagnostics.apps.count - 2) more apps")) {
                ui.showAll = true
            }.buttonStyle(.link)
        }
    }

    @ViewBuilder private var options: some View {
        AwakeToggleItem(title: L10n.t("本次自动修复常醒", "Auto-repair This Session"),
            subtitle: L10n.t("连续两次未检测到自身请求才补回，最多两次。不改其他应用，无法阻止主动休眠、手动锁屏或系统保护。",
                             "Retries missing Awake requests twice at most after two checks. Other apps, explicit sleep, manual locks and safety protections take priority."),
            isOn: Binding(get: { diagnostics.guarding }, set: { diagnostics.setGuarding($0) }),
            disabled: diagnostics.repairCount >= RepairPolicy.maximum)
        if diagnostics.repairCount > 0 {
            Text(L10n.t("本次已尝试修复 \(diagnostics.repairCount)/2 次，请以上方核对结果为准。", "Repair attempts \(diagnostics.repairCount)/2. See the status above."))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        if awake.countThroughVideo || (awake.offersVideoOverride && diagnostics.apps.contains { $0.request.effects.contains(.video) }) {
            AwakeToggleItem(title: L10n.t("本次播放视频也计时", "Count Video Time"),
                subtitle: L10n.t("本次按原定时锁屏或调暗，播放视频时也可能触发。", "For this session, lock or dim on schedule even during playback."),
                isOn: Binding(get: { awake.countThroughVideo }, set: { awake.setCountThroughVideo($0) }))
        }
    }
}

private struct RecentSleeps: View {
    @ObservedObject var history: SleepHistory
    let expanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch history.report {
            case .pending:
                Text(L10n.t("正在读取休眠记录…", "Checking sleep history…"))
            case .unavailable:
                Text(L10n.t("休眠记录不可用", "Sleep history unavailable"))
            case .events(let events):
                if events.isEmpty {
                    Text(L10n.t("近两天未查到休眠记录", "No sleep found today or yesterday"))
                } else {
                    ForEach(events.prefix(expanded ? 3 : 1)) { event in
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Image(systemName: "moon.zzz").frame(width: 15)
                            Text(event.date.formatted(.dateTime.month(.twoDigits).day(.twoDigits)) + " " + event.date.shortClock)
                                .monospacedDigit().fixedSize()
                            Text(event.label)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if expanded, case .software(let pid?) = event.cause, event.possibleSender != nil {
                            Text(L10n.t("按休眠前两分钟的 PID \(pid) 推测", "Matched PID \(pid) in the preceding two minutes"))
                                .padding(.leading, 20).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if let interruption = history.lastInterruption {
                Text(L10n.t("开启常醒期间收到休眠通知", "Sleep reported while Awake was on") + " · " + interruption.date.shortClock)
                    .fixedSize(horizontal: false, vertical: true).foregroundStyle(.orange)
                if expanded && interruption.gateway != .off {
                    Text(L10n.t("休眠前", "Before sleep") + " · " + interruption.gateway.label)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }.foregroundStyle(.secondary)
    }
}

private struct GatewayLine: View {
    @ObservedObject var monitor: HotspotMonitor
    let enabled: Bool
    let details: Bool
    var body: some View {
        if enabled {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "personalhotspot").frame(width: 15).foregroundStyle(monitor.status.warning ? Color.orange : .secondary)
                Text(monitor.status.label).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            }
            if details {
                if monitor.status.warning, let last = monitor.lastResponse {
                    Text(L10n.t("上次网关响应", "Last gateway reply") + " · " + last.shortClock).foregroundStyle(.secondary)
                } else if case .reply(.received, _) = monitor.status, let missed = monitor.lastFailure {
                    Text(L10n.t("上次未能确认连接", "Last unverified check") + " · " + missed.shortClock).foregroundStyle(.secondary)
                }
                Text(L10n.t("只检查本地网关。无响应也可能是网关不回包，无法保证外网或休眠期间不断线。",
                            "Checks only the local gateway. It may ignore probes. Internet access and connections during sleep are not guaranteed."))
                    .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
            }
        } else {
            Label(L10n.t("当前配置未开启热点保活", "Hotspot checks off in this profile"), systemImage: "personalhotspot")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct HotspotControls: View {
    @ObservedObject var awake: AwakeManager
    @ObservedObject var monitor: HotspotMonitor
    var body: some View {
        AwakeToggleItem(title: L10n.t("保持热点连接", "Keep Hotspot Connected"),
            subtitle: L10n.t("常醒时识别常见热点，每分钟探测一次网关，降低空闲断开概率。", "While Awake is on, probe known hotspot gateways once a minute to help prevent idle drops."),
            isOn: $awake.editing.keepHotspotEnabled)
        if awake.editingBattery == awake.battery && awake.editing.keepHotspotEnabled {
            Text(awake.isActive ? monitor.status.label : L10n.t("开启常醒后开始探测", "Checks start with Awake"))
                .font(.caption).foregroundStyle(awake.isActive && monitor.status.warning ? Color.orange : .secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct KeyboardRecoveryNotice: View {
    @ObservedObject var light: KeyboardBacklight
    var body: some View {
        if light.state == .restoreFailed {
            Label(L10n.t("键盘背光未恢复，请展开高级设置重试。", "Keyboard lighting was not restored. Open Advanced Settings to retry."), systemImage: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.bottom, 10)
        }
    }
}

struct KeyboardControls: View {
    @ObservedObject var awake: AwakeManager
    @ObservedObject var light: KeyboardBacklight

    private var message: String {
        switch light.state {
        case .normal: return L10n.t("调暗到 0% 或仅使用外屏时熄灭内建键盘背光，恢复时保留手动调整。", "Turn off built-in key lighting at 0% panel brightness or in external-only mode. Manual changes are respected.")
        case .checking: return L10n.t("正在核对键盘背光…", "Checking keyboard lighting…")
        case .dark: return L10n.t("上次核对时背光已熄灭，Caps Lock 指示灯不受影响。", "Key lighting was off at the last check. Caps Lock is unaffected.")
        case .unavailable: return L10n.t("无法读取内建键盘背光，未更改。", "Built-in key lighting unavailable. No change made.")
        case .unconfirmed: return L10n.t("未能确认背光已熄灭，可在控制中心调整。", "Could not confirm key lighting is off. Check Control Center.")
        case .restoring: return L10n.t("正在核对键盘背光恢复情况…", "Verifying keyboard lighting restoration…")
        case .restoreFailed: return L10n.t("未能恢复键盘背光，请重试或在控制中心调整。", "Could not restore key lighting. Retry or adjust in Control Center.")
        }
    }

    var body: some View {
        AwakeToggleItem(title: L10n.t("键盘背光跟随内建屏", "Sync Keyboard Backlight"),
                        subtitle: message, inline: light.state != .normal, isOn: $awake.followKeyboardLight)
        if awake.followKeyboardLight && light.state == .normal, let result = light.lastCheck {
            Text((result.confirmed ? L10n.t("上次已确认背光熄灭", "Last checked off")
                                  : L10n.t("上次未能确认背光熄灭", "Last check unconfirmed")) + " · " + result.date.shortClock)
                .font(.caption).monospacedDigit().foregroundStyle(result.confirmed ? Color.secondary : .orange)
                .fixedSize(horizontal: false, vertical: true)
        }
        if light.state == .restoreFailed || light.state == .unconfirmed || light.state == .unavailable {
            Button(L10n.t("重试键盘背光", "Retry Keyboard Lighting")) { light.retry() }.buttonStyle(.link).font(.caption)
        }
    }
}

struct ExternalStatus: View {
    @ObservedObject var display: ExternalDisplayController
    let reveal: () -> Void
    var body: some View {
        if display.phase != .off || !display.message.isEmpty {
            Button(action: reveal) {
                Label(display.message.isEmpty ? L10n.t("查看仅外屏状态", "Check external display status") : display.message,
                      systemImage: "display").font(.caption).fixedSize(horizontal: false, vertical: true)
            }.buttonStyle(.link).padding(.horizontal, 12).padding(.bottom, 10)
        }
    }
}

struct ExternalControls: View {
    @ObservedObject var awake: AwakeManager
    @ObservedObject var display: ExternalDisplayController
    let expanded: Bool
    let style: PopoverBackgroundStyle

    var embedded = false
    private var subtitle: String {
        switch display.phase {
        case .off:
            if !display.supported() { return L10n.t("此系统不支持停用内建屏。", "Display switching is unavailable on this system.") }
            return L10n.t("保持 MacBook 开盖，停用内建屏，只用外接屏，显示效果与合盖使用外屏相同。请先唤醒外接屏，选择扩展显示并关闭镜像。此设置仅本次有效。",
                          "Keep the MacBook open and turn off its built-in display to work on the external screen just as you would with the lid closed. Wake the display and use extended mode with mirroring off. Applies to this session only.")
        case .preview: return L10n.t("请在外屏上继续。", "Continue on the external display.")
        case .switching: return L10n.t("正在切换显示器…", "Switching displays…")
        case .confirming: return L10n.t("请在外屏上确认，否则会尝试恢复内建屏。", "Confirm on the external display or the switch will revert.")
        case .active: return L10n.t("内建屏调暗已暂停。拔掉目标外屏、合盖、睡眠或退出时会尝试恢复。", "Built-in dimming paused. Restoration is requested on disconnect, lid close, sleep or quit.")
        case .restoring: return L10n.t("正在恢复内建屏…", "Restoring the built-in display…")
        case .failed: return L10n.t("未能确认内建屏已恢复。请开盖重试，或退出 Skylight。", "Restoration unconfirmed. Open the lid and retry or quit Skylight.")
        }
    }

    private var keepDescription: String {
        if awake.idleLockActive { return L10n.t("当前常醒的定时锁屏优先。", "Awake’s timed lock takes priority.") }
        if awake.profileKeepsDisplayOn { return L10n.t("当前常醒配置已保持亮屏。", "The active Awake profile already keeps the screen on.") }
        if awake.externalWillYieldToLock {
            return L10n.t("常醒未开启。启动常醒后，定时锁屏会接管。仍可手动锁屏。", "Awake is off. Its timed lock takes over when started. Manual locking still works.")
        }
        if awake.profilePausesLock {
            return L10n.t("当前常醒配置已暂停自动锁屏。此开关额外保持外屏常亮。", "Awake already pauses idle locking. This also keeps the display on.")
        }
        if awake.isActive && awake.external.keepOn {
            return L10n.t("常醒结束时同步关闭。仍可手动锁屏。", "Stops when Awake ends. Manual locking remains available.")
        }
        return L10n.t("仅本次暂停自动锁屏，仍可手动锁屏。请在可信环境使用。", "Pauses idle locking for this session. Manual lock still works. Use only in trusted spaces.")
    }

    var body: some View {
        if embedded { controls }
        else {
            controls.padding(expanded ? 15 : 12)
                .awakeCardSurface(cornerRadius: expanded ? 16 : 13, highlighted: display.phase == .active, style: style)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 9) {
            AwakeToggleItem(title: L10n.t("仅使用外接显示器", "External Displays Only"),
                            subtitle: subtitle, inline: display.phase != .off,
                            isOn: Binding(get: { display.phase != .off },
                                          set: { if $0 { display.begin() } else { display.stop() } }),
                            disabled: (display.phase == .off && display.candidate == nil) || display.phase == .restoring)
            if display.phase == .active {
                Divider().opacity(0.42)
                AwakeToggleItem(title: L10n.t("外屏不熄屏、不锁屏", "Keep On & Unlocked"),
                                subtitle: keepDescription, inline: true,
                                isOn: Binding(get: { display.keepOn || awake.profileKeepsDisplayOn },
                                              set: { display.setKeepOn($0) }),
                                disabled: awake.idleLockActive || awake.profileKeepsDisplayOn)
                    .padding(.leading, 12)
            }
            if display.phase == .failed {
                Button(L10n.t("重试恢复内建屏", "Retry Restore")) { display.stop() }.buttonStyle(.link)
            } else if !display.message.isEmpty {
                Text(display.message).font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
