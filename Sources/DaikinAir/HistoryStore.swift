import Foundation
import SQLite3

enum HistoryRange: String, CaseIterable, Identifiable {
    case day = "24h"
    case week = "7天"
    case month = "30天"
    case halfYear = "6个月"
    case all = "全部"

    var id: Self { self }

    var localizedTitle: String {
        switch self {
        case .day: return "24h"
        case .week: return L10n.t("7天", "7D")
        case .month: return L10n.t("30天", "30D")
        case .halfYear: return L10n.t("6个月", "6M")
        case .all: return L10n.t("全部", "All")
        }
    }

    var duration: TimeInterval? {
        switch self {
        case .day: return 86_400
        case .week: return 7 * 86_400
        case .month: return 30 * 86_400
        case .halfYear: return 182 * 86_400
        case .all: return nil
        }
    }

    func resolution(for span: TimeInterval) -> Int64 {
        switch self {
        case .day: return 300
        case .week: return 1_800
        case .month: return 7_200
        case .halfYear: return 43_200
        case .all:
            if span <= 2 * 86_400 { return 300 }
            if span <= 14 * 86_400 { return 1_800 }
            if span <= 60 * 86_400 { return 7_200 }
            if span <= 240 * 86_400 { return 43_200 }
            return max(86_400, Int64(ceil(span / (730 * 86_400))) * 86_400)
        }
    }
}

struct HistoryPoint: Identifiable {
    var id: Date
    var average: Double
    var minimum: Double
    var maximum: Double
    var count: Int
}

final class HistoryStore: @unchecked Sendable {
    private let database: OpaquePointer
    let backupPath: String
    private let queue = DispatchQueue(label: "local.skylight.history.store", qos: .utility)

