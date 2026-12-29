import AppKit
import Combine
import Foundation
import UserNotifications

struct RealtimeSpeedPoint: Identifiable {
    let id: Date
    let downBps: Double
    let upBps: Double
}

struct TrafficQuotaConfig: Codable, Equatable {
    var monthlyEnabled: Bool = false
    var monthlyLimitGB: Double = 100.0
    var weeklyEnabled: Bool = false
    var weeklyLimitGB: Double = 30.0
    var dailyEnabled: Bool = false
    var dailyLimitGB: Double = 5.0
    var alertThresholdPercent: Double = 80.0
    var networkLimitsGB: [String: Double] = [:]

    var abnormalUploadEnabled: Bool = true
    var abnormalUploadMBps: Double = 5.0
    var abnormalUploadSeconds: Int = 10
}

enum TrafficExportFormat {
    case csv
    case json
}

// Stop the producer first, then drain queued frames even if the main run loop is exiting.
private final class SampleInbox: @unchecked Sendable {
    private let lock = NSLock()
    private var frames: [TrafficSampleFrame] = []
    func append(_ frame: TrafficSampleFrame) {
        lock.lock()
        defer { lock.unlock() }
        frames.append(frame)
    }
    func take() -> [TrafficSampleFrame] {
        lock.lock()
        defer { lock.unlock() }
        defer { frames = [] }
        return frames
    }
}

@MainActor
final class TrafficManager: ObservableObject {
    // Route 3 Decoupled Engines
    let collector: TrafficCollectorEngine
    let controlEngine: TrafficControlEngine
    private let store: TrafficStore?
    var backupStore: TrafficStore? { store }

    // Navigation & Filter State
    @Published var subTab: TrafficSubTab = .overview {
        didSet { if subTab == .analysis { refreshAnalysis() } }
    }
    @Published var analysisDimension: TrafficAnalysisDimension = .apps {
        didSet {
            if analysisDimension == .hosts && selectedAnalysisAppID != nil {
                selectedAnalysisAppID = nil
            }
        }
    }
    @Published var analysisChartMode: TrafficChartMode = .curve
    @Published var analysisRange: TrafficTimeRange = .thisMonth {
        didSet { refreshAnalysis() }
    }
    @Published var selectedNetworkID: String? = nil {
        didSet {
            refreshOverview()
            refreshAnalysis()
        }
    }
    @Published var selectedAnalysisAppID: String? = nil {
        didSet { refreshAnalysis() }
    }
    @Published var realtimeWindow: TrafficRealtimeWindow = .sixtySeconds
    @Published var realtimeFilterAppID: String? = nil

    // Live Telemetry (1s tick)
    @Published var monitoringEnabled: Bool {
        didSet {
            defaults.set(monitoringEnabled, forKey: Self.monitoringEnabledKey)
            if monitoringEnabled {
                startMonitoring()
            } else {
                stopMonitoring()
            }
        }
    }
    @Published private(set) var isRunning = false
    @Published private(set) var liveDownloadBps: Double = 0
    @Published private(set) var liveUploadBps: Double = 0
    @Published private(set) var liveLanDownloadBps: Double = 0
    @Published private(set) var liveLanUploadBps: Double = 0
    @Published private(set) var activeProcesses: [LiveProcessSample] = []
    @Published private(set) var currentNetwork: TrafficNetworkInfo = TrafficNetworkInfo(
        id: "default", name: "Wi-Fi", kind: .wifi, interfaceName: "en0", gatewayMAC: "", lastSeen: Date()
    )
    @Published private(set) var knownNetworks: [TrafficNetworkInfo] = []

    // Rolling 15-minute live history (900 seconds max)
    @Published private(set) var globalLiveHistory: [RealtimeSpeedPoint] = []
    private var appLiveHistory: [String: [RealtimeSpeedPoint]] = [:]

    // Overview & Analysis Snapshots
    @Published private(set) var monthSummary: TrafficMonthSummary = .empty
    @Published private(set) var last7Days: [TrafficDaySummary] = []
    @Published private(set) var topMonthApps: [TrafficAppUsage] = []
    @Published private(set) var recent7DayApps: [TrafficAppUsage] = []

