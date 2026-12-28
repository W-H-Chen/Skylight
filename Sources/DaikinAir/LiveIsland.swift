import AppKit
import Combine
#if canImport(ActivityKit)
import ActivityKit
#endif

struct IslandCounts: Equatable {
    var running = 0
    var sleeping = 0
    var resume: Date?

    init(_ tasks: [CodexActivity] = [], at now: Date = Date()) {
        for task in tasks {
            switch task.status(at: now) {
            case .running, .persistent: running += 1
            case .sleeping(let end): sleeping += 1; resume = min(resume ?? end, end)
            case .completed: break
            }
        }
    }
}

extension IslandState {
    static func project(_ counts: IslandCounts, local: ProviderState?, air: DeviceDisplay,
                        enabled: Bool, deadline: Date?, now: Date, home: PanelHome = .ai) -> Self {
        var state = Self(chinese: L10n.current == .zh, running: counts.running,
                         sleeping: counts.sleeping, resumeAt: counts.resume)
        state.preferAir = home == .air
        if state.hasTasks, local?.error == nil, let data = local?.snapshot,
           data.provider == .codex, !data.isStale(at: now), !data.restricted,
           let group = data.groups.first {
            for window in group.windows where !window.isDue(at: now) {
                guard let value = window.remaining, (0...100).contains(value) else { continue }
                if window.minutes == 300 { state.fiveHour = QuotaWindow.percentText(value) }
                if window.minutes == 10080 { state.weekly = QuotaWindow.percentText(value) }
            }
        }
        if enabled && !air.stale {
            for index in ids.indices where air.notchWarning(at: index, enabled: enabled) != nil {
                guard let number = air.readings[index].number, abs(number) < 1e8 else { continue }
                state.warningCount += 1
                if state.warning == nil {
                    let text = String(format: (3...4).contains(index) ? "%.1f" : "%.0f", number)
                    state.warning = "\(titles[index])  \(text) \(units[index])"
                }
            }
        }
        if let deadline, deadline > now { state.awakeUntil = deadline }
        return state
    }
}

// Launch links only select an existing visible tab. Never run commands from a URL.
@MainActor
final class IslandDelegate: NSObject, NSApplicationDelegate {
    var route: ((AppTab) -> Void)? {
        didSet { if let pending { route?(pending); self.pending = nil } }
    }
    private var pending: AppTab?
    static func tab(_ url: URL) -> AppTab? {
        switch url.absoluteString {
        case "skylight-live://air": return .air
        case "skylight-live://quota": return .quota
        case "skylight-live://awake": return .awake
        default: return nil
        }
    }

    private var launched = false
    private var launchAction: (() -> Void)?

    func afterLaunch(_ action: @escaping () -> Void) {
        if launched { action() }
        else { launchAction = action }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        launched = true
        let action = launchAction
        launchAction = nil
        action?()
    }

    var stopActivities: (() -> Bool)?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        stopActivities?() == true ? .terminateLater : .terminateNow
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, let tab = Self.tab(url) else { return }
        if let route { route(tab) } else { pending = tab }
    }
}

enum LiveIsland {
    static var supported: Bool {
        #if canImport(ActivityKit)
        if #available(macOS 27.3, *) { return true }
        #endif
        return false
    }

    @MainActor static func connect(_ meter: Meter, delegate: IslandDelegate) -> AnyObject? {
        #if canImport(ActivityKit)
        if #available(macOS 27.3, *) {
            let session = IslandSession(meter)
            delegate.stopActivities = { [weak session] in session?.stopForQuit() ?? false }
            return session
        }
        #endif
        return nil
    }
}

#if canImport(ActivityKit)
@available(macOS 27.3, *)
@MainActor
private final class IslandSession {
    typealias Live = Activity<SkylightActivity>
    private weak var meter: Meter?
    private var tokens = Set<AnyCancellable>()
    private var active: Live?
    private var pending: Task<Void, Never>?
    private var refresh: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    private var permission: Task<Void, Never>?
    private var wasDismissed = false
    private var last: IslandState?
    private var deferred = false
    private var quitting = false
    private var first = true
    private var retryOnActivation = false

