import Foundation
import CoreFoundation

enum QuotaProvider: String, CaseIterable, Identifiable, Sendable {
    case codex, antigravity, claude, gemini, copilot, cursor

    var id: Self { self }
    var usesCodexBar: Bool { self != .codex && self != .antigravity }
    var title: String {
        switch self {
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .claude: return "Claude"
        case .gemini: return "Gemini"
        case .copilot: return "GitHub Copilot"
        case .cursor: return "Cursor"
        }
    }
    var source: String {
        switch self {
        case .codex: return "Codex App Server"
        case .antigravity: return "Antigravity CLI"
        default: return "CodexBar"
        }
    }
    var symbol: String {
        switch self {
        case .codex: return "terminal"
        case .antigravity: return "triangle"
        case .claude: return "sun.max"
        case .gemini: return "sparkles"
        case .copilot: return "chevron.left.forwardslash.chevron.right"
        case .cursor: return "cursorarrow"
        }
    }
}

struct QuotaWindow: Equatable, Sendable {
    var minutes: Int?
    var label: String?
    var remaining: Double?
    var count: Int? = nil
    var resetsAt: Date?

    var title: String {
        switch minutes {
        case 300: return L10n.t("5 小时", "5 hours")
        case 10080: return L10n.t("每周", "Weekly")
        case 1440: return L10n.t("每日", "Daily")
        case let value? where value % 1440 == 0: return L10n.t("\(value / 1440) 天", "\(value / 1440) days")
        case let value? where value % 60 == 0: return L10n.t("\(value / 60) 小时", "\(value / 60) hours")
        case let value?: return L10n.t("\(value) 分钟", "\(value) min")
        default: return label ?? L10n.t("额度", "Limit")
        }
    }

    var shortTitle: String {
        switch minutes {
        case 300: return "5h"
        case 10080: return "7d"
        default: return title
        }
    }

    func isDue(at date: Date) -> Bool { resetsAt.map { $0 <= date } ?? false }

    static func percentText(_ value: Double) -> String {
        if value > 0 && value < 1 { return "<1%" }
        if value > 99 && value < 100 { return ">99%" }
        return String(format: "%.0f%%", value)
    }

    var remainingText: String {
        if let remaining { return Self.percentText(remaining) }
        if let count { return String(count) }
        return "—"
    }
}

struct QuotaGroup: Equatable, Sendable {
    var name: String?
    var windows: [QuotaWindow]
}

struct QuotaResets: Equatable, Sendable {
    var count: Int
    // The server may return fewer details than the count. Never infer inventory from this list.
    var expiries: [Date]
}

struct QuotaSnapshot: Equatable, Sendable {
    let provider: QuotaProvider
    var plan: String?
    var groups: [QuotaGroup]
    var resets: QuotaResets?
    var restricted: Bool = false
    var updatedAt: Date
    // Per-launch comparison only. No account identifier goes to disk or the UI.
    var accountMarker: Int? = nil

    func isStale(at date: Date) -> Bool {
        date.timeIntervalSince(updatedAt) > 600 || updatedAt.timeIntervalSince(date) > 60
    }

    var nextChange: Date? {
        (groups.flatMap(\.windows).compactMap(\.resetsAt) + (resets?.expiries ?? []))
            .filter { $0 > updatedAt }.min()
    }
}

enum QuotaFailure: Error, Equatable, Sendable {
    case missingTool, untrustedTool, signIn, incompatible, timeout, unavailable, invalidData, cancelled
    case profileStorage, loginBusy, signInFailed
}

// Data is deliberately projected onto a few display fields. Account IDs, emails, prompt text,
// redemption handles, raw process errors and the surrounding JSON never enter UI state.
enum QuotaDecoder {
    typealias Object = [String: Any]

