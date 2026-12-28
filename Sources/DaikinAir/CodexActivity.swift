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

    func elapsed(at date: Date) -> String {
        let seconds = Int(min(31_536_000, max(0, date.timeIntervalSince(start))))
        return seconds < 3600 ? String(format: "%d:%02d", seconds / 60, seconds % 60)
            : String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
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
    private enum ReadError: Error { case invalid }

    static func read(details: Bool, now: Date = Date(),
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
            let minMS = Int64((now.timeIntervalSince1970 - recent) * 1000)
            let name = details ? "substr(name,1,100)" : "NULL"
            let threads = try index.prepare("""
                SELECT id, updated_at_ms, \(name) FROM threads
                WHERE archived = 0 AND updated_at_ms >= ?1 AND attached_thread_parent_id IS NULL
                  AND source IN ('vscode','cli','{"custom":"chatgpt"}','{"custom":"atlas"}')
                ORDER BY updated_at_ms DESC, id DESC LIMIT 32
                """)
            defer { sqlite3_finalize(threads) }
            sqlite3_bind_int64(threads, 1, minMS)
            let turn = try history.prepare("""
                SELECT turn_id, status, started_at, completed_at FROM thread_turns
                WHERE thread_id = ?1 ORDER BY rollout_ordinal DESC LIMIT 1
                """)
            defer { sqlite3_finalize(turn) }
            let items = try history.prepare("""
                SELECT item_type, completed_at_ms FROM thread_items
                WHERE thread_id = ?1 AND turn_id = ?2 ORDER BY rollout_ordinal DESC LIMIT 1
                """)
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
                                            title: details ? snippet(string(threads, 2)) : nil, progress: progress))
            }
            // Keep rows stable while two tasks take turns reporting progress.
            return .ready(result.sorted { $0.start == $1.start ? $0.id < $1.id : $0.start > $1.start })
        } catch { return .unavailable }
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