    init?(url: URL? = nil) {
        let fm = FileManager.default
        let file: URL
        if let url {
            file = url
        } else {
            let skylightDir = URL.applicationSupportDirectory.appendingPathComponent("Skylight", isDirectory: true)
            let skylightDB = skylightDir.appendingPathComponent("history.sqlite")
            let legacyDB = URL.applicationSupportDirectory
                .appendingPathComponent("Daikin Air", isDirectory: true)
                .appendingPathComponent("history.sqlite")
            if !fm.fileExists(atPath: skylightDB.path), fm.fileExists(atPath: legacyDB.path) {
                try? fm.createDirectory(at: skylightDir, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
                try? fm.copyItem(at: legacyDB, to: skylightDB)
            }
            file = skylightDB
        }
        let parentDir = file.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: parentDir,
                                   withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: parentDir.path)
        } catch { return nil }
        guard let resolvedDir = realpath(parentDir.path, nil) else { return nil }
        defer { free(resolvedDir) }
        let resolvedPath = String(cString: resolvedDir) + "/" + file.lastPathComponent
        var handle: OpaquePointer?
        guard sqlite3_open_v2(resolvedPath, &handle, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK,
              let handle else {
            if let handle { sqlite3_close(handle) }
            return nil
        }
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: resolvedPath)
        backupPath = resolvedPath
        let schema = """
            CREATE TABLE IF NOT EXISTS measurements(
                device TEXT NOT NULL, metric INTEGER NOT NULL, bucket INTEGER NOT NULL,
                total REAL NOT NULL, low REAL NOT NULL, high REAL NOT NULL, count INTEGER NOT NULL,
                PRIMARY KEY(device, metric, bucket)
            ) WITHOUT ROWID;
            CREATE INDEX IF NOT EXISTS idx_measurements_bucket ON measurements(bucket);
            """
        guard sqlite3_exec(handle, schema, nil, nil, nil) == SQLITE_OK else {
            sqlite3_close(handle)
            return nil
        }
        _ = sqlite3_exec(handle, "PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA journal_size_limit=4194304; PRAGMA wal_autocheckpoint=512; PRAGMA cache_size=-2048;", nil, nil, nil)
        database = handle
        sqlite3_busy_timeout(database, 500)
    }

    deinit { sqlite3_close(database) }

    func record(_ samples: [String: [Reading]], at time: Date = Date()) {
        guard !samples.isEmpty else { return }
        queue.sync {
            let sql = """
                INSERT INTO measurements VALUES(?1, ?2, ?3, ?4, ?4, ?4, 1)
                ON CONFLICT(device, metric, bucket) DO UPDATE SET
                    total = total + excluded.total, low = min(low, excluded.low),
                    high = max(high, excluded.high), count = count + 1
                """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
                  let statement else { return }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_exec(database, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return }
            let bucket = Int64(time.timeIntervalSince1970) / 300 * 300
            for (device, readings) in samples {
                for (index, reading) in readings.enumerated() {
                    guard let value = reading.number, value.isFinite else { continue }
                    bind(device, to: statement)
                    sqlite3_bind_int(statement, 2, Int32(index))
                    sqlite3_bind_int64(statement, 3, bucket)
                    sqlite3_bind_double(statement, 4, value)
                    if sqlite3_step(statement) != SQLITE_DONE {
                        sqlite3_exec(database, "ROLLBACK", nil, nil, nil)
                        return
                    }
                    sqlite3_reset(statement)
                }
            }
            if sqlite3_exec(database, "COMMIT", nil, nil, nil) != SQLITE_OK {
                sqlite3_exec(database, "ROLLBACK", nil, nil, nil)
            }
        }
    }

    func rowCount() -> Int64 {
        queue.sync {
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(database, "SELECT COUNT(*) FROM measurements", -1, &stmt, nil) == SQLITE_OK,
                  let stmt else { return 0 }
            defer { sqlite3_finalize(stmt) }
            return sqlite3_step(stmt) == SQLITE_ROW ? sqlite3_column_int64(stmt, 0) : 0
        }
    }

    func prune(before cutoff: Int64, compact: Bool) -> Bool {
        clean(before: cutoff, compact: compact)
    }

    func clean(before cutoff: Int64?, compact: Bool) -> Bool {
        queue.sync {
            var success = true
            if let cutoff {
                let sql = "DELETE FROM measurements WHERE (device,metric,bucket) IN (SELECT device,metric,bucket FROM measurements WHERE bucket < \(cutoff) LIMIT 1000)"
                repeat {
                    if sqlite3_exec(database, sql, nil, nil, nil) != SQLITE_OK {
                        NSLog("History cleanup failed for measurements (%d)", sqlite3_errcode(database))
                        success = false
                        break
                    }
                } while sqlite3_changes(database) == 1000
            } else {
                if sqlite3_exec(database, "DELETE FROM measurements;", nil, nil, nil) != SQLITE_OK {
                    success = false
                }
            }
            if compact && sqlite3_exec(database, "VACUUM", nil, nil, nil) != SQLITE_OK {
                success = false
            }
            _ = sqlite3_exec(database, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
            return success
        }
    }

    /// Downsamples 5-minute air buckets older than `cutoff` into 1-hour buckets while preserving
    /// exact weighted averages, min, max, and sample counts, then vacuums to reclaim disk space.
    func compress(before cutoff: Int64) -> Bool {
        queue.sync {
            let alignedCutoff = (cutoff / 3600) * 3600
            guard alignedCutoff > 0 else { return true }
            let script = """
                BEGIN IMMEDIATE;
                CREATE TEMP TABLE IF NOT EXISTS _air_agg(
                    device TEXT NOT NULL, metric INTEGER NOT NULL, bucket INTEGER NOT NULL,
                    total REAL NOT NULL, low REAL NOT NULL, high REAL NOT NULL, count INTEGER NOT NULL
                );
                DELETE FROM _air_agg;
                INSERT INTO _air_agg
                    SELECT device, metric, (bucket / 3600) * 3600,
                           SUM(total), MIN(low), MAX(high), SUM(count)
                    FROM measurements
                    WHERE bucket < \(alignedCutoff)
                    GROUP BY device, metric, (bucket / 3600) * 3600;
                DELETE FROM measurements WHERE bucket < \(alignedCutoff);
                INSERT INTO measurements(device, metric, bucket, total, low, high, count)
                    SELECT device, metric, bucket, total, low, high, count FROM _air_agg
                    WHERE true
                    ON CONFLICT(device, metric, bucket) DO UPDATE SET
                        total = total + excluded.total,
                        low = min(low, excluded.low),
                        high = max(high, excluded.high),
                        count = count + excluded.count;
                DROP TABLE _air_agg;
                COMMIT;
                """
            if sqlite3_exec(database, script, nil, nil, nil) != SQLITE_OK {
                let errCode = sqlite3_errcode(database)
                _ = sqlite3_exec(database, "ROLLBACK;", nil, nil, nil)
                NSLog("History compression failed (%d)", errCode)
                return false
            }
            let vacuumOK = sqlite3_exec(database, "VACUUM;", nil, nil, nil) == SQLITE_OK
            _ = sqlite3_exec(database, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
            return vacuumOK
        }
    }

    /// Deletes up to `limit` oldest rows in bounded batches (ascending by bucket) and optionally compacts.
    func pruneOldest(limit: Int, compact: Bool = true) -> (removed: Int, compacted: Bool) {
        queue.sync {
            guard limit > 0 else { return (0, true) }
            var remaining = limit
            var totalRemoved = 0
            while remaining > 0 {
                let batch = min(remaining, 2000)
                let sql = """
                    DELETE FROM measurements WHERE (device,metric,bucket) IN (
                        SELECT device,metric,bucket FROM measurements ORDER BY bucket ASC LIMIT \(batch)
                    );
                    """
                guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else { break }
                let deleted = Int(sqlite3_changes(database))
                totalRemoved += deleted
                remaining -= deleted
                if deleted < batch { break }
            }
            var compacted = true
            if totalRemoved > 0 && compact {
                compacted = sqlite3_exec(database, "VACUUM;", nil, nil, nil) == SQLITE_OK
                _ = sqlite3_exec(database, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
            }
            return (totalRemoved, compacted)
        }
    }

    private func earliestBucket(device: String, metric: Int) -> Int64? {
        let sql = "SELECT MIN(bucket) FROM measurements WHERE device = ?1 AND metric = ?2"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(device, to: statement)
        sqlite3_bind_int(statement, 2, Int32(metric))
        guard sqlite3_step(statement) == SQLITE_ROW,
              sqlite3_column_type(statement, 0) != SQLITE_NULL else { return nil }
        return sqlite3_column_int64(statement, 0)
    }

    func points(device: String, metric: Int, range: HistoryRange, now: Date = Date()) -> [HistoryPoint] {
        queue.sync {
            let nowSec = now.timeIntervalSince1970
            let startBucket: Int64
            let span: TimeInterval
            if let duration = range.duration {
                startBucket = Int64(nowSec - duration) / 300 * 300
                span = duration
            } else if let earliest = earliestBucket(device: device, metric: metric) {
                startBucket = earliest
                span = max(3600, nowSec - Double(earliest))
            } else {
                startBucket = 0
                span = 86_400
            }
            let resolution = range.resolution(for: span)

            let sql = """
                SELECT bucket / ?4 * ?4 AS period, SUM(total) / SUM(count), MIN(low), MAX(high), SUM(count)
                FROM measurements WHERE device = ?1 AND metric = ?2 AND bucket >= ?3
                GROUP BY period ORDER BY period
                """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
                  let statement else { return [] }
            defer { sqlite3_finalize(statement) }
            bind(device, to: statement)
            sqlite3_bind_int(statement, 2, Int32(metric))
            sqlite3_bind_int64(statement, 3, startBucket)
            sqlite3_bind_int64(statement, 4, resolution)
            var points: [HistoryPoint] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                points.append(HistoryPoint(
                    id: Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 0))),
                    average: sqlite3_column_double(statement, 1),
                    minimum: sqlite3_column_double(statement, 2),
                    maximum: sqlite3_column_double(statement, 3),
                    count: Int(sqlite3_column_int64(statement, 4))
                ))
            }
            return points
        }
    }

    private func bind(_ device: String, to statement: OpaquePointer) {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, 1, device, -1, transient)
    }
}

