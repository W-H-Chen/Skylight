import SwiftUI

struct NotchAirStatus: View {
    @ObservedObject var monitor: QuotaMonitor
    let aiFirst: Bool
    let select: () -> Void

    var body: some View {
        NotchAIButton(count: monitor.activity?.tasks.count ?? 0, aiFirst: aiFirst, select: select)
    }
}

struct NotchAIButton: View {
    let count: Int
    let aiFirst: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 3) {
                if aiFirst { Image(systemName: "chevron.left").font(.system(size: 8, weight: .bold)) }
                Text(verbatim: count > 0 ? "AI · \(count)" : "AI").monospacedDigit()
                if !aiFirst { Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)) }
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.mint)
            .lineLimit(1).minimumScaleFactor(0.76)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(.mint.opacity(0.15), in: Capsule())
            .frame(minHeight: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(aiFirst ? L10n.t("点按或双指右滑查看 AI", "Click or swipe right for AI")
                      : L10n.t("点按或双指左滑查看 AI", "Click or swipe left for AI"))
        .accessibilityLabel(L10n.t("AI 额度，\(count) 个任务", count == 1 ? "AI quota, 1 task" : "AI quota, \(count) tasks"))
    }
}

// The fade sits in the gap after row three, including at the end of the list.
private struct TaskScrollEdge: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("edgeMaskStrength") private var strength = 0.56

    func body(content: Content) -> some View {
        let height = NotchGeometry.taskFadeHeight
        if reduceTransparency || strength <= 0 {
            content
        } else {
            content
                .overlay(alignment: .bottom) {
                    // Reuse the window blur without painting a rectangular
                    // window-background tint over the rounded notch.
                    MaskedBackdropBlurView(isTop: false)
                        .frame(height: height)
                        .opacity(min(1, strength))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .mask {
                    VStack(spacing: 0) {
                        Color.white
                        LinearGradient(colors: [.white, .white.opacity(0.35), .clear],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: height)
                    }
                }
        }
    }
}

struct NotchQuotaView: View {
    @ObservedObject var monitor: QuotaMonitor
    let geometry: NotchGeometry
    @ObservedObject var presentation: NotchPresentation
    let canOpenQuota: Bool
    let aiFirst: Bool

