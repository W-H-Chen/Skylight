import AppKit
import Combine
import os

struct ProviderState: Equatable, Sendable {
    var snapshot: QuotaSnapshot?
    var error: QuotaFailure?
    var running = false
    var attempted: Date?
    var lastSuccess: Date?
    var updatedAt: Date? { snapshot?.updatedAt ?? lastSuccess }
    var schedule = QuotaSchedule()
    var notice: QuotaNotice?

    func due(at now: Date, forced: Bool) -> Bool {
        guard !running else { return false }
        guard let attempted else { return true }
        if forced { return attempted.timeIntervalSince(now) > 5 || now.timeIntervalSince(attempted) >= 10 }
        return schedule.deadline(provider: snapshot?.provider ?? .codex, minutes: 0, visible: true,
                                 running: false, state: self, now: now).map { $0 <= now } ?? false
    }
}

/// Shared by both dashboards, the notch and the optional background scheduler.
/// Only provider choices, aliases, opaque profile IDs and preferences persist.
@MainActor
final class QuotaMonitor: ObservableObject {
    enum Surface { case menu, window, air, ai, orbAir, orbAI }
    typealias Fetch = @Sendable (QuotaRequest, @escaping @Sendable () -> Bool) -> Result<QuotaSnapshot, QuotaFailure>
    typealias Read = @Sendable (Bool) -> ActivityRead
    typealias AccountRunner = @Sendable (CodexAccountAction, UUID, @escaping @Sendable () -> Bool,
                                         @escaping @Sendable (CodexDevicePrompt) -> Void) -> Result<String?, QuotaFailure>
    typealias Permission = @Sendable (Bool) async -> Bool
    typealias Delivery = @Sendable (QuotaNotice, String, String) async -> Bool

    @Published var displayPreferences: QuotaDisplayPreferences {
        didSet {
            if oldValue != displayPreferences, let data = try? JSONEncoder().encode(displayPreferences) {
                defaults.set(data, forKey: "quotaDisplay.v1")
            }
        }
    }
    @Published var dashboardProvider: QuotaProvider = .codex
    @Published var notchProvider: QuotaProvider = .codex
    @Published private(set) var panels: QuotaPanelLayout
    @Published private(set) var enabled: Set<QuotaProvider>
    @Published private(set) var states: [QuotaTarget: ProviderState] = [:]
    @Published private(set) var profiles: [CodexProfile]
    @Published private(set) var localLabels: AccountLabels
    @Published private(set) var devicePrompt: CodexDevicePrompt?
    @Published private(set) var profileIssues: [UUID: QuotaFailure] = [:]
    @Published private(set) var managing: UUID?
    @Published private(set) var accountAction: CodexAccountAction?
    @Published private(set) var options: QuotaOptions
    @Published private(set) var notificationsBlocked = false
    @Published private(set) var activity: ActivityRead?
    // Air only needs a count. Do not present its anonymous sample as a
    // second version of the AI page while a requested detail read is pending.
    @Published private var awaitingDetails = false
    var dashboardActivity: ActivityRead? { awaitingDetails ? nil : activity }
    @Published private(set) var activityEnabled: Bool
    @Published private(set) var showDetails: Bool
    @Published private(set) var suspended = false
    @Published private(set) var refreshLocked = false
    @Published private(set) var localBusy = false
    @Published private(set) var displayTime = Date()
    @Published private(set) var islandCounts = IslandCounts()
    private var islandMonitoring = false
    private var orbMotionMonitoring = false
    private var surfaces: Set<Surface> = []
    private var pauses: Set<String> = []
    private var screenOff = false
    private var pausedStates: [QuotaTarget: ProviderState] = [:]
    private var subscriptions = Set<AnyCancellable>()
    private let defaults: UserDefaults
    private let pool = CodexPool()
    private var timer: Timer?
    private var unlockTask: Task<Void, Never>?
    private var notchDelay: Task<Void, Never>?
    private var activityJob: Task<Void, Never>?
    private var readingDetails = false
    private var lastActivity: Date?
    private var wakeRequested: Date?
    private var sequence = 0
    private let fetch: Fetch
    private let read: Read?
    private let accountRunner: AccountRunner
    private let permission: Permission
    private let delivery: Delivery
    private let listenForChanges: Bool
    private let workers = OperationQueue()
    private let accountWorker = OperationQueue()
    private let wake = QuotaWake()
    private var trackers: [QuotaTarget: QuotaAlertTracker] = [:]
    private var deliveries: [QuotaTarget: Task<Void, Never>] = [:]
    private var permissionJob: Task<Bool, Never>?
    private var managedTicket: Ticket?
    private final class Ticket: Sendable {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        func cancel() { cancelled.withLock { $0 = true } }
        var isCancelled: Bool { cancelled.withLock { $0 } }
    }
    private var jobs: [QuotaTarget: Ticket] = [:]
    // A cancelled read can still be shutting down its child. Serialize only
    // operations on the same profile, always off the main thread.
    private var profileLocks: [UUID: NSLock] = [:]
    private func profileLock(_ id: UUID) -> NSLock {
        if let lock = profileLocks[id] { return lock }
        let lock = NSLock()
        profileLocks[id] = lock
        return lock
    }