enum StorageCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case air
    case trafficApps
    case trafficHosts
    case trafficAlerts

    var id: Self { self }

    var title: String {
        switch self {
        case .air: return L10n.t("空气质量历史", "Air Quality History")
        case .trafficApps: return L10n.t("流量应用统计", "Traffic App Usage")
        case .trafficHosts: return L10n.t("流量站点与域名", "Traffic Sites & Hosts")
        case .trafficAlerts: return L10n.t("流量提醒记录", "Traffic Alerts")
        }
    }
}

enum StorageCleanRange: String, CaseIterable, Identifiable, Sendable {
    case olderThan7Days
    case olderThan30Days
    case olderThan90Days
    case olderThan1Year
    case all

    var id: Self { self }

    var title: String {
        switch self {
        case .olderThan7Days: return L10n.t("7 天前", "7D+")
        case .olderThan30Days: return L10n.t("30 天前", "30D+")
        case .olderThan90Days: return L10n.t("90 天前", "90D+")
        case .olderThan1Year: return L10n.t("1 年前", "1Y+")
        case .all: return L10n.t("全部数据", "All")
        }
    }

    func cutoff(now: Date = Date()) -> Int64? {
        let nowSec = Int64(now.timeIntervalSince1970)
        switch self {
        case .olderThan7Days: return nowSec - 7 * 86_400
        case .olderThan30Days: return nowSec - 30 * 86_400
        case .olderThan90Days: return nowSec - 90 * 86_400
        case .olderThan1Year: return nowSec - 365 * 86_400
        case .all: return nil
        }
    }
}

