import SwiftUI

struct NotchAirStatus: View {
    @ObservedObject var monitor: QuotaMonitor
    let title: String
    let color: Color
    let canSwitch: Bool
    let select: () -> Void

    var body: some View {
        if canSwitch {
            let count = monitor.activity?.tasks.count ?? 0
            let tint = count > 0 ? Color.mint : color
            Button(action: select) {
                HStack(spacing: 2) {
                    Text(count > 0 ? "AI · \(count)" : title)
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold))
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 5).padding(.vertical, 3)
                .background(tint.opacity(0.15), in: Capsule())
                .frame(minHeight: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L10n.t("\(title) · 点按或双指左滑查看 AI 额度和活动",
                         "\(title) · Click or swipe left to see AI quotas and activity"))
            .accessibilityLabel(L10n.t("AI 额度，\(count) 个任务", count == 1 ? "AI quota, 1 task" : "AI quota, \(count) tasks"))
        } else {
            Text(title)
                .font(.system(size: 9, weight: .semibold)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(color.opacity(0.15), in: Capsule())
        }
    }
}

struct NotchQuotaView: View {
    @ObservedObject var monitor: QuotaMonitor
    let geometry: NotchGeometry
    @ObservedObject var presentation: NotchPresentation
    let canOpenQuota: Bool

    @MainActor private final class Selection: ObservableObject {
        @Published var chosen: SliceID?
        @Published var taskPage = 0
    }

    @StateObject private var selection = Selection()
    private struct SliceID: Equatable {
        let target: QuotaTarget
        let group: Int
        let offset: Int
    }
    private struct Slice {
        let id: SliceID
        var provider: QuotaProvider { id.target.provider }
        let state: ProviderState
        var group: String?
        var windows: [QuotaWindow]
    }

    private var slices: [Slice] {
        let all = monitor.targets.map { target -> [Slice] in
            let state = monitor.states[target] ?? ProviderState()
            guard let data = state.snapshot, !data.groups.isEmpty else {
                return [Slice(id: SliceID(target: target, group: 0, offset: 0), state: state, windows: [])]
            }
            return data.groups.enumerated().flatMap { number, group in
                stride(from: 0, to: group.windows.count, by: 2).map { index in
                    Slice(id: SliceID(target: target, group: number, offset: index), state: state, group: group.name,
                          windows: Array(group.windows.dropFirst(index).prefix(2)))
                }
            }
        }
        // Visit each account once before cycling through its extra model limits.
        return all.compactMap(\.first) + all.flatMap { $0.dropFirst() }
    }

