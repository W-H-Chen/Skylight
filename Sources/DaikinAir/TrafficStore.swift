import Foundation
import SQLite3

// MARK: - Data Models

enum TrafficSubTab: Int, CaseIterable, Identifiable {
    case overview = 0
    case analysis = 1
    case realtime = 2
    case rules = 3

    var id: Self { self }

    var title: String {
        switch self {
        case .overview: return L10n.t("总览", "Overview")
        case .analysis: return L10n.t("分析", "Analysis")
        case .realtime: return L10n.t("实时", "Live")
        case .rules: return L10n.t("规则", "Rules")
        }
    }
}

enum TrafficAnalysisDimension: Int, CaseIterable, Identifiable {
    case apps = 0
    case hosts = 1

    var id: Self { self }

    var title: String {
        switch self {
        case .apps: return L10n.t("应用", "Apps")
        case .hosts: return L10n.t("网站与服务", "Sites & Services")
        }
    }
}

enum TrafficChartMode: Int, CaseIterable, Identifiable {
    case curve = 0
    case heatmap = 1

    var id: Self { self }

    var title: String {
        switch self {
        case .curve: return L10n.t("曲线", "Curve")
        case .heatmap: return L10n.t("热力图", "Heatmap")
        }
    }
}

enum TrafficTimeRange: String, CaseIterable, Identifiable {
    case tenMinutes
    case oneHour
    case today
    case sevenDays
    case thirtyDays
    case thisMonth

    var id: Self { self }

    var title: String {
        switch self {
        case .tenMinutes: return L10n.t("10 分钟", "10m")
        case .oneHour: return L10n.t("1 小时", "1h")
        case .today: return L10n.t("今天", "Today")
        case .sevenDays: return L10n.t("7 天", "7D")
        case .thirtyDays: return L10n.t("30 天", "30D")
        case .thisMonth: return L10n.t("本月", "Month")
        }
    }

    func bounds(now: Date = Date()) -> (start: Date, end: Date, bucketSeconds: Int64) {
        let cal = Calendar.current
        switch self {
        case .tenMinutes:
            return (now.addingTimeInterval(-600), now, 60)
        case .oneHour:
            return (now.addingTimeInterval(-3600), now, 300)
        case .today:
            let start = cal.startOfDay(for: now)
            return (start, now, 1800)
        case .sevenDays:
            let start = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now)) ?? now.addingTimeInterval(-7 * 86400)
            return (start, now, 7200)
        case .thirtyDays:
            let start = cal.date(byAdding: .day, value: -29, to: cal.startOfDay(for: now)) ?? now.addingTimeInterval(-30 * 86400)
            return (start, now, 86400)
        case .thisMonth:
            let comps = cal.dateComponents([.year, .month], from: now)
            let start = cal.date(from: comps) ?? cal.startOfDay(for: now)
            return (start, now, 86400)
        }
    }
}

enum TrafficRealtimeWindow: Int, CaseIterable, Identifiable {
    case sixtySeconds = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900

    var id: Self { self }

    var title: String {
        switch self {
        case .sixtySeconds: return "60s"
        case .fiveMinutes: return "5m"
        case .fifteenMinutes: return "15m"
        }
    }
}

enum TrafficNetworkKind: String, Codable, CaseIterable {
    case wifi
    case wired
    case hotspot
    case other

    var title: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .wired: return L10n.t("有线网络", "Ethernet")
        case .hotspot: return L10n.t("个人热点", "Hotspot")
        case .other: return L10n.t("其他网络", "Other")
        }
    }

    var symbol: String {
        switch self {
        case .wifi: return "wifi"
        case .wired: return "cable.connector"
        case .hotspot: return "personalhotspot"
        case .other: return "network"
        }
    }
}

struct TrafficNetworkInfo: Identifiable, Hashable, Codable {
    var id: String
    var name: String
    var kind: TrafficNetworkKind
    var interfaceName: String
    var gatewayMAC: String
    var lastSeen: Date
}

struct TrafficAppUsage: Identifiable, Hashable {
    let appID: String
    let appName: String
    let bundlePath: String
    let rxBytes: Int64
    let txBytes: Int64
    let lanRxBytes: Int64
    let lanTxBytes: Int64
    let isProxy: Bool
    let share: Double

    var id: String { appID }
    var totalBytes: Int64 { rxBytes + txBytes }
    var lanTotalBytes: Int64 { lanRxBytes + lanTxBytes }
}

struct TrafficTimelinePoint: Identifiable {
    let id: Date
    let rxBytes: Int64
    let txBytes: Int64
    let hasAlert: Bool

    var totalBytes: Int64 { rxBytes + txBytes }
}

struct TrafficDaySummary: Identifiable {
    let id: Date
    let label: String
    let rxBytes: Int64
    let txBytes: Int64

    var totalBytes: Int64 { rxBytes + txBytes }
}

