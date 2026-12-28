import Foundation
import SQLite3

struct CodexActivity: Identifiable, Equatable, Sendable {
    enum Step: Sendable {
        case working, replying, editing, running, searching, usingTool

        var text: String {
            switch self {
            case .working: return L10n.t("处理中", "Working")
            case .replying: return L10n.t("正在回复", "Responding")
            case .editing: return L10n.t("正在编辑文件", "Editing files")
            case .running: return L10n.t("正在运行命令", "Running command")
            case .searching: return L10n.t("正在搜索", "Searching")
            case .usingTool: return L10n.t("正在使用工具", "Using a tool")
            }
        }

        init(item: String?, completed: Bool) {
            switch item {
            case "agentMessage" where !completed: self = .replying
            case "commandExecution" where !completed: self = .running
            case "fileChange" where !completed: self = .editing
            case "webSearch" where !completed: self = .searching
            case "mcpToolCall" where !completed, "dynamicToolCall" where !completed: self = .usingTool
            default: self = .working
            }
        }
    }

    let id: String
    let start: Date
    let updated: Date
    let step: Step
    let title: String?
    let progress: String?
    var persistent = false
    var sleepingUntil: Date?
    var completedAt: Date?

    enum Status: Equatable {
        case running, persistent, sleeping(Date), completed(Date)
    }

    func status(at now: Date) -> Status {
        if let completedAt { return .completed(completedAt) }
        if let deadline = sleepingUntil, deadline > now { return .sleeping(deadline) }
        return persistent ? .persistent : .running
    }

    func working(at now: Date) -> Bool {
        switch status(at: now) {
        case .running, .persistent: return true
        case .sleeping, .completed: return false
        }
    }

    func withoutText() -> Self {
        Self(id: id, start: start, updated: updated, step: step, title: nil, progress: nil,
             persistent: persistent, sleepingUntil: sleepingUntil, completedAt: completedAt)
    }

    static func completionTime(_ end: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(end))
        if seconds < 60 { return L10n.t("刚刚", "Just now") }
        if seconds < 3600 {
            let minutes = Int(seconds / 60)
            return L10n.t("\(minutes) 分钟前", "\(minutes)m ago")
        }
        if seconds < 86_400 {
            let hours = Int(seconds / 3600)
            return L10n.t("\(hours)h前", "\(hours)h ago")
        }
        let days = Int(seconds / 86_400)
        return L10n.t("\(days)d前", "\(days)d ago")
    }

    static func countdown(until deadline: Date, now: Date) -> String {
        let seconds = Int(min(43_200, max(0, deadline.timeIntervalSince(now).rounded(.up))))
        return duration(seconds)
    }

    private static func duration(_ seconds: Int) -> String {
        seconds < 3600 ? String(format: "%d:%02d", seconds / 60, seconds % 60)
            : String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }

    func elapsed(at date: Date) -> String {
        let seconds = Int(min(31_536_000, max(0, date.timeIntervalSince(start))))
        return Self.duration(seconds)
    }
}

enum ActivityRead: Equatable, Sendable {
    case unavailable
    case ready([CodexActivity])

    var tasks: [CodexActivity] {
        if case .ready(let tasks) = self { return tasks }
        return []
    }
}

// A new stdio App Server does not own the desktop app's running turns. Use the local
// projection as a best-effort observation only. Never attach to, resume or subscribe to a turn.
enum CodexActivityReader {
    private static let recent: TimeInterval = 600
    private static let longestSleep: TimeInterval = 43_200
    private enum ReadError: Error { case invalid }