    init(_ meter: Meter) {
        self.meter = meter
        let center = NotificationCenter.default
        let changes: [AnyPublisher<Void, Never>] = [
            meter.$islandEnabled.map { _ in () }.eraseToAnyPublisher(),
            meter.$devices.map { _ in () }.eraseToAnyPublisher(),
            meter.$preferred.map { _ in () }.eraseToAnyPublisher(),
            meter.$panelHome.map { _ in () }.eraseToAnyPublisher(),
            meter.$language.map { _ in () }.eraseToAnyPublisher(),
            meter.$airEnabled.map { _ in () }.eraseToAnyPublisher(),
            meter.awake.$isActive.map { _ in () }.eraseToAnyPublisher(),
            meter.awake.$deadline.map { _ in () }.eraseToAnyPublisher(),
            meter.quota.$islandCounts.map { _ in () }.eraseToAnyPublisher(),
            meter.quota.$states.map { _ in () }.eraseToAnyPublisher(),
            meter.quota.$suspended.map { _ in () }.eraseToAnyPublisher()
        ]
        Publishers.MergeMany(changes).receive(on: RunLoop.main)
            .sink { [weak self] in self?.schedule() }.store(in: &tokens)
        center.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                self?.retryOnActivation = false
                self?.schedule()
            }.store(in: &tokens)
        meter.retryIsland = { [weak self] in
            self?.wasDismissed = false
            self?.retryOnActivation = false
            self?.schedule()
        }
    }

    // Activity is not Sendable in SDK 27.3. Resolve an ID inside each
    // asynchronous operation rather than sharing the observation handle.
    nonisolated private static func end(_ id: String) async {
        await Live.activities.first(where: { $0.id == id })?.end(nil, dismissalPolicy: .immediate)
    }

    nonisolated private static func update(_ id: String, _ state: IslandState, _ stale: Date) async {
        await Live.activities.first(where: { $0.id == id })?.update(ActivityContent(state: state, staleDate: stale))
    }

    func stopForQuit() -> Bool {
        quitting = true
        guard let live = active else { return false }
        watching?.cancel()
        refresh?.cancel()
        let timeout = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            if self.quitting {
                self.quitting = false
                NSApp.reply(toApplicationShouldTerminate: true)
            }
        }
        Task { @MainActor in
            await Self.end(live.id)
            if self.quitting {
                timeout.cancel()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
        }
        return true
    }

    private func watchAuthorization(_ on: Bool) {
        if !on { permission?.cancel(); permission = nil; return }
        guard permission == nil else { return }
        permission = Task { [weak self] in
            for await _ in ActivityAuthorizationInfo().activityEnablementUpdates {
                if Task.isCancelled { return }
                self?.schedule()
            }
        }
    }

    deinit { permission?.cancel(); pending?.cancel(); refresh?.cancel(); watching?.cancel() }

    // Serialize lifecycle operations; coalesce observer bursts and evaluate the
    // latest state again after any in-flight request, update or dismissal.
    private func schedule() {
        guard !quitting, let meter, first || meter.islandEnabled || active != nil || pending != nil || meter.islandStatus != nil else { return }
        if pending != nil { deferred = true; return }
        pending = Task { [weak self] in
            guard let self else { return }
            repeat {
                self.deferred = false
                await self.sync()
            } while self.deferred
            self.pending = nil
        }
    }

    private func sync() async {
        guard !quitting, let meter else { return }
        if first {
            first = false
            if meter.islandEnabled {
                for orphan in Live.activities { await orphan.end(nil, dismissalPolicy: .immediate) }
            }
        }
        let on = meter.islandEnabled && !meter.quota.suspended
        watchAuthorization(on)
        let allowed = on && ActivityAuthorizationInfo().areActivitiesEnabled
        meter.quota.observeIsland(allowed)
        let now = Date()
        let state = IslandState.project(meter.quota.islandCounts, local: meter.quota.states[.codex],
                                        air: meter.displayed, enabled: meter.airEnabled,
                                        deadline: meter.awake.isActive ? meter.awake.deadline : nil, now: now, home: meter.panelHome)
        guard allowed, state.relevant else {
            refresh?.cancel()
            watching?.cancel()
            wasDismissed = false
            retryOnActivation = false
            last = nil
            if let live = active {
                active = nil
                await Self.end(live.id)
            }
            meter.islandStatus = !on ? nil : !allowed ? .disabled : .waiting
            return
        }
        if wasDismissed { meter.islandStatus = .dismissed; return }
        if let live = active, last == state, live.activityState == .active { return }
        let stale = min(state.awakeUntil ?? .distantFuture, state.resumeAt ?? .distantFuture, now.addingTimeInterval(180))
        let content = ActivityContent(state: state, staleDate: stale)
        if let live = active {
            await Self.update(live.id, state, stale)
        } else {
            guard NSApp.isActive && !retryOnActivation else {
                meter.islandStatus = retryOnActivation ? .failed : .foreground
                return
            }
            do {
                let live = try Live.request(attributes: SkylightActivity(), content: content, pushType: nil)
                active = live
                watching = Task { [weak self] in
                    for await change in live.activityStateUpdates {
                        guard !Task.isCancelled, self?.active?.id == live.id else { return }
                        if change == .dismissed || change == .ended {
                            self?.active = nil
                            self?.wasDismissed = true
                            self?.refresh?.cancel()
                            self?.schedule()
                            return
                        }
                    }
                }
            } catch {
                retryOnActivation = true
                meter.islandStatus = .failed
                return
            }
        }
        last = state
        meter.islandStatus = .showing
        refresh?.cancel()
        refresh = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(1, min(120, stale.timeIntervalSinceNow)))) }
            catch { return }
            self?.last = nil
            self?.schedule()
        }
    }
}
#endif

enum IslandStatus {
    case disabled, waiting, dismissed, foreground, failed, showing

    var message: String {
        switch self {
        case .disabled: return L10n.t("请在系统设置中允许 Skylight 实时活动。", "Allow Skylight Live Activities in System Settings.")
        case .waiting: return L10n.t("等待任务、空气提醒或常醒计时。", "Waiting for a task, air alert or Awake timer.")
        case .dismissed: return L10n.t("本次实时活动已收起。", "This Live Activity has ended.")
        case .foreground: return L10n.t("打开 Skylight 窗口以开始实时活动。", "Open the Skylight window to start a Live Activity.")
        case .failed: return L10n.t("系统未能启动实时活动，请检查扩展与授权。", "Unable to start. Check extension registration and permissions.")
        case .showing: return L10n.t("实时活动已启动。", "Live Activity started.")
        }
    }
}
