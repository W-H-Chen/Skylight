import SwiftUI

/// Only the small indicator redraws at animation cadence. No database reads
/// or updates of the task text are tied to these frames.
struct TaskIndicator: View {
    let status: CodexActivity.Status
    let visible: Bool
    var sampleTime: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            switch status {
            case .completed:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.mint)
            case .sleeping:
                Image(systemName: "moon.zzz.fill").foregroundStyle(scheme == .dark ? Color.cyan : .indigo)
            case .running, .persistent:
                if let sampleTime {
                    let period = status == .persistent ? 1.5 : 0.95
                    marker(phase: sampleTime.truncatingRemainder(dividingBy: period) / period)
                } else if visible && !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1 / 24)) { frame in
                        let seconds = frame.date.timeIntervalSinceReferenceDate
                        let period = status == .persistent ? 1.5 : 0.95
                        marker(phase: seconds.truncatingRemainder(dividingBy: period) / period)
                    }
                } else {
                    marker(phase: 0.18)
                }
            }
        }
        .frame(width: 17, height: 15)
        .font(.system(size: 12, weight: .medium))
        .accessibilityHidden(true)
    }

    @ViewBuilder private func marker(phase: Double) -> some View {
        if status == .persistent {
            let purple = scheme == .dark ? Color(red: 0.78, green: 0.62, blue: 1)
                                         : Color(red: 0.37, green: 0.19, blue: 0.64)
            let stroke = StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
            let loop = InfinityPath()
            ZStack {
                loop.stroke(purple.opacity(0.38), style: stroke)
                loop.trim(from: phase, to: min(1, phase + 0.38)).stroke(purple, style: stroke)
                if phase > 0.62 {
                    loop.trim(from: 0, to: phase - 0.62).stroke(purple, style: stroke)
                }
            }
            .frame(width: 14.6, height: 6.4)
        } else {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.18), lineWidth: 1.45)
                Circle().trim(from: 0.05, to: 0.83)
                    .stroke(AngularGradient(colors: [.primary.opacity(0.08), .primary.opacity(0.88), .primary],
                                            center: .center), style: StrokeStyle(lineWidth: 1.45, lineCap: .round))
                    .rotationEffect(.degrees(phase * 360))
            }
            .frame(width: 9.6, height: 9.6)
        }
    }

    private struct InfinityPath: Shape {
        func path(in rect: CGRect) -> Path {
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * rect.width, y: y * rect.height)
            }
            var path = Path()
            path.move(to: point(0.5, 0.5))
            path.addCurve(to: point(1, 0.5), control1: point(0.73, -0.30), control2: point(1, -0.05))
            path.addCurve(to: point(0.5, 0.5), control1: point(1, 1.05), control2: point(0.73, 1.30))
            path.addCurve(to: point(0, 0.5), control1: point(0.27, -0.30), control2: point(0, -0.05))
            path.addCurve(to: point(0.5, 0.5), control1: point(0, 1.05), control2: point(0.27, 1.30))
            return path
        }
    }
}

#if SKYLIGHT_TEST
private enum HoveredTaskKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    var previewHoveredTask: String? {
        get { self[HoveredTaskKey.self] }
        set { self[HoveredTaskKey.self] = newValue }
    }
}
#endif

struct QuotaTaskRow: View {
    let task: CodexActivity
    let number: Int
    var notchRadius: CGFloat? = nil
    private var compact: Bool { notchRadius != nil }
    #if SKYLIGHT_TEST
    @Environment(\.previewHoveredTask) private var previewHoveredTask
    #endif
    private var hovered: Bool {
        #if SKYLIGHT_TEST
        if let previewHoveredTask { return previewHoveredTask == task.id }
        #endif
        return navigation.hover
    }
    let visible: Bool
    @MainActor private final class Navigation: ObservableObject {
        @Published var opening = false
        @Published var failed = false
        @Published var hover = false
        @Published var inViewport = false
    }
    @StateObject private var navigation = Navigation()

