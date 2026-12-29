import Foundation
import SQLite3

private func checkEqual<T: Equatable>(_ lhs: T, _ rhs: T, line: UInt = #line) {
    precondition(lhs == rhs, "Line \(line): \(lhs) != \(rhs)")
}

private final class MockCollector: TrafficCollectorEngine {
    let engineName = "Test"
    var onSample: ((TrafficSampleFrame) -> Void)?
    func start() {}
    func stop() {}
}

@main
struct RegressionTests {
    @MainActor static func main() async {
        let tests = RegressionTests()
        try! testBackups()
        testLid()
        await testDisplays()
        await testAwakeStatus()
        checkEqual(ChangelogRelease.all.filter { !$0.localBuild }.prefix(2).map(\.version), ["v4.0", "v3.8"])
        checkEqual(ChangelogRelease.all.contains { $0.version.hasPrefix("v3.8.") }, false)
        checkEqual(ChangelogRelease.all.filter(\.localBuild).map(\.version), ["v4.1.1"])
        let log = Dictionary(uniqueKeysWithValues: ChangelogRelease.all.map { ($0.version, $0.releaseURL) })
        for version in ["v4.0", "v3.8", "v3.5", "v3.4.4"] {
            checkEqual(log[version]?.path, "/W-H-Chen/Skylight/releases/tag/\(version)")
        }
        for version in ["v3.7", "v3.6", "v3.4", "v3.3", "v3.2.1"] {
            checkEqual(log[version]?.path, "/W-H-Chen/Skylight/blob/v3.8/CHANGELOG.md")
            checkEqual(log[version]?.fragment, version.replacingOccurrences(of: ".", with: "-"))
        }
        print("PASS: public releases and versioned changelog links for intermediate builds")
        checkEqual(RefreshUnit.days.interval(Int.max), 30 * 86400)
        checkEqual(RefreshUnit.minutes.interval(10), 600)
        checkEqual(TrafficFormatter.quotaBytes(0.05), 50_000_000)
        for invalid in [Double.infinity, .nan, .greatestFiniteMagnitude, -1] {
            checkEqual(TrafficFormatter.quotaBytes(invalid), 0)
        }
        print("PASS: interval and quota bounds")
        checkEqual(MenuReading.preference(nil), .iconOnly)
        checkEqual(MenuReading.preference("invalid"), .iconOnly)
        checkEqual(MenuReading.iconOnly.metrics, [])
        for reading in MenuReading.allCases {
            checkEqual(MenuReading.preference(reading.rawValue), reading)
        }
        var incomplete = DeviceDisplay(name: "partial")
        incomplete.readings[3].number = 22
        incomplete.update([Reading()], source: "test", fresh: true, unavailable: "-", interval: 60)
        checkEqual(incomplete.readings[3].number, 22)
        checkEqual(incomplete.stale, true)
        var lid = AwakeManager.LidTracker()
        for (sample, opened) in [(false, false), (true, false), (nil, false), (false, true), (false, false)] as [(Bool?, Bool)] {
            checkEqual(lid.opened(on: sample), opened)
        }
        checkEqual(AppIconChoice.allCases.first, .night)
        for show in [false,true] {
            for status in [false,true] {
                for active in [false,true] {
                    let expected: MenuMark = show ? (status ? (active ? .on : .off) : .mono) : (status && active ? .dot : .hidden)
                    checkEqual(MenuMark.resolve(show: show, status: status, active: active), expected)
                }
            }
        }
        checkEqual(AwakeManager.displayTimes("Battery Power:\n displaysleep 5\nAC Power:\n displaysleep 10"), [true:5,false:10])
        typealias Video = AwakeManager.PlaybackIdle
        precondition(Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "Video Wake Lock", process: "Google Chrome"))
        precondition(Video.isVideo(type: "NoDisplaySleepAssertion", name: "playback", process: "IINA"))
        precondition(Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "WebKit Media Playback", process: "com.apple.WebKit.WebContent"))
        precondition(Video.isVideo(type: "NoDisplaySleepAssertion", name: "com.apple.WebCore: HTMLMediaElement", process: "com.apple.WebKit.WebContent"))
        precondition(Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "Display sleep prevention for media playback", process: "firefox"))
        precondition(Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "Media", process: "Safari", framework: "com.apple.WebCore"))
        precondition(!Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "WebKit Audio Playback", process: "com.apple.WebKit.WebContent"))
        precondition(!Video.isVideo(type: "PreventUserIdleSystemSleep", name: "Video", process: "Chrome"))
        precondition(!Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "Audio", process: "Music"))
        precondition(!Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "Skylight Awake", process: "Skylight"))
        precondition(!Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "Prevent Display Sleep", process: "Amphetamine"))
        for timeout in [3, 6, 15, 60, 300, 86400] {
            let lead = min(5, timeout / 3)
            for offset in 0...lead+1 {
                checkEqual(AwakeManager.dimStage(idle: Double(timeout-offset), timeout: timeout), offset == 0 ? 2 : (offset > lead ? 0 : 1))
            }
        }
        for base in 0...100 {
            for target in 0...100 {
                let b = Float(base)/100, t = Float(target)/100
                let hint = AwakeManager.dimTarget(base: b, target: t, preview: true)
                let final = AwakeManager.dimTarget(base: b, target: t, preview: false)
                precondition(b >= hint && hint >= final && final == min(b,t))
            }
        }
        var race = Video()
        _ = race.elapsed(raw: 299.5, now: 299.5, threshold: 60) { false }
        checkEqual(race.elapsed(raw: 300, now: 300, threshold: 60, force: true) { true }, 0)
        precondition(!Video.isVideo(type: "PreventUserIdleDisplaySleep", name: "paused video", process: "IINA"))
        tests.testStorage()
        tests.testStorageManagement()
        print("PASS: dim stages, 10201 brightness pairs, last-moment playback and history retention")
        var media = Video()
        var timer = AwakeManager.IdleLock()
        for t in 0...600 {
            let idle = media.elapsed(raw: Double(t), now: Double(t), threshold: 60) { t < 300 }
            if t <= 300 { precondition(idle < 60) }
            checkEqual(timer.due(idle: idle, seconds: 300), t == 600)
        }
        checkEqual(media.elapsed(raw: 0, now: 601, threshold: 60) { false }, 0)
        checkEqual(HistoryRange.all.resolution(for: 3650 * 86400), 5 * 86400)
        print("PASS: video hold, pause countdown, audio exclusion, long history")
        timer = AwakeManager.IdleLock()
        for (seconds, expected) in [(299.0,false),(300,true),(301,false),(0,false),(300,true)] {
            checkEqual(timer.due(idle: seconds, seconds: 300), expected)
        }
        print("PASS: status combinations, idle lock trigger and rearm")
        checkEqual(SkylightStatusArtwork.compactWidth, 10)
        print("PASS: partial readings, lid transitions and compact icon width")
        tests.testTabLayout()
        await testQuota()
        var display = DeviceDisplay(name: "test")
        display.stale = false
        for (metric, reading, expected) in [(0, 1038.0, MetricTone.caution), (0, 2000, .high), (5, 2999, .caution), (1, 3, .good), (3, 30, .caution), (4, 70, .caution)] {
            display.readings[metric].number = reading
            let tone = currentGrade(display, metric)?.tone
            checkEqual(tone, expected)
            checkEqual(tone?.badgePulse, expected != .good)
            checkEqual(tone?.pointPulse, expected == .caution)
        }
        display.stale = true
        precondition(currentGrade(display, 0) == nil)
        print("PASS: shared badges, yellow-only point pulse and stale data")
        tests.testSleepLease()
        tests.testUnknownSleepStateAndRetry()
        tests.testSecurityAndTrafficFixes()
        await tests.testTraffic()
        print("PASS: sleep ownership, rapid switching, retry, shutdown, stale samples and midnight")
    }

    @MainActor func testSecurityAndTrafficFixes() {
        // LAN server() validation & normalization
        precondition(server("HTTP://192.168.1.35:80/")?.absoluteString == "http://192.168.1.35")
        precondition(server("HTTPS://daikin.local:443/")?.absoluteString == "https://daikin.local")
        precondition(server("10.0.0.5") != nil)
        precondition(server("172.16.0.10") != nil)
        precondition(server("http://127.0.0.1") == nil)
        precondition(server("http://localhost") == nil)
        precondition(server("http://169.254.169.254") == nil)
        precondition(server("https://example.com") == nil)

        // Proxy name matching must not false-positive on *Daemon processes
        precondition(UserSpaceTrafficCollector.matchesProxyName(exec: "dae", fallback: "dae", app: "dae"))
        precondition(UserSpaceTrafficCollector.matchesProxyName(exec: "clash-meta", fallback: "clash", app: "Clash"))
        precondition(!UserSpaceTrafficCollector.matchesProxyName(exec: "AppSSODaemon", fallback: "AppSSODaemon", app: "AppSSODaemon"))
        precondition(!UserSpaceTrafficCollector.matchesProxyName(exec: "LemonDaemon", fallback: "LemonDaemon", app: "Lemon"))

        // TrafficStore: CSV formula neutralization, true grandTotal share, and timeline downsampling sum
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TrafficStore(url: dir.appendingPathComponent("traffic.sqlite"))!
        let now = Date()
        let deltas = [
            TrafficBucketDelta(networkID: "n1", appID: "a1", appName: "=SUM(A1:A2)", bundlePath: "", rxBytes: 1000, txBytes: 0, lanRxBytes: 0, lanTxBytes: 0, isProxy: false),
            TrafficBucketDelta(networkID: "n1", appID: "a2", appName: "NormalApp", bundlePath: "", rxBytes: 1000, txBytes: 0, lanRxBytes: 0, lanTxBytes: 0, isProxy: false)
        ]
        store.recordBatch(appDeltas: deltas, hostDeltas: [], at: now, sync: true)
        let csv = store.exportCSV(from: now.addingTimeInterval(-3600), to: now.addingTimeInterval(60))
        precondition(csv.contains("\"'=SUM(A1:A2)\""))
        let top1 = store.topApps(from: now.addingTimeInterval(-3600), to: now.addingTimeInterval(60), limit: 1)
        precondition(top1.count == 1 && abs(top1[0].share - 0.5) < 0.001)

        // Timeline downsampling over >240 buckets must sum all intermediate buckets (no dropped bytes)
        let base = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970 / 3600) * 3600 - 10 * 3600)
        for i in 0..<300 {
            let t = base.addingTimeInterval(Double(i * 60))
            let d = [TrafficBucketDelta(networkID: "n2", appID: "sum", appName: "Sum", bundlePath: "", rxBytes: 10, txBytes: 0, lanRxBytes: 0, lanTxBytes: 0, isProxy: false)]
            store.recordBatch(appDeltas: d, hostDeltas: [], at: t, sync: true)
        }
        let series = store.timeline(from: base, to: base.addingTimeInterval(300 * 60), bucketSeconds: 60, networkID: "n2")
        let summedRx = series.reduce(Int64(0)) { $0 + $1.rxBytes }
        checkEqual(summedRx, 3000)
        print("PASS: LAN host validation, proxy daemon precision, CSV neutralization, share accuracy and timeline downsampling")
    }

    @MainActor func testTraffic() async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = "Skylight.TrafficTest." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let store = TrafficStore(url: dir.appendingPathComponent("test.sqlite"))!
        let mock = MockCollector()
        let manager = TrafficManager(collector: mock, store: store, initiallyEnabled: true, defaults: prefs)
        let midnight = Calendar.current.startOfDay(for: Date())
        let testNet = TrafficNetworkInfo(id: "test", name: "RawWiFi", kind: .wifi, interfaceName: "en0", gatewayMAC: "", lastSeen: midnight)
        func frame(_ offset: Double, _ rx: Int64) -> TrafficSampleFrame {
            let delta = TrafficBucketDelta(networkID: "test", appID: "a", appName: "A", bundlePath: "",
                                           rxBytes: rx, txBytes: 0, lanRxBytes: 0, lanTxBytes: 0, isProxy: false)
            return TrafficSampleFrame(timestamp: midnight.addingTimeInterval(offset), elapsedSeconds: 1,
                network: testNet, internetRxBytes: rx, internetTxBytes: 0, lanRxBytes: 0,
                lanTxBytes: 0, appDeltas: [delta], hostDeltas: [], activeProcesses: [])
        }
        manager.startMonitoring()
        let stale = mock.onSample!
        stale(frame(-1, 35))
        stale(frame(1, 65))
        for _ in 0..<50 {
            if manager.currentNetwork.id == "test" { break }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        // Verify network rename persists across subsequent frames
        manager.renameNetwork(id: "test", newName: "Home Fiber")
        stale(frame(1.5, 0))
        try? await Task.sleep(nanoseconds: 30_000_000)
        checkEqual(manager.currentNetwork.name, "Home Fiber")
        manager.stopMonitoring()
        manager.startMonitoring()
        stale(frame(2, 9999))
        mock.onSample!(frame(3, 10))
        manager.shutdown()
        checkEqual(store.monthSummary(now: midnight.addingTimeInterval(-1)).todayBytes, 35)
        checkEqual(store.monthSummary(now: midnight.addingTimeInterval(4)).todayBytes, 75)
        checkEqual(manager.liveDownloadBps, 0)
        manager.subTab = .analysis
        manager.selectedNetworkID = "absent"
        manager.selectedNetworkID = "test"
        for _ in 0..<300 {
            if manager.analysisApps.first?.appID == "a" { break }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        checkEqual(manager.analysisApps.first?.appID, "a")
        manager.clearAllHistory()
        for _ in 0..<300 {
            if manager.monthSummary.totalBytes == 0 { break }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        checkEqual(manager.monthSummary.totalBytes, 0)
        checkEqual(store.monthSummary().totalBytes, 0)
        precondition(manager.analysisApps.isEmpty)
        print("PASS: background filters, network rename persistence and clear history")
    }

    func testTabLayout() {
        let expected: [AppTab] = [.air, .awake, .traffic, .quota]
        checkEqual(TabLayout().visible, [.quota, .awake, .air, .traffic])
        checkEqual(TabLayout([Int.min, Int.max, 0, 4, -4, 1, 1, 2]).visible, expected)
        checkEqual(TabLayout([-1, -2, -3, -5]).visible, [.air])
        checkEqual(TabLayout([-1, -2, -3]).visible, [.air, .quota])
        checkEqual(TabLayout([-1, -2, -3, 5]).visible, [.quota])
        checkEqual(TabLayout([3, -2, 1]).visible, [.traffic, .air, .quota])
        checkEqual(TabLayout([3, -2, 1]).encoded, [3, -2, 1, 5])
        var checked = 0
        for first in expected {
            for second in expected where first != second {
                for third in expected where third != first && third != second {
                    let head = [first, second, third]
                    let order = head + expected.filter { !head.contains($0) }
                    for mask in 0..<15 {
                        var layout = TabLayout(order.map { $0.rawValue + 1 })
                        for (i, tab) in order.enumerated() where mask & (1 << i) != 0 { layout.toggle(tab) }
                        checkEqual(layout.visible, order.indices.filter { mask & (1 << $0) == 0 }.map { order[$0] })
                        checkEqual(TabLayout(layout.encoded), layout)
                        if layout.visible.count == 1 {
                            let last = layout.visible[0]
                            layout.toggle(last)
                            checkEqual(layout.visible, [last])
                        }
                        layout.move(first, by: 3)
                        checkEqual(layout.order, [second, third, order[3], first])
                        layout.move(first, by: Int.max)
                        layout.move(first, by: Int.min)
                        layout.move(first, by: -3)
                        checkEqual(layout.order, order)
                        layout.move(first, by: 1)
                        checkEqual(layout.order[0], second)
                        layout.move(first, by: -1)
                        checkEqual(layout.order, order)
                        checked += 1
                    }
                }
            }
        }
        checkEqual(checked, 360)
        print("PASS: 360 tab configurations, legacy migration, invalid preferences and last-tab protection")
    }

    func testStorage() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("history.sqlite")
        let history = HistoryStore(url: path)!
        let traffic = TrafficStore(url: dir.appendingPathComponent("traffic.sqlite"))!
        defer { withExtendedLifetime((history, traffic)) {} }
        var db: OpaquePointer?
        checkEqual(sqlite3_open(path.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        checkEqual(sqlite3_exec(db, "INSERT INTO measurements VALUES ('a',0,1,1,1,1,1),('a',0,2,1,1,1,1)", nil,nil,nil), SQLITE_OK)
        precondition(HistoryMaintenance.bytes(in: dir) > 0)
        precondition(HistoryMaintenance.prune(in: dir, before: 2, compact: true))
        var stmt: OpaquePointer?
        checkEqual(sqlite3_prepare_v2(db, "SELECT bucket FROM measurements", -1, &stmt, nil), SQLITE_OK)
        defer { sqlite3_finalize(stmt) }
        checkEqual(sqlite3_step(stmt), SQLITE_ROW)
        checkEqual(sqlite3_column_int(stmt, 0), 2)
        checkEqual(sqlite3_step(stmt), SQLITE_DONE)
    }

    func testStorageManagement() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let history = HistoryStore(url: dir.appendingPathComponent("history.sqlite"))!
        let traffic = TrafficStore(url: dir.appendingPathComponent("traffic.sqlite"))!
        defer { withExtendedLifetime((history, traffic)) {} }

        // 1. Air quality compression preserves exact average/min/max/count and is idempotent.
        let tzOffset = Int64(TimeZone.current.secondsFromGMT())
        let baseDay: Int64 = ((1_700_006_400 + tzOffset) / 86_400) * 86_400 - tzOffset // local midnight
        let oldHour = baseDay + 3600
        let cutoff = baseDay + 2 * 86_400
        let recentHour = cutoff + 3600

        for (offset, val) in [(0, 10.0), (300, 20.0), (600, 30.0), (900, 40.0)] {
            var readings = Array(repeating: Reading(), count: 6)
            readings[0] = Reading(text: "\(val)", number: val)
            history.record(["dev1": readings], at: Date(timeIntervalSince1970: Double(oldHour + Int64(offset))))
        }
        for (offset, val) in [(300, 55.0), (600, 65.0)] {
            var readings = Array(repeating: Reading(), count: 6)
            readings[0] = Reading(text: "\(val)", number: val)
            history.record(["dev1": readings], at: Date(timeIntervalSince1970: Double(recentHour + Int64(offset))))
        }
        checkEqual(history.rowCount(), 6)
        precondition(history.compress(before: cutoff))
        checkEqual(history.rowCount(), 3)

        let points1 = history.points(device: "dev1", metric: 0, range: .all, now: Date(timeIntervalSince1970: Double(recentHour + 3600)))
        precondition(points1.count >= 2)
        let firstPt = points1[0]
        checkEqual(firstPt.count, 4)
        precondition(abs(firstPt.average - 25.0) < 0.001)
        precondition(abs(firstPt.minimum - 10.0) < 0.001)
        precondition(abs(firstPt.maximum - 40.0) < 0.001)

        // Second compress must be idempotent (no double-counting).
        precondition(history.compress(before: cutoff))
        checkEqual(history.rowCount(), 3)
        let points2 = history.points(device: "dev1", metric: 0, range: .all, now: Date(timeIntervalSince1970: Double(recentHour + 3600)))
        checkEqual(points2[0].count, 4)
        precondition(abs(points2[0].average - 25.0) < 0.001)

        // Oldest-first pruning deletes the compressed oldest bucket first and compacts.
        let airPrune = history.pruneOldest(limit: 1, compact: true)
        checkEqual(airPrune.removed, 1)
        precondition(airPrune.compacted)
        checkEqual(history.rowCount(), 2)
        precondition(history.clean(before: nil, compact: true))
        checkEqual(history.rowCount(), 0)

        // 2. Traffic compression rolls up 1-min app buckets to 1-hour and CDN hosts to local-day canonical domains.
        let appDelta = { (rx: Int64, tx: Int64) in
            TrafficBucketDelta(networkID: "net1", appID: "com.test.app", appName: "TestApp",
                               bundlePath: "/Applications/TestApp.app", rxBytes: rx, txBytes: tx,
                               lanRxBytes: 0, lanTxBytes: 0, isProxy: false)
        }
        let hostDelta = { (host: String, rx: Int64, tx: Int64) in
            TrafficHostDelta(networkID: "net1", appID: "com.test.app", domain: "example.com",
                             host: host, rxBytes: rx, txBytes: tx)
        }
        traffic.recordBatch(appDeltas: [appDelta(100, 10)], hostDeltas: [hostDelta("cdn1.example.com", 100, 10)],
                            at: Date(timeIntervalSince1970: Double(oldHour + 60)), sync: true)
        traffic.recordBatch(appDeltas: [appDelta(200, 20)], hostDeltas: [hostDelta("cdn2.example.com", 200, 20)],
                            at: Date(timeIntervalSince1970: Double(oldHour + 120)), sync: true)
        traffic.recordBatch(appDeltas: [appDelta(300, 30)], hostDeltas: [hostDelta("cdn3.example.com", 300, 30)],
                            at: Date(timeIntervalSince1970: Double(oldHour + 3720)), sync: true)
        traffic.recordBatch(appDeltas: [appDelta(400, 40)], hostDeltas: [hostDelta("live.example.com", 400, 40)],
                            at: Date(timeIntervalSince1970: Double(recentHour + 60)), sync: true)
        traffic.recordAlert(kind: "quota", title: "Old", detail: "old", appID: "com.test.app", valueBytes: 100,
                            at: Date(timeIntervalSince1970: Double(oldHour)))
        traffic.recordAlert(kind: "quota", title: "New", detail: "new", appID: "com.test.app", valueBytes: 200,
                            at: Date(timeIntervalSince1970: Double(recentHour)))
        traffic.drain()

        let beforeCounts = traffic.tableCounts()
        checkEqual(beforeCounts.apps, 4)
        checkEqual(beforeCounts.hosts, 4)
        checkEqual(beforeCounts.alerts, 2)

        let totalBefore = traffic.appTotal(appID: "com.test.app",
                                           start: Date(timeIntervalSince1970: Double(baseDay)),
                                           end: Date(timeIntervalSince1970: Double(recentHour + 3600)))
        checkEqual(totalBefore, 1100)

        precondition(traffic.compress(categories: [.trafficApps, .trafficHosts], before: cutoff))
        let afterCounts = traffic.tableCounts()
        // oldHour+60 and oldHour+120 collapse into 1 hour; oldHour+3720 is next hour; recentHour+60 untouched => 3 app rows
        checkEqual(afterCounts.apps, 3)
        // All 3 old host rows on local baseDay merge into 1 local-day canonical-domain row; recentHour untouched => 2 host rows
        checkEqual(afterCounts.hosts, 2)
        checkEqual(afterCounts.alerts, 2)

        let totalAfter = traffic.appTotal(appID: "com.test.app",
                                          start: Date(timeIntervalSince1970: Double(baseDay)),
                                          end: Date(timeIntervalSince1970: Double(recentHour + 3600)))
        checkEqual(totalAfter, 1100)
        // Local midnight query must still include the compressed local-day host row!
        let hostGroups = traffic.hostGroups(from: Date(timeIntervalSince1970: Double(baseDay)),
                                            to: Date(timeIntervalSince1970: Double(recentHour + 3600)))
        checkEqual(hostGroups.first?.totalBytes, 1100)

        // Second compress is idempotent
        precondition(traffic.compress(categories: [.trafficApps, .trafficHosts], before: cutoff))
        let repeatCounts = traffic.tableCounts()
        checkEqual(repeatCounts.apps, 3)
        checkEqual(repeatCounts.hosts, 2)

        // Selective category clean only touches selected table
        precondition(traffic.clean(categories: [.trafficAlerts], before: cutoff, compact: true))
        checkEqual(traffic.tableCounts().alerts, 1)
        checkEqual(traffic.tableCounts().apps, 3)

        // Breakdown accounting matches exact file sizes and assigns 0 bytes to 0-row categories
        let breakdown = HistoryMaintenance.breakdown(in: dir, airRows: history.rowCount(), trafficCounts: traffic.tableCounts())
        checkEqual(breakdown.totalBytes, HistoryMaintenance.bytes(in: dir))
        checkEqual(breakdown.trafficTotalBytes, HistoryMaintenance.fileBytes("traffic.sqlite", in: dir))
        let zeroAlertsBreakdown = HistoryMaintenance.breakdown(in: dir, airRows: 0, trafficCounts: (apps: 10, hosts: 10, alerts: 0))
        checkEqual(zeroAlertsBreakdown.trafficAlertsBytes, 0)
        checkEqual(zeroAlertsBreakdown.trafficTotalBytes, HistoryMaintenance.fileBytes("traffic.sqlite", in: dir))

        // Oldest-first pruning deletes old buckets/hosts while protecting newer alerts at recentHour
        let trafficPrune = traffic.pruneOldest(limit: 2, compact: true)
        precondition(trafficPrune.removed >= 2 && trafficPrune.compacted)
        checkEqual(traffic.tableCounts().alerts, 1)
        print("PASS: storage breakdown, selective clean, lossless-aggregate compression, idempotency and oldest-first pruning")
    }
    func testSleepLease() {
        var reads = 0
        var lost = false
        var actions: [Bool] = []
        let conflict = SleepOverride(read: { reads += 1; return reads == 2 },
            disown: { lost = true }, write: { actions.append($0); return true })
        conflict.submit(true) { _ in }
        conflict.submit(true) { _ in }
        precondition(conflict.restore() && lost && actions == [true])
        for initial in [true, false] {
            var state = initial
            var writes: [Bool] = []
            let lease = SleepOverride(read: { state }, write: { state = $0; writes.append($0); return true })
            for value in [true, true, false, true] { lease.submit(value) { _ in } }
            precondition(lease.restore())
            checkEqual(state, initial)
            checkEqual(writes, initial ? [] : [true, false, true, false])
        }
    }

    func testUnknownSleepStateAndRetry() {
        precondition(AwakeManager.parseSleepDisabled("unknown") == nil)
        checkEqual(AwakeManager.parseSleepDisabled(" SleepDisabled  0"), false)
        checkEqual(AwakeManager.parseSleepDisabled(" SleepDisabled  1"), true)
        var state: Bool?
        var fail = true
        let lease = SleepOverride(read: { state }, write: {
            if !$0 && fail { return false }
            state = $0
            return true
        })
        lease.submit(true) { _ in }
        precondition(lease.restore())
        precondition(state == nil)
        state = false
        lease.submit(true) { _ in }
        precondition(!lease.restore())
        fail = false
        precondition(lease.restore())
        checkEqual(state, false)
    }
}
