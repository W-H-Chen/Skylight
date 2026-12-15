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

@MainActor
final class TrafficManager: ObservableObject {
    // Route 3 Decoupled Engines
    let collector: TrafficCollectorEngine
    let controlEngine: TrafficControlEngine
    private let store: TrafficStore?

    // Navigation & Filter State
    @Published var subTab: TrafficSubTab = .overview
    @Published var analysisDimension: TrafficAnalysisDimension = .apps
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
            UserDefaults.standard.set(monitoringEnabled, forKey: Self.monitoringEnabledKey)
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
    private var ticksSinceFlush = 0
    private var ticksSinceDashboardRefresh = 0
    private var highUploadStreakSeconds = 0
    private var alertCooldowns: [String: Date] = [:]
    private var terminationObserver: NSObjectProtocol?

    private static let quotaDefaultsKey = "SkylightTrafficQuotaConfig"
    private static let rulesDefaultsKey = "SkylightTrafficRules"
    private static let monitoringEnabledKey = "SkylightTrafficMonitoringEnabled"

    init(
        collector: TrafficCollectorEngine = UserSpaceTrafficCollector(),
        controlEngine: TrafficControlEngine = UserSpaceTrafficControlEngine(),
        store: TrafficStore? = TrafficStore()
    ) {
        self.collector = collector
        self.controlEngine = controlEngine
        self.store = store
        self.monitoringEnabled = UserDefaults.standard.object(forKey: Self.monitoringEnabledKey) as? Bool ?? true

        if let data = UserDefaults.standard.data(forKey: Self.quotaDefaultsKey),
           let decoded = try? JSONDecoder().decode(TrafficQuotaConfig.self, from: data) {
            self.quota = decoded
        } else {
            self.quota = TrafficQuotaConfig()
        }

        if let data = UserDefaults.standard.data(forKey: Self.rulesDefaultsKey),
           let decoded = try? JSONDecoder().decode([TrafficRule].self, from: data) {
            self.rules = decoded
        }

        // Pre-seed 60 empty points so the live curve looks continuous immediately
        let now = Date()
        self.globalLiveHistory = (0..<60).map { offset in
            RealtimeSpeedPoint(id: now.addingTimeInterval(Double(offset - 59)), downBps: 0, upBps: 0)
        }

        self.collector.onSample = { [weak self] frame in
            Task { @MainActor [weak self] in
                self?.handleSample(frame)
            }
        }

        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.shutdown()
            }
        }
    }

    deinit {
        if let observer = terminationObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func startMonitoring() {
        guard monitoringEnabled, !isRunning else { return }
        isRunning = true
        refreshAllSnapshots()
        collector.start()
        requestNotificationPermissionIfAvailable()
    }

    func stopMonitoring() {
        flushPendingToStore(sync: true)
        collector.stop()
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

    // MARK: - Live Sample Handling

    private func handleSample(_ frame: TrafficSampleFrame) {
        let elapsed = max(0.25, frame.elapsedSeconds)
        let downBps = Double(frame.internetRxBytes) / elapsed
        let upBps = Double(frame.internetTxBytes) / elapsed
        let lanDownBps = Double(frame.lanRxBytes) / elapsed
        let lanUpBps = Double(frame.lanTxBytes) / elapsed

        liveDownloadBps = downBps
        liveUploadBps = upBps
        liveLanDownloadBps = lanDownBps
        liveLanUploadBps = lanUpBps
        activeProcesses = frame.activeProcesses

        if frame.network.id != currentNetwork.id || frame.network.name != currentNetwork.name {
            store?.upsertNetwork(frame.network)
            knownNetworks = store?.networks() ?? [frame.network]
        }
        currentNetwork = frame.network

        // Append global rolling history (keep 900s = 15m)
        globalLiveHistory.append(RealtimeSpeedPoint(id: frame.timestamp, downBps: downBps, upBps: upBps))
        if globalLiveHistory.count > 900 {
            globalLiveHistory.removeFirst(globalLiveHistory.count - 900)
        }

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
            var arr = appLiveHistory[appID] ?? []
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

        // Accumulate DB deltas
        for d in frame.appDeltas {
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
        for h in frame.hostDeltas {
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
        if ticksSinceDashboardRefresh >= 10 {
            ticksSinceDashboardRefresh = 0
            refreshOverview()
            if subTab == .analysis {
                refreshAnalysis()
            }
            evaluateQuotaAlerts()
        }
    }

    func flushPendingToStore(sync: Bool = false) {
        let appBatch = Array(pendingAppDeltas.values)
        let hostBatch = Array(pendingHostDeltas.values)
        pendingAppDeltas.removeAll(keepingCapacity: true)
        pendingHostDeltas.removeAll(keepingCapacity: true)
        guard !appBatch.isEmpty || !hostBatch.isEmpty else { return }
        store?.upsertNetwork(currentNetwork)
        store?.recordBatch(appDeltas: appBatch, hostDeltas: hostBatch, at: Date(), sync: sync)
    }

    // MARK: - Realtime Filtered Series

    func realtimePoints() -> [RealtimeSpeedPoint] {
        let windowCount = realtimeWindow.rawValue
        let source: [RealtimeSpeedPoint]
        if let appID = realtimeFilterAppID {
            source = appLiveHistory[appID] ?? []
        } else {
            source = globalLiveHistory
        }
        if source.count <= windowCount {
            return source
        }
        return Array(source.suffix(windowCount))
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

    func refreshAllSnapshots() {
        flushPendingToStore(sync: true)
        knownNetworks = store?.networks() ?? [currentNetwork]
        alerts = store?.recentAlerts(limit: 40) ?? []
        refreshOverview()
        refreshAnalysis()
    }

    func refreshOverview() {
        guard let store else { return }
        let now = Date()
        let cal = Calendar.current
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        let sevenDaysAgo = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now)) ?? now

        monthSummary = store.monthSummary(now: now, networkID: selectedNetworkID)
        last7Days = store.last7Days(now: now, networkID: selectedNetworkID)
        topMonthApps = store.topApps(from: monthStart, to: now, networkID: selectedNetworkID, includeProxy: false, limit: 12)
        recent7DayApps = store.topApps(from: sevenDaysAgo, to: now, networkID: nil, includeProxy: false, limit: 30)
    }

    func refreshAnalysis() {
        guard let store else { return }
        let now = Date()
        let bounds = analysisRange.bounds(now: now)
        analysisApps = store.topApps(from: bounds.start, to: bounds.end, networkID: selectedNetworkID, includeProxy: false, limit: 100)
        analysisTimeline = store.timeline(
            from: bounds.start,
            to: bounds.end,
            bucketSeconds: bounds.bucketSeconds,
            networkID: selectedNetworkID,
            appID: selectedAnalysisAppID
        )
        analysisHeatmap = store.heatmap(now: now, networkID: selectedNetworkID, appID: selectedAnalysisAppID)
        analysisHosts = store.hostGroups(
            from: bounds.start,
            to: bounds.end,
            networkID: selectedNetworkID,
            appID: selectedAnalysisAppID,
            limit: 40
        )
    }

    func drillIntoApp(_ appID: String) {
        selectedAnalysisAppID = appID
        analysisDimension = .apps
        subTab = .analysis
        refreshAnalysis()
    }

    func inspectAppRealtime(_ appID: String) {
        realtimeFilterAppID = appID
        subTab = .realtime
    }

    func renameNetwork(id: String, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store?.renameNetwork(id: id, name: trimmed)
        knownNetworks = store?.networks() ?? knownNetworks
        if currentNetwork.id == id {
            currentNetwork.name = trimmed
        }
    }

    func clearAllHistory() {
        pendingAppDeltas.removeAll()
        pendingHostDeltas.removeAll()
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
        guard let store else { return 0 }
        let now = Date()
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

    func networkMonthlyUsageBytes(networkID: String) -> Int64 {
        store?.monthSummary(now: Date(), networkID: networkID).totalBytes ?? 0
    }

    // MARK: - Alerts Engine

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

    private func evaluateQuotaAlerts() {
        let ratio = max(0.1, min(1.0, quota.alertThresholdPercent / 100.0))

        if quota.monthlyEnabled && quota.monthlyLimitGB > 0 {
            let limitBytes = Int64(quota.monthlyLimitGB * 1_000_000_000.0)
            let used = store?.monthSummary(now: Date(), networkID: nil).totalBytes ?? monthSummary.totalBytes
            checkQuotaThreshold(key: "quota_month", label: L10n.t("本月总流量", "Monthly Total"), used: used, limit: limitBytes, ratio: ratio)
        }
        if quota.weeklyEnabled && quota.weeklyLimitGB > 0 {
            let limitBytes = Int64(quota.weeklyLimitGB * 1_000_000_000.0)
            let used = store?.monthSummary(now: Date(), networkID: nil).weekBytes ?? monthSummary.weekBytes
            checkQuotaThreshold(key: "quota_week", label: L10n.t("近 7 天流量", "Weekly Total"), used: used, limit: limitBytes, ratio: ratio)
        }
        if quota.dailyEnabled && quota.dailyLimitGB > 0 {
            let limitBytes = Int64(quota.dailyLimitGB * 1_000_000_000.0)
            let used = store?.monthSummary(now: Date(), networkID: nil).todayBytes ?? monthSummary.todayBytes
            checkQuotaThreshold(key: "quota_day", label: L10n.t("今日流量", "Daily Total"), used: used, limit: limitBytes, ratio: ratio)
        }

        // Per-network limit
        if let netLimitGB = quota.networkLimitsGB[currentNetwork.id], netLimitGB > 0 {
            let limitBytes = Int64(netLimitGB * 1_000_000_000.0)
            let used = networkMonthlyUsageBytes(networkID: currentNetwork.id)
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
            let limitBytes = Int64(rule.limitGB * 1_000_000_000.0)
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
        alerts = store?.recentAlerts(limit: 40) ?? alerts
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
        flushPendingToStore(sync: true)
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
            switch format {
            case .csv:
                let csv = store.exportCSV(from: bounds.start, to: bounds.end, networkID: self.selectedNetworkID)
                try? csv.write(to: url, atomically: true, encoding: .utf8)
            case .json:
                if let data = store.exportJSON(from: bounds.start, to: bounds.end, networkID: self.selectedNetworkID) {
                    try? data.write(to: url)
                }
            }
        }
    }

    // MARK: - Persistence

    private func saveQuotaConfig() {
        if let data = try? JSONEncoder().encode(quota) {
            UserDefaults.standard.set(data, forKey: Self.quotaDefaultsKey)
        }
    }

    private func saveRules() {
        if let data = try? JSONEncoder().encode(rules) {
            UserDefaults.standard.set(data, forKey: Self.rulesDefaultsKey)
        }
    }
}