struct TrafficMonthSummary {
    let totalBytes: Int64
    let rxBytes: Int64
    let txBytes: Int64
    let todayBytes: Int64
    let todayRxBytes: Int64
    let todayTxBytes: Int64
    let weekBytes: Int64
    let dayOfMonth: Int
    let daysInMonth: Int
    let projectedMonthBytes: Int64

    static let empty = TrafficMonthSummary(
        totalBytes: 0, rxBytes: 0, txBytes: 0,
        todayBytes: 0, todayRxBytes: 0, todayTxBytes: 0,
        weekBytes: 0, dayOfMonth: 1, daysInMonth: 30, projectedMonthBytes: 0
    )
}

struct TrafficHostSubItem: Identifiable, Hashable {
    let host: String
    let rxBytes: Int64
    let txBytes: Int64

    var id: String { host }
    var totalBytes: Int64 { rxBytes + txBytes }
}

struct TrafficHostGroup: Identifiable, Hashable {
    let domain: String
    let rxBytes: Int64
    let txBytes: Int64
    let hosts: [TrafficHostSubItem]

    var id: String { domain }
    var totalBytes: Int64 { rxBytes + txBytes }
}

struct TrafficHeatmapCell: Identifiable {
    let dayIndex: Int      // 0..6 (oldest to today)
    let hour: Int          // 0..23
    let dayLabel: String
    let date: Date
    let totalBytes: Int64
    let intensity: Double  // 0...1

    var id: String { "\(dayIndex)-\(hour)" }
}

struct TrafficAlertRecord: Identifiable, Codable, Hashable {
    let id: Int64
    let timestamp: Date
    let kind: String
    let title: String
    let detail: String
    let appID: String
    let valueBytes: Int64
}

struct TrafficBucketDelta {
    let networkID: String
    let appID: String
    let appName: String
    let bundlePath: String
    let rxBytes: Int64
    let txBytes: Int64
    let lanRxBytes: Int64
    let lanTxBytes: Int64
    let isProxy: Bool
}

struct TrafficHostDelta {
    let networkID: String
    let appID: String
    let domain: String
    let host: String
    let rxBytes: Int64
    let txBytes: Int64
}

// MARK: - Formatting Helpers

enum TrafficFormatter {
    static func bytes(_ value: Int64) -> String {
        let v = max(0, value)
        let d = Double(v)
        if v < 1_000 {
            return "\(v) B"
        } else if d < 1_000_000 {
            return String(format: "%.1f KB", d / 1_000.0)
        } else if d < 1_000_000_000 {
            let mb = d / 1_000_000.0
            return mb >= 100 ? String(format: "%.0f MB", mb) : String(format: "%.1f MB", mb)
        } else {
            let gb = d / 1_000_000_000.0
            return gb >= 100 ? String(format: "%.1f GB", gb) : String(format: "%.2f GB", gb)
        }
    }

    static func compactBytes(_ value: Int64) -> String {
        let v = max(0, value)
        let d = Double(v)
        if v < 1_000 {
            return "\(v)B"
        } else if d < 1_000_000 {
            return String(format: "%.0fK", d / 1_000.0)
        } else if d < 1_000_000_000 {
            let mb = d / 1_000_000.0
            return mb >= 10 ? String(format: "%.0fM", mb) : String(format: "%.1fM", mb)
        } else {
            let gb = d / 1_000_000_000.0
            return gb >= 10 ? String(format: "%.1fG", gb) : String(format: "%.2fG", gb)
        }
    }

    static func speed(_ bytesPerSecond: Double) -> String {
        let d = max(0, bytesPerSecond)
        if d < 1_000 {
            return String(format: "%.0f B/s", d)
        } else if d < 1_000_000 {
            return String(format: "%.1f KB/s", d / 1_000.0)
        } else if d < 1_000_000_000 {
            return String(format: "%.2f MB/s", d / 1_000_000.0)
        } else {
            return String(format: "%.2f GB/s", d / 1_000_000_000.0)
        }
    }

    static func compactSpeed(_ bytesPerSecond: Double) -> String {
        let d = max(0, bytesPerSecond)
        if d < 1_000 {
            return String(format: "%.0fB", d)
        } else if d < 1_000_000 {
            let kb = d / 1_000.0
            return kb >= 100 ? String(format: "%.0fK", kb) : String(format: "%.1fK", kb)
        } else if d < 1_000_000_000 {
            let mb = d / 1_000_000.0
            return mb >= 10 ? String(format: "%.1fM", mb) : String(format: "%.2fM", mb)
        } else {
            return String(format: "%.2fG", d / 1_000_000_000.0)
        }
    }
}

// MARK: - SQLite Traffic Store

final class TrafficStore: @unchecked Sendable {
    private let database: OpaquePointer
    private let queue = DispatchQueue(label: "local.skylight.traffic.store", qos: .utility)