    @MainActor private final class Selection: ObservableObject {
        @Published var chosen: SliceID?
        @Published var byAccount: [QuotaTarget: SliceID] = [:]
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
            guard let data = state.snapshot, data.groups.contains(where: { !$0.windows.isEmpty }) else {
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
        let tasks = monitor.dashboardActivity?.tasks ?? []
        let all = monitor.displayPreferences.dynamicAll
        let provider = monitor.selectedProvider(notch: true)
        let options = slices.filter { all || $0.provider == provider }
        VStack(spacing: 0) {
            NotchTaskShoulders(geometry: geometry, count: monitor.activity?.tasks.count ?? 0, aiFirst: aiFirst,
                               idle: monitor.activityEnabled && monitor.activity == .ready([]),
                               selectAir: { presentation.switchPage?(.air) })
            VStack(alignment: .leading, spacing: NotchGeometry.sectionSpacing(hasQuota: !options.isEmpty)) {
                if all && !options.isEmpty {
                    accounts(options)
                } else if !options.isEmpty {
                    let index = options.firstIndex { $0.id == selection.chosen } ?? 0
                    quota(options[index], position: index, options: options)
                } else {
                    HStack(spacing: 6) {
                        Label(L10n.t("AI 额度未开启", "AI quota is off"), systemImage: AppTab.quota.symbol)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 2)
                        if canOpenQuota {
                            Button { presentation.openQuota?() } label: {
                                HStack(spacing: 4) {
                                    Text(L10n.t("去设置", "Set up"))
                                    Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
                                }
                                .foregroundStyle(.mint)
                                .frame(height: NotchGeometry.hintHeight).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(L10n.t("打开额度窗口，选择要连接的订阅", "Open Quota to connect a subscription"))
                        } else {
                            Text(L10n.t("在设置中显示「额度」标签", "Show the Quota tab in Settings")).foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1).font(.system(size: 11, weight: .medium))
                    .frame(height: NotchGeometry.hintHeight)
                }
                Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
                if presentation.layout?.page == .air || !presentation.showReadings {
                    Color.clear.frame(height: 22).transition(.identity)
                } else if tasks.isEmpty {
                    Text(monitor.activityEnabled ? activityMessage(monitor.dashboardActivity) :
                            L10n.t("本机任务显示已关闭", "Local activity is off"))
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                        .frame(height: 22)
                } else {
                    taskList(tasks)
                        .padding(.horizontal, -NotchGeometry.taskSidePadding)
                        .padding(.top, -NotchGeometry.taskTopPadding)
                        .transition(.identity)
                }
            }
            .padding(.horizontal, geometry.contentInset)
            .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white, Color.white.opacity(0.68))
        .shadow(color: Color.black.opacity(0.4), radius: 1, y: 1)
        .onChange(of: monitor.targets) { targets in
            if let chosen = selection.chosen, !targets.contains(chosen.target) { selection.chosen = nil }
            selection.byAccount = selection.byAccount.filter { targets.contains($0.key) }
        }
    }

    @ViewBuilder private func taskList(_ tasks: [CodexActivity]) -> some View {
        let rows = ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
            QuotaTaskRow(task: task, number: index + 1, notchRadius: geometry.taskCornerRadius,
                         visible: presentation.showReadings)
        }
        if tasks.count > NotchGeometry.maxVisibleTasks {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: NotchGeometry.taskGap) { rows }
                    .padding(.bottom, NotchGeometry.taskFadeHeight)
            }
            .frame(height: NotchGeometry.scrollHeight)
            .modifier(TaskScrollEdge())
            .accessibilityLabel(L10n.t("Codex 任务列表", "Codex tasks"))
        } else {
            VStack(alignment: .leading, spacing: NotchGeometry.taskGap) { rows }
        }
    }

    @ViewBuilder private func accounts(_ options: [Slice]) -> some View {
        let targets = monitor.targets
        let byAccount = Dictionary(grouping: options, by: { $0.id.target })
        let columns = monitor.displayPreferences.dynamicColumns(for: targets.count)
        let grid = LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 14), count: columns), spacing: 9) {
            ForEach(targets) { target in
                if let limits = byAccount[target], !limits.isEmpty {
                    let index = limits.firstIndex { $0.id == selection.byAccount[target] } ?? 0
                    let current = limits[index]
                    if columns == 2 {
                        Button {
                            if limits.count > 1 { selection.byAccount[target] = limits[(index + 1) % limits.count].id }
                            else if canOpenQuota { presentation.openQuota?() }
                        } label: {
                            QuotaSummary(provider: current.provider,
                                         name: monitor.alias(target) ?? current.provider.title,
                                         state: current.state, windows: current.windows,
                                         detail: limits.count > 1 ? current.group ?? "\(index + 1)/\(limits.count)" : nil)
                                .frame(height: NotchGeometry.quotaHeight).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        .help(limits.count > 1 ? L10n.t("切换模型组", "Next model group") : current.provider.title)
                    } else {
                        quota(current, position: index, options: limits)
                    }
                }
            }
        }
        if monitor.notchRows > NotchGeometry.maxQuotaRows {
            ScrollView(.vertical) { grid }.frame(height: NotchGeometry.quotaAreaHeight(rows: monitor.notchRows))
        } else {
            grid.frame(height: NotchGeometry.quotaAreaHeight(rows: monitor.notchRows))
        }
    }

    private func quota(_ slice: Slice, position: Int, options: [Slice]) -> some View {
        let all = monitor.displayPreferences.dynamicAll
        let picker = !all && monitor.availableProviders.count > 1
        return NotchQuotaHeader(provider: slice.provider, state: slice.state, alias: monitor.alias(slice.id.target),
                         group: slice.group, windows: slice.windows, now: Date(), position: position,
                         total: options.count, next: {
                             let next = options[(position + 1) % options.count].id
                             if all { selection.byAccount[slice.id.target] = next } else { selection.chosen = next }
                         },
                         openQuota: canOpenQuota ? { presentation.openQuota?() } : nil,
                         selector: picker ? QuotaProviderPicker(monitor: monitor, notch: true) : nil)
    }
}