enum StorageCompressRange: String, CaseIterable, Identifiable, Sendable {
    case olderThan1Week
    case olderThan1Month
    case olderThan3Months
    case olderThan6Months
    case olderThan1Year

    var id: Self { self }

    var title: String {
        switch self {
        case .olderThan1Week: return L10n.t("1 周前", "1W+")
        case .olderThan1Month: return L10n.t("1 个月前", "1M+")
        case .olderThan3Months: return L10n.t("3 个月前", "3M+")
        case .olderThan6Months: return L10n.t("半年前", "6M+")
        case .olderThan1Year: return L10n.t("1 年前", "1Y+")
        }
    }

    func cutoff(now: Date = Date()) -> Int64 {
        let nowSec = Int64(now.timeIntervalSince1970)
        switch self {
        case .olderThan1Week: return nowSec - 7 * 86_400
        case .olderThan1Month: return nowSec - 30 * 86_400
        case .olderThan3Months: return nowSec - 90 * 86_400
        case .olderThan6Months: return nowSec - 180 * 86_400
        case .olderThan1Year: return nowSec - 365 * 86_400
        }
    }
}

enum StorageLimitOption: Int, CaseIterable, Identifiable, Sendable {
    case mb100 = 0
    case mb256 = 1
    case mb512 = 2
    case gb1 = 3
    case unlimited = 4

    var id: Self { self }

    var title: String {
        switch self {
        case .mb100: return "100 MB"
        case .mb256: return "256 MB"
        case .mb512: return "512 MB"
        case .gb1: return "1 GB"
        case .unlimited: return L10n.t("无限制", "No Limit")
        }
    }

    var maxBytes: Int64? {
        switch self {
        case .mb100: return 100 * 1024 * 1024
        case .mb256: return 256 * 1024 * 1024
        case .mb512: return 512 * 1024 * 1024
        case .gb1: return 1024 * 1024 * 1024
        case .unlimited: return nil
        }
    }
}

struct StorageBreakdown: Equatable, Sendable {
    var airBytes: Int64 = 0
    var airRows: Int64 = 0
    var trafficAppsBytes: Int64 = 0
    var trafficAppsRows: Int64 = 0
    var trafficHostsBytes: Int64 = 0
    var trafficHostsRows: Int64 = 0
    var trafficAlertsBytes: Int64 = 0
    var trafficAlertsRows: Int64 = 0
    var trafficOverheadBytes: Int64 = 0
    var volumeTotalBytes: Int64 = 0

    var trafficTotalBytes: Int64 {
        trafficAppsBytes + trafficHostsBytes + trafficAlertsBytes + trafficOverheadBytes
    }

    var totalBytes: Int64 {
        airBytes + trafficTotalBytes
    }

    var totalRows: Int64 {
        airRows + trafficAppsRows + trafficHostsRows + trafficAlertsRows
    }

    func bytes(for category: StorageCategory) -> Int64 {
        switch category {
        case .air: return airBytes
        case .trafficApps: return trafficAppsBytes
        case .trafficHosts: return trafficHostsBytes
        case .trafficAlerts: return trafficAlertsBytes
        }
    }

    func rows(for category: StorageCategory) -> Int64 {
        switch category {
        case .air: return airRows
        case .trafficApps: return trafficAppsRows
        case .trafficHosts: return trafficHostsRows
        case .trafficAlerts: return trafficAlertsRows
        }
    }

    func selectedBytes(_ categories: Set<StorageCategory>) -> Int64 {
        categories.reduce(0) { $0 + bytes(for: $1) }
    }
}

enum HistoryMaintenance {
    static let directory = URL.applicationSupportDirectory.appendingPathComponent("Skylight", isDirectory: true)
    static let threshold: Int64 = 512 * 1024 * 1024
    private static let files = ["history.sqlite", "traffic.sqlite"]

    static func formatBytes(_ value: Int64) -> String {
        let v = max(0, value)
        if v == 0 { return "0 B" }
        let d = Double(v)
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        if d < kb {
            return "\(v) B"
        } else if d < mb {
            return String(format: "%.1f KB", d / kb)
        } else if d < gb {
            let m = d / mb
            return m >= 100 ? String(format: "%.0f MB", m) : String(format: "%.1f MB", m)
        } else {
            return String(format: "%.2f GB", d / gb)
        }
    }