    init?(url: URL? = nil) {
        let fm = FileManager.default
        let file: URL
        if let url {
            file = url
        } else {
            let dir = URL.applicationSupportDirectory.appendingPathComponent("Skylight", isDirectory: true)
            file = dir.appendingPathComponent("traffic.sqlite")
        }
        do {
            try fm.createDirectory(at: file.deletingLastPathComponent(),
                                   withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        } catch {
            return nil
        }

        var handle: OpaquePointer?
        guard sqlite3_open_v2(file.path, &handle, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let handle else {
            if let handle { sqlite3_close(handle) }
            return nil
        }

        let schema = """
            PRAGMA journal_mode=WAL;
            PRAGMA synchronous=NORMAL;

            CREATE TABLE IF NOT EXISTS traffic_buckets(
                bucket INTEGER NOT NULL,
                network_id TEXT NOT NULL,
                app_id TEXT NOT NULL,
                app_name TEXT NOT NULL,
                bundle_path TEXT NOT NULL,
                rx_bytes INTEGER NOT NULL,
                tx_bytes INTEGER NOT NULL,
                lan_rx INTEGER NOT NULL,
                lan_tx INTEGER NOT NULL,
                is_proxy INTEGER NOT NULL,
                PRIMARY KEY(bucket, network_id, app_id)
            ) WITHOUT ROWID;

            CREATE INDEX IF NOT EXISTS idx_traffic_buckets_app ON traffic_buckets(app_id, bucket);
            CREATE INDEX IF NOT EXISTS idx_traffic_buckets_net ON traffic_buckets(network_id, bucket);

            CREATE TABLE IF NOT EXISTS traffic_hosts(
                bucket INTEGER NOT NULL,
                network_id TEXT NOT NULL,
                app_id TEXT NOT NULL,
                domain TEXT NOT NULL,
                host TEXT NOT NULL,
                rx_bytes INTEGER NOT NULL,
                tx_bytes INTEGER NOT NULL,
                PRIMARY KEY(bucket, network_id, app_id, host)
            ) WITHOUT ROWID;

            CREATE INDEX IF NOT EXISTS idx_traffic_hosts_app ON traffic_hosts(app_id, bucket);

            CREATE TABLE IF NOT EXISTS traffic_networks(
                network_id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                kind TEXT NOT NULL,
                interface_name TEXT NOT NULL,
                gateway_mac TEXT NOT NULL,
                last_seen INTEGER NOT NULL
            ) WITHOUT ROWID;

            CREATE TABLE IF NOT EXISTS traffic_alerts(
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                timestamp INTEGER NOT NULL,
                kind TEXT NOT NULL,
                title TEXT NOT NULL,
                detail TEXT NOT NULL,
                app_id TEXT NOT NULL,
                value_bytes INTEGER NOT NULL
            );

            CREATE INDEX IF NOT EXISTS idx_traffic_alerts_ts ON traffic_alerts(timestamp);
            """
        guard sqlite3_exec(handle, schema, nil, nil, nil) == SQLITE_OK else {
            sqlite3_close(handle)
            return nil
        }

        sqlite3_busy_timeout(handle, 1000)
        self.database = handle
    }

    deinit {
        sqlite3_close(database)
    }

    private func bindText(_ text: String, index: Int32, to stmt: OpaquePointer) {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, index, text, -1, transient)
    }

    private func columnText(_ stmt: OpaquePointer, index: Int32) -> String {
        guard let ptr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: ptr)
    }

    // MARK: - Writes

    func upsertNetwork(_ info: TrafficNetworkInfo) {
        queue.async { [self] in
            let sql = """
                INSERT INTO traffic_networks(network_id, name, kind, interface_name, gateway_mac, last_seen)
                VALUES(?1, ?2, ?3, ?4, ?5, ?6)
                ON CONFLICT(network_id) DO UPDATE SET
                    kind = excluded.kind,
                    interface_name = excluded.interface_name,
                    gateway_mac = CASE WHEN excluded.gateway_mac != '' THEN excluded.gateway_mac ELSE traffic_networks.gateway_mac END,
                    last_seen = excluded.last_seen
                """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
            defer { sqlite3_finalize(stmt) }
            bindText(info.id, index: 1, to: stmt)
            bindText(info.name, index: 2, to: stmt)
            bindText(info.kind.rawValue, index: 3, to: stmt)
            bindText(info.interfaceName, index: 4, to: stmt)
            bindText(info.gatewayMAC, index: 5, to: stmt)
            sqlite3_bind_int64(stmt, 6, Int64(info.lastSeen.timeIntervalSince1970))
            sqlite3_step(stmt)
        }
    }

    func renameNetwork(id: String, name: String) {
        queue.sync {
            let sql = "UPDATE traffic_networks SET name = ?1 WHERE network_id = ?2"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
            defer { sqlite3_finalize(stmt) }
            bindText(name, index: 1, to: stmt)
            bindText(id, index: 2, to: stmt)
            sqlite3_step(stmt)
        }
    }

