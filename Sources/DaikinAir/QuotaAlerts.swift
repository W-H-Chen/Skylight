import Foundation
import UserNotifications

/// A notification contains a user-defined alias, measured percentages, the
/// scheduled reset and the number of banked resets. Never include task text.
struct QuotaNotice: Equatable, Sendable {
    enum Reason: Int, Sendable { case fast = 1, low, empty }
    let reason: Reason
    let window: QuotaWindow
    let group: String?
    let drop: Double?
    let measuredAt: Date
    let resets: Int?
    let isCodex: Bool

    var headline: String {
        switch reason {
        case .empty: return L10n.t("额度已用尽", "Quota exhausted")
        case .low: return L10n.t("额度即将用尽", "Low quota")
        case .fast: return L10n.t("额度消耗较快", "Rapid quota use")
        }
    }

    var summary: String {
        let title = [group, window.title].compactMap { $0 }.joined(separator: " · ")
        let left = window.remainingText
        var result = L10n.t("\(title) 剩余 \(left)", "\(title) · \(left) left")
        if let drop {
            let points = Int(drop.rounded(.down))
            result += L10n.t("，10 分钟内下降 \(points) 个百分点", " · down \(points) points within 10 min")
        }
        return result
    }

    func text(at date: Date) -> String {
        var lines = [summary, QuotaClock.reset(window.resetsAt, from: date)]
        if isCodex {
            if let resets {
                lines.append(L10n.t("可用重置卡 \(resets) 张", "Available resets · \(resets)"))
            } else { lines.append(L10n.t("重置卡数量未知", "Reset count unknown")) }
        }
        return lines.joined(separator: "\n")
    }
}

struct QuotaAlertTracker: Sendable {
    private struct Key: Hashable, Sendable {
        var group: String?
        var minutes: Int?
        var label: String?
        var slot: Int
    }
    private struct Track: Sendable {
        var reset: Date?
        var level = 0
        var samples: [(date: Date, left: Double)] = []
        var lastFast: Date?

        mutating func observe(window: QuotaWindow, options: QuotaOptions, now: Date) -> (QuotaNotice.Reason, Double?)? {
            guard let left = window.remaining, !window.isDue(at: now) else { return nil }
            let movedToNewPeriod = reset.map { $0 <= now } == true
            let changedSchedule = reset != window.resetsAt &&
                abs((reset ?? .distantPast).timeIntervalSince(window.resetsAt ?? .distantPast)) > 60
            let previous = samples.last
            if movedToNewPeriod || previous.map({ $0.date > now || left > $0.left + 0.01 }) == true {
                self = Track()
            } else if changedSchedule {
                // A corrected reset timestamp alone cannot be treated as rapid consumption.
                samples.removeAll()
            }
            reset = window.resetsAt
            samples.removeAll { now.timeIntervalSince($0.date) > 600 }
            let peak = samples.map(\.left).max()
            if samples.count >= 128 { samples.removeFirst() }
            samples.append((now, left))
            let current = left <= 0 ? 2 : (left <= Double(options.lowPercent) ? 1 : 0)
            let entering = current > level
            level = current
            let drop = peak.map { $0 - left } ?? 0
            let fast = options.burnAlerts && drop >= Double(options.burnPoints) &&
                (lastFast.map { now.timeIntervalSince($0) >= 1800 } ?? true)
            if fast { lastFast = now }
            if options.lowAlerts && entering {
                return (current == 2 ? .empty : .low, fast ? drop : nil)
            }
            if fast { return (.fast, drop) }
            return nil
        }
    }
    private var tracks: [Key: Track] = [:]
    private var lastMeasurement: Date?
    private var marker: Int?
    private var tier: String?

    mutating func reconfigure(from old: QuotaOptions, to next: QuotaOptions) {
        // Toggling rapid-use alerts must not replay a pending low warning.
        // Re-evaluate a cached percentage only when its threshold changed.
        if old.lowAlerts != next.lowAlerts || old.lowPercent != next.lowPercent {
            lastMeasurement = nil
            if !old.lowAlerts || !next.lowAlerts {
                for key in Array(tracks.keys) { tracks[key]?.level = 0 }
            }
        }
        if old.burnAlerts != next.burnAlerts {
            for key in Array(tracks.keys) {
                tracks[key]?.lastFast = nil
                if let last = tracks[key]?.samples.last { tracks[key]?.samples = [last] }
            }
        }
    }

    /// Compare observation times, reset when a reported identity changes,
    /// and merge warnings that arrive in one snapshot.
    mutating func observe(_ value: QuotaSnapshot, options: QuotaOptions, now: Date) -> QuotaNotice? {
        guard options.wantsNotifications, !value.isStale(at: now) else { return nil }
        if marker != value.accountMarker || tier != value.plan {
            self = Self()
        }
        if let lastMeasurement, lastMeasurement >= value.updatedAt { return nil }
        marker = value.accountMarker
        tier = value.plan
        lastMeasurement = value.updatedAt
        var updated: [Key: Track] = [:]
        var notice: QuotaNotice?
        for group in value.groups {
            for (index, window) in group.windows.enumerated() where !window.isDue(at: now) && window.remaining != nil {
                let key = Key(group: group.name, minutes: window.minutes, label: window.label,
                              slot: window.minutes == nil && window.label == nil ? index : 0)
                var track = tracks[key] ?? Track()
                if let (reason, drop) = track.observe(window: window, options: options, now: value.updatedAt) {
                    let candidate = QuotaNotice(reason: reason, window: window, group: group.name,
                                                drop: drop, measuredAt: value.updatedAt, resets: value.resets?.count,
                                                isCodex: value.provider == .codex)
                    if notice == nil || reason.rawValue > (notice?.reason.rawValue ?? 0) ||
                        (reason == notice?.reason && (window.remaining ?? 100) < (notice?.window.remaining ?? 100)) {
                        notice = candidate
                    }
                }
                updated[key] = track
            }
        }
        tracks = updated
        return notice
    }
}

enum QuotaNotifications {
    static func available(request: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined && request {
            return (try? await center.requestAuthorization(options: [.alert, .sound])) == true
        }
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    static func deliver(_ notice: QuotaNotice, label: String, key: String) async -> Bool {
        guard !Task.isCancelled, await available(request: false), !Task.isCancelled else { return false }
        let content = UNMutableNotificationContent()
        content.title = label + " · " + notice.headline
        content.body = notice.text(at: Date())
        content.sound = .default
        let request = UNNotificationRequest(identifier: "skylight-quota-" + key, content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
            return true
        } catch { return false }
    }
}
