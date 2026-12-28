import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

// The extension receives only these bounded display fields. No shared container,
// task titles, account identifiers, thread links or device names.
struct IslandState: Codable, Hashable, Sendable {
    var chinese: Bool
    var running = 0
    var sleeping = 0
    var resumeAt: Date?
    var fiveHour: String?
    var weekly: String?
    var warning: String?
    var warningCount = 0
    var awakeUntil: Date?

    var preferAir: Bool?
    var leadsWithTasks: Bool { hasTasks && !(preferAir == true && warning != nil) }
    var hasTasks: Bool { running + sleeping > 0 }
    var relevant: Bool { hasTasks || warning != nil || awakeUntil != nil }
    var destination: String { leadsWithTasks ? "quota" : warning != nil ? "air" : "awake" }
    var url: URL? { URL(string: "skylight-live://" + destination) }
    var symbol: String {
        if leadsWithTasks { return running > 0 ? "terminal.fill" : "moon.zzz.fill" }
        return warning != nil ? "wind" : "cup.and.saucer.fill"
    }
    var title: String {
        if leadsWithTasks { return "Codex" }
        if warning != nil { return chinese ? "空气提醒" : "Air alert" }
        return chinese ? "定时常醒" : "Awake timer"
    }
    var compact: String {
        if leadsWithTasks { return "\(running + sleeping)" }
        if warning != nil { return "\(warningCount)" }
        return ""
    }
}

#if canImport(ActivityKit)
@available(macOS 27.3, *)
struct SkylightActivity: ActivityAttributes {
    typealias ContentState = IslandState
}
#endif
