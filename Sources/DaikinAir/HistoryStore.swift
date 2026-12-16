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

    func prune(before cutoff: Int64, compact: Bool) -> Bool {
        queue.sync {
            var success = true
            let sql = "DELETE FROM measurements WHERE (device,metric,bucket) IN (SELECT device,metric,bucket FROM measurements WHERE bucket < \(cutoff) LIMIT 1000)"
            repeat {
                if sqlite3_exec(database, sql, nil, nil, nil) != SQLITE_OK {
                    NSLog("History cleanup failed for measurements (%d)", sqlite3_errcode(database))
                    success = false
                    break
                }
            } while sqlite3_changes(database) == 1000
            if compact && sqlite3_exec(database, "VACUUM", nil, nil, nil) != SQLITE_OK {
                success = false
            }
            _ = sqlite3_exec(database, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
            return success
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

enum HistoryMaintenance {
    static let directory = URL.applicationSupportDirectory.appendingPathComponent("Skylight", isDirectory: true)
    static let threshold: Int64 = 512 * 1024 * 1024
    private static let files = ["history.sqlite", "traffic.sqlite"]
    static func bytes(in dir: URL = directory) -> Int64 {
        var sum: Int64 = 0
        for file in files {
            for suffix in ["", "-wal", "-shm"] {
                let path = dir.appendingPathComponent(file + suffix).path
                let attrs = try? FileManager.default.attributesOfItem(atPath: path)
                sum += (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            }
        }
        return sum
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