    static func fileBytes(_ name: String, in dir: URL = directory) -> Int64 {
        var sum: Int64 = 0
        for suffix in ["", "-wal", "-shm"] {
            let path = dir.appendingPathComponent(name + suffix).path
            let attrs = try? FileManager.default.attributesOfItem(atPath: path)
            sum += (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        }
        return sum
    }

    static func bytes(in dir: URL = directory) -> Int64 {
        files.reduce(0) { $0 + fileBytes($1, in: dir) }
    }

    static func breakdown(in dir: URL = directory,
                          airRows: Int64,
                          trafficCounts: (apps: Int64, hosts: Int64, alerts: Int64)) -> StorageBreakdown {
        let airBytes = fileBytes("history.sqlite", in: dir)
        let trafficBytes = fileBytes("traffic.sqlite", in: dir)

        // Distribute traffic.sqlite on-disk bytes strictly across non-empty tables; assign any
        // rounding remainder to the largest non-empty table so 0-row categories always get 0 bytes
        // and the sum equals exact on-disk trafficBytes.
        let weights: [Double] = [
            Double(max(0, trafficCounts.apps)) * 96.0,
            Double(max(0, trafficCounts.hosts)) * 128.0,
            Double(max(0, trafficCounts.alerts)) * 112.0
        ]
        let wSum = weights.reduce(0, +)
        var allocated: [Int64] = [0, 0, 0]
        var overheadBytes: Int64 = 0
        if wSum > 0 && trafficBytes > 0 {
            var largestIndex = 0
            var largestWeight = -1.0
            for i in 0..<3 where weights[i] > 0 {
                allocated[i] = Int64((Double(trafficBytes) * (weights[i] / wSum)).rounded(.down))
                if weights[i] > largestWeight {
                    largestWeight = weights[i]
                    largestIndex = i
                }
            }
            let assigned = allocated.reduce(0, +)
            let remainder = trafficBytes - assigned
            if remainder != 0 {
                allocated[largestIndex] = max(0, allocated[largestIndex] + remainder)
            }
        } else {
            overheadBytes = trafficBytes
        }

        let volTotal = (try? dir.resourceValues(forKeys: [.volumeTotalCapacityKey]).volumeTotalCapacity).map(Int64.init) ?? 0
        return StorageBreakdown(
            airBytes: airBytes,
            airRows: airRows,
            trafficAppsBytes: allocated[0],
            trafficAppsRows: trafficCounts.apps,
            trafficHostsBytes: allocated[1],
            trafficHostsRows: trafficCounts.hosts,
            trafficAlertsBytes: allocated[2],
            trafficAlertsRows: trafficCounts.alerts,
            trafficOverheadBytes: overheadBytes,
            volumeTotalBytes: volTotal
        )
    }

    // Keep network aliases and device preferences. Small transactions allow live samples between batches.
    static func prune(in dir: URL = directory, before cutoff: Int64, compact: Bool) -> Bool {
        var success = true
        guard let directoryPath = realpath(dir.path, nil) else { return false }
        defer { free(directoryPath) }
        for file in files {
            let path = String(cString: directoryPath) + "/" + file
            guard FileManager.default.fileExists(atPath: path) else { continue }
            var handle: OpaquePointer?
            defer { sqlite3_close(handle) }
            guard sqlite3_open_v2(path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK,
                  let db = handle else { success = false; continue }
            sqlite3_busy_timeout(db, 1000)
            let tables = file == "history.sqlite" ? [("measurements","device,metric,bucket","bucket")] :
                [("traffic_buckets","bucket,network_id,app_id","bucket"),
                 ("traffic_hosts","bucket,network_id,app_id,host","bucket"), ("traffic_alerts","id","timestamp")]
            for (table, key, time) in tables {
                let sql = "DELETE FROM \(table) WHERE (\(key)) IN (SELECT \(key) FROM \(table) WHERE \(time) < \(cutoff) LIMIT 1000)"
                repeat {
                    if sqlite3_exec(db, sql, nil, nil, nil) != SQLITE_OK { NSLog("History cleanup failed for %@ (%d)", table, sqlite3_errcode(db)); success = false; break }
                } while sqlite3_changes(db) == 1000
            }
            if compact && sqlite3_exec(db, "VACUUM", nil, nil, nil) != SQLITE_OK { success = false }
            _ = sqlite3_exec(db, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
        }
        return success
    }
}
