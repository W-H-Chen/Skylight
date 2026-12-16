import AppKit
import Charts
import SwiftUI

// MARK: - Shared Styling & Helpers

private enum TrafficPalette {
    static let download = Color(red: 0.24, green: 0.48, blue: 0.90)
    static let upload = Color(red: 0.85, green: 0.54, blue: 0.16)
    static let okGreen = Color(red: 0.22, green: 0.78, blue: 0.45)
    static let warnAmber = Color(red: 0.94, green: 0.65, blue: 0.18)
    static let alertRed = Color(red: 0.92, green: 0.34, blue: 0.33)
}

private struct TrafficAppIconView: View {
    let bundlePath: String
    let appID: String
    var size: CGFloat = 24

    var body: some View {
        if let nsImage = TrafficIconCache.shared.icon(for: bundlePath, appID: appID) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                Image(systemName: "gearshape.2.fill")
                    .font(.system(size: size * 0.48, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(width: size, height: size)
        }
    }
}

private struct TrafficSubTabBar: View {
    @Binding var selection: TrafficSubTab

    var body: some View {
        HStack(spacing: 3) {
            ForEach(TrafficSubTab.allCases) { tab in
                let selected = selection == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selection = tab
                    }
                } label: {
                    Text(tab.title)
                        .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5.5)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Color(nsColor: .controlBackgroundColor))
                                    .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                                    .overlay(
                                        Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                                    )
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.055), in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
        )
    }
}

private struct TrafficPillSegment<T: Hashable & Identifiable>: View {
    let items: [(title: String, value: T)]
    @Binding var selection: T
    var activeFill: Color = TrafficPalette.download

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.value.id) { item in
                let isSelected = selection == item.value
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        selection = item.value
                    }
                } label: {
                    Text(item.title)
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.76))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(activeFill)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2.5)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.6)
        )
    }
}

@MainActor
private final class TrafficUIState: ObservableObject {
    @Published var searchQuery: String = ""
    @Published var expandedDomains: Set<String> = []
    @Published var draftRuleApp: TrafficAppUsage? = nil
    @Published var draftRulePeriod: TrafficQuotaPeriod = .daily
    @Published var draftRuleLimitText: String = "2.0"
    @Published var hoveredHeatmapCell: TrafficHeatmapCell? = nil
    @Published var renamingNetworkID: String? = nil
    @Published var renameNetworkDraft: String = ""
}

// MARK: - Main Entry Point

struct TrafficDashboardView: View {
    @ObservedObject var traffic: TrafficManager
    @ObservedObject private var l10n = L10n.shared
    let expanded: Bool
    let cardStyle: PopoverBackgroundStyle
    var openMainWindow: (() -> Void)? = nil

    @StateObject private var ui = TrafficUIState()

    var body: some View {
        let _ = l10n.language
        Group {
            if expanded {
                expandedBody
            } else {
                compactPopoverBody
            }
        }
        .onAppear {
            traffic.refreshAllSnapshots()
        }
    }

    private func presentQuota() {
        guard let app = ui.draftRuleApp else { return }
        AuxiliaryWindows.shared.present(.quota, title: app.appName) {
            Group {
                PerAppQuotaSheet(
                    app: app,
                    period: $ui.draftRulePeriod,
                    limitText: $ui.draftRuleLimitText,
                    onCancel: { AuxiliaryWindows.shared.close(.quota) },
                    onSave: {
                        guard let gb = Double(ui.draftRuleLimitText), gb >= 0.05, TrafficFormatter.quotaBytes(gb) > 0 else { return }
                        let rule = TrafficRule(
                            appID: app.appID,
                            appName: app.appName,
                            bundlePath: app.bundlePath,
                            kind: .quotaAlert,
                            period: ui.draftRulePeriod,
                            limitGB: gb
                        )
                        _ = traffic.addRule(rule)
                        AuxiliaryWindows.shared.close(.quota)
                    }
                )
            }
        }
    }

    // MARK: - Hero Status Card (Matches Awake Hero Design)