    static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
              n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }

    static func integer(_ value: Any?) -> Int? {
        guard let number = number(value), number >= 0, number <= 1_000_000_000 else { return nil }
        return Int(exactly: number)
    }

    static func time(_ value: Any?) -> Date? {
        if let seconds = number(value), (1..<253402300800).contains(seconds) {
            return Date(timeIntervalSince1970: seconds)
        }
        guard let s = value as? String, s.utf8.count <= 48 else { return nil }
        let formatter = ISO8601DateFormatter()
        if s.contains(".") { formatter.formatOptions.insert(.withFractionalSeconds) }
        guard let parsed = formatter.date(from: s), parsed.timeIntervalSince1970 > 0 else { return nil }
        return parsed
    }

    static func label(_ raw: Any?) -> String? {
        guard let s = raw as? String, !s.isEmpty, s.utf8.count <= 140, !s.contains("@"),
              !s.contains("://"), !s.contains("\\"), !s.lowercased().contains("token"),
              s.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return nil }
        let text = s.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : String(text.prefix(40))
    }

    static func plan(_ raw: Any?) -> String? {
        guard let text = label(raw), !["unknown", "oauth", "api", "cli", "web"].contains(text.lowercased()) else { return nil }
        return text == text.lowercased() ? text.capitalized : text
    }

    private static func window(_ bucket: Object, fallback: Any? = nil) -> QuotaWindow? {
        guard bucket["usageKnown"] as? Bool != false,
              let used = number(bucket["usedPercent"]), (0...100).contains(used) else { return nil }
        let minutes = integer(bucket["windowDurationMins"] ?? bucket["windowMinutes"])
        return QuotaWindow(minutes: minutes == 0 ? nil : minutes, label: label(bucket["name"]) ?? label(fallback),
                           remaining: 100 - used, resetsAt: time(bucket["resetsAt"]))
    }

    private static func windows(_ object: Object, labels: Object = [:]) -> [QuotaWindow] {
        ["primary", "secondary", "tertiary"].compactMap { key in
            guard let bucket = object[key] as? Object else { return nil }
            return window(bucket, fallback: labels[key])
        }.sorted { ($0.minutes ?? Int.max) < ($1.minutes ?? Int.max) }
    }

    static func codex(_ result: Object, now: Date) throws -> QuotaSnapshot {
        let byID = result["rateLimitsByLimitId"] as? [String: Object] ?? [:]
        guard let base = byID["codex"] ?? result["rateLimits"] as? Object else { throw QuotaFailure.invalidData }
        let primaryID = base["limitId"] as? String ?? "codex"
        var groups = [QuotaGroup(name: nil, windows: windows(base))]
        for key in byID.keys.sorted().prefix(24) where key != "codex" && key != primaryID {
            guard let bucket = byID[key] else { continue }
            let name = label(bucket["limitName"]) ?? label(key)
            let windows = windows(bucket)
            if !windows.isEmpty { groups.append(QuotaGroup(name: name, windows: windows)) }
        }
        groups.removeAll { $0.windows.isEmpty }
        var resets: QuotaResets?
        if let summary = result["rateLimitResetCredits"] as? Object, let count = integer(summary["availableCount"]) {
            let entries = summary["credits"] as? [Object] ?? []
            let expiries = entries.filter { $0["status"] as? String == "available" }
                .compactMap { time($0["expiresAt"]) }.filter { $0 > now }.sorted()
            resets = QuotaResets(count: count, expiries: Array(expiries.prefix(min(count, 100))))
        }
        let restricted = (result["ordinaryUsageAllowed"] as? Bool == false) ||
            base["rateLimitReachedType"] is String || base["spendControlReached"] as? Bool == true
        let tier = plan(base["planType"])
        guard !groups.isEmpty || resets != nil || restricted || tier != nil else { throw QuotaFailure.unavailable }
        return QuotaSnapshot(provider: .codex, plan: tier, groups: groups, resets: resets, restricted: restricted, updatedAt: now,
                             accountMarker: (result["accountId"] as? String).flatMap { $0.isEmpty ? nil : $0.hashValue })
    }


    static func antigravity(_ root: Object, now: Date) throws -> QuotaSnapshot {
        if let status = root["status"] as? String, status.lowercased() != "success" {
            throw QuotaFailure.unavailable
        }
        let report: Object
        if let command = root["command"] as? Object {
            guard command["name"] as? String == "usage", let data = command["data"] as? Object else {
                throw QuotaFailure.invalidData
            }
            report = data
        } else { report = root }

        guard let data = report["groups"] as? [Object] else { throw QuotaFailure.invalidData }
        var groups = [QuotaGroup]()
        for group in data.prefix(24) {
            guard let buckets = group["buckets"] as? [Object] else { continue }
            let windows = buckets.prefix(12).compactMap(antigravityWindow)
                .sorted { ($0.minutes ?? Int.max) < ($1.minutes ?? Int.max) }
            guard !windows.isEmpty else { continue }
            let name = label(group["displayName"] ?? group["display_name"] ?? group["name"])
            groups.append(QuotaGroup(name: name, windows: windows))
        }
        guard !groups.isEmpty else { throw QuotaFailure.unavailable }
        return QuotaSnapshot(provider: .antigravity, plan: plan(report["plan"] ?? report["plan_name"]),
                             groups: groups, updatedAt: now)
    }

    private static func antigravityWindow(_ bucket: Object) -> QuotaWindow? {
        guard bucket["disabled"] as? Bool != true else { return nil }
        let remaining = bucket["remaining"] as? Object ?? [:]
        let kind = remaining["case"] as? String
        let fraction = number(bucket["remaining_fraction"] ?? bucket["remainingFraction"])
            ?? number(remaining["remaining_fraction"] ?? remaining["remainingFraction"])
            ?? (kind == "remainingFraction" ? number(remaining["value"]) : nil)
        let count = integer(bucket["remaining_count"] ?? bucket["remainingCount"])
            ?? integer(remaining["remaining_count"] ?? remaining["remainingCount"])
            ?? (kind == "remainingCount" ? integer(remaining["value"]) : nil)
        let percent = fraction.flatMap { (0...1).contains($0) ? $0 * 100 : nil }
        guard count != nil || percent != nil else { return nil }
        let name = label(bucket["displayName"] ?? bucket["display_name"] ?? bucket["name"])
        let window = [bucket["window"], bucket["bucketId"], bucket["bucket_id"], bucket["id"], name]
            .compactMap { $0 as? String }.joined(separator: " ").lowercased()
        let minutes: Int?
        if window.contains("week") || window.contains("7d") { minutes = 10080 }
        else if ["5h", "5 h", "5-hour", "five hour", "five_hour"].contains(where: window.contains) { minutes = 300 }
        else if window.contains("daily") { minutes = 1440 }
        else { minutes = nil }
        return QuotaWindow(minutes: minutes, label: name, remaining: percent, count: count,
                           resetsAt: time(bucket["reset_time"] ?? bucket["resetTime"]))
    }

    static func codexBar(_ json: Any, provider: QuotaProvider, now: Date) throws -> QuotaSnapshot {
        let rows = json as? [Object] ?? (json as? Object).map { [$0] } ?? []
        guard provider.usesCodexBar, let row = rows.first(where: { $0["provider"] as? String == provider.rawValue }),
              row["error"] == nil || row["error"] is NSNull, let usage = row["usage"] as? Object else {
            throw QuotaFailure.unavailable
        }
        let identity = usage["identity"] as? Object
        let tier = plan(usage["loginMethod"] ?? identity?["loginMethod"])
        let list = windows(usage, labels: row["rateWindowLabels"] as? Object ?? [:])
        var groups = [QuotaGroup]()
        var ordinary = [QuotaWindow]()
        for limit in list {
            // Some plans have both an overall weekly limit and another weekly limit
            // for a single model. Preserve the provider's distinction on both surfaces.
            if let minutes = limit.minutes, let name = limit.label,
               ordinary.contains(where: { $0.minutes == minutes }) {
                groups.append(QuotaGroup(name: name, windows: [limit]))
            } else {
                ordinary.append(limit)
            }
        }
        if !ordinary.isEmpty { groups.insert(QuotaGroup(name: nil, windows: ordinary), at: 0) }
        for extra in (usage["extraRateWindows"] as? [Object] ?? []).prefix(16) {
            guard extra["usageKnown"] as? Bool != false, let bucket = extra["window"] as? Object,
                  let name = label(extra["title"]), let limit = window(bucket) else { continue }
            let group = QuotaGroup(name: name, windows: [limit])
            if !groups.contains(group) { groups.append(group) }
        }
        guard !groups.isEmpty else { throw QuotaFailure.unavailable }
        let measured = time(usage["updatedAt"]) ?? now
        let cached = integer(row["ageSeconds"]).map { now.addingTimeInterval(-Double($0)) }
        return QuotaSnapshot(provider: provider, plan: tier, groups: groups,
                             updatedAt: cached.map { min($0, measured) } ?? measured)
    }
}