    init(defaults: UserDefaults = .standard, fetch: Fetch? = nil,
         read: Read? = nil,
         accountRunner: @escaping AccountRunner = { CodexAccounts.run($0, id: $1, cancelled: $2, present: $3) },
         permission: @escaping Permission = { await QuotaNotifications.available(request: $0) },
         delivery: @escaping Delivery = { await QuotaNotifications.deliver($0, label: $1, key: $2) },
         listenForChanges: Bool = true) {
        self.defaults = defaults
        displayPreferences = defaults.data(forKey: "quotaDisplay.v1").flatMap {
            try? JSONDecoder().decode(QuotaDisplayPreferences.self, from: $0)
        } ?? .init()
        panels = QuotaPanelLayout(rawValue: defaults.string(forKey: "quotaPanelLayout.v1") ?? "") ?? .activityFirst
        self.fetch = fetch ?? { [pool] in QuotaClient.fetch($0, pool: pool, cancelled: $1) }
        self.read = read
        self.accountRunner = accountRunner
        self.permission = permission
        self.delivery = delivery
        self.listenForChanges = listenForChanges
        let enabled = Set((defaults.stringArray(forKey: "quotaProviders") ?? []).compactMap(QuotaProvider.init(rawValue:)))
        let accounts = defaults.data(forKey: "quotaProfiles.v1").flatMap { try? JSONDecoder().decode([CodexProfile].self, from: $0) } ?? []
        var seen = Set<UUID>()
        let profiles = accounts.filter { seen.insert($0.id).inserted }.map { saved -> CodexProfile in
            var profile = saved
            profile.labels = saved.labels.validated
            if profile.label.isEmpty { profile.label = "Codex" }
            profile.hint = CodexProfile.checkedHint(saved.hint)
            profile.enabled = saved.connected && saved.enabled
            return profile
        }
        localLabels = defaults.data(forKey: "quotaLocalLabels.v1")
            .flatMap { try? JSONDecoder().decode(AccountLabels.self, from: $0) }?.validated ?? AccountLabels()
        self.enabled = enabled
        self.profiles = profiles
        options = QuotaOptions.load(from: defaults, providers: enabled, profiles: profiles)
        let localActivity = defaults.object(forKey: "codexActivity") as? Bool ?? true
        activityEnabled = localActivity
        showDetails = localActivity && defaults.bool(forKey: "codexActivityText")
        workers.name = "local.skylight.quota"
        workers.qualityOfService = .utility
        workers.maxConcurrentOperationCount = 2
        accountWorker.name = "local.skylight.codex-login"
        accountWorker.qualityOfService = .userInitiated
        accountWorker.maxConcurrentOperationCount = 1
        let center = NSWorkspace.shared.notificationCenter
        for (before, after, key) in [(NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "sleep"),
                                     (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "display"),
                                     (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "session")] {
            for (notification, stop) in [(before, true), (after, false)] {
                center.publisher(for: notification).receive(on: RunLoop.main).sink { [weak self] _ in
                    self?.pause(key, stop)
                }.store(in: &subscriptions)
            }
        }
        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification).sink { [weak self] _ in
            self?.pause("quit", true)
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSNotification.Name.NSSystemClockDidChange).receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.clockChanged() }.store(in: &subscriptions)
        if options.wantsNotifications { checkPermission(request: false) }
        if targets.contains(where: { options.effectiveMinutes(for: $0) != 0 }) { update() }
    }

    deinit {
        MainActor.assumeIsolated {
            timer?.invalidate()
            unlockTask?.cancel()
            notchDelay?.cancel()
            activityJob?.cancel()
            managedTicket?.cancel()
            permissionJob?.cancel()
            deliveries.values.forEach { $0.cancel() }
            jobs.values.forEach { $0.cancel() }
            workers.cancelAllOperations()
            accountWorker.cancelAllOperations()
            wake.stop()
            pool.discard()
        }
    }

    var providers: [QuotaProvider] { QuotaProvider.allCases.filter(enabled.contains) }
    var targets: [QuotaTarget] {
        var list = enabled.contains(.codex) ? [QuotaTarget.codex] : []
        list += profiles.filter { $0.connected && $0.enabled }.map(\.target)
        list += providers.filter { $0 != .codex }.map(QuotaTarget.current)
        return list
    }
    var fetching: Bool { states.values.contains { $0.running } }
    func arrange(_ layout: QuotaPanelLayout) {
        guard layout != panels, managing == nil else { return }
        panels = layout
        defaults.set(layout.rawValue, forKey: "quotaPanelLayout.v1")
        update()
    }

    // Dashboard preferences never suppress a visible notch, orb, or scheduled check.
    private var dashboardVisible: Bool { surfaces.contains(.menu) || surfaces.contains(.window) }
    var needsQuota: Bool {
        !suspended && !screenOff && (surfaces.contains(.ai) || surfaces.contains(.orbAI)
            || (dashboardVisible && panels != .activityOnly))
    }
    private var taskListVisible: Bool {
        !suspended && !screenOff && activityEnabled &&
            ((dashboardVisible && panels != .quotaOnly) || surfaces.contains(.ai) || surfaces.contains(.orbAI))
    }
    var needsActivity: Bool {
        taskListVisible || (!suspended && !screenOff && activityEnabled &&
            (surfaces.contains(.air) || surfaces.contains(.orbAir)))
    }
    // Activity comes from the default local Codex home. A separate sign-in
    // never inherits this signal, even if its quota changes at the same time.
    var adaptsToTasks: Bool { enabled.contains(.codex) && options.effectiveMinutes(for: .codex) == -1 && activityEnabled }
    // The orb and Live Activities share one anonymous local sample. Neither
    // counts as an open dashboard or grants access to task text.
    private var summaryObserving: Bool { (islandMonitoring || orbMotionMonitoring) && activityEnabled && !suspended && !screenOff }
    private var backgroundActivity: Bool { !suspended && (adaptsToTasks || summaryObserving) }

    func observeOrbMotion(_ enabled: Bool) {
        guard orbMotionMonitoring != enabled else { return }
        let wasReading = readingAllowed
        orbMotionMonitoring = enabled
        if enabled && !wasReading { lastActivity = nil }
        update()
    }

    func observeIsland(_ enabled: Bool) {
        guard islandMonitoring != enabled else { return }
        islandMonitoring = enabled
        if enabled { lastActivity = nil }
        update()
    }
    private func running(_ target: QuotaTarget) -> Bool { target == .codex && localBusy && adaptsToTasks }
    private var visibleQuota: Bool { needsQuota && notchDelay == nil }
    private var readingAllowed: Bool { needsActivity || backgroundActivity }

    func labels(for target: QuotaTarget) -> AccountLabels {
        if target == .codex { return localLabels }
        return profiles.first { $0.id == target.profileID }?.labels ?? AccountLabels()
    }

    func alias(_ target: QuotaTarget) -> String? {
        guard target.provider == .codex else { return nil }
        let name = labels(for: target).name
        if !name.isEmpty { return name }
        return target == .codex ? L10n.t("本机账号", "Local account") : nil
    }

    var filters: [AccountFilter] {
        var choices: [AccountFilter] = []
        for filter in targets.flatMap({ labels(for: $0).filters }) where !choices.contains(where: filter.matches) {
            choices.append(filter)
        }
        return choices.sorted { a, b in
            a.isGroup != b.isGroup ? a.isGroup : a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
    }

    func matching(_ filter: AccountFilter?) -> [QuotaTarget] {
        guard let filter else { return targets }
        let accounts = targets.filter { labels(for: $0).filters.contains(where: filter.matches) }
        return accounts.isEmpty ? targets : accounts
    }

    func sameAccount(as target: QuotaTarget) -> String? {
        guard let identity = states[target]?.snapshot?.accountMarker else { return nil }
        let other = targets.first { $0 != target && states[$0]?.snapshot?.accountMarker == identity }
        return other.flatMap(alias)
    }

    func setEnabled(_ provider: QuotaProvider, _ on: Bool) {
        guard enabled.contains(provider) != on else { return }
        if on { enabled.insert(provider) } else { enabled.remove(provider) }
        defaults.set(providers.map(\.rawValue), forKey: "quotaProviders")
        update()
    }

    func setActivityEnabled(_ on: Bool) {
        guard on != activityEnabled else { return }
        activityEnabled = on
        defaults.set(on, forKey: "codexActivity")
        if !on { setDetails(false) }
        update()
    }

    func setDetails(_ on: Bool) {
        guard on != showDetails, activityEnabled || !on else { return }
        clearActivity()
        showDetails = on
        defaults.set(on, forKey: "codexActivityText")
        update()
    }

    func changeOptions(_ edit: (inout QuotaOptions) -> Void) {
        let old = options
        var next = old
        edit(&next)
        next = next.validated()
        next.retainProfiles(Set(profiles.map(\.id)))
        guard old != next else { return }
        options = next
        defaults.set(try? JSONEncoder().encode(next), forKey: QuotaOptions.key)
        for target in Array(states.keys) where old.effectiveMinutes(for: target) != next.effectiveMinutes(for: target) {
            let previous = states[target]?.attempted
            states[target]?.schedule.restart(from: previous)
        }
        pausedStates = pausedStates.filter { old.effectiveMinutes(for: $0.key) == next.effectiveMinutes(for: $0.key) }
        if old.lowAlerts != next.lowAlerts || old.burnAlerts != next.burnAlerts ||
            old.lowPercent != next.lowPercent || old.burnPoints != next.burnPoints {
            if next.wantsNotifications {
                if !old.wantsNotifications { checkPermission(request: true) }
                for target in Array(trackers.keys) {
                    trackers[target]?.reconfigure(from: old, to: next)
                }
                for target in targets {
                    if let notice = states[target]?.notice {
                        let keep = notice.reason == .fast ? next.burnAlerts :
                            next.lowAlerts && (notice.window.remaining ?? 100) <= Double(next.lowPercent)
                        if !keep {
                            states[target]?.notice = nil
                            deliveries.removeValue(forKey: target)?.cancel()
                        }
                    }
                    if let snapshot = states[target]?.snapshot { observe(snapshot, for: target) }
                }
            } else {
                trackers.removeAll()
                deliveries.values.forEach { $0.cancel() }
                deliveries.removeAll()
                for target in Array(states.keys) { states[target]?.notice = nil }
                for target in Array(pausedStates.keys) { pausedStates[target]?.notice = nil }
                permissionJob?.cancel()
                notificationsBlocked = false
            }
        }
        update()
    }

    func setInterval(_ minutes: Int, for target: QuotaTarget) {
        changeOptions { $0.setInterval(minutes, for: target) }
    }

    func setVisible(_ surface: Surface, _ visible: Bool) {
        guard surfaces.contains(surface) != visible else { return }
        if visible { surfaces.insert(surface) } else { surfaces.remove(surface) }
        if visible && notificationsBlocked { checkPermission(request: false) }
        update()
    }

    func setOrb(_ page: NotchPage?) {
        var next = surfaces.subtracting([.orbAir, .orbAI])
        if let page { next.insert(page == .ai ? .orbAI : .orbAir) }
        guard next != surfaces else { return }
        surfaces = next
        update()
    }

    func setNotch(_ surface: Surface?) {
        var next = surfaces.subtracting([.air, .ai])
        if let surface { next.insert(surface) }
        guard next != surfaces else { return }
        surfaces = next
        if next == [.ai], !suspended, !screenOff, !targets.isEmpty {
            notchDelay?.cancel()
            notchDelay = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                self?.notchDelay = nil
                self?.sample()
            }
        }
        update()
    }

    func pause(_ key: String, _ paused: Bool) {
        // Keep explicitly requested background checks while only the display
        // is off (e.g. a long compile in Awake mode). Never keep task text.
        if key == "display" {
            guard screenOff != paused else { return }
            screenOff = paused
            if paused { cancelLogin() }
            update()
            return
        }
        if key == "quit" { managedTicket?.cancel(); pausedStates.removeAll() }
        if paused { pauses.insert(key) } else { pauses.remove(key) }
        guard suspended != !pauses.isEmpty else { return }
        suspended = !pauses.isEmpty
        if suspended {
            cancelLogin()
            deliveries.values.forEach { $0.cancel() }
            // Resume an idle/fixed schedule at its original deadline instead
            // of starting a new batch on every sleep/wake or user switch.
            if key != "quit" {
                pausedStates = states.filter { options.effectiveMinutes(for: $0.key) != 0 && !$0.value.running }
            }
            states.removeAll()
        } else {
            let allowed = Set(targets)
            states = pausedStates.filter { allowed.contains($0.key) && options.effectiveMinutes(for: $0.key) != 0 }
            pausedStates.removeAll()
        }
        update()
    }

    private func clockChanged() {
        trackers.removeAll()
        pausedStates.removeAll()
        for target in Array(states.keys) {
            states[target]?.schedule = QuotaSchedule()
            states[target]?.attempted = nil
        }
        lastActivity = nil
        update()
    }

    func refresh() {
        guard needsQuota, !refreshLocked, !fetching else { return }
        sample(forced: true)
    }

    func refresh(_ target: QuotaTarget) {
        let now = Date()
        guard visibleQuota, mayFetch(target), targets.contains(target),
              (states[target] ?? ProviderState()).due(at: now, forced: true) else { return }
        request(target, now: now, forced: true)
        schedule()
    }

    private func throttleRefresh() {
        refreshLocked = true
        unlockTask?.cancel()
        unlockTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { self?.refreshLocked = false }
        }
    }

    private func mayFetch(_ target: QuotaTarget) -> Bool {
        !suspended && (visibleQuota || options.effectiveMinutes(for: target) != 0) &&
            (managing == nil || target.profileID != managing)
    }

    private func update() {
        if !summaryObserving && islandCounts != IslandCounts() { islandCounts = IslandCounts() }
        if surfaces != [.ai] || suspended || screenOff || targets.isEmpty {
            notchDelay?.cancel()
            notchDelay = nil
        }
        let allowed = Set(targets)
        if !pausedStates.isEmpty { pausedStates = pausedStates.filter { allowed.contains($0.key) } }
        for target in Set(states.keys).union(jobs.keys) {
            if !allowed.contains(target) || !mayFetch(target) {
                if let job = jobs.removeValue(forKey: target) {
                    job.cancel()
                    states[target]?.running = false
                    states[target]?.attempted = nil
                }
                if !allowed.contains(target) || (managing != nil && managing == target.profileID) {
                    states.removeValue(forKey: target)
                    trackers.removeValue(forKey: target)
                    deliveries.removeValue(forKey: target)?.cancel()
                }
            }
        }
        if jobs.isEmpty { workers.cancelAllOperations() }
        pool.discard(except: running(.codex) && mayFetch(.codex) ? [.codex] : [])
        if !backgroundActivity || needsActivity {
            wake.stop()
            wakeRequested = nil
        }
        if !readingAllowed || readingDetails != (taskListVisible && showDetails) {
            clearActivity(keepAnonymous: needsActivity)
        }
        if !needsActivity && activity != nil { activity = nil }
        if !readingAllowed { changeBusy(false) }
        sample()
    }

    private func clearActivity(keepAnonymous: Bool = false) {
        sequence &+= 1
        activityJob?.cancel()
        activityJob = nil
        lastActivity = nil
        readingDetails = false
        if keepAnonymous, case .ready(let tasks) = activity {
            // Strip all text immediately on exit without collapsing the
            // notch to zero tasks and then expanding it again on re-entry.
            if tasks.contains(where: { $0.title != nil || $0.progress != nil }) {
                activity = .ready(tasks.map { $0.withoutText() })
            }
        } else if activity != nil {
            activity = nil
        }
        let pending = keepAnonymous && taskListVisible && showDetails && activity != nil
        if awaitingDetails != pending { awaitingDetails = pending }
    }

    private func changeBusy(_ value: Bool) {
        guard localBusy != value else { return }
        localBusy = value
        if value { wake.stop(); wakeRequested = nil }
        if !value { pool.discard() }
        if enabled.contains(.codex) && options.effectiveMinutes(for: .codex) == -1 {
            states[.codex]?.schedule.activityChanged(at: Date(), running: value)
        }
    }

    func nextRefresh(_ target: QuotaTarget, now: Date) -> Date? {
        guard mayFetch(target), targets.contains(target) else { return nil }
        let state = states[target] ?? ProviderState()
        return state.schedule.deadline(provider: target.provider, minutes: options.effectiveMinutes(for: target),
                                       visible: visibleQuota, running: running(target), state: state, now: now)
    }

    private func nextActivity(_ now: Date) -> Date? {
        guard readingAllowed, activityJob == nil else { return nil }
        guard let last = lastActivity, last <= now.addingTimeInterval(5) else { return now }
        if needsActivity {
            if activity == nil { return now }
            return last.addingTimeInterval(taskListVisible ? 3 : 8)
        }
        if localBusy { return last.addingTimeInterval(5) }
        if summaryObserving, let resume = islandCounts.resume {
            return max(last.addingTimeInterval(3), min(resume, last.addingTimeInterval(60)))
        }
        if let request = wakeRequested { return max(last.addingTimeInterval(2), request) }
        return last.addingTimeInterval(wake.armed ? 300 : 60)
    }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard !suspended else { return }
        if listenForChanges && backgroundActivity && !needsActivity && !localBusy && wakeRequested == nil && activityJob == nil {
            wake.arm { [weak self] in
                guard let self, self.backgroundActivity else { return }
                self.wakeRequested = Date().addingTimeInterval(0.4)
                self.schedule()
            }
        }
        let now = Date()
        var deadlines = targets.compactMap { nextRefresh($0, now: now) }
        if let check = nextActivity(now) { deadlines.append(check) }
        if needsQuota && !targets.isEmpty {
            let minute = floor(now.timeIntervalSince1970 / 60)
            if floor(displayTime.timeIntervalSince1970 / 60) != minute { displayTime = now }
            deadlines.append(Date(timeIntervalSince1970: (minute + 1) * 60))
        }
        guard let next = deadlines.min() else { return }
        let delay = max(0.1, next.timeIntervalSince(now))
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        timer.tolerance = min(delay <= 5 ? 0.05 : delay <= 60 ? 0.4 : 15, delay * 0.06)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func sample(forced: Bool = false) {
        let now = Date()
        var issued = false
        for target in targets {
            guard let date = nextRefresh(target, now: now) else { continue }
            let state = states[target] ?? ProviderState()
            if date <= now || (forced && state.due(at: now, forced: true)) {
                request(target, now: now, forced: forced)
                issued = true
            }
        }
        if issued && forced && visibleQuota { throttleRefresh() }
        if let date = nextActivity(now), forced || date <= now {
            startReading(now)
        }
        schedule()
    }

    private func startReading(_ now: Date) {
        lastActivity = now
        wakeRequested = nil
        let generation = sequence
        let detail = taskListVisible && showDetails
        readingDetails = detail
        let foreground = needsActivity
        let task = Task.detached(priority: .utility) { [read] in
            read?(detail) ?? CodexActivityReader.read(details: detail, includingUnread: foreground)
        }
        activityJob = Task { [weak self] in
            let value = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
            guard let self, self.sequence == generation, !Task.isCancelled else { return }
            self.activityJob = nil
            guard self.readingAllowed, !detail || (self.taskListVisible && self.showDetails) else { return }
            if self.needsActivity && value != self.activity { self.activity = value }
            if self.awaitingDetails { self.awaitingDetails = false }
            let now = Date()
            if self.summaryObserving {
                let counts = IslandCounts(value.tasks, at: now)
                if counts != self.islandCounts { self.islandCounts = counts }
            }
            self.changeBusy(value.tasks.contains { $0.working(at: now) })
            self.sample()
        }
    }

    private func request(_ target: QuotaTarget, now: Date, forced: Bool) {
        let ticket = Ticket()
        jobs[target] = ticket
        var state = states[target] ?? ProviderState()
        state.attempted = now
        state.running = true
        states[target] = state
        let reuse = running(target) && (state.snapshot?.busyInterval(at: now) ?? 60) <= 30
        let brief = running(target) && !forced && !visibleQuota && state.snapshot != nil &&
            (state.snapshot?.accountMarker != nil || state.snapshot?.resets?.count == 0)
        let input = QuotaRequest(target: target, reuse: reuse, brief: brief)
        let lock = target.profileID.map(profileLock)
        let operation = BlockOperation { [weak self, fetch] in
            lock?.lock()
            defer { lock?.unlock() }
            guard !ticket.isCancelled else { return }
            let result = fetch(input) { ticket.isCancelled }
            Task { @MainActor [weak self] in
                guard let self, self.jobs[target] === ticket, !ticket.isCancelled else { return }
                self.jobs.removeValue(forKey: target)
                self.finish(input, result: result)
            }
        }
        if target == .codex { operation.queuePriority = .high }
        workers.addOperation(operation)
    }

    private func finish(_ request: QuotaRequest, result: Result<QuotaSnapshot, QuotaFailure>) {
        let target = request.target
        let now = Date()
        guard var state = states[target] else { return }
        state.running = false
        switch result {
        case .success(var value):
            let old = state.snapshot
            if request.brief, let old, let marker = value.accountMarker, marker == old.accountMarker,
               old.resets?.count == value.resets?.count, value.resets?.expiries.isEmpty == true,
               let known = old.resets?.expiries, known.allSatisfy({ $0 > now }) {
                value.resets?.expiries = known
            }
            state.schedule.received(value, replacing: old, active: running(target), now: now)
            // Resuming after sleep or a network failure has no displayed snapshot.
            // The tracker retains the last identity and handles real account changes.
            if let old, old.accountMarker != value.accountMarker || old.plan != value.plan {
                state.notice = nil
            }
            state.snapshot = value
            state.lastSuccess = value.updatedAt
            state.error = nil
            states[target] = state
            observe(value, for: target)
        case .failure(let error):
            state.lastSuccess = state.updatedAt
            state.snapshot = nil
            state.notice = nil
            state.error = error
            state.schedule.failed()
            states[target] = state
        }
        if request.reuse && !running(target) { pool.discard() }
        schedule()
    }

    private func checkPermission(request: Bool) {
        permissionJob?.cancel()
        permissionJob = Task { [weak self, permission] in
            let granted = await permission(request)
            if !Task.isCancelled { self?.notificationsBlocked = !granted }
            return granted
        }
    }

    private func observe(_ value: QuotaSnapshot, for target: QuotaTarget) {
        guard options.wantsNotifications else { return }
        let now = Date()
        if let existing = states[target]?.notice,
           now.timeIntervalSince(existing.measuredAt) >= 600 || existing.window.isDue(at: now) ||
            !value.groups.contains(where: { group in group.name == existing.group && group.windows.contains { window in
                window.minutes == existing.window.minutes && window.label == existing.window.label &&
                    (window.remaining ?? 100) <= (existing.window.remaining ?? 0)
            } }) {
            states[target]?.notice = nil
        }
        guard let notice = trackers[target, default: QuotaAlertTracker()].observe(value, options: options, now: now)
        else { return }
        states[target]?.notice = notice
        let key = target.profileID?.uuidString ?? target.provider.rawValue
        let label = [target.provider.title, alias(target)].compactMap { $0 }.joined(separator: " · ")
        deliveries[target]?.cancel()
        deliveries[target] = Task { [weak self, permissionJob, delivery] in
            if let job = permissionJob, !(await job.value) { return }
            guard !Task.isCancelled else { return }
            let success = await delivery(notice, label, key)
            if !success && !Task.isCancelled { self?.notificationsBlocked = true }
        }
    }

    // MARK: - Separate official Codex sign-ins
    func canUse(_ labels: AccountLabels, for target: QuotaTarget) -> Bool {
        guard target == .codex || profiles.contains(where: { $0.target == target }),
              labels.validated == labels else { return false }
        return labels.name.isEmpty || available(labels.name, for: target)
    }

    private func available(_ name: String, for target: QuotaTarget) -> Bool {
        guard !["本机账号", "local account"].contains(name.lowercased()) else { return false }
        if target != .codex && localLabels.name.caseInsensitiveCompare(name) == .orderedSame { return false }
        return !profiles.contains { $0.target != target && $0.label.caseInsensitiveCompare(name) == .orderedSame }
    }

    private func numberedName(for target: QuotaTarget) -> String {
        var number = 1
        while true {
            let name = L10n.t("账号 \(number)", "Account \(number)")
            if available(name, for: target) { return name }
            number += 1
        }
    }

    private func saveProfiles() {
        defaults.set(try? JSONEncoder().encode(profiles), forKey: "quotaProfiles.v1")
    }

    @discardableResult
    func addProfile(method: CodexLoginMethod = .browser) -> UUID? {
        guard !suspended, !screenOff, managing == nil else { return nil }
        let id = UUID()
        // The random ID isolates the official sign-in. A name is never a
        // prerequisite. Keep an interrupted login recoverable by its ID.
        profiles.append(CodexProfile(id: id, label: numberedName(for: .profile(id)), connected: false, enabled: false))
        saveProfiles()
        manage(.signIn(method), id: id)
        return id
    }

    func organize(_ target: QuotaTarget, labels: AccountLabels) {
        guard canUse(labels, for: target) else { return }
        if target == .codex {
            localLabels = labels
            defaults.set(try? JSONEncoder().encode(labels), forKey: "quotaLocalLabels.v1")
        } else if let i = profiles.firstIndex(where: { $0.target == target }) {
            var metadata = labels
            if metadata.name.isEmpty { metadata.name = numberedName(for: target) }
            profiles[i].labels = metadata
            saveProfiles()
        }
    }

    func setProfile(_ id: UUID, enabled: Bool) {
        guard managing != id, let i = profiles.firstIndex(where: { $0.id == id }), profiles[i].connected else { return }
        profiles[i].enabled = enabled
        saveProfiles()
        update()
    }

    func cancelLogin() {
        guard accountAction?.isLogin == true else { return }
        devicePrompt = nil
        managedTicket?.cancel()
        managedTicket = nil
        managing = nil
        accountAction = nil
        update()
    }

    func manage(_ action: CodexAccountAction, id: UUID) {
        guard managing == nil, !suspended, !screenOff, profiles.contains(where: { $0.id == id }) else { return }
        let ticket = Ticket()
        managedTicket = ticket
        profileIssues.removeValue(forKey: id)
        managing = id
        accountAction = action
        update()
        let lock = profileLock(id)
        accountWorker.addOperation { [weak self, accountRunner] in
            lock.lock()
            defer { lock.unlock() }
            guard !ticket.isCancelled else { return }
            let result = accountRunner(action, id, { ticket.isCancelled }) { [weak self] prompt in
                Task { @MainActor [weak self] in
                    guard let self, self.managedTicket === ticket, !ticket.isCancelled,
                          action == .signIn(.deviceCode) else { return }
                    self.devicePrompt = prompt
                }
            }
            Task { @MainActor [weak self] in
                guard let self, self.managedTicket === ticket,
                      let i = self.profiles.firstIndex(where: { $0.id == id }) else { return }
                self.managedTicket = nil
                self.devicePrompt = nil
                self.managing = nil
                self.accountAction = nil
                switch result {
                case .success(let hint):
                    if action.isLogin {
                        var account = self.profiles[i]
                        if !account.connected { account.enabled = true }
                        account.connected = true
                        account.hint = CodexProfile.checkedHint(hint)
                        account.signedInAt = Date()
                        self.profiles[i] = account
                    } else {
                        self.profiles.remove(at: i)
                        self.profileLocks.removeValue(forKey: id)
                        self.setInterval(0, for: .profile(id))
                    }
                    self.saveProfiles()
                case .failure(let error):
                    if error != .cancelled { self.profileIssues[id] = error }
                }
                self.update()
            }
        }
    }

    #if SKYLIGHT_TEST
    func preview(_ data: [QuotaProvider: ProviderState], tasks: [CodexActivity], details: Bool = true,
                 extra: [(CodexProfile, ProviderState)] = [], config: QuotaOptions = .init()) {
        profiles = extra.map(\.0)
        options = config
        enabled = Set(data.keys)
        states = Dictionary(uniqueKeysWithValues: data.map { (QuotaTarget.current($0.key), $0.value) } +
            extra.map { ($0.0.target, $0.1) })
        activity = .ready(tasks)
        localBusy = tasks.contains { $0.working(at: Date()) }
        showDetails = details
        activityEnabled = true
    }
    #endif
}
