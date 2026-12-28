import Foundation

/// Unmanaged targets always use the vendor's current login. A managed target
/// always represents one separate Codex home, even if the local CLI is signed out.
enum QuotaTarget: Hashable, Identifiable, Sendable {
    case current(QuotaProvider)
    case profile(UUID)

    static let codex = Self.current(.codex)
    static let antigravity = Self.current(.antigravity)
    var id: Self { self }
    var provider: QuotaProvider {
        switch self {
        case .current(let service): return service
        case .profile: return .codex
        }
    }
    var profileID: UUID? {
        if case .profile(let id) = self { return id }
        return nil
    }
    // The current login is a slot. Never key a setting by email, account
    // identifier or the editable label of a separate login.
    var preferenceKey: String { profileID?.uuidString ?? provider.rawValue }
    var minimumMinutes: Int { provider == .codex ? 1 : 5 }
}

struct CodexProfile: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var label: String
    var connected: Bool
    var enabled: Bool
    var target: QuotaTarget { .profile(id) }

    static func cleaned(_ name: String) -> String {
        let trimmed = name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard trimmed.utf8.count <= 160, !trimmed.contains("@"), !trimmed.contains("://"),
              !trimmed.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              trimmed.range(of: #"(?i)(sk-[a-z0-9]|bearer\s|gh[pousr]_|token|password|api[_ -]?key)"#,
                            options: .regularExpression) == nil else { return "" }
        return String(trimmed.prefix(24))
    }
}

struct QuotaOptions: Codable, Equatable, Sendable {
    // 0 = visible only, -1 = adaptive, 1...1440 = fixed minutes.
    static let choices = [0, -1, 1, 5, 15, 30, 60, 120, 300, 720, 1440]
    static let thresholds = [5, 10, 15, 20, 25]
    var minutes = 0
    var includeOthers = false
    var lowAlerts = false
    var burnAlerts = false
    var lowPercent = 10
    var burnPoints = 10
    // Optional so settings from before per-account overrides still decode.
    private var intervals: [String: Int]?

    var adaptive: Bool { minutes == -1 }
    var background: Bool { minutes != 0 }
    var wantsNotifications: Bool { lowAlerts || burnAlerts }

    func background(for provider: QuotaProvider) -> Bool {
        background && (provider == .codex || includeOthers)
    }

    func override(for target: QuotaTarget) -> Int? { intervals?[target.preferenceKey] }

    mutating func setInterval(_ value: Int?, for target: QuotaTarget) {
        if let value, value != 0 && value != -1 && !(target.minimumMinutes...1440).contains(value) { return }
        var settings = intervals ?? [:]
        settings[target.preferenceKey] = value
        intervals = settings.isEmpty ? nil : settings
    }

    mutating func retainProfiles(_ ids: Set<UUID>) {
        intervals = intervals?.filter { key, value in
            if let provider = QuotaProvider(rawValue: key) {
                return value == 0 || value == -1 || (QuotaTarget.current(provider).minimumMinutes...1440).contains(value)
            }
            return UUID(uuidString: key).map(ids.contains) == true && (-1...1440).contains(value)
        }
        if intervals?.isEmpty == true { intervals = nil }
    }

    func defaultMinutes(for target: QuotaTarget) -> Int {
        guard background(for: target.provider) else { return 0 }
        return adaptive ? -1 : max(minutes, target.minimumMinutes)
    }

    func effectiveMinutes(for target: QuotaTarget) -> Int {
        override(for: target) ?? defaultMinutes(for: target)
    }

    func resolved(for target: QuotaTarget) -> Self {
        var specific = self
        specific.minutes = effectiveMinutes(for: target)
        // An explicit selection on a non-Codex card opts in that service alone.
        specific.includeOthers = specific.minutes != 0 && target.provider != .codex
        return specific
    }

    func validated() -> Self {
        var copy = self
        if !(-1...1440).contains(minutes) { copy.minutes = 0 }
        if !Self.thresholds.contains(lowPercent) { copy.lowPercent = 10 }
        if !Self.thresholds.contains(burnPoints) { copy.burnPoints = 10 }
        return copy
    }

    static func title(_ minutes: Int) -> String {
        switch minutes {
        case 0: return L10n.t("仅查看时", "While open")
        case -1: return L10n.t("自适应", "Adaptive")
        case 60: return L10n.t("1 小时", "1 hour")
        case let m where m.isMultiple(of: 60): return L10n.t("\(m / 60) 小时", "\(m / 60) hours")
        default: return L10n.t("\(minutes) 分钟", "\(minutes) min")
        }
    }
}

extension QuotaSnapshot {
    var ordinary: [QuotaWindow] {
        groups.first(where: { $0.name == nil })?.windows ?? groups.first?.windows ?? []
    }

    /// Codex TUI uses 60/30/15/5 s at 0/75/90/99 percent used. The desktop
    /// client's selected model is not known here. Use the ordinary windows.
    func busyInterval(at now: Date) -> TimeInterval {
        let left = ordinary.filter { !$0.isDue(at: now) }.compactMap(\.remaining).min() ?? 100
        if left <= 1 { return 5 }
        if left <= 10 { return 15 }
        if left <= 25 { return 30 }
        return 60
    }