    static func read(details: Bool, includingUnread: Bool = true, now: Date = Date(),
                     directory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")) -> ActivityRead {
        do {
            // macOS may expose the parent via /var -> /private/var. Canonicalize only the
            // directory. Both the final file check and SQLite still reject symlink files.
            guard let path = realpath(directory.path, nil) else { return .unavailable }
            defer { free(path) }
            let root = URL(fileURLWithPath: String(cString: path), isDirectory: true)
            let index = try Database(root.appendingPathComponent("state_5.sqlite"))
            let history = try Database(root.appendingPathComponent("thread_history_1.sqlite"))
            defer { withExtendedLifetime((index, history)) {} }
            let minMS = Int64((now.timeIntervalSince1970 - recent - longestSleep) * 1000)
            // Resolve names only for rows that will actually be displayed.
            let name = details ? try? index.prepare("SELECT substr(name,1,100) FROM threads WHERE id=?1 LIMIT 1") : nil
            defer { sqlite3_finalize(name) }
            func title(for thread: String) -> String? {
                guard let name else { return nil }
                bind(name, thread)
                guard (try? row(name)) == true else { return nil }
                return snippet(string(name, 0))
            }
            let visible = """
                t.archived = 0 AND t.attached_thread_parent_id IS NULL
                  AND t.source IN ('vscode','cli','{"custom":"chatgpt"}','{"custom":"atlas"}')
                """
            // Local projections vary by release. Missing optional columns
            // must not suppress the running tasks we can still identify.
            func candidates(_ effort: String) throws -> OpaquePointer {
                try index.prepare("""
                    SELECT t.id, t.updated_at_ms, \(effort) FROM threads t
                    WHERE \(visible) AND t.updated_at_ms >= ?1
                    ORDER BY t.updated_at_ms DESC, t.id DESC LIMIT 96
                    """)
            }
            let threads: OpaquePointer
            do { threads = try candidates("t.reasoning_effort = 'persistent'") }
            catch { threads = try candidates("0") }
            defer { sqlite3_finalize(threads) }
            sqlite3_bind_int64(threads, 1, minMS)
            let turn = try history.prepare("""
                SELECT turn_id, status, started_at, completed_at FROM thread_turns
                WHERE thread_id = ?1 ORDER BY rollout_ordinal DESC LIMIT 1
                """)
            defer { sqlite3_finalize(turn) }
            let items: OpaquePointer
            do {
                items = try history.prepare("""
                    SELECT item_type, completed_at_ms, started_at_ms,
                           CASE WHEN item_type = 'sleep' AND completed_at_ms IS NULL
                                THEN CASE WHEN length(CAST(item_json AS BLOB)) <= 1024 THEN item_json END END
                    FROM thread_items WHERE thread_id = ?1 AND turn_id = ?2 ORDER BY rollout_ordinal DESC LIMIT 1
                    """)
            } catch {
                items = try history.prepare("""
                    SELECT item_type, completed_at_ms, NULL, NULL FROM thread_items
                    WHERE thread_id = ?1 AND turn_id = ?2 ORDER BY rollout_ordinal DESC LIMIT 1
                    """)
            }
            defer { sqlite3_finalize(items) }
            let message = try details ? history.prepare("""
                SELECT snippet FROM (
                    SELECT item_type, CASE WHEN item_type = 'agentMessage'
                        THEN CASE WHEN length(CAST(item_json AS BLOB)) <= 32768 THEN item_json END END AS snippet
                    FROM thread_items WHERE thread_id = ?1 AND turn_id = ?2 ORDER BY rollout_ordinal DESC LIMIT 64
                ) WHERE item_type = 'agentMessage' LIMIT 1
                """) : nil
            defer { sqlite3_finalize(message) }

            var result = [CodexActivity]()
            while try row(threads) {
                guard !Task.isCancelled, let id = string(threads, 0), id.utf8.count < 160 else { continue }
                let updated = Date(timeIntervalSince1970: Double(sqlite3_column_int64(threads, 1)) / 1000)
                guard updated <= now.addingTimeInterval(30) else { continue }
                bind(turn, id)
                guard try row(turn), string(turn, 1) == "inProgress", sqlite3_column_type(turn, 3) == SQLITE_NULL,
                      let turnID = string(turn, 0), turnID.utf8.count < 160 else { continue }
                let start = Date(timeIntervalSince1970: sqlite3_column_double(turn, 2))
                guard start.timeIntervalSince1970 > 0, start <= updated.addingTimeInterval(30),
                      start <= now.addingTimeInterval(30) else { continue }
                bind(items, id, turnID)
                let hasItem = try row(items)
                let step = CodexActivity.Step(item: hasItem ? string(items, 0) : nil,
                                              completed: hasItem && sqlite3_column_type(items, 1) != SQLITE_NULL)
                let until = hasItem ? sleepDeadline(items, start: start, now: now) : nil
                // Normally suppress orphaned turns after ten minutes. A
                // recorded, unexpired clock.sleep can be much longer.
                guard now.timeIntervalSince(updated) <= recent || until != nil else { continue }
                var progress: String?
                if let message {
                    bind(message, id, turnID)
                    if try row(message), let value = string(message, 0),
                       let event = try? JSONDecoder().decode(ProgressMessage.self, from: Data(value.utf8)),
                       event.type == "agentMessage", event.phase == "commentary" {
                        progress = snippet(event.text)
                    }
                }
                result.append(CodexActivity(id: id, start: start, updated: updated, step: step,
                                            title: title(for: id), progress: progress,
                                            persistent: sqlite3_column_int(threads, 2) == 1, sleepingUntil: until))
            }
            // Keep active rows stable while tasks take turns reporting progress.
            result.sort { $0.start == $1.start ? $0.id < $1.id : $0.start > $1.start }
            // Read receipts are owned by Codex. No local seen/timeout list,
            // no completion body and no write when a link is clicked.
            if includingUnread, !Task.isCancelled, let receipts = try? index.prepare("""
                SELECT t.id, r.last_published_turn
                FROM thread_read_receipts r CROSS JOIN threads t ON t.id = r.thread_id
                WHERE r.first_unread_turn IS NOT NULL AND r.first_unread_turn <> ''
                  AND r.last_published_turn IS NOT NULL AND \(visible)
                ORDER BY t.updated_at_ms DESC, t.id DESC LIMIT 64
                """) {
                defer { sqlite3_finalize(receipts) }
                let live = Set(result.map(\.id))
                var unread = [CodexActivity]()
                while !Task.isCancelled, (try? row(receipts)) == true {
                    guard let id = string(receipts, 0), !id.isEmpty, id.utf8.count < 160,
                          !live.contains(id), let published = string(receipts, 1),
                          !published.isEmpty, published.utf8.count < 160 else { continue }
                    bind(turn, id)
                    guard (try? row(turn)) == true, string(turn, 0) == published, string(turn, 1) == "completed",
                          sqlite3_column_type(turn, 3) == SQLITE_INTEGER else { continue }
                    let start = Date(timeIntervalSince1970: sqlite3_column_double(turn, 2))
                    let end = Date(timeIntervalSince1970: sqlite3_column_double(turn, 3))
                    guard start.timeIntervalSince1970 > 0, end >= start, end <= now.addingTimeInterval(30) else { continue }
                    unread.append(CodexActivity(id: id, start: start, updated: end, step: .working,
                                                title: title(for: id),
                                                progress: nil, completedAt: end))
                }
                result += unread.sorted { $0.updated == $1.updated ? $0.id < $1.id : $0.updated > $1.updated }
            }
            return .ready(result)
        } catch { return .unavailable }
    }

