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

/// Optional organization is local only. Display names are never used to
/// locate a login, choose its interval or match a notification.
struct AccountLabels: Codable, Equatable, Sendable {
    var name = ""
    var group = ""
    var tags: [String] = []

    static func parse(name: String, group: String, tags: String) -> Self? {
        func field(_ raw: String, maxLength: Int) -> String? {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty { return "" }
            guard value.count <= maxLength else { return nil }
            let text = CodexProfile.cleaned(value)
            return text.isEmpty ? nil : text
        }
        guard let title = field(name, maxLength: 24), let category = field(group, maxLength: 16),
              tags.utf8.count <= 512 else { return nil }
        var list = [String]()
        for part in tags.split(whereSeparator: { ",，、".contains($0) }) {
            let item = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let tag = field(String(item.drop(while: { $0 == "#" })), maxLength: 12) else { return nil }
            if !tag.isEmpty && !list.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                list.append(tag)
            }
        }
        guard list.count <= 6 else { return nil }
        return Self(name: title, group: category, tags: list)
    }

    var validated: Self {
        Self.parse(name: name, group: group, tags: tags.joined(separator: ",")) ?? Self()
    }

    var filters: [AccountFilter] {
        (group.isEmpty ? [] : [AccountFilter.group(group)]) + tags.map(AccountFilter.tag)
    }
}

enum AccountFilter: Hashable, Identifiable, Sendable {
    case group(String), tag(String)
    var id: Self { self }
    var title: String {
        switch self {
        case .group(let name): return name
        case .tag(let name): return "#" + name
        }
    }
    var isGroup: Bool {
        if case .group = self { return true }
        return false
    }
    func matches(_ candidate: Self) -> Bool {
        isGroup == candidate.isGroup && title.caseInsensitiveCompare(candidate.title) == .orderedSame
    }
}

struct CodexProfile: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var label: String
    var connected: Bool
    var enabled: Bool
    var group: String?
    var tags: [String]?
    var signedInAt: Date?
    var hint: String?

    var labels: AccountLabels {
        get { AccountLabels(name: label, group: group ?? "", tags: tags ?? []) }
        set {
            label = newValue.name
            group = newValue.group.isEmpty ? nil : newValue.group
            tags = newValue.tags.isEmpty ? nil : newValue.tags
        }
    }

    var target: QuotaTarget { .profile(id) }

    // Only a short hint is retained. Never keep the mailbox or its domain.
    static func maskedHint(_ address: String) -> String? {
        guard address.utf8.count <= 320 else { return nil }
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[1].isEmpty, parts[0].count >= 2,
              parts[0].range(of: #"^[a-zA-Z0-9._+-]+$"#, options: .regularExpression) != nil else { return nil }
        let local = parts[0]
        let prefix = local.prefix(local.count >= 5 ? 2 : 1)
        let suffix = local.suffix(local.count >= 5 ? 1 : 0)
        return checkedHint("\(prefix)•••\(suffix)@…")
    }

    static func checkedHint(_ hint: String?) -> String? {
        guard let hint, hint.utf8.count <= 24,
              hint.range(of: #"^[a-zA-Z0-9._+-]{1,2}•••[a-zA-Z0-9._+-]?@…\z"#,
                         options: .regularExpression) != nil else { return nil }
        return hint
    }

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
    var lowAlerts = false
    var burnAlerts = false
    var lowPercent = 10
    var burnPoints = 10
    // An absent entry means visible-only. A v3.8 zero was an explicit opt-out
    // and must take precedence over its global interval during migration.
    private var intervals: [String: Int]?
    var wantsNotifications: Bool { lowAlerts || burnAlerts }

    private struct Legacy: Decodable {
        let minutes: Int
        let includeOthers: Bool
    }

    static let key = "quotaOptions.v2"

    static func load(from defaults: UserDefaults, providers: Set<QuotaProvider>, profiles: [CodexProfile]) -> Self {
        let current = defaults.data(forKey: key)
        guard let data = current ?? defaults.data(forKey: "quotaOptions.v1"),
              let decoded = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        var result = decoded.validated()
        result.retainProfiles(Set(profiles.map(\.id)))
        if current == nil {
            // Freeze the effective v3.8 settings once, including paused profiles.
            // A provider first enabled or an account added later never inherits.
            if let old = try? JSONDecoder().decode(Legacy.self, from: data),
               old.minutes == -1 || (1...1440).contains(old.minutes) {
                for target in providers.map(QuotaTarget.current) + profiles.filter(\.connected).map(\.target) {
                    guard result.intervals?[target.preferenceKey] == nil,
                          target.provider == .codex || old.includeOthers else { continue }
                    result.setInterval(old.minutes == -1 ? -1 : max(old.minutes, target.minimumMinutes), for: target)
                }
            }
            defaults.set(try? JSONEncoder().encode(result), forKey: key)
        }
        return result
    }

    func effectiveMinutes(for target: QuotaTarget) -> Int { intervals?[target.preferenceKey] ?? 0 }

    mutating func setInterval(_ value: Int, for target: QuotaTarget) {
        guard value == 0 || value == -1 || (target.minimumMinutes...1440).contains(value) else { return }
        var settings = intervals ?? [:]
        settings[target.preferenceKey] = value == 0 ? nil : value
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

    func validated() -> Self {
        var copy = self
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

    func deadline(provider: QuotaProvider, minutes: Int, visible: Bool, running: Bool,
                  state: ProviderState, now: Date) -> Date? {
        let background = minutes != 0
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
            let fixed = minutes > 0 ? Double(minutes * 60) : 0
            return attempted.addingTimeInterval(max(fixed, retry, provider == .codex ? 0 : 300))
        }
        guard let value = state.snapshot else { return attempted.addingTimeInterval(180) }
        let codex = provider == .codex
        var next: Date
        if !background {
            next = attempted.addingTimeInterval(180)
        } else if minutes == -1 {
            if codex && running {
                next = attempted.addingTimeInterval(value.busyInterval(at: now))
            } else {
                next = (idleSince ?? attempted).addingTimeInterval(Self.idle[level])
            }
            if codex && running, let edge = activityEdge, edge.timeIntervalSince(attempted) >= 5 {
                next = min(next, edge)
            }
        } else {
            next = attempted.addingTimeInterval(Double(max(minutes, codex ? 1 : 5) * 60))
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