// These views have no account or session access. The guide supplies sample values.
struct NotchTaskShoulders: View {
    let geometry: NotchGeometry
    let count: Int
    let aiFirst: Bool
    let idle: Bool
    let selectAir: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if aiFirst { taskCount(count) } else { airButton }
            Color.clear.frame(width: geometry.cutout.width)
            if aiFirst { airButton } else { taskCount(count) }
        }
        .font(.system(size: 11, weight: .semibold))
        .padding(.horizontal, NotchGeometry.shoulder + 4)
        .frame(height: geometry.cutout.height)
    }

    private var airButton: some View {
        Button(action: selectAir) {
            HStack(spacing: 4) {
                if !aiFirst { Image(systemName: "chevron.left").font(.system(size: 9, weight: .bold)) }
                Image(systemName: "wind")
                Text(AppTab.air.title)
                if aiFirst { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)) }
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(.white.opacity(0.09), in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(aiFirst ? L10n.t("点按或双指左滑查看空气", "Click or swipe left for Air")
                      : L10n.t("点按或双指右滑查看空气", "Click or swipe right for Air"))
        .frame(maxWidth: .infinity)
    }

    private func taskCount(_ count: Int) -> some View {
        Group {
            if count > NotchGeometry.maxVisibleTasks {
                HStack(spacing: 4) {
                    Text(L10n.t("\(count) 个任务", "\(count) tasks"))
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 9, weight: .medium))
                }
                .help(L10n.t("在任务列表内上下滚动查看更多", "Scroll up or down in the task list"))
            } else if count > 0 {
                Text(L10n.t("\(count) 个任务", count == 1 ? "1 task" : "\(count) tasks"))
            } else {
                Text(idle ? L10n.t("空闲", "Idle") : "AI")
            }
        }
        .foregroundStyle(count > 0 ? .mint : Color.white.opacity(0.62))
        .lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity)
    }

}

struct NotchQuotaHeader: View {
    let provider: QuotaProvider
    let state: ProviderState
    let alias: String?
    let group: String?
    let windows: [QuotaWindow]
    let now: Date
    let position: Int
    let total: Int
    let next: () -> Void
    let openQuota: (() -> Void)?
    var selector: QuotaProviderPicker? = nil

    @ViewBuilder private var openButton: some View {
        if let openQuota {
            Button(action: openQuota) {
                Image(systemName: "arrow.up.right.square").frame(width: 22, height: 21)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(L10n.t("打开额度窗口", "Open quota dashboard"))
            .accessibilityLabel(L10n.t("打开额度窗口", "Open quota dashboard"))
        }
    }

    var body: some View {
        let snapshot = state.snapshot
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let selector { selector }
                Button {
                    next()
                } label: {
                    HStack(spacing: 6) {
                        if selector == nil { QuotaLogo(provider: provider, size: 18) }
                        if selector == nil || alias == nil {
                            Text(provider.title).fontWeight(.semibold).lineLimit(1).layoutPriority(1)
                        }
                        if let alias {
                            Text(verbatim: alias).font(.callout.weight(.semibold)).lineLimit(1)
                                .truncationMode(.middle).layoutPriority(0.8)
                        }
                        if let label = group ?? snapshot?.plan {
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
                .help(total > 1 ? L10n.t("切换账号、订阅或模型组", "Next account, subscription or model group") : provider.title)
                Spacer(minLength: 0)
                if let last = state.updatedAt {
                    Text(QuotaText.lastUpdate(last, now: now))
                        .font(.system(size: 10, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.secondary).lineLimit(1).fixedSize()
                        .help(L10n.t("上次成功更新", "Last successful update") + " · " + QuotaClock.absolute(last))
                }
                if let notice = state.notice, now.timeIntervalSince(notice.measuredAt) < 600,
                   !notice.window.isDue(at: now) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                        .help(notice.text(at: now))
                }
                if state.running {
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
            if windows.isEmpty {
                Text(state.running || (snapshot == nil && state.error == nil) ? L10n.t("正在查询…", "Checking quota…") :
                        state.error?.title(provider) ?? L10n.t("服务未提供周期用量", "No usage windows reported"))
                    .foregroundStyle(.secondary).lineLimit(1).font(.callout).frame(height: 28)
            } else {
                HStack(spacing: 18) {
                    ForEach(Array(windows.enumerated()), id: \.offset) { _, window in
                        limit(window, now: now, tint: provider.tint, stale: snapshot?.isStale(at: now) == true)
                    }
                }
                .frame(height: 28)
            }
        }
        .frame(height: NotchGeometry.quotaHeight)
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