    private struct SleepItem: Decodable {
        let type: String
        let durationMs: Int
    }

    private static func sleepDeadline(_ item: OpaquePointer, start: Date, now: Date) -> Date? {
        guard string(item, 0) == "sleep", sqlite3_column_type(item, 1) == SQLITE_NULL,
              sqlite3_column_type(item, 2) == SQLITE_INTEGER,
              let json = string(item, 3),
              let event = try? JSONDecoder().decode(SleepItem.self, from: Data(json.utf8)),
              event.type == "sleep", (1...Int(longestSleep * 1000)).contains(event.durationMs) else { return nil }
        let began = Date(timeIntervalSince1970: sqlite3_column_double(item, 2) / 1000)
        let until = began.addingTimeInterval(Double(event.durationMs) / 1000)
        guard began >= start.addingTimeInterval(-1), began <= now.addingTimeInterval(1), until > now else { return nil }
        return until
    }

    private struct ProgressMessage: Decodable {
        let type: String
        let phase: String
        let text: String
    }

    private static func snippet(_ text: String?) -> String? {
        guard let text else { return nil }
        let line = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !line.isEmpty, !line.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              line.range(of: #"(?i)(?:https?://|/users/|sk-[a-z0-9]|bearer\s|gh[pousr]_|[\w.+-]+@[\w.-]+\.|password|api[_ -]?key|secret|token|密码|密钥|令牌)"#,
                         options: .regularExpression) == nil else { return nil }
        return String(line.prefix(128))
    }

    private static func row(_ statement: OpaquePointer) throws -> Bool {
        switch sqlite3_step(statement) {
        case SQLITE_ROW: return true
        case SQLITE_DONE: return false
        default: throw ReadError.invalid
        }
    }

    private static func string(_ statement: OpaquePointer, _ index: Int32) -> String? {
        guard let bytes = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: bytes)
    }

    private static func bind(_ statement: OpaquePointer, _ thread: String, _ turn: String? = nil) {
        sqlite3_reset(statement)
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, 1, thread, -1, copy)
        if let turn { sqlite3_bind_text(statement, 2, turn, -1, copy) }
    }

    private final class Database {
        private let connection: OpaquePointer
        private var budget = 160

        init(_ url: URL) throws {
            var info = stat()
            guard lstat(url.path, &info) == 0, info.st_uid == getuid(), (info.st_mode & S_IFMT) == S_IFREG else {
                throw ReadError.invalid
            }
            var handle: OpaquePointer?
            let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW
            guard sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let handle else {
                sqlite3_close(handle)
                throw ReadError.invalid
            }
            connection = handle
            sqlite3_busy_timeout(handle, 20)
            sqlite3_limit(handle, SQLITE_LIMIT_LENGTH, 2_097_152)
            sqlite3_exec(handle, "PRAGMA trusted_schema=OFF; PRAGMA query_only=ON; PRAGMA temp_store=MEMORY;", nil, nil, nil)
            sqlite3_progress_handler(handle, 1000, { context in
                guard let context else { return 1 }
                let db = Unmanaged<Database>.fromOpaque(context).takeUnretainedValue()
                db.budget -= 1
                return db.budget <= 0 || Task.isCancelled ? 1 : 0
            }, Unmanaged.passUnretained(self).toOpaque())
        }

        func prepare(_ sql: String) throws -> OpaquePointer {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK,
                  let statement else { throw ReadError.invalid }
            return statement
        }

        deinit { sqlite3_close(connection) }
    }
}
