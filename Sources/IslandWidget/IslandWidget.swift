import ActivityKit
import SwiftUI
import WidgetKit

@main
struct SkylightLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SkylightActivity.self) { context in
            let state = context.state
            VStack(alignment: .leading, spacing: 6) {
                Label(state.title, systemImage: state.symbol).font(.headline)
                IslandDetails(state: state, stale: context.isStale)
            }.padding().widgetURL(state.url)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(state.title, systemImage: state.symbol).font(.headline).foregroundStyle(state.tint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandDetails(state: state, stale: context.isStale)
                }
            } compactLeading: {
                Image(systemName: state.symbol).foregroundStyle(state.tint)
            } compactTrailing: {
                if context.isStale {
                    Image(systemName: "clock.badge.questionmark")
                } else if state.compact.isEmpty, let end = state.awakeUntil {
                    Countdown(end: end)
                } else {
                    Text(state.compact).monospacedDigit().foregroundStyle(state.tint)
                }
            } minimal: {
                Image(systemName: context.isStale ? "clock" : state.symbol).foregroundStyle(state.tint)
            }
            .widgetURL(state.url)
        }
    }
}