    var body: some View {
        let tasks = monitor.activity?.tasks ?? []
        let options = slices
        VStack(spacing: 0) {
            shoulders(tasks.count)
            VStack(alignment: .leading, spacing: 9) {
                if !options.isEmpty {
                    let index = options.firstIndex { $0.id == selection.chosen } ?? 0
                    quota(options[index], position: index, options: options)
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(L10n.t("AI 额度", "AI quota")).font(.headline)
                            Spacer()
                            openButton
                        }
                        Text(canOpenQuota ? L10n.t("在「额度」里连接订阅", "Connect a subscription in Quota")
                             : L10n.t("在设置中显示「额度」标签来连接订阅", "Show the Quota tab in Settings to connect"))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(height: 55)
                }
                Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
                if tasks.isEmpty {
                    Text(monitor.activityEnabled ? activityMessage(monitor.activity) :
                            L10n.t("本机任务显示已关闭", "Local activity is off"))
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                        .frame(height: 22)
                } else {
                    let page = selection.taskPage % ((tasks.count + 1) / 2)
                    VStack(spacing: 8) {
                        ForEach(tasks.dropFirst(page * 2).prefix(2)) { task in
                            QuotaTaskRow(task: task, number: (tasks.firstIndex(of: task) ?? 0) + 1,
                                         compact: true, visible: presentation.showReadings)
                                .frame(height: 34, alignment: .top)
                        }
                    }
                }
            }
            .padding(.horizontal, geometry.style == .liquid ? 32 : 27)
            .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white, Color.white.opacity(0.68))
        .shadow(color: Color.black.opacity(0.4), radius: 1, y: 1)
        .onChange(of: monitor.targets) { targets in
            if let chosen = selection.chosen, !targets.contains(chosen.target) { selection.chosen = nil }
        }
        .onChange(of: tasks.map(\.id)) { _ in selection.taskPage = 0 }
    }

    private func shoulders(_ count: Int) -> some View {
        HStack(spacing: 0) {
            Button { presentation.switchPage?(.air) } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left").font(.system(size: 9, weight: .bold))
                    Image(systemName: "wind")
                    Text(AppTab.air.title)
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(.white.opacity(0.09), in: Capsule())
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L10n.t("返回空气页，也可双指右滑", "Return to Air or swipe right"))
            .frame(maxWidth: .infinity)
            Color.clear.frame(width: geometry.cutout.width)
            Group {
                if count > 2 {
                    Button {
                        selection.taskPage = (selection.taskPage + 1) % ((count + 1) / 2)
                    } label: {
                        HStack(spacing: 4) {
                            Text(L10n.t("\(count) 个任务", "\(count) tasks"))
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        }
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(.mint.opacity(0.13), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("下一组任务", "Next tasks"))
                } else if count > 0 {
                    Text(L10n.t("\(count) 个任务", count == 1 ? "1 task" : "\(count) tasks"))
                } else {
                    Text(monitor.activityEnabled && monitor.activity == .ready([]) ? L10n.t("空闲", "Idle") : "AI")
                }
            }
            .foregroundStyle(count > 0 ? .mint : Color.white.opacity(0.62))
            .lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity)
        }
        .font(.system(size: 11, weight: .semibold))
        .padding(.horizontal, NotchGeometry.shoulder + 4)
        .frame(height: geometry.cutout.height)
    }

    @ViewBuilder private var openButton: some View {
        if canOpenQuota {
            Button { presentation.openQuota?() } label: {
                Image(systemName: "arrow.up.right.square").frame(width: 22, height: 21)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(L10n.t("打开额度窗口", "Open quota dashboard"))
            .accessibilityLabel(L10n.t("打开额度窗口", "Open quota dashboard"))
        }
    }

    private func quota(_ slice: Slice, position: Int, options: [Slice]) -> some View {
        let now = Date()
        let total = options.count
        let alias = monitor.alias(slice.id.target)
        let snapshot = slice.state.snapshot
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    selection.chosen = options[(position + 1) % total].id
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: slice.provider.symbol).foregroundStyle(slice.provider.tint)
                        Text(slice.provider.title).fontWeight(.semibold).lineLimit(1).layoutPriority(1)
                        if let alias {
                            Text(verbatim: alias).font(.callout.weight(.semibold)).lineLimit(1)
                                .truncationMode(.middle).layoutPriority(0.8)
                        }
                        if let label = slice.group ?? snapshot?.plan {
                            Text(verbatim: label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if total > 1 {
                            Text("\(position + 1)/\(total)").font(.system(size: 9, weight: .medium)).monospacedDigit()
                            Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
                        }
                    }
                    .frame(height: 21).contentShape(Rectangle())
                }
                .buttonStyle(.plain).allowsHitTesting(total > 1)
                .help(total > 1 ? L10n.t("切换账号、订阅或模型组", "Next account, subscription or model group") : slice.provider.title)
                Spacer(minLength: 0)
                if let last = slice.state.updatedAt {
                    Text(QuotaText.lastUpdate(last, now: now))
                        .font(.system(size: 10, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.secondary).lineLimit(1).fixedSize()
                        .help(L10n.t("上次成功更新", "Last successful update") + " · " + QuotaClock.absolute(last))
                }
                if let notice = slice.state.notice, now.timeIntervalSince(notice.measuredAt) < 600,
                   !notice.window.isDue(at: now) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                        .help(notice.text(at: now))
                }
                if slice.state.running {
                    Text(L10n.t("刷新中", "Refreshing")).font(.caption).foregroundStyle(.secondary)
                } else if snapshot?.isStale(at: now) == true {
                    Text(L10n.t("数据较旧", "Stale")).font(.caption).foregroundStyle(.orange)
                } else if snapshot?.restricted == true {
                    Text(L10n.t("已受限", "Restricted")).font(.caption).foregroundStyle(.orange)
                } else if let resets = snapshot?.resets, resets.expiries.first.map({ $0 > now }) ?? true {
                    Label("\(resets.count)", systemImage: "ticket")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.mint)
                        .help(L10n.t("可用重置卡", "Available resets"))
                }
                openButton
            }
            .font(.system(size: 13))
            if slice.windows.isEmpty {
                Text(slice.state.running || (snapshot == nil && slice.state.error == nil) ? L10n.t("正在查询…", "Checking quota…") :
                        slice.state.error?.title(slice.provider) ?? L10n.t("服务未提供周期用量", "No usage windows reported"))
                    .foregroundStyle(.secondary).lineLimit(1).font(.callout).frame(height: 28)
            } else {
                HStack(spacing: 18) {
                    ForEach(Array(slice.windows.enumerated()), id: \.offset) { _, window in
                        limit(window, now: now, tint: slice.provider.tint, stale: snapshot?.isStale(at: now) == true)
                    }
                }
                .frame(height: 28)
            }
        }
        .frame(height: 55)
    }

    private func limit(_ window: QuotaWindow, now: Date, tint: Color, stale: Bool) -> some View {
        let due = window.isDue(at: now)
        let left = due ? "—" : window.remainingText
        return VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(window.shortTitle).foregroundStyle(.secondary).lineLimit(1)
                Text(L10n.t("余 \(left)", "\(left) left")).fontWeight(.semibold).fixedSize()
                Spacer(minLength: 0)
                if let time = window.resetsAt {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 8))
                        Text(due ? "—" : QuotaClock.remaining(time, from: now))
                    }
                    .lineLimit(1).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 11)).monospacedDigit()
            if window.remaining != nil && !due { QuotaBar(window: window, tint: tint, stale: stale) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .help(QuotaText.reset(window, now: now))
    }
}