    var body: some View {
        let canOpen = CodexConversation.link(for: task.id) != nil
        let animate = visible && navigation.inViewport
        Button {
            guard !navigation.opening, canOpen else { return }
            navigation.opening = true
            navigation.failed = false
            Task { @MainActor in
                navigation.failed = !(await CodexConversation.open(task.id))
                navigation.opening = false
            }
        } label: {
            let label = TimelineView(.animation(minimumInterval: task.completedAt == nil ? 1 : 15, paused: !animate)) { tick in
                QuotaTaskLabel(task: task, number: number, now: tick.date, compact: compact,
                               visible: animate, hovered: hovered, opening: navigation.opening,
                               failed: navigation.failed)
            }
            if let notchRadius {
                let shape = RoundedRectangle(cornerRadius: notchRadius, style: .circular)
                label
                    .padding(.horizontal, NotchGeometry.taskSidePadding)
                    .padding(.top, NotchGeometry.taskTopPadding)
                    .frame(height: NotchGeometry.taskHeight, alignment: .top)
                    .background(hovered && canOpen ? Color.white.opacity(0.09) : .clear, in: shape)
                    .contentShape(shape)
            } else {
                label.background {
                    if hovered && canOpen {
                        RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.07)).padding(-4)
                    }
                }
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(canOpen && visible)
        .onHover { navigation.hover = $0 }
        .onAppear { navigation.inViewport = true }
        .onDisappear { navigation.hover = false; navigation.inViewport = false }
        .onChange(of: visible) { if !$0 { navigation.hover = false; navigation.failed = false } }
        .help(hint(canOpen))
        .accessibilityHint(canOpen ? L10n.t("在 Codex 中打开对话", "Open the conversation in Codex") : "")
    }

    private func hint(_ canOpen: Bool) -> String {
        var lines = [String]()
        if canOpen { lines.append(L10n.t("在 Codex 中打开对话", "Open conversation in Codex")) }
        if let end = task.completedAt { lines.append(L10n.t("已完成", "Completed") + " · " + QuotaClock.absolute(end)) }
        else if let wake = task.sleepingUntil { lines.append(L10n.t("唤醒", "Wakes") + " · " + QuotaClock.absolute(wake)) }
        else { lines.append(task.persistent ? L10n.t("持续模式", "Persistent mode") : L10n.t("运行中", "Running")) }
        return lines.joined(separator: "\n")
    }

}

// The tour renders only the label, never a button that opens a conversation.
struct QuotaTaskLabel: View {
    let task: CodexActivity
    let number: Int
    let now: Date
    let compact: Bool
    let visible: Bool
    var hovered = false
    var opening = false
    var failed = false
    var sampleTime: Double? = nil
    private var fallback: String { L10n.t("任务 \(number)", "Task \(number)") }

    var body: some View {
        let status = task.status(at: now)
        return HStack(alignment: .top, spacing: 6) {
            TaskIndicator(status: status, visible: visible, sampleTime: sampleTime)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(verbatim: task.title ?? fallback)
                        .font(.system(size: compact ? 12 : 13, weight: .semibold))
                        .lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    if hovered || opening {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    Text(verbatim: time(status, at: now))
                        .font(.system(size: compact ? 11 : 12, weight: .medium, design: .rounded))
                        .monospacedDigit().foregroundStyle(.secondary).fixedSize()
                }
                Text(verbatim: caption(status))
                    .font(.system(size: compact ? 11 : 12))
                    .foregroundStyle(failed ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary))
                    .lineLimit(compact ? 1 : 2).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibleStatus(status))
    }

    private func time(_ status: CodexActivity.Status, at now: Date) -> String {
        switch status {
        case .completed(let end): return CodexActivity.completionTime(end, now: now)
        case .sleeping(let wake): return L10n.t("还剩 ", "In ") + CodexActivity.countdown(until: wake, now: now)
        case .running, .persistent: return task.elapsed(at: now)
        }
    }

    private func caption(_ status: CodexActivity.Status) -> String {
        if failed {
            return L10n.t("无法打开此对话，请确认已安装官方桌面版", "Couldn’t open the chat. Check the official desktop app.")
        }
        switch status {
        case .completed:
            return L10n.t("已完成 · 未查看", "Completed · Unread")
        case .sleeping(let wake):
            return L10n.t("休眠中 · ", "Sleeping · ") + L10n.t("唤醒时间 ", "Wakes ") + QuotaClock.absolute(wake)
        case .running, .persistent:
            return task.progress ?? task.step.text
        }
    }

    private func accessibleStatus(_ status: CodexActivity.Status) -> String {
        switch status {
        case .completed: return L10n.t("已完成", "Completed")
        case .sleeping: return L10n.t("休眠中", "Sleeping")
        case .running: return L10n.t("运行中", "Running")
        case .persistent: return L10n.t("持续模式", "Persistent mode")
        }
    }
}
