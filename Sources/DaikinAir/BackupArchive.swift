import Foundation
import SQLite3
import CryptoKit

struct BackupStores: Sendable {
    let air: HistoryStore?
    let traffic: TrafficStore?
}

struct BackupManifest: Codable, Sendable {
    let format: String
    let version: Int
    let created: Date
    let settings: BackupSettings
    let history: Set<BackupPart>
    var available: Set<BackupPart> { settings.parts.union(history) }

    init(settings: BackupSettings, history: Set<BackupPart>) {
        self.format = "Skylight"
        self.version = 1
        self.created = Date()
        self.settings = settings
        self.history = history
    }

    func validate() throws {
        guard format == "Skylight", version == 1 else { throw BackupFailure.unsupported }
        guard !available.isEmpty, history.isSubset(of: BackupPart.records),
              (0...4102444800).contains(created.timeIntervalSince1970) else { throw BackupFailure.invalid }
        try settings.validate()
    }
}

// All SQL identifiers and column order come from this allowlist, never the file.
// Paths to installed apps and gateway MAC fields aren't needed to restore totals.
private enum BackupTable: String, CaseIterable {
    case measurements, traffic_networks, traffic_buckets, traffic_hosts, traffic_alerts

    var schema: String { self == .measurements ? "air" : "traffic" }
    var columns: String {
        switch self {
        case .measurements: return "device,metric,bucket,total,low,high,count"
        case .traffic_networks: return "network_id,name,kind,interface_name,last_seen"
        case .traffic_buckets: return "bucket,network_id,app_id,app_name,rx_bytes,tx_bytes,lan_rx,lan_tx,is_proxy"
        case .traffic_hosts: return "bucket,network_id,app_id,domain,host,rx_bytes,tx_bytes"
        case .traffic_alerts: return "timestamp,kind,title,detail,app_id,value_bytes"
        }
    }
    func included(_ parts: Set<BackupPart>) -> Bool {
        switch self {
        case .measurements: return parts.contains(.air)
        case .traffic_networks: return parts.contains(.trafficApps)
        case .traffic_buckets: return parts.contains(.trafficApps)
        case .traffic_hosts: return parts.contains(.trafficHosts)
        case .traffic_alerts: return parts.contains(.trafficAlerts)
        }
    }

    var merge: String {
        var fields = columns
        var values = columns
        if self == .traffic_networks { fields += ",gateway_mac"; values += ",''" }
        if self == .traffic_buckets { fields += ",bundle_path"; values += ",''" }
        // Local alert IDs come from AUTOINCREMENT and are not portable.
        let except = self == .traffic_alerts ? " EXCEPT SELECT \(columns) FROM traffic.traffic_alerts" : ""
        return "INSERT OR IGNORE INTO \(schema).\(rawValue)(\(fields)) SELECT \(values) FROM temp.\(rawValue)\(except)"
    }

    func validate(_ row: [Cell]) throws {
        guard row.count == columns.split(separator: ",").count else { throw BackupFailure.invalid }
        let timestamp: Int64 = 4_102_444_800
        func integer(_ i: Int, _ max: Int64 = 1_000_000_000_000_000) -> Bool {
            if case .integer(let x) = row[i] { return x >= 0 && x <= max }
            return false
        }
        func strings(_ indexes: Int...) -> Bool {
            indexes.allSatisfy { i in
                guard case .text(let x) = row[i] else { return false }
                return x.utf8.count <= 8192 && !x.utf8.contains(0)
            }
        }
        let valid: Bool
        switch self {
        case .measurements:
            valid = strings(0) && integer(1, 5) && integer(2, timestamp) && integer(6, 1_000_000_000)
                && row[6].number > 0 && abs(row[3].number) < 1e18
                && abs(row[4].number) < 1e9 && abs(row[5].number) < 1e9 && row[4].number <= row[5].number
        case .traffic_networks:
            valid = strings(0,1,2,3) && integer(4, timestamp)
        case .traffic_buckets:
            valid = integer(0, timestamp) && strings(1,2,3) && integer(4) && integer(5)
                && integer(6) && integer(7) && integer(8, 1)
        case .traffic_hosts:
            valid = integer(0, timestamp) && strings(1,2,3,4) && integer(5) && integer(6)
        case .traffic_alerts:
            valid = integer(0, timestamp) && strings(1,2,3,4) && integer(5)
        }
        guard valid else { throw BackupFailure.invalid }
    }
}