    func recordBatch(appDeltas: [TrafficBucketDelta], hostDeltas: [TrafficHostDelta], at time: Date = Date(), sync: Bool = false) {
        guard !appDeltas.isEmpty || !hostDeltas.isEmpty else { return }
        let work = { [self] in
            let sec = Int64(time.timeIntervalSince1970)
            let appBucket = (sec / 60) * 60       // 1-minute bucket for sharp 10m/1h timelines
            let hostBucket = (sec / 3600) * 3600  // 1-hour bucket for hosts

            guard sqlite3_exec(database, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return }

            if !appDeltas.isEmpty {
                let sql = """
                    INSERT INTO traffic_buckets(bucket, network_id, app_id, app_name, bundle_path, rx_bytes, tx_bytes, lan_rx, lan_tx, is_proxy)
                    VALUES(?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)
                    ON CONFLICT(bucket, network_id, app_id) DO UPDATE SET
                        app_name = excluded.app_name,
                        bundle_path = CASE WHEN excluded.bundle_path != '' THEN excluded.bundle_path ELSE traffic_buckets.bundle_path END,
                        rx_bytes = rx_bytes + excluded.rx_bytes,
                        tx_bytes = tx_bytes + excluded.tx_bytes,
                        lan_rx = lan_rx + excluded.lan_rx,
                        lan_tx = lan_tx + excluded.lan_tx,
                        is_proxy = excluded.is_proxy
                    """
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt {
                    defer { sqlite3_finalize(stmt) }
                    for d in appDeltas {
                        sqlite3_bind_int64(stmt, 1, appBucket)
                        bindText(d.networkID, index: 2, to: stmt)
                        bindText(d.appID, index: 3, to: stmt)
                        bindText(d.appName, index: 4, to: stmt)
                        bindText(d.bundlePath, index: 5, to: stmt)
                        sqlite3_bind_int64(stmt, 6, d.rxBytes)
                        sqlite3_bind_int64(stmt, 7, d.txBytes)
                        sqlite3_bind_int64(stmt, 8, d.lanRxBytes)
                        sqlite3_bind_int64(stmt, 9, d.lanTxBytes)
                        sqlite3_bind_int(stmt, 10, d.isProxy ? 1 : 0)
                        sqlite3_step(stmt)
                        sqlite3_reset(stmt)
                    }
                }
            }

            if !hostDeltas.isEmpty {
                let sql = """
                    INSERT INTO traffic_hosts(bucket, network_id, app_id, domain, host, rx_bytes, tx_bytes)
                    VALUES(?1, ?2, ?3, ?4, ?5, ?6, ?7)
                    ON CONFLICT(bucket, network_id, app_id, host) DO UPDATE SET
                        domain = excluded.domain,
                        rx_bytes = rx_bytes + excluded.rx_bytes,
                        tx_bytes = tx_bytes + excluded.tx_bytes
                    """
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt {
                    defer { sqlite3_finalize(stmt) }
                    for h in hostDeltas {
                        sqlite3_bind_int64(stmt, 1, hostBucket)
                        bindText(h.networkID, index: 2, to: stmt)
                        bindText(h.appID, index: 3, to: stmt)
                        bindText(h.domain, index: 4, to: stmt)
                        bindText(h.host, index: 5, to: stmt)
                        sqlite3_bind_int64(stmt, 6, h.rxBytes)
                        sqlite3_bind_int64(stmt, 7, h.txBytes)
                        sqlite3_step(stmt)
                        sqlite3_reset(stmt)
                    }
                }
            }

            if sqlite3_exec(database, "COMMIT", nil, nil, nil) != SQLITE_OK {
                sqlite3_exec(database, "ROLLBACK", nil, nil, nil)
            }
        }
        if sync {
            queue.sync(execute: work)
        } else {
            queue.async(execute: work)
        }
    }

    func recordAlert(kind: String, title: String, detail: String, appID: String = "", valueBytes: Int64 = 0, at time: Date = Date()) {
        queue.async { [self] in
            let sql = "INSERT INTO traffic_alerts(timestamp, kind, title, detail, app_id, value_bytes) VALUES(?1, ?2, ?3, ?4, ?5, ?6)"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int64(stmt, 1, Int64(time.timeIntervalSince1970))
            bindText(kind, index: 2, to: stmt)
            bindText(title, index: 3, to: stmt)
            bindText(detail, index: 4, to: stmt)
            bindText(appID, index: 5, to: stmt)
            sqlite3_bind_int64(stmt, 6, valueBytes)
            sqlite3_step(stmt)
        }
    }

    func clearHistory() {
        queue.sync {
            _ = sqlite3_exec(database, "DELETE FROM traffic_buckets; DELETE FROM traffic_hosts; DELETE FROM traffic_alerts; VACUUM;", nil, nil, nil)
        }
    }

