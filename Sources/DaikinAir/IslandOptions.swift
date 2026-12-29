import SwiftUI

struct IslandOptions: View {
    @ObservedObject var meter: Meter
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            SettingsSwitchRow(title: L10n.t("水晶悬浮球", "Crystal Orb"), isOn: $meter.orbEnabled)
            Text(L10n.t("点按展开面板，按住可跨屏拖动。双指点按或右键打开菜单。", "Click for Air and AI. Drag between displays. Two-finger click or right-click for options."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if meter.orbEnabled {
                SettingsSwitchRow(title: L10n.t("AI 运行时旋转标志", "Rotate Logo During AI Tasks"), isOn: $meter.animateOrb)
                if meter.animateOrb {
                    Text(L10n.t("跟随本机 Codex 任务。休眠、完成或关闭任务监测时停止。", "Follows local Codex tasks. Stops when sleeping, finished or monitoring is off."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if meter.orbEnabled, meter.orbHiddenOn != nil {
                HStack {
                    Text(L10n.t("今日已隐藏", "Hidden for today")).foregroundStyle(.secondary)
                    Button(L10n.t("立即显示", "Show Now")) { meter.orbHiddenOn = nil }
                        .buttonStyle(.link)
                }.font(.caption)
            } else if meter.orbEnabled {
                Button(L10n.t("移回主屏幕", "Return to Main Display")) { meter.resetOrb?() }
                    .buttonStyle(.link).font(.caption)
            }
        }
        Divider()
        VStack(alignment: .leading, spacing: 5) {
            SettingsSwitchRow(title: L10n.t("系统灵动岛 · 实时活动", "Dynamic Island · Live Activities"), isOn: $meter.islandEnabled)
                .disabled(!LiveIsland.supported)
                .onChange(of: meter.islandEnabled) { enabled in
                    if enabled { NSApp.activate(ignoringOtherApps: true) }
                }
            Text(LiveIsland.supported
                ? L10n.t("系统在灵动岛或菜单栏显示 Codex 任务数、本机额度、空气提醒和常醒倒计时。不会显示对话内容。",
                         "macOS shows task counts, local quota, air alerts and Awake timers in the Dynamic Island or menu bar. No conversation text.")
                : L10n.t("需要 macOS 27.3 或更高版本。", "Requires macOS 27.3 or later."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if meter.islandEnabled, let status = meter.islandStatus {
                Text(status.message).font(.caption).fixedSize(horizontal: false, vertical: true)
                if status == .failed || status == .dismissed || status == .foreground {
                    Button(L10n.t("重新启动实时活动", "Restart Live Activity")) {
                        NSApp.activate(ignoringOtherApps: true)
                        meter.retryIsland?()
                    }.buttonStyle(.link).font(.caption)
                }
            }
        }
    }
}