private enum Cell: Decodable {
    case integer(Int64), real(Double), text(String)
    var number: Double {
        switch self {
        case .integer(let x): return Double(x)
        case .real(let x): return x
        case .text: return .nan
        }
    }
    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let x = try? value.decode(Int64.self) { self = .integer(x) }
        else if let x = try? value.decode(Double.self) { self = .real(x) }
        else { self = .text(try value.decode(String.self)) }
    }
    func bind(_ statement: OpaquePointer, _ index: Int32) throws {
        let code: Int32
        switch self {
        case .integer(let x): code = sqlite3_bind_int64(statement, index, x)
        case .real(let x): code = sqlite3_bind_double(statement, index, x)
        case .text(let x): code = sqlite3_bind_text(statement, index, x, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        guard code == SQLITE_OK else { throw BackupFailure.write }
    }
}

// Independent connection for background work. Stage validated rows first, then
// hold write locks only for the merge, not while reading a potentially slow file.
private final class BackupDatabase {
    private let db: OpaquePointer
    private var statements: [BackupTable: OpaquePointer] = [:]
    private let tables: [BackupTable]
    init(_ stores: BackupStores, parts: Set<BackupPart>) throws {
        tables = BackupTable.allCases.filter { $0.included(parts) }
        var handle: OpaquePointer?
        let code = sqlite3_open_v2(":memory:", &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW, nil)
        guard code == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw BackupFailure.unavailable
        }
        db = handle
        sqlite3_busy_timeout(db, 2500)
        try execute("PRAGMA temp_store=FILE; PRAGMA trusted_schema=OFF")
        for schema in ["air","traffic"] where tables.contains(where: { $0.schema == schema }) {
            if schema == "traffic" { stores.traffic?.drain() }
            guard let path = schema == "air" ? stores.air?.backupPath : stores.traffic?.backupPath else {
                throw BackupFailure.unavailable
            }
            let statement = try prepare("ATTACH DATABASE ? AS \(schema)")
            defer { sqlite3_finalize(statement) }
            try Cell.text(path).bind(statement, 1)
            guard sqlite3_step(statement) == SQLITE_DONE else { throw BackupFailure.unavailable }
        }
    }

    deinit {
        statements.values.forEach { sqlite3_finalize($0) }
        sqlite3_close(db)
    }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw BackupFailure.write }
    }
    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw BackupFailure.unavailable
        }
        return statement
    }
    func export(_ emit: (Data) throws -> Void) throws {
        try execute("BEGIN")
        defer { try? execute("ROLLBACK") }
        for table in tables {
            let stmt = try prepare("SELECT json_array(\(table.columns)) FROM \(table.schema).\(table.rawValue)")
            defer { sqlite3_finalize(stmt) }
            let prefix = Data((table.rawValue + "\t").utf8)
            while true {
                let code = sqlite3_step(stmt)
                if code == SQLITE_DONE { break }
                guard code == SQLITE_ROW, let text = sqlite3_column_text(stmt, 0) else { throw BackupFailure.write }
                var row = prefix
                row.append(text, count: Int(sqlite3_column_bytes(stmt, 0)))
                try emit(row)
            }
        }
    }

    func stage(_ table: BackupTable, _ row: [Cell]) throws {
        try table.validate(row)
        let stmt: OpaquePointer
        if let existing = statements[table] { stmt = existing }
        else {
            try execute("CREATE TEMP TABLE \(table.rawValue) AS SELECT \(table.columns) FROM \(table.schema).\(table.rawValue) WHERE 0")
            let placeholders = Array(repeating: "?", count: row.count).joined(separator: ",")
            stmt = try prepare("INSERT INTO temp.\(table.rawValue) VALUES (\(placeholders))")
            statements[table] = stmt
        }
        sqlite3_reset(stmt)
        for (i, cell) in row.enumerated() { try cell.bind(stmt, Int32(i + 1)) }
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw BackupFailure.write }
    }

    func merge() throws -> Int {
        guard !statements.isEmpty else { return 0 }
        try execute("BEGIN IMMEDIATE")
        do {
            var count = 0
            for table in tables where statements[table] != nil {
                try execute(table.merge)
                count += Int(sqlite3_changes(db))
                if table == .traffic_buckets || table == .traffic_hosts {
                    let extra = table == .traffic_buckets ? "+total(lan_rx)+total(lan_tx)" : ""
                    let check = try prepare("SELECT total(rx_bytes)+total(tx_bytes)\(extra) FROM traffic.\(table.rawValue)")
                    defer { sqlite3_finalize(check) }
                    guard sqlite3_step(check) == SQLITE_ROW, sqlite3_column_double(check, 0) < 1e18 else { throw BackupFailure.invalid }
                }
            }
            try execute("COMMIT")
            return count
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
}

enum BackupArchive {
    static let suffix = "skylightbackup"
    private static let maxLine = 128 * 1024
    struct Preview: Sendable {
        let manifest: BackupManifest
        let breakdown: StorageBreakdown
        fileprivate let checksum: Data
    }

    // A bounded stream of UTF-8 records, followed by an integrity checksum.
    // The checksum detects incomplete copies, it doesn't authenticate the sender.
    static func write(to url: URL, manifest: BackupManifest, stores: BackupStores) throws {
        try manifest.validate()
        guard url.isFileURL, url.pathExtension.lowercased() == suffix else { throw BackupFailure.write }
        let temp = url.deletingLastPathComponent().appendingPathComponent(".skylight-" + UUID().uuidString)
        let fd = open(temp.path, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw BackupFailure.write }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close(); unlink(temp.path) }
        var hash = SHA256()
        var buffer = Data()
        func flush() throws {
            hash.update(data: buffer)
            try file.write(contentsOf: buffer)
            buffer.removeAll(keepingCapacity: true)
        }
        func line(_ data: Data) throws {
            guard data.count <= maxLine else { throw BackupFailure.invalid }
            buffer.append(data)
            buffer.append(10)
            if buffer.count >= maxLine { try flush() }
        }
        try line(JSONEncoder().encode(manifest))
        if !manifest.history.isEmpty {
            try BackupDatabase(stores, parts: manifest.history).export(line)
        }
        try flush()
        try file.write(contentsOf: Data(("#" + Data(hash.finalize()).base64EncodedString() + "\n").utf8))
        try file.synchronize()
        try file.close()
        guard rename(temp.path, url.path) == 0 else { throw BackupFailure.write }
    }

    private static func lines(_ url: URL, visit: (Data) throws -> Bool) throws {
        guard url.isFileURL else { throw BackupFailure.invalid }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw BackupFailure.unavailable }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_size > 0 else { throw BackupFailure.invalid }
        var pending = Data()
        while let data = try file.read(upToCount: maxLine), !data.isEmpty {
            var start = data.startIndex
            while let end = data[start...].firstIndex(of: 10) {
                pending.append(data[start..<end])
                guard !pending.isEmpty, pending.count <= maxLine else { throw BackupFailure.invalid }
                if try !visit(pending) { return }
                pending.removeAll(keepingCapacity: true)
                start = end + 1
            }
            pending.append(data[start...])
            guard pending.count <= maxLine else { throw BackupFailure.invalid }
        }
        guard pending.isEmpty else { throw BackupFailure.invalid }
    }

    static func inspect(_ url: URL) throws -> Preview {
        try read(url) { _, _ in }
    }

    // Count actual record bytes in the file, never infer import sizes from the current Mac.
    private static func read(_ url: URL, stage: (BackupTable, Data) throws -> Void) throws -> Preview {
        var manifest: BackupManifest?
        var checksum: Data?
        var sizes = StorageBreakdown()
        var hash = SHA256()
        var buffer = Data()
        try lines(url) { data in
            guard checksum == nil else { throw BackupFailure.invalid }
            if manifest == nil {
                let decoded = try JSONDecoder().decode(BackupManifest.self, from: data)
                try decoded.validate()
                manifest = decoded
            } else if data.first == 35 {
                hash.update(data: buffer)
                guard data == Data(("#" + Data(hash.finalize()).base64EncodedString()).utf8) else { throw BackupFailure.invalid }
                checksum = data
                return true
            } else {
                guard let manifest, let tab = data.firstIndex(of: 9),
                      let table = BackupTable(rawValue: String(decoding: data[..<tab], as: UTF8.self)),
                      table.included(manifest.history) else { throw BackupFailure.invalid }
                let bytes = Int64(data.count + 1)
                switch table {
                case .measurements: sizes.airBytes += bytes; sizes.airRows += 1
                case .traffic_networks: sizes.trafficAppsBytes += bytes
                case .traffic_buckets: sizes.trafficAppsBytes += bytes; sizes.trafficAppsRows += 1
                case .traffic_hosts: sizes.trafficHostsBytes += bytes; sizes.trafficHostsRows += 1
                case .traffic_alerts: sizes.trafficAlertsBytes += bytes; sizes.trafficAlertsRows += 1
                }
                try stage(table, data[(tab + 1)...])
            }
            buffer.append(data)
            buffer.append(10)
            if buffer.count >= maxLine {
                hash.update(data: buffer)
                buffer.removeAll(keepingCapacity: true)
            }
            return true
        }
        guard let manifest, let checksum else { throw BackupFailure.invalid }
        return Preview(manifest: manifest, breakdown: sizes, checksum: checksum)
    }

    static func restore(_ url: URL, preview: Preview, selected: Set<BackupPart>, stores: BackupStores) throws -> Int {
        guard !selected.isEmpty, selected.isSubset(of: preview.manifest.available) else { throw BackupFailure.invalid }
        let history = preview.manifest.history.intersection(selected)
        let db = history.isEmpty ? nil : try BackupDatabase(stores, parts: history)
        let decoder = JSONDecoder()
        let actual = try read(url) { table, data in
            if table.included(history) {
                try db?.stage(table, decoder.decode([Cell].self, from: data))
            }
        }
        guard actual.checksum == preview.checksum else { throw BackupFailure.invalid }
        return try db?.merge() ?? 0
    }
}