    private var trafficHeroStatusCard: some View {
        let active = traffic.monitoringEnabled
        let ledState: AwakeLEDState = active ? .active : .off
        let badgeColor: Color = active ? TrafficPalette.okGreen : .secondary
        let badgeText: String = active
            ? (expanded ? L10n.t("实时采集 · 代理去重", "Live · Proxy Dedup") : L10n.t("监控中", "Active"))
            : L10n.t("已关闭", "Off")

        return HStack(alignment: .center, spacing: expanded ? 14 : 10) {
            AwakeLEDDot(state: ledState, size: expanded ? 12 : 10)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(L10n.t("流量", "Traffic"))
                        .font(expanded ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
                    Text(badgeText)
                        .font(.system(size: expanded ? 11.5 : 10.5, weight: .semibold))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(badgeColor.opacity(0.13), in: Capsule())
                        .lineLimit(1)
                }
                if expanded {
                    Text(
                        active
                            ? L10n.t(
                                "当前网络：\(traffic.currentNetwork.name) · 零权限运行，数据均在本机 SQLite 计算",
                                "Network: \(traffic.currentNetwork.name) · Zero-privilege local SQLite engine"
                            )
                            : L10n.t(
                                "已终止后台采集进程（零开销），历史统计、热力图与导出仍可正常查看",
                                "Background collector stopped (zero overhead); history & export remain available"
                            )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if expanded {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(active ? TrafficFormatter.speed(traffic.liveDownloadBps + traffic.liveUploadBps) : "—")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(active ? .primary : .secondary)
                    Text(active ? L10n.t("当前总速率", "Total Speed") : L10n.t("已停止采集", "Paused"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.trailing, 6)
            }

            AwakeActionPillButton(
                title: active ? L10n.t("关闭", "Turn Off") : L10n.t("开启", "Turn On"),
                symbol: active ? "pause.circle.fill" : "waveform.path.ecg",
                prominent: !active,
                tint: TrafficPalette.okGreen,
                compact: !expanded
            ) {
                withAnimation(.easeInOut(duration: 0.16)) {
                    traffic.monitoringEnabled.toggle()
                }
            }
        }
        .padding(expanded ? 16 : 12)
        .awakeCardSurface(cornerRadius: expanded ? 16 : 13, highlighted: active, style: cardStyle)
    }

    // MARK: - Compact Popover View

    private var compactPopoverBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            trafficHeroStatusCard

            // Live speed & sparkline card
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: traffic.currentNetwork.kind.symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(traffic.monitoringEnabled ? TrafficPalette.download : .secondary)
                        Text(traffic.currentNetwork.name)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(traffic.monitoringEnabled ? .primary : .secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if traffic.monitoringEnabled && traffic.liveLanDownloadBps + traffic.liveLanUploadBps > 128 {
                        Text(L10n.t("局域网 ", "LAN ") + TrafficFormatter.compactSpeed(traffic.liveLanDownloadBps + traffic.liveLanUploadBps))
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(L10n.t("下载", "Down"), systemImage: "arrow.down")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(TrafficFormatter.speed(traffic.liveDownloadBps))
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(TrafficPalette.download)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 2) {
                        Label(L10n.t("上传", "Up"), systemImage: "arrow.up")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(TrafficFormatter.speed(traffic.liveUploadBps))
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(TrafficPalette.upload)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                let sparkPoints = Array(traffic.globalLiveHistory.suffix(60))
                Chart(sparkPoints) { pt in
                    AreaMark(
                        x: .value("T", pt.id),
                        y: .value("Down", pt.downBps)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [TrafficPalette.download.opacity(0.28), TrafficPalette.download.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("T", pt.id),
                        y: .value("Down", pt.downBps)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(TrafficPalette.download)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))

                    LineMark(
                        x: .value("T", pt.id),
                        y: .value("Up", pt.upBps)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(TrafficPalette.upload.opacity(0.9))
                    .lineStyle(StrokeStyle(lineWidth: 1.2))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 52)
            }
            .padding(12)
            .awakeCardSurface(cornerRadius: 13, style: cardStyle)

            // Today & Month summary card
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("今日流量", "Today"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        Text(TrafficFormatter.bytes(traffic.monthSummary.todayBytes))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("本月累计", "This Month"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        Text(TrafficFormatter.bytes(traffic.monthSummary.totalBytes))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if traffic.quota.monthlyEnabled && traffic.quota.monthlyLimitGB > 0 {
                    let limitBytes = max(1.0, traffic.quota.monthlyLimitGB * 1_000_000_000.0)
                    let pct = min(1.0, Double(traffic.monthSummary.totalBytes) / limitBytes)
                    VStack(alignment: .leading, spacing: 3) {
                        ProgressView(value: pct)
                            .tint(pct >= 1.0 ? TrafficPalette.alertRed : (pct >= traffic.quota.alertThresholdPercent / 100.0 ? TrafficPalette.warnAmber : TrafficPalette.download))
                        HStack {
                            Text(String(format: L10n.t("月度配额 %.0f%%", "Monthly %.0f%%"), pct * 100))
                            Spacer()
                            Text(String(format: "%.1f GB", traffic.quota.monthlyLimitGB))
                        }
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }
                }
            }
            .padding(12)
            .awakeCardSurface(cornerRadius: 13, style: cardStyle)

            // Live active apps list
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.t("活跃应用", "Active Apps"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let openMainWindow {
                        Button {
                            traffic.subTab = .overview
                            openMainWindow()
                        } label: {
                            HStack(spacing: 2) {
                                Text(L10n.t("完整分析", "Full Analytics"))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(TrafficPalette.download)
                        }
                        .buttonStyle(.plain)
                    }
                }

                let liveTop = Array(traffic.activeProcesses.filter { !$0.isProxy && !$0.isLocalOnly }.prefix(5))
                if liveTop.isEmpty {
                    let fallbackTop = Array(traffic.topMonthApps.prefix(4))
                    if fallbackTop.isEmpty {
                        Text(L10n.t("正在采样网络流量…", "Sampling network traffic…"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(fallbackTop) { app in
                            HStack(spacing: 8) {
                                TrafficAppIconView(bundlePath: app.bundlePath, appID: app.appID, size: 18)
                                Text(app.appName)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                                Spacer()
                                Text(TrafficFormatter.bytes(app.totalBytes))
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                } else {
                    ForEach(liveTop) { proc in
                        HStack(spacing: 8) {
                            TrafficAppIconView(bundlePath: proc.bundlePath, appID: proc.appID, size: 18)
                            Text(proc.appName)
                                .font(.system(size: 12))
                                .lineLimit(1)
                            Spacer()
                            HStack(spacing: 6) {
                                Text("↓ " + TrafficFormatter.compactSpeed(proc.rxBps))
                                    .foregroundStyle(TrafficPalette.download)
                                Text("↑ " + TrafficFormatter.compactSpeed(proc.txBps))
                                    .foregroundStyle(TrafficPalette.upload)
                            }
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        }
                    }
                }
            }
            .padding(12)
            .awakeCardSurface(cornerRadius: 13, style: cardStyle)
        }
    }

    // MARK: - Expanded Standalone Window Body

    private var expandedBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            trafficHeroStatusCard

            expandedSubHeader

            if let banner = traffic.lastControlBanner {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(TrafficPalette.download)
                    Text(banner)
                        .font(.system(size: 12))
                        .foregroundStyle(.primary.opacity(0.88))
                    Spacer()
                    Button {
                        traffic.lastControlBanner = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(TrafficPalette.download.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(TrafficPalette.download.opacity(0.25), lineWidth: 0.8)
                )
            }

            switch traffic.subTab {
            case .overview:
                overviewTab
            case .analysis:
                analysisTab
            case .realtime:
                realtimeTab
            case .rules:
                rulesTab
            }

            HStack {
                Spacer()
                Text(L10n.t("所有数据均在本机计算。无账号、无遥测。", "All metrics computed locally. No account, no telemetry."))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary.opacity(0.75))
                Spacer()
            }
            .padding(.top, 4)
        }
    }

    private var expandedSubHeader: some View {
        HStack(spacing: 10) {
            TrafficSubTabBar(selection: $traffic.subTab)

            Spacer()

            // Active network indicator pill
            HStack(spacing: 5) {
                Image(systemName: traffic.currentNetwork.kind.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(traffic.monitoringEnabled ? TrafficPalette.download : .secondary)
                Text(traffic.currentNetwork.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.045), in: Capsule())

            // Alerts bell button
            Button {
                traffic.unreadAlertCount = 0
                AuxiliaryWindows.shared.present(.alerts, title: L10n.t("流量告警记录", "Traffic Alerts")) {
                    TrafficAlertList(traffic: traffic)
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bell")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.055), in: Circle())
                    if traffic.unreadAlertCount > 0 {
                        Circle()
                            .fill(TrafficPalette.alertRed)
                            .frame(width: 7, height: 7)
                            .offset(x: -3, y: 3)
                    }
                }
            }
            .buttonStyle(.plain)
            .help(L10n.t("告警记录", "Alerts"))
            // Refresh button
            Button {
                traffic.refreshAllSnapshots()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12.5, weight: .medium))
                    .frame(width: 28, height: 28)
                    .background(Color.primary.opacity(0.055), in: Circle())
            }
            .buttonStyle(.plain)
            .help(L10n.t("立即刷新并落盘", "Refresh & Flush"))
        }
    }

    // MARK: - Sub-Tab 1: Overview (总览)

    private var overviewTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Hero Monthly Summary Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(TrafficFormatter.bytes(traffic.monthSummary.totalBytes))
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(L10n.t("本月", "This Month"))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()

                    // Live speed badge
                    HStack(spacing: 10) {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(TrafficPalette.download)
                            Text(TrafficFormatter.speed(traffic.liveDownloadBps))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(TrafficPalette.upload)
                            Text(TrafficFormatter.speed(traffic.liveUploadBps))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.primary.opacity(0.045), in: Capsule())
                }

                if traffic.quota.monthlyEnabled && traffic.quota.monthlyLimitGB > 0 {
                    let limitBytes = TrafficFormatter.quotaBytes(traffic.quota.monthlyLimitGB)
                    let remaining = max(0, limitBytes - traffic.monthSummary.totalBytes)
                    let pct = min(1.0, Double(traffic.monthSummary.totalBytes) / max(1.0, Double(limitBytes)))
                    VStack(alignment: .leading, spacing: 5) {
                        ProgressView(value: pct)
                            .tint(pct >= 1.0 ? TrafficPalette.alertRed : (pct >= traffic.quota.alertThresholdPercent / 100.0 ? TrafficPalette.warnAmber : TrafficPalette.download))
                        HStack {
                            Text(L10n.t(
                                "剩余 \(TrafficFormatter.bytes(remaining))（上限 \(String(format: "%.1f", traffic.quota.monthlyLimitGB)) GB）",
                                "Remaining \(TrafficFormatter.bytes(remaining)) (Limit \(String(format: "%.1f", traffic.quota.monthlyLimitGB)) GB)"
                            ))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            Spacer()
                            Button(L10n.t("调整配额", "Edit Quota")) {
                                traffic.subTab = .rules
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(TrafficPalette.download)
                        }
                    }
                } else {
                    Button {
                        traffic.subTab = .rules
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 12))
                            Text(L10n.t("设置每月上限，就能看到「还剩多少」", "Set a monthly quota to track remaining allowance"))
                                .font(.system(size: 12.5))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(TrafficPalette.download)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 14) {
                    Text(L10n.t(
                        "本月第 \(traffic.monthSummary.dayOfMonth) / \(traffic.monthSummary.daysInMonth) 天",
                        "Day \(traffic.monthSummary.dayOfMonth) / \(traffic.monthSummary.daysInMonth)"
                    ))
                    Text("·")
                    Label(
                        L10n.t(
                            "预计月底将达 \(TrafficFormatter.bytes(traffic.monthSummary.projectedMonthBytes))",
                            "Projected month-end: \(TrafficFormatter.bytes(traffic.monthSummary.projectedMonthBytes))"
                        ),
                        systemImage: "clock"
                    )
                    Spacer()
                    Text(L10n.t(
                        "今日 \(TrafficFormatter.bytes(traffic.monthSummary.todayBytes))",
                        "Today \(TrafficFormatter.bytes(traffic.monthSummary.todayBytes))"
                    ))
                    .monospacedDigit()
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            .padding(18)
            .awakeCardSurface(cornerRadius: 16, style: cardStyle)

            // Last 7 Days Card
            VStack(alignment: .leading, spacing: 10) {
                let weekTotal = traffic.last7Days.reduce(Int64(0)) { $0 + $1.totalBytes }
                let dailyAvg = weekTotal / Int64(max(1, traffic.last7Days.count))

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("近 7 天", "Last 7 Days"))
                        .font(.system(size: 14, weight: .semibold))
                    Text(L10n.t(
                        "日均 \(TrafficFormatter.bytes(dailyAvg)) · 7 天合计 \(TrafficFormatter.bytes(weekTotal))",
                        "Daily avg \(TrafficFormatter.bytes(dailyAvg)) · 7-day total \(TrafficFormatter.bytes(weekTotal))"
                    ))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }

                Chart(traffic.last7Days) { day in
                    AreaMark(
                        x: .value("Day", day.id),
                        y: .value("Bytes", Double(day.totalBytes))
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [TrafficPalette.download.opacity(0.24), TrafficPalette.download.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Day", day.id),
                        y: .value("Bytes", Double(day.totalBytes))
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(TrafficPalette.download)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 92)

                HStack(spacing: 4) {
                    ForEach(Array(traffic.last7Days.enumerated()), id: \.element.id) { idx, day in
                        let isToday = idx == traffic.last7Days.count - 1
                        VStack(spacing: 3) {
                            Text(day.label)
                                .font(.system(size: 11, weight: isToday ? .semibold : .regular))
                                .foregroundStyle(isToday ? .primary : .secondary)
                            Text(TrafficFormatter.compactBytes(day.totalBytes))
                                .font(.system(size: 12, weight: isToday ? .bold : .medium, design: .rounded))
                                .foregroundStyle(isToday ? .primary : .secondary)
                                .monospacedDigit()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(18)
            .awakeCardSurface(cornerRadius: 16, style: cardStyle)

            // Top Apps This Month Card
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.t("本月流量最高的应用", "Top Apps This Month"))
                            .font(.system(size: 14, weight: .semibold))
                        Text(L10n.t(
                            "按总流量排序。已排除代理和 VPN —— 它们的流量算在使用它们的 App 名下。",
                            "Sorted by total traffic. Proxies & VPNs are excluded — their traffic is attributed to the originating apps."
                        ))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L10n.t("查看全部", "View All")) {
                        traffic.selectedAnalysisAppID = nil
                        traffic.analysisDimension = .apps
                        traffic.analysisRange = .thisMonth
                        traffic.subTab = .analysis
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(TrafficPalette.download)
                }

                if traffic.topMonthApps.isEmpty {
                    Text(L10n.t("正在积累本月流量数据，稍等几秒即会出现应用排行。", "Collecting traffic samples — top apps will appear in a few seconds."))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .center)
                } else {
                    let columns = [GridItem(.adaptive(minimum: 220, maximum: 340), spacing: 10)]
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(traffic.topMonthApps.prefix(9)) { app in
                            Button {
                                traffic.drillIntoApp(app.appID)
                            } label: {
                                HStack(spacing: 10) {
                                    TrafficAppIconView(bundlePath: app.bundlePath, appID: app.appID, size: 30)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(app.appName)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        let pctText = app.share >= 0.01
                                            ? String(format: "%.0f%%", app.share * 100)
                                            : String(format: "%.1f%%", app.share * 100)
                                        Text("\(TrafficFormatter.bytes(app.totalBytes)) · \(pctText)")
                                            .font(.system(size: 11.5, design: .rounded))
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                    Spacer(minLength: 4)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(18)
            .awakeCardSurface(cornerRadius: 16, style: cardStyle)
        }
    }

    // MARK: - Sub-Tab 2: Analysis (分析)

    private var analysisTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Filter & Control Strip
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    TrafficPillSegment(
                        items: TrafficAnalysisDimension.allCases.map { ($0.title, $0) },
                        selection: $traffic.analysisDimension
                    )
                    Spacer()

                    TrafficPillSegment(
                        items: TrafficChartMode.allCases.map { ($0.title, $0) },
                        selection: $traffic.analysisChartMode
                    )

                    // Network Filter Dropdown
                    Menu {
                        Button {
                            traffic.selectedNetworkID = nil
                        } label: {
                            if traffic.selectedNetworkID == nil {
                                Label(L10n.t("全部网络", "All Networks"), systemImage: "checkmark")
                            } else {
                                Text(L10n.t("全部网络", "All Networks"))
                            }
                        }
                        if !traffic.knownNetworks.isEmpty {
                            Divider()
                            ForEach(traffic.knownNetworks) { net in
                                Button {
                                    traffic.selectedNetworkID = net.id
                                } label: {
                                    if traffic.selectedNetworkID == net.id {
                                        Label(net.name, systemImage: "checkmark")
                                    } else {
                                        Text(net.name)
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "wifi")
                                .font(.system(size: 11))
                            Text(selectedNetworkLabel)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    // Export Dropdown
                    Menu {
                        Button(L10n.t("导出 CSV 表格…", "Export CSV…")) {
                            traffic.exportData(format: .csv)
                        }
                        Button(L10n.t("导出 JSON 数据…", "Export JSON…")) {
                            traffic.exportData(format: .json)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 11))
                            Text(L10n.t("导出", "Export"))
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                // Time range pills
                HStack(spacing: 4) {
                    ForEach(TrafficTimeRange.allCases) { r in
                        let selected = traffic.analysisRange == r
                        Button {
                            traffic.analysisRange = r
                        } label: {
                            Text(r.title)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? .white : .primary.opacity(0.75))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4.5)
                                .background(
                                    selected ? TrafficPalette.download : Color.primary.opacity(0.05),
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
            }
            .padding(14)
            .awakeCardSurface(cornerRadius: 15, style: cardStyle)

            if traffic.analysisDimension == .apps, let appID = traffic.selectedAnalysisAppID {
                appDetailAnalysisSection(appID: appID)
            } else if traffic.analysisDimension == .apps {
                allAppsAnalysisSection
            } else {
                hostsAnalysisSection(title: L10n.t("全部网站与服务", "All Sites & Services"))
            }
        }
    }

    private var selectedNetworkLabel: String {
        guard let id = traffic.selectedNetworkID else {
            return L10n.t("全部网络", "All Networks")
        }
        return traffic.knownNetworks.first(where: { $0.id == id })?.name ?? id
    }

    private var allAppsAnalysisSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            analysisChartCard(
                title: traffic.analysisChartMode == .curve
                    ? L10n.t("流量时间轴", "Traffic Timeline")
                    : L10n.t("近 7 天分时热力图", "7-Day Hourly Heatmap")
            )

            // Searchable App List
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L10n.t("应用流量明细", "App Usage Breakdown"))
                        .font(.system(size: 13.5, weight: .semibold))
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField(L10n.t("搜索应用", "Search apps"), text: $ui.searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .frame(width: 150)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                let filtered = traffic.analysisApps.filter { app in
                    ui.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty
                        || app.appName.localizedCaseInsensitiveContains(ui.searchQuery)
                        || app.appID.localizedCaseInsensitiveContains(ui.searchQuery)
                }

                if filtered.isEmpty {
                    Text(L10n.t("所选时段暂无应用流量记录", "No traffic recorded for this range"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 70, alignment: .center)
                } else {
                    // Column headers
                    HStack {
                        Text(L10n.t("应用", "App")).frame(maxWidth: .infinity, alignment: .leading)
                        Text("↓ " + L10n.t("下载", "Down")).frame(width: 86, alignment: .trailing)
                        Text("↑ " + L10n.t("上传", "Up")).frame(width: 86, alignment: .trailing)
                        Text(L10n.t("总计", "Total")).frame(width: 90, alignment: .trailing)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)

                    Divider().opacity(0.4)

                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { app in
                            Button {
                                traffic.selectedAnalysisAppID = app.appID
                            } label: {
                                HStack(spacing: 8) {
                                    TrafficAppIconView(bundlePath: app.bundlePath, appID: app.appID, size: 22)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(app.appName)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        GeometryReader { geo in
                                            RoundedRectangle(cornerRadius: 2)
                                                .fill(TrafficPalette.download.opacity(0.35))
                                                .frame(width: max(2, geo.size.width * min(1, app.share)), height: 3)
                                        }
                                        .frame(height: 3)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Text(TrafficFormatter.bytes(app.rxBytes))
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(TrafficPalette.download)
                                        .monospacedDigit()
                                        .frame(width: 86, alignment: .trailing)

                                    Text(TrafficFormatter.bytes(app.txBytes))
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(TrafficPalette.upload)
                                        .monospacedDigit()
                                        .frame(width: 86, alignment: .trailing)

                                    HStack(spacing: 4) {
                                        Text(TrafficFormatter.bytes(app.totalBytes))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.primary)
                                            .monospacedDigit()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(.secondary.opacity(0.7))
                                    }
                                    .frame(width: 90, alignment: .trailing)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
            .awakeCardSurface(cornerRadius: 15, style: cardStyle)
        }
    }

    private func appDetailAnalysisSection(appID: String) -> some View {
        let meta = traffic.topMonthApps.first(where: { $0.appID == appID })
            ?? traffic.recent7DayApps.first(where: { $0.appID == appID })
        let app = traffic.analysisApps.first(where: { $0.appID == appID })
            ?? TrafficAppUsage(
                appID: appID,
                appName: meta?.appName ?? traffic.activeAppName(for: appID),
                bundlePath: meta?.bundlePath ?? "",
                rxBytes: 0, txBytes: 0, lanRxBytes: 0, lanTxBytes: 0,
                isProxy: meta?.isProxy ?? false,
                share: 0
            )

        return VStack(alignment: .leading, spacing: 12) {
            // Breadcrumb & App Header
            HStack(spacing: 10) {
                Button {
                    traffic.selectedAnalysisAppID = nil
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L10n.t("全部应用", "All Apps"))
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                TrafficAppIconView(bundlePath: app.bundlePath, appID: app.appID, size: 24)
                Text(app.appName)
                    .font(.system(size: 16, weight: .bold))

                Spacer()

                Button {
                    ui.draftRuleApp = app
                    ui.draftRulePeriod = .daily
                    ui.draftRuleLimitText = "2.0"
                    presentQuota()
                } label: {
                    Label(L10n.t("设配额", "Set Quota"), systemImage: "gauge.with.dots.needle.33percent")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    traffic.inspectAppRealtime(app.appID)
                } label: {
                    HStack(spacing: 3) {
                        Text(L10n.t("查看实时", "Live View"))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(TrafficPalette.download)
                }
                .buttonStyle(.plain)
            }

            // 3 KPI Cards
            HStack(spacing: 12) {
                kpiCard(title: "↓ " + L10n.t("下载", "Download"), value: TrafficFormatter.bytes(app.rxBytes), tint: TrafficPalette.download)
                kpiCard(title: "↑ " + L10n.t("上传", "Upload"), value: TrafficFormatter.bytes(app.txBytes), tint: TrafficPalette.upload)
                kpiCard(title: L10n.t("总计", "Total"), value: TrafficFormatter.bytes(app.totalBytes), tint: .primary)
            }

            analysisChartCard(
                title: traffic.analysisChartMode == .curve
                    ? L10n.t("流量时间轴", "Traffic Timeline")
                    : L10n.t("近 7 天分时热力图", "7-Day Hourly Heatmap")
            )

            hostsAnalysisSection(title: L10n.t("网络活动", "Network Activity"))

            // Processes & Local LAN breakdown
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("该应用的进程与本地流量", "App Processes & Local Traffic"))
                    .font(.system(size: 13.5, weight: .semibold))

                let matchingProcs = traffic.activeProcesses.filter { $0.appID == app.appID }
                HStack {
                    Text(app.appName)
                        .font(.system(size: 12.5, weight: .medium))
                    if !matchingProcs.isEmpty {
                        Text(L10n.t("\(matchingProcs.count) 个活跃进程", "\(matchingProcs.count) active"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                    Spacer()
                    Text(TrafficFormatter.bytes(app.rxBytes))
                        .foregroundStyle(TrafficPalette.download)
                        .frame(width: 84, alignment: .trailing)
                    Text(TrafficFormatter.bytes(app.txBytes))
                        .foregroundStyle(TrafficPalette.upload)
                        .frame(width: 84, alignment: .trailing)
                    Text(TrafficFormatter.bytes(app.totalBytes))
                        .fontWeight(.semibold)
                        .frame(width: 86, alignment: .trailing)
                }
                .font(.system(size: 12, design: .rounded))
                .monospacedDigit()

                Divider().opacity(0.35)

                HStack {
                    Label(L10n.t("本机 / 局域网流量（不出网）", "Local / LAN Traffic (Excluded)"), systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(TrafficFormatter.bytes(app.lanRxBytes))
                        .foregroundStyle(.secondary)
                        .frame(width: 84, alignment: .trailing)
                    Text(TrafficFormatter.bytes(app.lanTxBytes))
                        .foregroundStyle(.secondary)
                        .frame(width: 84, alignment: .trailing)
                    Text(TrafficFormatter.bytes(app.lanTotalBytes))
                        .foregroundStyle(.secondary)
                        .frame(width: 86, alignment: .trailing)
                }
                .font(.system(size: 12, design: .rounded))
                .monospacedDigit()
            }
            .padding(16)
            .awakeCardSurface(cornerRadius: 15, style: cardStyle)
        }
    }

    private func kpiCard(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .awakeCardSurface(cornerRadius: 14, style: cardStyle)
    }

    private func analysisChartCard(title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                    if traffic.analysisChartMode == .curve {
                        Text(L10n.t("蓝线为下载，橙线为上传 · ▲ 为告警标记", "Blue = Download, Amber = Upload · ▲ = Alert marker"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else if let hovered = ui.hoveredHeatmapCell {
                        Text("\(hovered.dayLabel) \(String(format: "%02d:00", hovered.hour)) · \(TrafficFormatter.bytes(hovered.totalBytes))")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(TrafficPalette.download)
                            .monospacedDigit()
                    } else {
                        Text(L10n.t("悬停任意色块查看该小时总流量", "Hover any cell to inspect hourly traffic"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            if traffic.analysisChartMode == .curve {
                if traffic.analysisTimeline.isEmpty {
                    Text(L10n.t("暂无历史时间轴数据", "No timeline data yet"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
                } else {
                    Chart(traffic.analysisTimeline) { pt in
                        AreaMark(
                            x: .value("Time", pt.id),
                            y: .value("Download", Double(pt.rxBytes))
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [TrafficPalette.download.opacity(0.24), TrafficPalette.download.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Time", pt.id),
                            y: .value("Download", Double(pt.rxBytes))
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(TrafficPalette.download)
                        .lineStyle(StrokeStyle(lineWidth: 1.8))

                        LineMark(
                            x: .value("Time", pt.id),
                            y: .value("Upload", Double(pt.txBytes))
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(TrafficPalette.upload)
                        .lineStyle(StrokeStyle(lineWidth: 1.4))

                        if pt.hasAlert {
                            PointMark(
                                x: .value("Time", pt.id),
                                y: .value("Alert", Double(max(pt.rxBytes, pt.txBytes)))
                            )
                            .symbol(.triangle)
                            .foregroundStyle(TrafficPalette.alertRed)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                            AxisGridLine().foregroundStyle(Color.primary.opacity(0.06))
                            AxisValueLabel {
                                if let d = value.as(Double.self) {
                                    Text(TrafficFormatter.compactBytes(Int64(max(0, d))))
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .frame(height: 175)
                }
            } else {
                heatmapGridView
            }
        }
        .padding(16)
        .awakeCardSurface(cornerRadius: 15, style: cardStyle)
    }

    private var heatmapGridView: some View {
        let groupedByDay = Dictionary(grouping: traffic.analysisHeatmap, by: \.dayIndex)
        return VStack(alignment: .leading, spacing: 4) {
            // Hour header ticks
            HStack(spacing: 3) {
                Text("").frame(width: 44)
                ForEach(0..<24, id: \.self) { hr in
                    Text(hr % 3 == 0 ? String(format: "%02d", hr) : "")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<7, id: \.self) { dayIdx in
                let rowCells = (groupedByDay[dayIdx] ?? []).sorted { $0.hour < $1.hour }
                HStack(spacing: 3) {
                    Text(rowCells.first?.dayLabel ?? "")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .leading)
                    ForEach(rowCells) { cell in
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .fill(
                                cell.totalBytes == 0
                                    ? Color.primary.opacity(0.05)
                                    : TrafficPalette.download.opacity(0.18 + cell.intensity * 0.80)
                            )
                            .frame(height: 18)
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                    .strokeBorder(
                                        ui.hoveredHeatmapCell?.id == cell.id ? Color.primary.opacity(0.6) : Color.clear,
                                        lineWidth: 1
                                    )
                            )
                            .onHover { inside in
                                if inside {
                                    ui.hoveredHeatmapCell = cell
                                } else if ui.hoveredHeatmapCell?.id == cell.id {
                                    ui.hoveredHeatmapCell = nil
                                }
                            }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func hostsAnalysisSection(title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(L10n.t(
                        "按总流量从高到低，点击条目展开主机/IP 明细（纯用户态下基于远端 IP 与反向 DNS 识别）",
                        "Sorted by total traffic. Click a row to expand hosts/IPs (resolved via remote IP & reverse DNS in user-space mode)."
                    ))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }

            if traffic.analysisHosts.isEmpty {
                Text(L10n.t("所选时段暂无可识别的远端连接明细", "No remote host activity recorded in this range"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .center)
            } else {
                HStack {
                    Text(L10n.t("网站 / 服务", "Site / Service")).frame(maxWidth: .infinity, alignment: .leading)
                    Text("↓ " + L10n.t("下载", "Down")).frame(width: 84, alignment: .trailing)
                    Text("↑ " + L10n.t("上传", "Up")).frame(width: 84, alignment: .trailing)
                    Text(L10n.t("总计", "Total")).frame(width: 86, alignment: .trailing)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)

                Divider().opacity(0.4)

                VStack(spacing: 3) {
                    ForEach(traffic.analysisHosts) { group in
                        let isExpanded = ui.expandedDomains.contains(group.domain)
                        VStack(alignment: .leading, spacing: 4) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.14)) {
                                    if isExpanded {
                                        ui.expandedDomains.remove(group.domain)
                                    } else {
                                        ui.expandedDomains.insert(group.domain)
                                    }
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 12)
                                    Image(systemName: "globe")
                                        .font(.system(size: 12))
                                        .foregroundStyle(TrafficPalette.download.opacity(0.85))
                                    Text(group.domain)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if group.hosts.count > 1 {
                                        Text("\(group.hosts.count)")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.primary.opacity(0.06), in: Capsule())
                                    }
                                    Spacer()
                                    Text(TrafficFormatter.bytes(group.rxBytes))
                                        .foregroundStyle(TrafficPalette.download)
                                        .frame(width: 84, alignment: .trailing)
                                    Text(TrafficFormatter.bytes(group.txBytes))
                                        .foregroundStyle(TrafficPalette.upload)
                                        .frame(width: 84, alignment: .trailing)
                                    Text(TrafficFormatter.bytes(group.totalBytes))
                                        .fontWeight(.semibold)
                                        .foregroundStyle(.primary)
                                        .frame(width: 86, alignment: .trailing)
                                }
                                .font(.system(size: 12, design: .rounded))
                                .monospacedDigit()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if isExpanded {
                                ForEach(group.hosts.prefix(12)) { sub in
                                    HStack {
                                        Text(sub.host)
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .padding(.leading, 32)
                                        Spacer()
                                        Text(TrafficFormatter.bytes(sub.rxBytes))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 84, alignment: .trailing)
                                        Text(TrafficFormatter.bytes(sub.txBytes))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 84, alignment: .trailing)
                                        Text(TrafficFormatter.bytes(sub.totalBytes))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 86, alignment: .trailing)
                                    }
                                    .font(.system(size: 11.5, design: .rounded))
                                    .monospacedDigit()
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .awakeCardSurface(cornerRadius: 15, style: cardStyle)
    }

    // MARK: - Sub-Tab 3: Realtime (实时)

    private var realtimeTab: some View {
        let filteredSpeed = traffic.filteredLiveSpeed()
        let livePoints = traffic.realtimePoints()

        return VStack(alignment: .leading, spacing: 12) {
            // App filter bar
            HStack(spacing: 8) {
                Button {
                    traffic.realtimeFilterAppID = nil
                } label: {
                    Label(L10n.t("全部应用", "All Apps"), systemImage: "square.grid.2x2")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(traffic.realtimeFilterAppID == nil ? .white : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5.5)
                        .background(
                            traffic.realtimeFilterAppID == nil ? TrafficPalette.download : Color.primary.opacity(0.06),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)

                if let appID = traffic.realtimeFilterAppID {
                    HStack(spacing: 5) {
                        Text(traffic.activeAppName(for: appID))
                            .font(.system(size: 12, weight: .semibold))
                        Button {
                            traffic.realtimeFilterAppID = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background(TrafficPalette.download, in: Capsule())
                }
                Spacer()
            }

            // Live KPI Banner Card
            HStack(spacing: 22) {
                Label(
                    traffic.realtimeFilterAppID.map { traffic.activeAppName(for: $0) } ?? L10n.t("全部应用", "All Apps"),
                    systemImage: "waveform.path.ecg"
                )
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)

                VStack(alignment: .leading, spacing: 2) {
                    Text("↓ " + L10n.t("下载", "Download")).font(.system(size: 11)).foregroundStyle(.secondary)
                    Text(TrafficFormatter.speed(filteredSpeed.down))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(TrafficPalette.download)
                        .monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("↑ " + L10n.t("上传", "Upload")).font(.system(size: 11)).foregroundStyle(.secondary)
                    Text(TrafficFormatter.speed(filteredSpeed.up))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(TrafficPalette.upload)
                        .monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("总计", "Total")).font(.system(size: 11)).foregroundStyle(.secondary)
                    Text(TrafficFormatter.speed(filteredSpeed.down + filteredSpeed.up))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(L10n.t("局域网（不计入）", "LAN (Excluded)"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("↓ \(TrafficFormatter.speed(traffic.liveLanDownloadBps))  ↑ \(TrafficFormatter.speed(traffic.liveLanUploadBps))")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .awakeCardSurface(cornerRadius: 15, style: cardStyle)

            // Rolling Realtime Chart Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(realtimeWindowHeaderTitle)
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(L10n.t("实时速率滚动显示 · 点击下方应用可单独查看", "Live rolling throughput · click any process below to isolate"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    TrafficPillSegment(
                        items: TrafficRealtimeWindow.allCases.map { ($0.title, $0) },
                        selection: $traffic.realtimeWindow
                    )
                }

                Chart(livePoints) { pt in
                    AreaMark(
                        x: .value("Time", pt.id),
                        y: .value("Down", pt.downBps)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [TrafficPalette.download.opacity(0.24), TrafficPalette.download.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Time", pt.id),
                        y: .value("Down", pt.downBps)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(TrafficPalette.download)
                    .lineStyle(StrokeStyle(lineWidth: 2))

                    AreaMark(
                        x: .value("Time", pt.id),
                        y: .value("Up", pt.upBps)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [TrafficPalette.upload.opacity(0.18), TrafficPalette.upload.opacity(0.01)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Time", pt.id),
                        y: .value("Up", pt.upBps)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(TrafficPalette.upload)
                    .lineStyle(StrokeStyle(lineWidth: 1.6))
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { val in
                        AxisGridLine().foregroundStyle(Color.primary.opacity(0.06))
                        AxisValueLabel {
                            if let bps = val.as(Double.self) {
                                Text(TrafficFormatter.speed(max(0, bps)))
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(height: 190)
            }
            .padding(16)
            .awakeCardSurface(cornerRadius: 15, style: cardStyle)

            // Active Processes List Card
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("活跃进程", "Active Processes"))
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(L10n.t("当前采样帧，按总速率排序。", "Current 1s sample frame, sorted by total throughput."))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                if traffic.activeProcesses.isEmpty {
                    Text(L10n.t("当前无活跃网络传输", "No active network transfers right now"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 60, alignment: .center)
                } else {
                    VStack(spacing: 4) {
                        ForEach(traffic.activeProcesses.prefix(20)) { proc in
                            let isSelected = traffic.realtimeFilterAppID == proc.appID
                            Button {
                                if !proc.isProxy {
                                    traffic.realtimeFilterAppID = isSelected ? nil : proc.appID
                                }
                            } label: {
                                HStack(spacing: 9) {
                                    TrafficAppIconView(bundlePath: proc.bundlePath, appID: proc.appID, size: 20)

                                    Text(proc.appName)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(proc.isProxy ? .secondary : .primary)
                                        .lineLimit(1)

                                    if proc.processName != proc.appName {
                                        Text("· \(proc.processName)")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    if proc.isLocalOnly {
                                        badgePill(L10n.t("本地", "Local"), color: TrafficPalette.download)
                                    } else if proc.isProxy {
                                        badgePill(L10n.t("代理 · 未计入", "Proxy · Excluded"), color: .secondary)
                                    } else if proc.usesProxy {
                                        badgePill(L10n.t("经代理", "Proxied"), color: .purple)
                                    }

                                    Spacer()

                                    HStack(spacing: 12) {
                                        Text("↑ " + TrafficFormatter.speed(proc.displayTxBps))
                                            .foregroundStyle(proc.isProxy ? .secondary : TrafficPalette.upload)
                                            .frame(width: 92, alignment: .trailing)
                                        Text("↓ " + TrafficFormatter.speed(proc.displayRxBps))
                                            .foregroundStyle(proc.isProxy ? .secondary : TrafficPalette.download)
                                            .frame(width: 92, alignment: .trailing)
                                    }
                                    .font(.system(size: 12, design: .monospaced))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6.5)
                                .background(
                                    isSelected ? TrafficPalette.download.opacity(0.12) : Color.primary.opacity(0.025),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
            .awakeCardSurface(cornerRadius: 15, style: cardStyle)
        }
    }

    private var realtimeWindowHeaderTitle: String {
        switch traffic.realtimeWindow {
        case .sixtySeconds: return L10n.t("最近 60 秒", "Last 60 Seconds")
        case .fiveMinutes: return L10n.t("最近 5 分钟", "Last 5 Minutes")
        case .fifteenMinutes: return L10n.t("最近 15 分钟", "Last 15 Minutes")
        }
    }

    private func badgePill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.13), in: Capsule())
    }

    // MARK: - Sub-Tab 4: Rules & Quotas (规则)

    private var rulesTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Active Rules & "+ 新建规则" Card
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 15))
                        .foregroundStyle(TrafficPalette.download)
                    Text(L10n.t(
                        "生效中的规则：\(traffic.rules.filter(\.enabled).count) 条",
                        "Active Rules: \(traffic.rules.filter(\.enabled).count)"
                    ))
                    .font(.system(size: 14, weight: .semibold))

                    Spacer()

                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(TrafficPalette.okGreen)
                        Text(L10n.t("监控与配额告警可用", "Quota & Alerts Ready"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    // "+ 新建规则" cascading app menu (matching Screenshot 5!)
                    Menu {
                        let candidates = traffic.recent7DayApps.isEmpty ? traffic.topMonthApps : traffic.recent7DayApps
                        if candidates.isEmpty {
                            Text(L10n.t("暂无最近 7 天联网的 App", "No recent networked apps yet"))
                        } else {
                            Section(L10n.t("最近 7 天联网的 App", "Apps Active in Last 7 Days")) {
                                ForEach(candidates.prefix(20)) { app in
                                    Menu(app.appName) {
                                        Button {
                                            ui.draftRuleApp = app
                                            ui.draftRulePeriod = .daily
                                            ui.draftRuleLimitText = "2.0"
                                            presentQuota()
                                        } label: {
                                            Label(L10n.t("设配额提醒…", "Set Quota Alert…"), systemImage: "gauge.with.dots.needle.33percent")
                                        }
                                        Divider()
                                        Button {
                                            _ = traffic.addRule(TrafficRule(appID: app.appID, appName: app.appName, bundlePath: app.bundlePath, kind: .blockApp))
                                        } label: {
                                            Label(L10n.t("断网…（需系统扩展）", "Block Network… (Extension)"), systemImage: "wifi.slash")
                                        }
                                        Button {
                                            _ = traffic.addRule(TrafficRule(appID: app.appID, appName: app.appName, bundlePath: app.bundlePath, kind: .throttleApp))
                                        } label: {
                                            Label(L10n.t("限速…（需系统扩展）", "Throttle Speed… (Extension)"), systemImage: "speedometer")
                                        }
                                        Button {
                                            _ = traffic.addRule(TrafficRule(appID: app.appID, appName: app.appName, bundlePath: app.bundlePath, kind: .blockDomain))
                                        } label: {
                                            Label(L10n.t("屏蔽它访问的网站…（需系统扩展）", "Block Website… (Extension)"), systemImage: "hand.raised")
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                            Text(L10n.t("新建规则", "New Rule"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(TrafficPalette.download, in: Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                Text(L10n.t("所有规则只保存在这台 Mac 上。", "All rules are stored locally on this Mac."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                Divider().opacity(0.4)

                if traffic.rules.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.t("尚无单 App 规则", "No Per-App Rules Yet"))
                            .font(.system(size: 13, weight: .semibold))
                        Text(L10n.t("点击右上角「新建规则」为单个 App 设置日/周/月流量配额提醒。", "Click \"New Rule\" above to set a daily/weekly/monthly quota alert for any app."))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } else {
                    VStack(spacing: 8) {
                        ForEach(traffic.rules) { rule in
                            let used = traffic.usageBytes(for: rule)
                            let limitBytes = max(1, TrafficFormatter.quotaBytes(rule.limitGB))
                            let pct = min(1.0, Double(used) / Double(limitBytes))
                            HStack(spacing: 10) {
                                TrafficAppIconView(bundlePath: rule.bundlePath, appID: rule.appID, size: 26)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(rule.appName)
                                            .font(.system(size: 13, weight: .semibold))
                                        badgePill("\(rule.period.title) · \(String(format: "%.2g GB", rule.limitGB))", color: TrafficPalette.download)
                                    }
                                    ProgressView(value: pct)
                                        .tint(pct >= 1.0 ? TrafficPalette.alertRed : TrafficPalette.download)
                                    Text(L10n.t(
                                        "已用 \(TrafficFormatter.bytes(used)) / \(TrafficFormatter.bytes(limitBytes))（\(Int((pct * 100).rounded()))%）",
                                        "Used \(TrafficFormatter.bytes(used)) / \(TrafficFormatter.bytes(limitBytes)) (\(Int((pct * 100).rounded()))%)"
                                    ))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { rule.enabled },
                                    set: { _ in traffic.toggleRule(id: rule.id) }
                                ))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)

                                Button {
                                    traffic.deleteRule(id: rule.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(10)
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                    }
                }
            }
            .padding(16)
            .awakeCardSurface(cornerRadius: 16, style: cardStyle)

            // Global Quotas & Abnormal Upload (2-column layout)
            HStack(alignment: .top, spacing: 14) {
                // Global Quotas
                VStack(alignment: .leading, spacing: 11) {
                    Text(L10n.t("全局配额与预警阈值", "Global Quotas & Threshold"))
                        .font(.system(size: 14, weight: .semibold))

                    quotaLimitRow(
                        title: L10n.t("月度上限", "Monthly Limit"),
                        enabled: $traffic.quota.monthlyEnabled,
                        limitGB: $traffic.quota.monthlyLimitGB
                    )
                    quotaLimitRow(
                        title: L10n.t("每周上限", "Weekly Limit"),
                        enabled: $traffic.quota.weeklyEnabled,
                        limitGB: $traffic.quota.weeklyLimitGB
                    )
                    quotaLimitRow(
                        title: L10n.t("每日上限", "Daily Limit"),
                        enabled: $traffic.quota.dailyEnabled,
                        limitGB: $traffic.quota.dailyLimitGB
                    )

                    Divider().opacity(0.4)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(L10n.t("预警阈值", "Alert Threshold"))
                                .font(.system(size: 12.5))
                            Spacer()
                            Text("\(Int(traffic.quota.alertThresholdPercent.rounded()))%")
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(TrafficPalette.download)
                                .monospacedDigit()
                        }
                        Slider(value: $traffic.quota.alertThresholdPercent, in: 50...100, step: 5)
                            .tint(TrafficPalette.download)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .awakeCardSurface(cornerRadius: 16, style: cardStyle)

                // Abnormal Upload & Per-Network Quotas
                VStack(alignment: .leading, spacing: 11) {
                    HStack {
                        Text(L10n.t("异常上传告警", "Abnormal Upload Alert"))
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Toggle("", isOn: $traffic.quota.abnormalUploadEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    Text(L10n.t(
                        "当持续上传速率超过设定阈值时发送系统通知，帮助及时发现后台异常偷跑上传。",
                        "Sends a notification when sustained upload speed exceeds your threshold."
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                    if traffic.quota.abnormalUploadEnabled {
                        HStack {
                            Text(L10n.t("触发速率", "Threshold"))
                                .font(.system(size: 12))
                            Spacer()
                            Stepper(
                                value: $traffic.quota.abnormalUploadMBps,
                                in: 0.5...100,
                                step: 0.5
                            ) {
                                Text(String(format: "%.1f MB/s", traffic.quota.abnormalUploadMBps))
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                            }
                        }

                        HStack {
                            Text(L10n.t("持续时长", "Duration"))
                                .font(.system(size: 12))
                            Spacer()
                            Stepper(
                                value: $traffic.quota.abnormalUploadSeconds,
                                in: 3...120,
                                step: 5
                            ) {
                                Text(L10n.t("\(traffic.quota.abnormalUploadSeconds) 秒", "\(traffic.quota.abnormalUploadSeconds)s"))
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                            }
                        }
                    }

                    Divider().opacity(0.4)

                    // Per-network limits
                    Text(L10n.t("按网络月度上限", "Per-Network Monthly Limits"))
                        .font(.system(size: 13, weight: .semibold))

                    if traffic.knownNetworks.isEmpty {
                        Text(L10n.t("检测到网络后可在此单独设定上限（如手机热点）", "Detected networks will appear here for custom limits."))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(traffic.knownNetworks.prefix(4)) { net in
                            let currentLimit = traffic.quota.networkLimitsGB[net.id] ?? 0
                            HStack(spacing: 8) {
                                Image(systemName: net.kind.symbol)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(TrafficPalette.download)
                                if ui.renamingNetworkID == net.id {
                                    TextField("", text: $ui.renameNetworkDraft, onCommit: {
                                        traffic.renameNetwork(id: net.id, newName: ui.renameNetworkDraft)
                                        ui.renamingNetworkID = nil
                                    })
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11.5))
                                } else {
                                    Text(net.name)
                                        .font(.system(size: 12, weight: .medium))
                                        .lineLimit(1)
                                    Button {
                                        ui.renamingNetworkID = net.id
                                        ui.renameNetworkDraft = net.name
                                    } label: {
                                        Image(systemName: "pencil")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Spacer()
                                Stepper(
                                    value: Binding(
                                        get: { currentLimit },
                                        set: { val in
                                            if val <= 0 {
                                                traffic.quota.networkLimitsGB.removeValue(forKey: net.id)
                                            } else {
                                                traffic.quota.networkLimitsGB[net.id] = val
                                            }
                                        }
                                    ),
                                    in: 0...500,
                                    step: 5
                                ) {
                                    Text(currentLimit > 0 ? String(format: "%.0f GB", currentLimit) : L10n.t("不限", "Unlimited"))
                                        .font(.system(size: 11.5, design: .rounded))
                                        .foregroundStyle(currentLimit > 0 ? .primary : .secondary)
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .awakeCardSurface(cornerRadius: 16, style: cardStyle)
            }

            // Route 3 Decoupled Engine & Auto-Execution Architecture Card
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(TrafficPalette.download)
                    Text(L10n.t("自动执行与管控引擎（路线 3 解耦架构）", "Auto-Execution & Control Engine (Decoupled Architecture)"))
                        .font(.system(size: 13.5, weight: .semibold))
                    Spacer()
                    badgePill(traffic.controlEngine.engineTitle, color: TrafficPalette.okGreen)
                }

                Text(L10n.t(
                    "当前默认运行在零权限用户态模式（无需关闭 SIP / AMFI，开箱即用）：已完整启用实时监控、历史热力图、代理去重、配额提醒与异常上传告警。代码层已预留 TrafficControlEngine 协议接口，后续接入已签名的 Network Extension 系统扩展插件后，即可无缝解锁单 App 断网、上下行限速、屏蔽指定网站与超额自动限速/断网。",
                    "Running in zero-privilege user-space mode (no SIP/AMFI changes needed): live monitoring, history heatmaps, proxy deduplication, quota & upload alerts are fully active. The decoupled TrafficControlEngine interface is ready for a signed Network Extension plugin to unlock per-app blocking, throttling, website blocking, and auto-enforcement."
                ))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                Divider().opacity(0.35)

                HStack {
                    Text(L10n.t("本地数据库：~/Library/Application Support/Skylight/traffic.sqlite", "Local DB: ~/Library/Application Support/Skylight/traffic.sqlite"))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(role: .destructive) {
                        AuxiliaryWindows.shared.present(.clear, title: L10n.t("清空所有流量历史？", "Clear all traffic history?")) {
                            VStack(alignment: .leading, spacing: 18) {
                                Text(L10n.t("将删除本地流量记录与告警，已设置的配额规则会保留。此操作无法撤销。", "Delete local traffic records and alerts. Quota rules will be kept. This cannot be undone."))
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack {
                                    Spacer()
                                    Button(L10n.t("取消", "Cancel")) { AuxiliaryWindows.shared.close(.clear) }
                                        .keyboardShortcut(.cancelAction)
                                    Button(L10n.t("确认清空", "Clear"), role: .destructive) {
                                        traffic.clearAllHistory()
                                        AuxiliaryWindows.shared.close(.clear)
                                    }
                                }
                            }.padding(20).frame(width: 340)
                        }
                    } label: {
                        Text(L10n.t("清空历史记录", "Clear History"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(TrafficPalette.alertRed)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .awakeCardSurface(cornerRadius: 16, style: cardStyle)
        }
    }

    private func quotaLimitRow(title: String, enabled: Binding<Bool>, limitGB: Binding<Double>) -> some View {
        HStack(spacing: 10) {
            Toggle(title, isOn: enabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 12.5))
            Spacer()
            if enabled.wrappedValue {
                Stepper(value: limitGB, in: 1...2000, step: 5) {
                    Text(String(format: "%.0f GB", limitGB.wrappedValue))
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
            } else {
                Text(L10n.t("未启用", "Off"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Per-App Quota Sheet

private struct PerAppQuotaSheet: View {
    let app: TrafficAppUsage
    @Binding var period: TrafficQuotaPeriod
    @Binding var limitText: String
    private var validLimit: Bool {
        guard let gb = Double(limitText) else { return false }
        return gb >= 0.05 && TrafficFormatter.quotaBytes(gb) > 0
    }
    let onCancel: () -> Void
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                TrafficAppIconView(bundlePath: app.bundlePath, appID: app.appID, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("设置单 App 流量配额", "Per-App Traffic Quota"))
                        .font(.system(size: 15, weight: .semibold))
                    Text(app.appName)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            HStack {
                Text(L10n.t("周期", "Period"))
                    .font(.system(size: 13))
                Spacer()
                Picker("", selection: $period) {
                    ForEach(TrafficQuotaPeriod.allCases) { p in
                        Text(p.title).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
            }

            HStack {
                Text(L10n.t("配额上限 (GB)", "Limit (GB)"))
                    .font(.system(size: 13))
                Spacer()
                TextField("2.0", text: $limitText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .multilineTextAlignment(.trailing)
                Text("GB")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            if !validLimit {
                Text(L10n.t("请输入至少 0.05 GB 且可换算为字节的有效数值。", "Enter a valid limit of at least 0.05 GB within the byte range."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button(L10n.t("取消", "Cancel"), action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(L10n.t("保存规则", "Save Rule"), action: onSave)
                    .disabled(!validLimit)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .padding(20)
        .frame(width: 360)
    }
}

private struct TrafficAlertList: View {
    @ObservedObject var traffic: TrafficManager
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.t("流量告警记录", "Traffic Alerts"))
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Text("\(traffic.alerts.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Divider().opacity(0.4)
            if traffic.alerts.isEmpty {
                Text(L10n.t("暂无告警记录", "No alerts yet"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .center)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(traffic.alerts) { alert in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Image(systemName: alert.kind == "abnormal_upload" ? "arrow.up.circle.fill" : "exclamationmark.triangle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(alert.kind == "quota_exceeded" ? TrafficPalette.alertRed : TrafficPalette.warnAmber)
                                    Text(alert.title)
                                        .font(.system(size: 12, weight: .semibold))
                                    Spacer()
                                    Text(alert.timestamp, style: .time)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Text(alert.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(8)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .padding(14)
        .frame(width: 320)
    }

}
