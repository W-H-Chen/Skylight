import Foundation
import Combine

/// Only structured causes, identities and dates survive parsing. Never look up a
/// historical PID in the *current* process list, where the ID may have been reused.
struct SleepEvent: Identifiable, Equatable, Sendable {
    enum Cause: Equatable, Sendable {
        case software(pid_t?), lid, idle, power, thermal, other
        var label: String {
            switch self {
            case .software: return L10n.t("软件请求休眠", "Software sleep")
            case .lid: return L10n.t("合盖休眠", "Lid closed")
            case .idle: return L10n.t("空闲休眠", "Idle sleep")
            case .power: return L10n.t("电量过低", "Low battery")
            case .thermal: return L10n.t("温度保护", "Thermal protection")
            case .other: return L10n.t("系统休眠，原因未确认", "System sleep, cause unknown")
            }
        }
    }
    let id: Int64
    var date: Date { Date(timeIntervalSince1970: Double(id)) }
    let cause: Cause
    var possibleSender: String?
    var label: String {
        guard case .software(let pid) = cause else { return cause.label }
        guard let pid else { return L10n.t("软件请求，来源未确认", "Software, source unknown") }
        let name = possibleSender.map { $0 == "com.apphousekitchen.aldente-pro" ? "AlDente" : $0 }
        if let name {
            return L10n.t("疑似 \(name) 请求休眠", "Sleep likely requested by \(name)")
        }
        return L10n.t("软件请求 · PID \(pid) 未确认", "Software · PID \(pid) unknown")
    }

    static func parse(_ text: String) -> [SleepEvent] {
        var events = [SleepEvent]()
        let prefix = "Entering Sleep state due to '"
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "|", maxSplits: 1)
            guard parts.count == 2, let time = Int64(parts[0]), (1...32_503_680_000).contains(time),
                  parts[1].hasPrefix(prefix) else { continue }
            let text = parts[1].dropFirst(prefix.count)
            guard let end = text.firstIndex(of: "'") else { continue }
            let reason = text[..<end]
            let cause: Cause
            switch reason {
            case "Maintenance Sleep", "Sleep Service Back to Sleep": continue
            case "Clamshell Sleep": cause = .lid
            case "Idle Sleep": cause = .idle
            case "Low Power Sleep", "Low Battery Sleep", "Emergency Sleep": cause = .power
            case "Thermal Emergency Sleep", "Thermal Sleep", "Dark Wake Thermal Emergency Sleep": cause = .thermal
            case let value where value.hasPrefix("Software Sleep"):
                let field = value.split(separator: " ").first(where: { $0.hasPrefix("pid=") })
                let pid = field.flatMap { pid_t($0.dropFirst(4)) }
                cause = .software(pid.flatMap { $0 > 0 ? $0 : nil })
            default: cause = .other
            }
            events.append(SleepEvent(id: time, cause: cause))
        }
        return events
    }

    func correlate(_ records: String) -> String? {
        guard case .software(let pid?) = cause else { return nil }
        var matches = Set<String>()
        for line in records.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: "|", omittingEmptySubsequences: false)
            guard fields.count == 3, let time = Int64(fields[0]), (id-120...id).contains(time),
                  pid_t(fields[1]) == pid else { continue }
            let candidate = fields[2]
            guard !candidate.isEmpty, candidate.count <= 80, candidate != "-",
                  candidate.unicodeScalars.allSatisfy({
                      CharacterSet.alphanumerics.contains($0) || ".-_ ()".unicodeScalars.contains($0)
                  }) else { return nil }
            matches.insert(String(candidate))
        }
        return matches.count == 1 ? matches.first : nil
    }
}

enum PowerHistoryReader {
    private static func file(for date: Date, calendar: Calendar) -> String? {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        let path = String(format: "/var/log/powermanagement/%04d.%02d.%02d.asl", year, month, day)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.intValue <= 32 * 1_048_576 else { return nil }
        return path
    }

    /// Read only powerd's sleep messages, plus at most three short, PID-specific
    /// attribution windows. Do not run a full "pmset -g log" on the UI thread.
    static func read(now: Date = Date()) -> [SleepEvent]? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        func query(_ path: String, _ domain: String, _ format: String, _ filters: [String] = []) -> String? {
            let output = AwakeCommandRunner.run("/usr/bin/syslog", [
                "-f", path, "-F", format, "-T", "sec", "-nodc", "-k", "Sender", "powerd",
                "-k", "com.apple.iokit.domain", domain
            ] + filters, timeout: 2, limit: 256 * 1024)
            return output.status == 0 ? output.stdout : nil
        }

        var events = [SleepEvent]()
        var readable = false
        for day in [0, -1] {
            guard let date = calendar.date(byAdding: .day, value: day, to: now),
                  let path = file(for: date, calendar: calendar),
                  let text = query(path, "Sleep", "$(Time)|$(Message)") else { continue }
            readable = true
            events.append(contentsOf: SleepEvent.parse(text))
            if events.count >= 3 { break }
        }
        guard readable else { return nil }
        var seen = Set<Int64>()
        return events.sorted(by: { $0.id > $1.id }).filter {
            $0.date <= now && seen.insert($0.id).inserted
        }.prefix(3).map { entry in
            guard case .software(let pid?) = entry.cause,
                  let path = file(for: entry.date, calendar: calendar) else { return entry }
            let filters = ["-k", "Process", String(pid), "-k", "Time", "ge", String(entry.id - 120),
                           "-k", "Time", "le", String(entry.id)]
            guard let rows = query(path, "Assertions", "$(Time)|$(Process)|$(ProcessName)", filters) else { return entry }
            var attributed = entry
            attributed.possibleSender = entry.correlate(rows)
            return attributed
        }
    }
}

@MainActor
final class SleepHistory: ObservableObject {
    enum Report: Equatable {
        case pending, unavailable, events([SleepEvent])
    }
    @Published private(set) var report: Report = .pending
    struct Interruption {
        let date: Date
        let gateway: HotspotStatus
    }
    @Published private(set) var lastInterruption: Interruption?
    private var lastRead = -100.0
    private var needsRead = true
    private var worker: Task<Void, Never>?
    private var visible = false
    private var generation = 0
    var read: @Sendable () -> [SleepEvent]? = {
        #if SKYLIGHT_TEST
        return []
        #else
        return PowerHistoryReader.read()
        #endif
    }

    func show(_ value: Bool) {
        visible = value
        if visible && needsRead { refresh() }
    }

    func willSleep(awake: Bool, hotspot: HotspotStatus = .off) {
        generation += 1
        lastInterruption = awake ? Interruption(date: Date(), gateway: hotspot) : nil
        needsRead = true
    }

    func didWake() {
        generation += 1
        needsRead = true
        report = .pending
        if visible { refresh() }
    }

    func refresh() {
        guard visible, worker == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard needsRead || now - lastRead >= 60 else { return }
        generation += 1
        let token = generation
        needsRead = false
        lastRead = now
        let source = read
        worker = Task { [weak self] in
            let events = await Task.detached(priority: .utility, operation: source).value
            guard let self else { return }
            self.worker = nil
            guard self.generation == token else {
                if self.visible && self.needsRead { self.refresh() }
                return
            }
            self.report = events.map(Report.events) ?? .unavailable
        }
    }

    #if SKYLIGHT_TEST
    func preview(_ value: Report) { report = value }
    #endif
}