    @Published private(set) var analysisApps: [TrafficAppUsage] = []
    @Published private(set) var analysisTimeline: [TrafficTimelinePoint] = []
    @Published private(set) var analysisHeatmap: [TrafficHeatmapCell] = []
    @Published private(set) var analysisHosts: [TrafficHostGroup] = []

    // Quotas, Rules & Alerts
    @Published var quota: TrafficQuotaConfig {
        didSet { saveQuotaConfig() }
    }
    @Published private(set) var rules: [TrafficRule] = []
    @Published private(set) var alerts: [TrafficAlertRecord] = []
    @Published var unreadAlertCount: Int = 0
    @Published var lastControlBanner: String? = nil

    // Batched DB Write Buffers
    private var pendingAppDeltas: [String: TrafficBucketDelta] = [:]
    private var pendingHostDeltas: [String: TrafficHostDelta] = [:]
    private var inbox = SampleInbox()
    private var pendingTime: Date?
    private var ticksSinceFlush = 0
    private var ticksSinceDashboardRefresh = 0
    private var highUploadStreakSeconds = 0
    private var alertCooldowns: [String: Date] = [:]
    private final class Observer {
        var token: NSObjectProtocol?
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }
    }
    private let terminationObserver = Observer()

    private static let quotaDefaultsKey = "SkylightTrafficQuotaConfig"
    private static let rulesDefaultsKey = "SkylightTrafficRules"
    private static let monitoringEnabledKey = "SkylightTrafficMonitoringEnabled"
    private let defaults: UserDefaults
    private var storedNetworkNames: [String: String] = [:]

    init(
        collector: TrafficCollectorEngine = UserSpaceTrafficCollector(),
        controlEngine: TrafficControlEngine = UserSpaceTrafficControlEngine(),
        store: TrafficStore? = TrafficStore(),
        initiallyEnabled: Bool? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.collector = collector
        self.controlEngine = controlEngine
        self.store = store
        self.defaults = defaults
        self.monitoringEnabled = initiallyEnabled ?? defaults.object(forKey: Self.monitoringEnabledKey) as? Bool ?? true

        if let data = defaults.data(forKey: Self.quotaDefaultsKey),
           let decoded = try? JSONDecoder().decode(TrafficQuotaConfig.self, from: data) {
            self.quota = decoded
        } else {
            self.quota = TrafficQuotaConfig()
        }

        if let data = defaults.data(forKey: Self.rulesDefaultsKey),
           let decoded = try? JSONDecoder().decode([TrafficRule].self, from: data) {
            self.rules = decoded
        }

        // Pre-seed 60 empty points so the live curve looks continuous immediately
        let now = Date()
        self.globalLiveHistory = (0..<60).map { offset in
            RealtimeSpeedPoint(id: now.addingTimeInterval(Double(offset - 59)), downBps: 0, upBps: 0)
        }

        terminationObserver.token = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.shutdown() }
        }
    }

    func startMonitoring() {
        guard monitoringEnabled, !isRunning else { return }
        isRunning = true
        refreshAllSnapshots()
        let session = SampleInbox()
        inbox = session
        collector.onSample = { [weak self] frame in
            session.append(frame)
            Task { @MainActor [weak self] in
                guard let self, self.isRunning, self.inbox === session else { return }
                for sample in session.take() { self.handleSample(sample) }
            }
        }
        collector.start()
        requestNotificationPermissionIfAvailable()
    }

    func stopMonitoring() {
        collector.stop()
        collector.onSample = nil
        for frame in inbox.take() { handleSample(frame) }
        flushPendingToStore(sync: true)
        ticksSinceFlush = 0
        ticksSinceDashboardRefresh = 0
        isRunning = false
        liveDownloadBps = 0
        liveUploadBps = 0
        liveLanDownloadBps = 0
        liveLanUploadBps = 0
        activeProcesses = []
        highUploadStreakSeconds = 0
    }

    func shutdown() {
        stopMonitoring()
    }

    #if SKYLIGHT_TEST
    func previewTraffic() {
        globalLiveHistory = (0..<60).map { i in
            let x = Double(i)
            return RealtimeSpeedPoint(id: Date(timeIntervalSince1970: x),
                downBps: (19 + 4 * sin(x * 0.46) + 2.4 * cos(x * 0.89)) * 1e6, upBps: 1.2e6)
        }
        liveDownloadBps = globalLiveHistory.last!.downBps
        liveUploadBps = 1.2e6
        activeProcesses = [LiveProcessSample(pid: 0, processName: "Safari", appID: "com.apple.Safari",
                            appName: "Safari", bundlePath: "/Applications/Safari.app", rxBps: liveDownloadBps,
                            txBps: liveUploadBps, lanRxBps: 0, lanTxBps: 0, isProxy: false, usesProxy: false, isLocalOnly: false)]
    }
    #endif

    // MARK: - Live Sample Handling

    private func handleSample(_ frame: TrafficSampleFrame) {
        let elapsed = max(0.25, frame.elapsedSeconds)
        let downBps = Double(frame.internetRxBytes) / elapsed
        let upBps = Double(frame.internetTxBytes) / elapsed
        let lanDownBps = Double(frame.lanRxBytes) / elapsed
        let lanUpBps = Double(frame.lanTxBytes) / elapsed

        if liveDownloadBps != downBps { liveDownloadBps = downBps }
        if liveUploadBps != upBps { liveUploadBps = upBps }
        if liveLanDownloadBps != lanDownBps { liveLanDownloadBps = lanDownBps }
        if liveLanUploadBps != lanUpBps { liveLanUploadBps = lanUpBps }
        if activeProcesses != frame.activeProcesses { activeProcesses = frame.activeProcesses }

        var resolvedNetwork = frame.network
        if let customName = storedNetworkNames[resolvedNetwork.id], !customName.isEmpty {
            resolvedNetwork.name = customName
        }
        if resolvedNetwork.id != currentNetwork.id {
            store?.upsertNetwork(resolvedNetwork)
            refreshMetadata()
            currentNetwork = resolvedNetwork
        } else if resolvedNetwork.name != currentNetwork.name || resolvedNetwork.kind != currentNetwork.kind {
            currentNetwork = resolvedNetwork
        }

        // Append global rolling history in a single published update (keep 900s = 15m), resetting across large sleep/pause gaps.
        var nextGlobal = globalLiveHistory
        if let last = nextGlobal.last, frame.timestamp.timeIntervalSince(last.id) > 15 {
            nextGlobal = (0..<59).map { offset in
                RealtimeSpeedPoint(id: frame.timestamp.addingTimeInterval(Double(offset - 59)), downBps: 0, upBps: 0)
            }
        }
        nextGlobal.append(RealtimeSpeedPoint(id: frame.timestamp, downBps: downBps, upBps: upBps))
        if nextGlobal.count > 900 {
            nextGlobal.removeFirst(nextGlobal.count - 900)
        }
        globalLiveHistory = nextGlobal

        // Update per-app rolling history for active non-zero apps + currently filtered app
        var frameAppRates: [String: (Double, Double)] = [:]
        for proc in frame.activeProcesses where !proc.isProxy {
            let cur = frameAppRates[proc.appID] ?? (0, 0)
            frameAppRates[proc.appID] = (cur.0 + proc.rxBps, cur.1 + proc.txBps)
        }
        if let filterID = realtimeFilterAppID, frameAppRates[filterID] == nil {
            frameAppRates[filterID] = (0, 0)
        }
        for (appID, rates) in frameAppRates {
            var arr = appLiveHistory.removeValue(forKey: appID) ?? []
            arr.append(RealtimeSpeedPoint(id: frame.timestamp, downBps: rates.0, upBps: rates.1))
            if arr.count > 900 {
                arr.removeFirst(arr.count - 900)
            }
            appLiveHistory[appID] = arr
        }
        // Keep appLiveHistory bounded
        if appLiveHistory.count > 80 {
            let activeSet = Set(frameAppRates.keys)
            for key in Array(appLiveHistory.keys) where !activeSet.contains(key) && key != realtimeFilterAppID {
                appLiveHistory.removeValue(forKey: key)
                if appLiveHistory.count <= 60 { break }
            }
        }

        // Keep a batch within one SQLite minute, even across midnight.
        if let pendingTime, Int64(pendingTime.timeIntervalSince1970) / 60 != Int64(frame.timestamp.timeIntervalSince1970) / 60 {
            flushPendingToStore()
        }
        pendingTime = frame.timestamp
        // Accumulate DB deltas
        for d in frame.appDeltas where d.rxBytes != 0 || d.txBytes != 0 || d.lanRxBytes != 0 || d.lanTxBytes != 0 {
            let key = "\(d.networkID)|\(d.appID)"
            if let old = pendingAppDeltas[key] {
                pendingAppDeltas[key] = TrafficBucketDelta(
                    networkID: d.networkID,
                    appID: d.appID,
                    appName: d.appName,
                    bundlePath: d.bundlePath.isEmpty ? old.bundlePath : d.bundlePath,
                    rxBytes: old.rxBytes + d.rxBytes,
                    txBytes: old.txBytes + d.txBytes,
                    lanRxBytes: old.lanRxBytes + d.lanRxBytes,
                    lanTxBytes: old.lanTxBytes + d.lanTxBytes,
                    isProxy: d.isProxy
                )
            } else {
                pendingAppDeltas[key] = d
            }
        }
        for h in frame.hostDeltas where h.rxBytes != 0 || h.txBytes != 0 {
            let key = "\(h.networkID)|\(h.appID)|\(h.host)"
            if let old = pendingHostDeltas[key] {
                pendingHostDeltas[key] = TrafficHostDelta(
                    networkID: h.networkID,
                    appID: h.appID,
                    domain: h.domain,
                    host: h.host,
                    rxBytes: old.rxBytes + h.rxBytes,
                    txBytes: old.txBytes + h.txBytes
                )
            } else {
                pendingHostDeltas[key] = h
            }
        }

        // Evaluate abnormal upload in real time
        evaluateAbnormalUpload(upBps: upBps, frame: frame)

        // Periodic SQLite flush every 5s
        ticksSinceFlush += 1
        if ticksSinceFlush >= 5 {
            ticksSinceFlush = 0
            flushPendingToStore(sync: false)
        }

        // Periodic UI summary & quota check every 10s
        ticksSinceDashboardRefresh += 1
        // Preserve one-second counters and alerts. Back off only expensive idle SQL refreshes.
        let idle = downBps + upBps + lanDownBps + lanUpBps == 0
        if ticksSinceDashboardRefresh >= (idle ? 30 : 10) {
            ticksSinceDashboardRefresh = 0
            refreshOverview(checkQuota: true)
            if subTab == .analysis {
                refreshAnalysis()
            }
        }
    }

    func flushPendingToStore(sync: Bool = false) {
        let appBatch = Array(pendingAppDeltas.values)
        let hostBatch = Array(pendingHostDeltas.values)
        pendingAppDeltas.removeAll(keepingCapacity: true)
        pendingHostDeltas.removeAll(keepingCapacity: true)
        let timestamp = pendingTime ?? Date()
        pendingTime = nil
        guard !appBatch.isEmpty || !hostBatch.isEmpty else {
            if sync { store?.drain() }
            return
        }
        store?.upsertNetwork(currentNetwork)
        store?.recordBatch(appDeltas: appBatch, hostDeltas: hostBatch, at: timestamp, sync: sync)
    }

    // MARK: - Realtime Filtered Series

    func realtimePoints() -> [RealtimeSpeedPoint] {
        let windowSeconds = TimeInterval(realtimeWindow.rawValue)
        let now = globalLiveHistory.last?.id ?? Date()
        let cutoff = now.addingTimeInterval(-windowSeconds)
        if let appID = realtimeFilterAppID {
            let recent = (appLiveHistory[appID] ?? []).filter { $0.id >= cutoff }
            if recent.isEmpty {
                return [
                    RealtimeSpeedPoint(id: cutoff, downBps: 0, upBps: 0),
                    RealtimeSpeedPoint(id: now, downBps: 0, upBps: 0)
                ]
            }
            if let first = recent.first, first.id.timeIntervalSince(cutoff) > 2 {
                return [RealtimeSpeedPoint(id: cutoff, downBps: 0, upBps: 0),
                        RealtimeSpeedPoint(id: first.id.addingTimeInterval(-1), downBps: 0, upBps: 0)] + recent
            }
            return recent
        }
        return globalLiveHistory.filter { $0.id >= cutoff }
    }

    func filteredLiveSpeed() -> (down: Double, up: Double) {
        guard let appID = realtimeFilterAppID else {
            return (liveDownloadBps, liveUploadBps)
        }
        let matching = activeProcesses.filter { $0.appID == appID && !$0.isProxy }
        let down = matching.reduce(0.0) { $0 + $1.rxBps }
        let up = matching.reduce(0.0) { $0 + $1.txBps }
        return (down, up)
    }

    func activeAppName(for appID: String) -> String {
        if let proc = activeProcesses.first(where: { $0.appID == appID }) {
            return proc.appName
        }
        if let app = analysisApps.first(where: { $0.appID == appID }) {
            return app.appName
        }
        if let app = topMonthApps.first(where: { $0.appID == appID }) {
            return app.appName
        }
        if let app = recent7DayApps.first(where: { $0.appID == appID }) {
            return app.appName
        }
        return appID
    }

    // MARK: - Dashboard Refresh Queries

    private let queries = DispatchQueue(label: "local.skylight.traffic.queries", qos: .utility)
    private var overviewRevision = 0
    private var analysisRevision = 0
    private var metadataRevision = 0
    private var ruleTotals: [UUID: Int64] = [:]
    private var needsQuotaCheck = false

    private func refreshMetadata() {
        guard let store else { return }
        metadataRevision += 1
        let revision = metadataRevision
        queries.async { [weak self] in
            let networks = store.networks()
            let alerts = store.recentAlerts(limit: 40)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.metadataRevision == revision else { return }
                self.knownNetworks = networks
                self.storedNetworkNames = Dictionary(uniqueKeysWithValues: networks.map { ($0.id, $0.name) })
                if let saved = self.storedNetworkNames[self.currentNetwork.id], !saved.isEmpty, self.currentNetwork.name != saved {
                    self.currentNetwork.name = saved
                }
                self.alerts = alerts
            }
        }
    }

    func refreshAllSnapshots() {
        flushPendingToStore()
        refreshMetadata()
        refreshOverview()
        if subTab == .analysis { refreshAnalysis() }
    }

    func refreshOverview(checkQuota: Bool = false) {
        guard let store else { return }
        overviewRevision += 1
        needsQuotaCheck = needsQuotaCheck || checkQuota
        let revision = overviewRevision
        let selected = selectedNetworkID
        let network = currentNetwork.id
        let tracked = rules
        let networkQuota = quota.networkLimitsGB[network] != nil
        let now = Date()
        let cal = Calendar.current
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        let sevenDaysAgo = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now)) ?? now

        queries.async { [weak self] in
            let summary = store.monthSummary(now: now, networkID: selected)
            let days = store.last7Days(now: now, networkID: selected)
            let top = store.topApps(from: monthStart, to: now, networkID: selected, includeProxy: false, limit: 12)
            let recent = store.topApps(from: sevenDaysAgo, to: now, networkID: nil, includeProxy: false, limit: 30)
            let global = selected == nil ? summary : store.monthSummary(now: now)
            let networkBytes = !networkQuota ? 0 : (selected == network ? summary : store.monthSummary(now: now, networkID: network)).totalBytes
            let totals = tracked.reduce(into: [UUID: Int64]()) { totals, rule in
                totals[rule.id] = Self.readUsage(for: rule, store: store, now: now)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.overviewRevision == revision else { return }
                self.ruleTotals = totals
                self.monthSummary = summary
                self.last7Days = days
                self.topMonthApps = top
                self.recent7DayApps = recent
                if self.needsQuotaCheck && self.isRunning && network == self.currentNetwork.id {
                    self.needsQuotaCheck = false
                    self.evaluateQuotaAlerts(global: global, networkBytes: networkBytes)
                }
            }
        }
    }

    func refreshAnalysis() {
        guard let store, subTab == .analysis else { return }
        analysisRevision += 1
        let revision = analysisRevision
        let network = selectedNetworkID
        let app = selectedAnalysisAppID
        let now = Date()
        let bounds = analysisRange.bounds(now: now)
        queries.async { [weak self] in
            let apps = store.topApps(from: bounds.start, to: bounds.end, networkID: network, includeProxy: false, limit: 100)
            let timeline = store.timeline(from: bounds.start, to: bounds.end, bucketSeconds: bounds.bucketSeconds,
                                          networkID: network, appID: app)
            let heatmap = store.heatmap(now: now, networkID: network, appID: app)
            let hosts = store.hostGroups(from: bounds.start, to: bounds.end, networkID: network, appID: app, limit: 40)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.analysisRevision == revision, self.subTab == .analysis else { return }
                self.analysisApps = apps
                self.analysisTimeline = timeline
                self.analysisHeatmap = heatmap
                self.analysisHosts = hosts
            }
        }
    }

    func drillIntoApp(_ appID: String) {
        selectedAnalysisAppID = appID
        analysisDimension = .apps
        subTab = .analysis
    }

    func inspectAppRealtime(_ appID: String) {
        realtimeFilterAppID = appID
        subTab = .realtime
    }

    func renameNetwork(id: String, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        storedNetworkNames[id] = trimmed
        store?.renameNetwork(id: id, name: trimmed)
        refreshMetadata()
        if currentNetwork.id == id {
            currentNetwork.name = trimmed
        }
    }

    func tableCounts() async -> (apps: Int64, hosts: Int64, alerts: Int64) {
        guard let store else { return (0, 0, 0) }
        return await Task.detached(priority: .utility) {
            store.tableCounts()
        }.value
    }

    func pruneHistory(before cutoff: Int64, compact: Bool) async -> Bool {
        await cleanHistory(categories: [.trafficApps, .trafficHosts, .trafficAlerts], before: cutoff, compact: compact)
    }

    func cleanHistory(categories: Set<StorageCategory>, before cutoff: Int64?, compact: Bool) async -> Bool {
        if cutoff == nil {
            if categories.contains(.trafficApps) {
                pendingAppDeltas.removeAll()
                analysisRevision += 1
                analysisApps = []
                analysisTimeline = []
                analysisHeatmap = []
            }
            if categories.contains(.trafficHosts) {
                pendingHostDeltas.removeAll()
                analysisHosts = []
            }
            if categories.contains(.trafficAlerts) {
                unreadAlertCount = 0
                alertCooldowns.removeAll()
            }
        }
        // Enqueue pending batch asynchronously onto the serial store queue so @MainActor never blocks
        // while still guaranteeing FIFO ordering ahead of the detached store operation below.
        flushPendingToStore(sync: false)
        guard let store else { return true }
        return await Task.detached(priority: .utility) {
            store.clean(categories: categories, before: cutoff, compact: compact)
        }.value
    }

    func compressHistory(categories: Set<StorageCategory>, before cutoff: Int64) async -> Bool {
        flushPendingToStore(sync: false)
        guard let store else { return true }
        return await Task.detached(priority: .utility) {
            store.compress(categories: categories, before: cutoff)
        }.value
    }

    func pruneOldestHistory(limit: Int, compact: Bool = true) async -> (removed: Int, compacted: Bool) {
        flushPendingToStore(sync: false)
        guard let store else { return (0, true) }
        return await Task.detached(priority: .utility) {
            store.pruneOldest(limit: limit, compact: compact)
        }.value
    }

    func clearAllHistory() {
        _ = inbox.take()
        pendingAppDeltas.removeAll()
        pendingHostDeltas.removeAll()
        analysisRevision += 1
        analysisApps = []
        analysisTimeline = []
        analysisHeatmap = []
        analysisHosts = []
        alertCooldowns.removeAll()
        store?.clearHistory()
        unreadAlertCount = 0
        refreshAllSnapshots()
    }

    // MARK: - Rules & Quotas (Route 3)

    @discardableResult
    func addRule(_ rule: TrafficRule) -> TrafficControlResult {
        let result = controlEngine.applyRule(rule)
        switch result {
        case .applied:
            rules.insert(rule, at: 0)
            saveRules()
            lastControlBanner = nil
        case .requiresSystemExtension:
            lastControlBanner = L10n.t(
                "「\(rule.kind.title)」需要安装已签名的 Network Extension 系统扩展插件；当前运行在零权限监控模式（配额提醒与异常上传告警已可直接生效）。",
                "\"\(rule.kind.title)\" requires a signed Network Extension plugin. Currently running in zero-privilege monitor mode (quota & upload alerts work out of the box)."
            )
        case .failed(let message):
            lastControlBanner = message
        }
        return result
    }

    func toggleRule(id: UUID) {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[idx].enabled.toggle()
        saveRules()
    }

    func deleteRule(id: UUID) {
        controlEngine.removeRule(id: id)
        rules.removeAll { $0.id == id }
        saveRules()
    }

    func usageBytes(for rule: TrafficRule) -> Int64 {
        ruleTotals[rule.id] ?? 0
    }

    nonisolated private static func readUsage(for rule: TrafficRule, store: TrafficStore, now: Date) -> Int64 {
        let cal = Calendar.current
        let start: Date
        switch rule.period {
        case .daily:
            start = cal.startOfDay(for: now)
        case .weekly:
            start = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now)) ?? now
        case .monthly:
            start = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        }
        return store.appTotal(appID: rule.appID, start: start, end: now)
    }

    private func evaluateAbnormalUpload(upBps: Double, frame: TrafficSampleFrame) {
        guard quota.abnormalUploadEnabled else {
            highUploadStreakSeconds = 0
            return
        }
        let thresholdBps = max(0.2, quota.abnormalUploadMBps) * 1_000_000.0
        if upBps >= thresholdBps {
            highUploadStreakSeconds += 1
            if highUploadStreakSeconds >= max(3, quota.abnormalUploadSeconds) {
                highUploadStreakSeconds = 0
                let topUploader = frame.activeProcesses
                    .filter { !$0.isProxy }
                    .max(by: { $0.txBps < $1.txBps })
                let appLabel = topUploader?.appName ?? L10n.t("未知进程", "Unknown")
                let title = L10n.t("异常上传速率告警", "Abnormal Upload Spike")
                let detail = L10n.t(
                    "检测到持续高速上传（\(TrafficFormatter.speed(upBps))），主要来源：\(appLabel)",
                    "Sustained high upload (\(TrafficFormatter.speed(upBps))) led by \(appLabel)"
                )
                triggerAlert(
                    cooldownKey: "abnormal_upload:\(topUploader?.appID ?? "global")",
                    cooldownSeconds: 300,
                    kind: "abnormal_upload",
                    title: title,
                    detail: detail,
                    appID: topUploader?.appID ?? "",
                    valueBytes: Int64(upBps)
                )
            }
        } else {
            highUploadStreakSeconds = max(0, highUploadStreakSeconds - 1)
        }
    }

    private func evaluateQuotaAlerts(global: TrafficMonthSummary, networkBytes: Int64) {
        let ratio = max(0.1, min(1.0, quota.alertThresholdPercent / 100.0))

        if quota.monthlyEnabled && quota.monthlyLimitGB > 0 {
            let limitBytes = TrafficFormatter.quotaBytes(quota.monthlyLimitGB)
            let used = global.totalBytes
            checkQuotaThreshold(key: "quota_month", label: L10n.t("本月总流量", "Monthly Total"), used: used, limit: limitBytes, ratio: ratio)
        }
        if quota.weeklyEnabled && quota.weeklyLimitGB > 0 {
            let limitBytes = TrafficFormatter.quotaBytes(quota.weeklyLimitGB)
            let used = global.weekBytes
            checkQuotaThreshold(key: "quota_week", label: L10n.t("近 7 天流量", "Weekly Total"), used: used, limit: limitBytes, ratio: ratio)
        }
        if quota.dailyEnabled && quota.dailyLimitGB > 0 {
            let limitBytes = TrafficFormatter.quotaBytes(quota.dailyLimitGB)
            let used = global.todayBytes
            checkQuotaThreshold(key: "quota_day", label: L10n.t("今日流量", "Daily Total"), used: used, limit: limitBytes, ratio: ratio)
        }

        // Per-network limit
        if let netLimitGB = quota.networkLimitsGB[currentNetwork.id], netLimitGB > 0 {
            let limitBytes = TrafficFormatter.quotaBytes(netLimitGB)
            let used = networkBytes
            checkQuotaThreshold(
                key: "quota_net:\(currentNetwork.id)",
                label: "\(currentNetwork.name) (\(L10n.t("本月", "Month")))",
                used: used,
                limit: limitBytes,
                ratio: ratio
            )
        }

        // Per-app quota rules
        for rule in rules where rule.enabled && rule.kind == .quotaAlert && rule.limitGB > 0 {
            let limitBytes = TrafficFormatter.quotaBytes(rule.limitGB)
            let used = usageBytes(for: rule)
            checkQuotaThreshold(
                key: "quota_app:\(rule.id.uuidString)",
                label: "\(rule.appName) (\(rule.period.title))",
                used: used,
                limit: limitBytes,
                ratio: ratio,
                appID: rule.appID
            )
        }
    }

    private func checkQuotaThreshold(key: String, label: String, used: Int64, limit: Int64, ratio: Double, appID: String = "") {
        guard limit > 0 else { return }
        let pct = Double(used) / Double(limit)
        if pct >= 1.0 {
            triggerAlert(
                cooldownKey: "\(key):100",
                cooldownSeconds: 3600,
                kind: "quota_exceeded",
                title: L10n.t("\(label)已超出配额", "\(label) Quota Exceeded"),
                detail: L10n.t(
                    "已使用 \(TrafficFormatter.bytes(used)) / 上限 \(TrafficFormatter.bytes(limit))",
                    "Used \(TrafficFormatter.bytes(used)) / Limit \(TrafficFormatter.bytes(limit))"
                ),
                appID: appID,
                valueBytes: used
            )
        } else if pct >= ratio {
            let pctInt = Int((pct * 100).rounded())
            triggerAlert(
                cooldownKey: "\(key):warn",
                cooldownSeconds: 3600,
                kind: "quota_warning",
                title: L10n.t("\(label)已达 \(pctInt)%", "\(label) Reached \(pctInt)%"),
                detail: L10n.t(
                    "已使用 \(TrafficFormatter.bytes(used)) / 上限 \(TrafficFormatter.bytes(limit))",
                    "Used \(TrafficFormatter.bytes(used)) / Limit \(TrafficFormatter.bytes(limit))"
                ),
                appID: appID,
                valueBytes: used
            )
        }
    }

    private func triggerAlert(cooldownKey: String, cooldownSeconds: TimeInterval, kind: String, title: String, detail: String, appID: String, valueBytes: Int64) {
        let now = Date()
        if let last = alertCooldowns[cooldownKey], now.timeIntervalSince(last) < cooldownSeconds {
            return
        }
        alertCooldowns[cooldownKey] = now
        store?.recordAlert(kind: kind, title: title, detail: detail, appID: appID, valueBytes: valueBytes, at: now)
        unreadAlertCount += 1
        refreshMetadata()
        sendSystemNotification(title: title, body: detail)
    }

    private func requestNotificationPermissionIfAvailable() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendSystemNotification(title: String, body: String) {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let content = UNMutableNotificationContent()
        content.title = "Skylight · \(title)"
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req) { _ in }
    }

    // MARK: - Export

    func exportData(format: TrafficExportFormat) {
        flushPendingToStore()
        guard let store else { return }
        let bounds = analysisRange.bounds(now: Date())
        let panel = NSSavePanel()
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmm"
        let stamp = df.string(from: Date())
        switch format {
        case .csv:
            panel.nameFieldStringValue = "Skylight-Traffic-\(stamp).csv"
            panel.allowedContentTypes = [.commaSeparatedText]
        case .json:
            panel.nameFieldStringValue = "Skylight-Traffic-\(stamp).json"
            panel.allowedContentTypes = [.json]
        }
        panel.canCreateDirectories = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            let network = self.selectedNetworkID
            self.queries.async {
                switch format {
                case .csv:
                    let csv = store.exportCSV(from: bounds.start, to: bounds.end, networkID: network)
                    try? csv.write(to: url, atomically: true, encoding: .utf8)
                case .json:
                    if let data = store.exportJSON(from: bounds.start, to: bounds.end, networkID: network) {
                        try? data.write(to: url)
                    }
                }
            }
        }
    }

    // MARK: - Persistence

    private func saveQuotaConfig() {
        if let data = try? JSONEncoder().encode(quota) {
            defaults.set(data, forKey: Self.quotaDefaultsKey)
        }
    }

    private func saveRules() {
        refreshOverview()
        if let data = try? JSONEncoder().encode(rules) {
            defaults.set(data, forKey: Self.rulesDefaultsKey)
        }
    }
}
