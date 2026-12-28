import SwiftUI

extension IslandState {
    var tint: Color {
        if leadsWithTasks { return running > 0 ? .mint : Color(red: 0.79, green: 0.70, blue: 1) }
        return warning == nil ? .mint : .airAttention
    }
}

extension Color {
    static let airAttention = airAttention(intensity: 1)

    static func airAttention(intensity: Double) -> Color {
        Color(.sRGB, red: 1, green: 1 - intensity * 17 / 255, blue: 1 - intensity * 92 / 255)
    }
}

struct Countdown: View {
    let end: Date
    var body: some View {
        Text(timerInterval: min(Date(), end)...end, countsDown: true)
            .monospacedDigit().lineLimit(1).frame(width: 62, alignment: .trailing)
    }
}

struct IslandDetails: View {
    let state: IslandState
    let stale: Bool

    private var zh: Bool { state.chinese }

    @ViewBuilder private var airAlert: some View {
        if let value = state.warning {
            HStack {
                Label(value, systemImage: "wind")
                Spacer(minLength: 2)
                if state.warningCount > 1 { Text("+\(state.warningCount - 1)") }
            }.foregroundStyle(Color.airAttention)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if stale {
                Label(zh ? "打开 Skylight 查看最新状态" : "Open Skylight to refresh", systemImage: "clock")
            } else {
                if !state.leadsWithTasks { airAlert }
                if state.hasTasks {
                    HStack {
                        if state.running > 0 {
                            Label(zh ? "\(state.running) 个运行中" : "\(state.running) running", systemImage: "play.fill")
                                .foregroundStyle(.mint)
                        }
                        if state.sleeping > 0 {
                            Label(zh ? "\(state.sleeping) 个休眠中" : "\(state.sleeping) sleeping", systemImage: "moon.zzz")
                            Spacer(minLength: 2)
                            if let end = state.resumeAt { Countdown(end: end) }
                        }
                    }
                    if state.fiveHour != nil || state.weekly != nil {
                        HStack(spacing: 12) {
                            Text(zh ? "本机剩余" : "Local quota left").foregroundStyle(.secondary)
                            if let five = state.fiveHour { Text("5h  \(five)") }
                            if let week = state.weekly { Text("7d  \(week)") }
                        }
                    }
                }
                if state.leadsWithTasks { airAlert }
                if let end = state.awakeUntil {
                    HStack {
                        Label(zh ? "常醒剩余" : "Awake remaining", systemImage: "cup.and.saucer")
                        Spacer(minLength: 2)
                        Countdown(end: end)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.subheadline.weight(.medium)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.75)
    }
}