    // MARK: - Queries

    func networks() -> [TrafficNetworkInfo] {
        queue.sync {
            let sql = "SELECT network_id, name, kind, interface_name, gateway_mac, last_seen FROM traffic_networks ORDER BY last_seen DESC"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
            defer { sqlite3_finalize(stmt) }
            var list: [TrafficNetworkInfo] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                list.append(TrafficNetworkInfo(
                    id: columnText(stmt, index: 0),
                    name: columnText(stmt, index: 1),
                    kind: TrafficNetworkKind(rawValue: columnText(stmt, index: 2)) ?? .other,
                    interfaceName: columnText(stmt, index: 3),
                    gatewayMAC: columnText(stmt, index: 4),
                    lastSeen: Date(timeIntervalSince1970: Double(sqlite3_column_int64(stmt, 5)))
                ))
            }
            return list
        }
    }

    func recentAlerts(limit: Int = 30) -> [TrafficAlertRecord] {
        queue.sync {
            let sql = "SELECT id, timestamp, kind, title, detail, app_id, value_bytes FROM traffic_alerts ORDER BY timestamp DESC LIMIT ?1"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, Int32(limit))
            var result: [TrafficAlertRecord] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                result.append(TrafficAlertRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    timestamp: Date(timeIntervalSince1970: Double(sqlite3_column_int64(stmt, 1))),
                    kind: columnText(stmt, index: 2),
                    title: columnText(stmt, index: 3),
                    detail: columnText(stmt, index: 4),
                    appID: columnText(stmt, index: 5),
                    valueBytes: sqlite3_column_int64(stmt, 6)
                ))
            }
            return result
        }
    }

    private func sumRange(start: Int64, end: Int64, networkID: String?, appID: String? = nil) -> (rx: Int64, tx: Int64) {
        var clauses = ["bucket >= ?1", "bucket <= ?2", "is_proxy = 0"]
        if networkID != nil { clauses.append("network_id = ?3") }
        if appID != nil { clauses.append("app_id = ?4") }
        let sql = "SELECT COALESCE(SUM(rx_bytes),0), COALESCE(SUM(tx_bytes),0) FROM traffic_buckets WHERE " + clauses.joined(separator: " AND ")
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return (0, 0) }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, start)
        sqlite3_bind_int64(stmt, 2, end)
        if let networkID { bindText(networkID, index: 3, to: stmt) }
        if let appID { bindText(appID, index: 4, to: stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else { return (0, 0) }
        return (sqlite3_column_int64(stmt, 0), sqlite3_column_int64(stmt, 1))
    }

    func monthSummary(now: Date = Date(), networkID: String? = nil) -> TrafficMonthSummary {
        queue.sync {
            let cal = Calendar.current
            let nowSec = Int64(now.timeIntervalSince1970)
            let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
            let todayStart = cal.startOfDay(for: now)
            let weekStart = cal.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart

            let monthTotals = sumRange(start: Int64(monthStart.timeIntervalSince1970), end: nowSec, networkID: networkID)
            let todayTotals = sumRange(start: Int64(todayStart.timeIntervalSince1970), end: nowSec, networkID: networkID)
            let weekTotals = sumRange(start: Int64(weekStart.timeIntervalSince1970), end: nowSec, networkID: networkID)

            let dayOfMonth = max(1, cal.component(.day, from: now))
            let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
            let elapsedFraction = max(0.05, now.timeIntervalSince(monthStart) / 86400.0)
            let totalMonth = monthTotals.rx + monthTotals.tx
            let projected = Int64((Double(totalMonth) / elapsedFraction) * Double(daysInMonth))

            return TrafficMonthSummary(
                totalBytes: totalMonth,
                rxBytes: monthTotals.rx,
                txBytes: monthTotals.tx,
                todayBytes: todayTotals.rx + todayTotals.tx,
                todayRxBytes: todayTotals.rx,
                todayTxBytes: todayTotals.tx,
                weekBytes: weekTotals.rx + weekTotals.tx,
                dayOfMonth: dayOfMonth,
                daysInMonth: daysInMonth,
                projectedMonthBytes: projected
            )
        }
    }

    func appTotal(appID: String, start: Date, end: Date = Date(), networkID: String? = nil) -> Int64 {
        queue.sync {
            let totals = sumRange(
                start: Int64(start.timeIntervalSince1970),
                end: Int64(end.timeIntervalSince1970),
                networkID: networkID,
                appID: appID
            )
            return totals.rx + totals.tx
        }
    }

    func last7Days(now: Date = Date(), networkID: String? = nil) -> [TrafficDaySummary] {
        queue.sync {
            let cal = Calendar.current
            let todayStart = cal.startOfDay(for: now)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: L10n.current == .zh ? "zh_CN" : "en_US")
            formatter.dateFormat = L10n.current == .zh ? "EEE" : "EEE"

            var result: [TrafficDaySummary] = []
            for offset in (-6...0) {
                guard let dayStart = cal.date(byAdding: .day, value: offset, to: todayStart),
                      let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { continue }
                let s = Int64(dayStart.timeIntervalSince1970)
                let e = Int64(dayEnd.timeIntervalSince1970) - 1
                let totals = sumRange(start: s, end: e, networkID: networkID)
                result.append(TrafficDaySummary(
                    id: dayStart,
                    label: formatter.string(from: dayStart),
                    rxBytes: totals.rx,
                    txBytes: totals.tx
                ))
            }
            return result
        }
    }

    func topApps(from start: Date, to end: Date = Date(), networkID: String? = nil, includeProxy: Bool = false, limit: Int = 50) -> [TrafficAppUsage] {
        queue.sync {
            var clauses = ["bucket >= ?1", "bucket <= ?2"]
            if !includeProxy { clauses.append("is_proxy = 0") }
            if networkID != nil { clauses.append("network_id = ?3") }
            let sql = """
                SELECT app_id,
                       MAX(app_name),
                       MAX(bundle_path),
                       COALESCE(SUM(rx_bytes), 0),
                       COALESCE(SUM(tx_bytes), 0),
                       COALESCE(SUM(lan_rx), 0),
                       COALESCE(SUM(lan_tx), 0),
                       MAX(is_proxy)
                FROM traffic_buckets
                WHERE \(clauses.joined(separator: " AND "))
                GROUP BY app_id
                HAVING (SUM(rx_bytes) + SUM(tx_bytes) + SUM(lan_rx) + SUM(lan_tx)) > 0
                ORDER BY (SUM(rx_bytes) + SUM(tx_bytes)) DESC, (SUM(lan_rx) + SUM(lan_tx)) DESC
                LIMIT ?4
                """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int64(stmt, 1, Int64(start.timeIntervalSince1970))
            sqlite3_bind_int64(stmt, 2, Int64(end.timeIntervalSince1970))
            if let networkID { bindText(networkID, index: 3, to: stmt) }
            sqlite3_bind_int(stmt, 4, Int32(limit))

            struct RawRow {
                let appID: String
                let appName: String
                let bundlePath: String
                let rx: Int64
                let tx: Int64
                let lanRx: Int64
                let lanTx: Int64
                let isProxy: Bool
            }

            var rows: [RawRow] = []
            var grandTotal: Int64 = 0
            while sqlite3_step(stmt) == SQLITE_ROW {
                let rx = sqlite3_column_int64(stmt, 3)
                let tx = sqlite3_column_int64(stmt, 4)
                let isProxy = sqlite3_column_int(stmt, 7) != 0
                if !isProxy { grandTotal += (rx + tx) }
                rows.append(RawRow(
                    appID: columnText(stmt, index: 0),
                    appName: columnText(stmt, index: 1),
                    bundlePath: columnText(stmt, index: 2),
                    rx: rx,
                    tx: tx,
                    lanRx: sqlite3_column_int64(stmt, 5),
                    lanTx: sqlite3_column_int64(stmt, 6),
                    isProxy: isProxy
                ))
            }

            return rows.map { r in
                let total = r.rx + r.tx
                let share = (!r.isProxy && grandTotal > 0) ? Double(total) / Double(grandTotal) : 0
                return TrafficAppUsage(
                    appID: r.appID,
                    appName: r.appName.isEmpty ? r.appID : r.appName,
                    bundlePath: r.bundlePath,
                    rxBytes: r.rx,
                    txBytes: r.tx,
                    lanRxBytes: r.lanRx,
                    lanTxBytes: r.lanTx,
                    isProxy: r.isProxy,
                    share: share
                )
            }
        }
    }

    func timeline(from start: Date, to end: Date = Date(), bucketSeconds: Int64, networkID: String? = nil, appID: String? = nil) -> [TrafficTimelinePoint] {
        queue.sync {
            let safeStep = max(60, bucketSeconds)
            let startSec = (Int64(start.timeIntervalSince1970) / safeStep) * safeStep
            let endSec = Int64(end.timeIntervalSince1970)

            var clauses = ["bucket >= ?1", "bucket <= ?2", "is_proxy = 0"]
            if networkID != nil { clauses.append("network_id = ?4") }
            if appID != nil { clauses.append("app_id = ?5") }

            let sql = """
                SELECT (bucket / ?3) * ?3 AS period,
                       COALESCE(SUM(rx_bytes), 0),
                       COALESCE(SUM(tx_bytes), 0)
                FROM traffic_buckets
                WHERE \(clauses.joined(separator: " AND "))
                GROUP BY period
                ORDER BY period
                """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int64(stmt, 1, startSec)
            sqlite3_bind_int64(stmt, 2, endSec)
            sqlite3_bind_int64(stmt, 3, safeStep)
            if let networkID { bindText(networkID, index: 4, to: stmt) }
            if let appID { bindText(appID, index: 5, to: stmt) }

            var map: [Int64: (Int64, Int64)] = [:]
            while sqlite3_step(stmt) == SQLITE_ROW {
                let period = sqlite3_column_int64(stmt, 0)
                let rx = sqlite3_column_int64(stmt, 1)
                let tx = sqlite3_column_int64(stmt, 2)
                map[period] = (rx, tx)
            }

            // Alert periods
            var alertPeriods = Set<Int64>()
            let alertSQL = appID == nil
                ? "SELECT (timestamp / ?3) * ?3 FROM traffic_alerts WHERE timestamp >= ?1 AND timestamp <= ?2"
                : "SELECT (timestamp / ?3) * ?3 FROM traffic_alerts WHERE timestamp >= ?1 AND timestamp <= ?2 AND (app_id = '' OR app_id = ?4)"
            var aStmt: OpaquePointer?
            if sqlite3_prepare_v2(database, alertSQL, -1, &aStmt, nil) == SQLITE_OK, let aStmt {
                defer { sqlite3_finalize(aStmt) }
                sqlite3_bind_int64(aStmt, 1, startSec)
                sqlite3_bind_int64(aStmt, 2, endSec)
                sqlite3_bind_int64(aStmt, 3, safeStep)
                if let appID { bindText(appID, index: 4, to: aStmt) }
                while sqlite3_step(aStmt) == SQLITE_ROW {
                    alertPeriods.insert(sqlite3_column_int64(aStmt, 0))
                }
            }

            var points: [TrafficTimelinePoint] = []
            var cursor = startSec
            let maxBuckets = 240
            let strideStep: Int64 = (endSec - startSec) / safeStep > maxBuckets
                ? max(safeStep, ((endSec - startSec) / Int64(maxBuckets) / safeStep) * safeStep)
                : safeStep
            while cursor <= endSec {
                let pair = map[cursor] ?? (0, 0)
                points.append(TrafficTimelinePoint(
                    id: Date(timeIntervalSince1970: Double(cursor)),
                    rxBytes: pair.0,
                    txBytes: pair.1,
                    hasAlert: alertPeriods.contains(cursor)
                ))
                cursor += strideStep
            }
            return points
        }
    }

    func heatmap(now: Date = Date(), networkID: String? = nil, appID: String? = nil) -> [TrafficHeatmapCell] {
        queue.sync {
            let cal = Calendar.current
            let todayStart = cal.startOfDay(for: now)
            guard let startDay = cal.date(byAdding: .day, value: -6, to: todayStart) else { return [] }
            let startSec = Int64(startDay.timeIntervalSince1970)
            let endSec = Int64(now.timeIntervalSince1970)

            var clauses = ["bucket >= ?1", "bucket <= ?2", "is_proxy = 0"]
            if networkID != nil { clauses.append("network_id = ?3") }
            if appID != nil { clauses.append("app_id = ?4") }

            let sql = """
                SELECT (bucket / 3600) * 3600 AS hr,
                       COALESCE(SUM(rx_bytes + tx_bytes), 0)
                FROM traffic_buckets
                WHERE \(clauses.joined(separator: " AND "))
                GROUP BY hr
                """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int64(stmt, 1, startSec)
            sqlite3_bind_int64(stmt, 2, endSec)
            if let networkID { bindText(networkID, index: 3, to: stmt) }
            if let appID { bindText(appID, index: 4, to: stmt) }

            var hourMap: [Int64: Int64] = [:]
            var maxBytes: Int64 = 1
            while sqlite3_step(stmt) == SQLITE_ROW {
                let hr = sqlite3_column_int64(stmt, 0)
                let total = sqlite3_column_int64(stmt, 1)
                hourMap[hr] = total
                if total > maxBytes { maxBytes = total }
            }

            let df = DateFormatter()
            df.locale = Locale(identifier: L10n.current == .zh ? "zh_CN" : "en_US")
            df.dateFormat = "MM/dd"

            var cells: [TrafficHeatmapCell] = []
            for dayOffset in 0..<7 {
                guard let dayDate = cal.date(byAdding: .day, value: dayOffset, to: startDay) else { continue }
                let label = df.string(from: dayDate)
                let dayBase = Int64(dayDate.timeIntervalSince1970)
                for hour in 0..<24 {
                    let hrKey = ((dayBase + Int64(hour) * 3600) / 3600) * 3600
                    let bytes = hourMap[hrKey] ?? 0
                    let intensity = bytes > 0 ? min(1.0, sqrt(Double(bytes) / Double(maxBytes))) : 0
                    cells.append(TrafficHeatmapCell(
                        dayIndex: dayOffset,
                        hour: hour,
                        dayLabel: label,
                        date: Date(timeIntervalSince1970: Double(hrKey)),
                        totalBytes: bytes,
                        intensity: intensity
                    ))
                }
            }
            return cells
        }
    }

    func hostGroups(from start: Date, to end: Date = Date(), networkID: String? = nil, appID: String? = nil, limit: Int = 40) -> [TrafficHostGroup] {
        queue.sync {
            let startHour = (Int64(start.timeIntervalSince1970) / 3600) * 3600
            let endHour = Int64(end.timeIntervalSince1970)
            var clauses = ["bucket >= ?1", "bucket <= ?2"]
            if networkID != nil { clauses.append("network_id = ?3") }
            if appID != nil { clauses.append("app_id = ?4") }

            let sql = """
                SELECT domain, host, COALESCE(SUM(rx_bytes), 0), COALESCE(SUM(tx_bytes), 0)
                FROM traffic_hosts
                WHERE \(clauses.joined(separator: " AND "))
                GROUP BY domain, host
                HAVING (SUM(rx_bytes) + SUM(tx_bytes)) > 0
                ORDER BY (SUM(rx_bytes) + SUM(tx_bytes)) DESC
                LIMIT 250
                """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int64(stmt, 1, startHour)
            sqlite3_bind_int64(stmt, 2, endHour)
            if let networkID { bindText(networkID, index: 3, to: stmt) }
            if let appID { bindText(appID, index: 4, to: stmt) }

            var grouped: [String: (rx: Int64, tx: Int64, hosts: [TrafficHostSubItem])] = [:]
            while sqlite3_step(stmt) == SQLITE_ROW {
                let domain = columnText(stmt, index: 0)
                let host = columnText(stmt, index: 1)
                let rx = sqlite3_column_int64(stmt, 2)
                let tx = sqlite3_column_int64(stmt, 3)
                var cur = grouped[domain] ?? (0, 0, [])
                cur.rx += rx
                cur.tx += tx
                cur.hosts.append(TrafficHostSubItem(host: host, rxBytes: rx, txBytes: tx))
                grouped[domain] = cur
            }

            return grouped.map { domain, val in
                TrafficHostGroup(
                    domain: domain,
                    rxBytes: val.rx,
                    txBytes: val.tx,
                    hosts: val.hosts.sorted { $0.totalBytes > $1.totalBytes }
                )
            }
            .sorted { $0.totalBytes > $1.totalBytes }
            .prefix(limit)
            .map { $0 }
        }
    }

    // MARK: - Export

    func exportCSV(from start: Date, to end: Date = Date(), networkID: String? = nil) -> String {
        let apps = topApps(from: start, to: end, networkID: networkID, includeProxy: true, limit: 500)
        var lines: [String] = [
            "\u{FEFF}AppID,AppName,DownloadBytes,UploadBytes,TotalBytes,LanDownloadBytes,LanUploadBytes,IsProxy,Download,Upload,Total"
        ]
        for app in apps {
            let escapedID = app.appID.replacingOccurrences(of: "\"", with: "\"\"")
            let escapedName = app.appName.replacingOccurrences(of: "\"", with: "\"\"")
            lines.append("\"\(escapedID)\",\"\(escapedName)\",\(app.rxBytes),\(app.txBytes),\(app.totalBytes),\(app.lanRxBytes),\(app.lanTxBytes),\(app.isProxy ? "true" : "false"),\"\(TrafficFormatter.bytes(app.rxBytes))\",\"\(TrafficFormatter.bytes(app.txBytes))\",\"\(TrafficFormatter.bytes(app.totalBytes))\"")
        }
        return lines.joined(separator: "\n")
    }

    func exportJSON(from start: Date, to end: Date = Date(), networkID: String? = nil) -> Data? {
        let apps = topApps(from: start, to: end, networkID: networkID, includeProxy: true, limit: 500)
        let hosts = hostGroups(from: start, to: end, networkID: networkID, limit: 100)
        let iso = ISO8601DateFormatter()

        let payload: [String: Any] = [
            "exported_at": iso.string(from: Date()),
            "range_start": iso.string(from: start),
            "range_end": iso.string(from: end),
            "network_filter": networkID ?? "all",
            "apps": apps.map { app -> [String: Any] in
                [
                    "app_id": app.appID,
                    "app_name": app.appName,
                    "download_bytes": app.rxBytes,
                    "upload_bytes": app.txBytes,
                    "total_bytes": app.totalBytes,
                    "lan_download_bytes": app.lanRxBytes,
                    "lan_upload_bytes": app.lanTxBytes,
                    "is_proxy": app.isProxy
                ]
            },
            "sites": hosts.map { g -> [String: Any] in
                [
                    "domain": g.domain,
                    "download_bytes": g.rxBytes,
                    "upload_bytes": g.txBytes,
                    "total_bytes": g.totalBytes,
                    "hosts": g.hosts.map { h -> [String: Any] in
                        [
                            "host": h.host,
                            "download_bytes": h.rxBytes,
                            "upload_bytes": h.txBytes
                        ]
                    }
                ]
            }
        ]
        return try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }
}