    func changed(since previous: Self) -> Bool {
        guard accountMarker == previous.accountMarker, plan == previous.plan, restricted == previous.restricted,
              resets?.count == previous.resets?.count, groups.count == previous.groups.count else { return true }
        for (group, old) in zip(groups, previous.groups) {
            guard group.name == old.name, group.windows.count == old.windows.count else { return true }
            for (window, last) in zip(group.windows, old.windows) {
                guard window.minutes == last.minutes, window.label == last.label,
                      window.remaining == last.remaining, window.count == last.count else { return true }
            }
        }
        // Providers can move the predicted reset timestamp on every read. A
        // corrected clock is not usage. The new reset is scheduled separately.
        return false
    }
}

/// Per-account progression. Advancing requires an actual, unchanged reading after
/// the hold period. Opening a window repeatedly cannot make the next interval longer.
struct QuotaSchedule: Equatable, Sendable {
    static let idle: [TimeInterval] = [300, 3600, 7200, 18000, 43200, 86400]
    private(set) var level = 0
    private(set) var idleSince: Date?
    private(set) var failures = 0
    private(set) var activityEdge: Date?

    mutating func restart(from previous: Date?) {
        self = Self()
        idleSince = previous
    }

    mutating func activityChanged(at now: Date, running: Bool = true) {
        level = 0
        idleSince = now
        activityEdge = running ? now : nil
    }

    mutating func received(_ value: QuotaSnapshot, replacing old: QuotaSnapshot?, active: Bool, now: Date) {
        failures = 0
        activityEdge = nil
        let changed = old.map(value.changed(since:)) ?? false
        if active || changed || old == nil || idleSince == nil || (idleSince ?? now) > now {
            level = 0
            idleSince = now
        } else if let previous = idleSince, now.timeIntervalSince(previous) >= Self.idle[level] {
            level = min(level + 1, Self.idle.count - 1)
            idleSince = now
        }
    }

    mutating func failed() {
        failures = min(failures + 1, 5)
        activityEdge = nil
    }

    func deadline(provider: QuotaProvider, options: QuotaOptions, visible: Bool, running: Bool,
                  state: ProviderState, now: Date) -> Date? {
        let background = options.background(for: provider)
        guard !state.running, visible || background else { return nil }
        guard let attempted = state.attempted, attempted <= now.addingTimeInterval(5) else { return now }
        if let error = state.error {
            let retry: TimeInterval
            switch error {
            case .missingTool, .incompatible, .untrustedTool, .signIn, .profileStorage:
                // No periodic prompts or repeated launches when user action is required.
                guard visible else { return nil }
                retry = 300
            default:
                retry = [60.0, 300, 900, 1800, 3600][max(0, failures - 1)]
            }
            let fixed = background && options.minutes > 0 ? Double(options.minutes * 60) : 0
            return attempted.addingTimeInterval(max(fixed, retry, provider == .codex ? 0 : 300))
        }
        guard let value = state.snapshot else { return attempted.addingTimeInterval(180) }
        let codex = provider == .codex
        var next: Date
        if !background {
            next = attempted.addingTimeInterval(180)
        } else if options.adaptive {
            if codex && running {
                next = attempted.addingTimeInterval(value.busyInterval(at: now))
            } else {
                next = (idleSince ?? attempted).addingTimeInterval(Self.idle[level])
            }
            if codex && running, let edge = activityEdge, edge.timeIntervalSince(attempted) >= 5 {
                next = min(next, edge)
            }
        } else {
            let minutes = max(options.minutes, codex ? 1 : 5)
            next = attempted.addingTimeInterval(Double(minutes * 60))
        }
        if let reset = value.nextChange, reset > attempted {
            next = min(next, reset.addingTimeInterval(1))
        }
        let minimum: TimeInterval = codex ? 5 : (background && !visible ? 300 : 10)
        return max(next, attempted.addingTimeInterval(minimum))
    }
}

enum QuotaClock {
    static func absolute(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d/%02d/%02d %02d:%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0,
                      parts.hour ?? 0, parts.minute ?? 0)
    }

    static func remaining(_ date: Date, from now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        guard seconds > 0 else { return L10n.t("待更新", "Due") }
        if seconds < 60 { return "<1m" }
        let total = Int(min(seconds, 253_402_300_800) / 60)
        let days = total / 1440, hours = total / 60 % 24, minutes = total % 60
        if days > 0 { return "\(days)d" + (hours > 0 ? "\(hours)h" : "") }
        if hours > 0 { return "\(hours)h" + (minutes > 0 ? "\(minutes)m" : "") }
        return "\(minutes)m"
    }

    static func reset(_ date: Date?, from now: Date) -> String {
        guard let date else { return L10n.t("重置时间未知", "Reset unknown") }
        if date <= now { return L10n.t("重置时间已到，待更新", "Reset due, awaiting update") }
        let span = remaining(date, from: now)
        return L10n.t("\(span) 后重置", "Resets in \(span)") + " · " + absolute(date)
    }
}
