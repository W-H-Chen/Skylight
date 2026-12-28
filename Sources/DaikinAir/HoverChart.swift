import AppKit
import Charts
import Combine
import SwiftUI

struct HistoryRangeSwitcher: View {
    @Binding var selection: HistoryRange
    var compact = false
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let _ = l10n.language
        LiquidGlassSegmentedBar(
            items: HistoryRange.allCases.map { .init(title: $0.localizedTitle, value: $0) },
            selection: $selection,
            controlSize: compact ? .regular : .large,
            distribution: .fillProportionally,
            roleKind: .tabs
        )
        .frame(height: compact ? 26 : 28)
    }
}

@MainActor
private final class ChartHoverState: ObservableObject {
    @Published var focus: HistoryPoint?
}

#if SKYLIGHT_TEST
private struct GuideChartFocus: EnvironmentKey {
    static let defaultValue = false
}
extension EnvironmentValues {
    var guideChartFocus: Bool {
        get { self[GuideChartFocus.self] }
        set { self[GuideChartFocus.self] = newValue }
    }
}
#endif

struct AreaGradientTrendChart: View {
    #if SKYLIGHT_TEST
    @Environment(\.guideChartFocus) private var guideFocus
    #endif
    let points: [HistoryPoint]
    let metricIndex: Int
    let range: HistoryRange
    let accent: Color
    var pulsePoint = false
    var compact = false
    var interactive = true
    @StateObject private var hoverState = ChartHoverState()

    private func formatValue(_ value: Double) -> String {
        let text = String(format: metricIndex == 3 || metricIndex == 4 ? "%.1f" : "%.0f", value)
        return text + " " + units[metricIndex]
    }

    private var yDomain: ClosedRange<Double> {
        let values = points.map(\.average)
        guard let minVal = values.min(), let maxVal = values.max() else { return 0...1 }
        let minSpan = (metricIndex == 3 || metricIndex == 4) ? 0.8 : 2.0
        let span = max(maxVal - minVal, minSpan)
        let rawLow = minVal - span * 0.22
        let low = (minVal >= 0 && rawLow < 0) ? 0 : rawLow
        let high = maxVal + span * 0.20
        return low...max(low + minSpan * 0.5, high)
    }

    private var xDomain: ClosedRange<Date> {
        let now = Date()
        if let duration = range.duration {
            return now.addingTimeInterval(-duration)...now
        }
        if let first = points.first?.id, let last = points.last?.id {
            if first < last {
                let pad = max(300, last.timeIntervalSince(first) * 0.03)
                return first...last.addingTimeInterval(pad)
            }
            return first.addingTimeInterval(-1800)...first.addingTimeInterval(1800)
        }
        return now.addingTimeInterval(-86_400)...now
    }

    private var segments: [[HistoryPoint]] {
        let span: TimeInterval
        if let duration = range.duration {
            span = duration
        } else if let first = points.first?.id, let last = points.last?.id {
            span = max(3600, last.timeIntervalSince(first))
        } else {
            span = 86_400
        }
        let maxGap = Double(range.resolution(for: span)) * 2.2
        return points.reduce(into: [[HistoryPoint]]()) { result, point in
            if let prev = result.last?.last, point.id.timeIntervalSince(prev.id) <= maxGap {
                result[result.count - 1].append(point)
            } else {
                result.append([point])
            }
        }
    }

    var body: some View {
        let domain = yDomain
        let baseline = domain.lowerBound
        let xSpan = xDomain.upperBound.timeIntervalSince(xDomain.lowerBound)
        let activePoint = interactive ? (hoverState.focus ?? points.last) : points.last

        Chart {
            ForEach(segments.indices, id: \.self) { section in
                ForEach(segments[section]) { point in
                    AreaMark(
                        x: .value("时间", point.id),
                        yStart: .value("基线", baseline),
                        yEnd: .value(units[metricIndex], point.average),
                        series: .value("时段", section)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(
                            stops: [
                                .init(color: accent.opacity(compact ? 0.28 : 0.34), location: 0),
                                .init(color: accent.opacity(compact ? 0.08 : 0.11), location: 0.62),
                                .init(color: accent.opacity(0.0), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("时间", point.id),
                        y: .value(units[metricIndex], point.average),
                        series: .value("时段", section)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(accent)
                    .lineStyle(StrokeStyle(lineWidth: compact ? 1.85 : 2.25, lineCap: .round, lineJoin: .round))
                }
            }

            if interactive, let focused = hoverState.focus {
                RuleMark(x: .value("时间", focused.id))
                    .foregroundStyle(accent.opacity(0.48))
                    .lineStyle(StrokeStyle(lineWidth: 1.25, dash: [3, 3]))
            }

            if let tip = activePoint {
                PointMark(x: .value("时间", tip.id), y: .value(units[metricIndex], tip.average))
                    .symbolSize(0)
                    .annotation(position: .overlay) {
                        ZStack {
                            Circle()
                                .fill(accent.opacity(0.24))
                                .frame(width: compact ? 13 : 16, height: compact ? 13 : 16)
                                .overlay { if pulsePoint { AdvisoryPulse(tint: accent) } }
                            Circle()
                                .fill(Color(nsColor: .windowBackgroundColor))
                                .frame(width: compact ? 7.5 : 9.5, height: compact ? 7.5 : 9.5)
                            Circle()
                                .strokeBorder(accent, lineWidth: compact ? 2.0 : 2.4)
                                .frame(width: compact ? 7.5 : 9.5, height: compact ? 7.5 : 9.5)
                        }
                    }
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: domain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: compact ? 3 : 5)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                    .foregroundStyle(Color.primary.opacity(0.11))
                if xSpan <= 2 * 86_400 {
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: compact ? 9 : 10).monospacedDigit())
                } else if xSpan <= 90 * 86_400 {
                    AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                        .font(.system(size: compact ? 9 : 10).monospacedDigit())
                } else {
                    AxisValueLabel(format: .dateTime.year().month(.defaultDigits))
                        .font(.system(size: compact ? 9 : 10).monospacedDigit())
                }
            }
        }
        .chartYAxis {
            if compact {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                    AxisValueLabel()
                        .font(.system(size: 9).monospacedDigit())
                }
            } else {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) {
                    AxisValueLabel()
                        .font(.system(size: 10).monospacedDigit())
                }
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.primary.opacity(0.10))
                .frame(height: 0.75)
                .padding(.bottom, compact ? 16 : 18)
        }
        .chartOverlay { proxy in
            if interactive {
                GeometryReader { geometry in
                    let plotFrame = geometry[proxy.plotAreaFrame]
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(.clear).contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let location):
                                    let x = location.x - plotFrame.minX
                                    guard let time: Date = proxy.value(atX: x) else { return }
                                    let nearest = nearestPoint(to: time)
                                    if hoverState.focus?.id != nearest?.id {
                                        hoverState.focus = nearest
                                    }
                                case .ended:
                                    if hoverState.focus != nil {
                                        hoverState.focus = nil
                                    }
                                }
                            }

                        if let focused = hoverState.focus,
                           let px = proxy.position(forX: focused.id),
                           let py = proxy.position(forY: focused.average) {
                            let isWide = plotFrame.width >= 380
                            let hasDetails = focused.count > 1
                            let cardW: CGFloat = hasDetails ? (isWide ? 208 : 178) : (isWide ? 172 : 150)
                            let cardH: CGFloat = hasDetails ? (isWide ? 76 : 66) : (isWide ? 56 : 50)
                            let anchorX = plotFrame.minX + px
                            let anchorY = plotFrame.minY + py
                            let gap: CGFloat = 14
                            let canPlaceRight = anchorX + gap + cardW <= plotFrame.maxX - 4
                            let canPlaceLeft = anchorX - gap - cardW >= plotFrame.minX + 4
                            let pos: CGPoint = {
                                if canPlaceRight {
                                    let x = anchorX + gap + cardW / 2
                                    let y = min(max(plotFrame.minY + cardH / 2 + 4, anchorY - 8), plotFrame.maxY - cardH / 2 - 4)
                                    return CGPoint(x: x, y: y)
                                } else if canPlaceLeft {
                                    let x = anchorX - gap - cardW / 2
                                    let y = min(max(plotFrame.minY + cardH / 2 + 4, anchorY - 8), plotFrame.maxY - cardH / 2 - 4)
                                    return CGPoint(x: x, y: y)
                                } else {
                                    let x = min(max(plotFrame.minX + cardW / 2 + 4, anchorX), plotFrame.maxX - cardW / 2 - 4)
                                    let aboveY = anchorY - cardH / 2 - 14
                                    let belowY = anchorY + cardH / 2 + 14
                                    let y = aboveY >= plotFrame.minY + cardH / 2 + 4
                                        ? aboveY
                                        : min(plotFrame.maxY - cardH / 2 - 4, belowY)
                                    return CGPoint(x: x, y: y)
                                }
                            }()

                            hoverCallout(for: focused, wide: isWide)
                                .frame(width: cardW)
                                .position(x: pos.x, y: pos.y)
                                .allowsHitTesting(false)
                        }
                    }
                }
            }
        }
        #if SKYLIGHT_TEST
        .onAppear {
            if guideFocus, !points.isEmpty { hoverState.focus = points[points.count * 4 / 5] }
        }
        #endif
        .onChange(of: metricIndex) { _ in hoverState.focus = nil }
        .onChange(of: range) { _ in hoverState.focus = nil }
        .onChange(of: points.count) { _ in hoverState.focus = nil }
        .onChange(of: points.last?.id) { _ in
            if let focused = hoverState.focus, !points.contains(where: { $0.id == focused.id }) {
                hoverState.focus = nil
            }
        }
    }

    private func hoverCallout(for point: HistoryPoint, wide: Bool) -> some View {
        let toneColor = metricToneColor(index: metricIndex, value: point.average) ?? accent
        let timeString: String = {
            switch range {
            case .day:
                return point.id.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
            case .week, .month:
                return point.id.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
            case .halfYear, .all:
                return point.id.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).hour().minute())
            }
        }()
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle()
                    .fill(toneColor)
                    .frame(width: 7, height: 7)
                Text(formatValue(point.average))
                    .font(.system(size: wide ? 16 : 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Text(timeString)
                .font(.system(size: wide ? 12 : 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            if point.count > 1 {
                HStack(spacing: 5) {
                    Text(L10n.t("低 ", "L ") + formatNumberOnly(point.minimum))
                    Text("·")
                    Text(L10n.t("高 ", "H ") + formatNumberOnly(point.maximum))
                    Text("·")
                    Text(L10n.t("\(point.count)次", "\(point.count)×"))
                }
                .font(.system(size: wide ? 11 : 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(.regularMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color(nsColor: .windowBackgroundColor).opacity(0.55))
                )
        }
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
        )
        .shadow(color: Color.black.opacity(0.16), radius: 8, x: 0, y: 3)
    }

    private func formatNumberOnly(_ value: Double) -> String {
        String(format: metricIndex == 3 || metricIndex == 4 ? "%.1f" : "%.0f", value)
    }

    private func nearestPoint(to time: Date) -> HistoryPoint? {
        guard !points.isEmpty else { return nil }
        var low = 0
        var high = points.count - 1
        while low < high {
            let mid = (low + high) / 2
            if points[mid].id < time {
                low = mid + 1
            } else {
                high = mid
            }
        }
        if low == 0 { return points[0] }
        let prev = points[low - 1]
        let curr = points[low]
        return abs(prev.id.timeIntervalSince(time)) <= abs(curr.id.timeIntervalSince(time)) ? prev : curr
    }
}

private final class SideChartPanel: NSPanel {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, event.locationInWindow.y > frame.height - 46 {
            performDrag(with: event)
            return
        }
        super.sendEvent(event)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class HoverChartModel: ObservableObject {
    @Published var metricIndex: Int = 1
    @Published var range: HistoryRange = .day
}

@MainActor
final class HoverChartController: ObservableObject {
    static let shared = HoverChartController()

    @Published private(set) var activeMetric: Int?
    private let model = HoverChartModel()
    private var panel: SideChartPanel?
    private weak var anchorWindow: NSWindow?
    private var cardHoverMetric: Int?
    private var insidePanel = false
    private var dismissTask: Task<Void, Never>?
    private var anchorObservers: [NSObjectProtocol] = []

    func cardHovered(metric: Int, in window: NSWindow?, meter: Meter) {
        guard let window, window.isVisible, !meter.selection.isEmpty else { return }
        dismissTask?.cancel()
        dismissTask = nil
        cardHoverMetric = metric
        activeMetric = metric
        if anchorWindow !== window {
            anchorWindow = window
            observeAnchorWindow(window)
        }
        model.metricIndex = metric
        showOrReposition(relativeTo: window, meter: meter)
    }

    func cardExited(metric: Int) {
        if cardHoverMetric == metric {
            cardHoverMetric = nil
        }
        scheduleDismissIfNeeded()
    }

    func panelHoverChanged(_ hovering: Bool) {
        insidePanel = hovering
        if hovering {
            dismissTask?.cancel()
            dismissTask = nil
        } else {
            scheduleDismissIfNeeded()
        }
    }

    func hideImmediately() {
        dismissTask?.cancel()
        dismissTask = nil
        removeAnchorObservers()
        anchorWindow = nil
        cardHoverMetric = nil
        insidePanel = false
        activeMetric = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
    }

    private func scheduleDismissIfNeeded() {
        dismissTask?.cancel()
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(210))
            guard !Task.isCancelled, let self else { return }
            if NSEvent.pressedMouseButtons & 1 != 0 {
                self.scheduleDismissIfNeeded()
                return
            }
            if self.cardHoverMetric == nil && !self.insidePanel {
                self.hideImmediately()
            }
        }
    }

    private func removeAnchorObservers() {
        for obs in anchorObservers {
            NotificationCenter.default.removeObserver(obs)
        }
        anchorObservers.removeAll()
    }

    private func observeAnchorWindow(_ window: NSWindow) {
        removeAnchorObservers()
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.willCloseNotification,
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didResignKeyNotification
        ]
        anchorObservers = names.map { name in
            center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if self.anchorWindow?.isVisible != true {
                        self.hideImmediately()
                    }
                }
            }
        }
    }

    private func showOrReposition(relativeTo anchor: NSWindow, meter: Meter) {
        let size = NSSize(width: 356, height: 342)
        let gap: CGFloat = 10
        let anchorFrame = anchor.frame
        let visible = anchor.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let leftRoom = anchorFrame.minX - visible.minX
        let rightRoom = visible.maxX - anchorFrame.maxX
        let x: CGFloat
        if leftRoom >= size.width + gap + 6 && (leftRoom >= rightRoom || rightRoom < size.width + gap + 6) {
            x = anchorFrame.minX - gap - size.width
        } else if rightRoom >= size.width + gap + 6 {
            x = anchorFrame.maxX + gap
        } else {
            x = max(visible.minX + 6, min(visible.maxX - size.width - 6, anchorFrame.minX - gap - size.width))
        }
        let idealY = anchorFrame.maxY - size.height
        let y = max(visible.minY + 8, min(visible.maxY - size.height - 8, idealY))
        let targetFrame = NSRect(origin: CGPoint(x: x, y: y), size: size)

        if panel == nil {
            let newPanel = SideChartPanel(
                contentRect: targetFrame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.isMovable = true
            newPanel.isMovableByWindowBackground = true
            newPanel.isOpaque = false
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = true
            newPanel.hidesOnDeactivate = false
            newPanel.level = anchor.level
            newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            panel = newPanel
        }
        if panel?.contentView == nil {
            let hosting = NSHostingView(
                rootView: HoverMetricSideView(meter: meter, model: model) { [weak self] hovering in
                    self?.panelHoverChanged(hovering)
                }
            )
            hosting.wantsLayer = true
            hosting.layer?.cornerRadius = 18
            hosting.layer?.cornerCurve = .continuous
            hosting.layer?.masksToBounds = true
            panel?.contentView = hosting
        }
        panel?.appearance = meter.menuTheme.nsAppearance
        panel?.level = anchor.level
        panel?.setFrame(targetFrame, display: true)
        panel?.invalidateShadow()
        panel?.orderFrontRegardless()
    }
}

struct HoverMetricSideView: View {
    @ObservedObject var meter: Meter
    @ObservedObject var model: HoverChartModel
    let onHoverChanged: (Bool) -> Void

    private var index: Int { model.metricIndex }
    private var display: DeviceDisplay { meter.displayed }
    private var title: String { index == 0 ? L10n.t("二氧化碳 CO₂", "Carbon Dioxide CO₂") : titles[index] }

    private var accentColor: Color {
        if let val = display.readings[index].number, !display.stale,
           let tone = metricToneColor(index: index, value: val) {
            return tone
        }
        return Color(red: 0.22, green: 0.78, blue: 0.56)
    }

    private func format(_ value: Double) -> String {
        let text = String(format: index == 3 || index == 4 ? "%.1f" : "%.0f", value)
        return text + " " + units[index]
    }

    var body: some View {
        let target = MetricDetailTarget(
            device: meter.selection,
            historyKey: meter.currentHistoryKey,
            metric: index
        )
        let points = meter.points(for: target, range: model.range)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title).font(.system(size: 15, weight: .semibold))
                        MetricBadge(display: display, index: index, enabled: meter.airEnabled)
                    }
                    if !display.name.isEmpty {
                        Text(display.name)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text(display.readings[index].text)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(display.stale ? .secondary : .primary)
            }
            .overlay(WindowGrip())

            HistoryRangeSwitcher(selection: $model.range, compact: true)

            if points.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.title3)
                    Text(L10n.t("暂无历史记录", "No history yet"))
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                AreaGradientTrendChart(
                    points: points,
                    metricIndex: index,
                    range: model.range,
                    accent: accentColor,
                    pulsePoint: meter.airEnabled && currentGrade(display, index)?.tone.pointPulse == true,
                    compact: false,
                    interactive: true
                )
                .frame(maxHeight: .infinity)

                let count = max(1, points.reduce(0) { $0 + $1.count })
                let avg = points.reduce(0.0) { $0 + $1.average * Double($1.count) } / Double(count)
                let low = points.map(\.minimum).min() ?? 0
                let high = points.map(\.maximum).max() ?? 0

                HStack(spacing: 0) {
                    statColumn(label: L10n.t("最低", "Min"), value: format(low))
                    statColumn(label: L10n.t("平均", "Avg"), value: format(avg))
                    statColumn(label: L10n.t("最高", "Max"), value: format(high))
                }
                .padding(.top, 2)
            }
        }
        .padding(16)
        .frame(width: 356, height: 342)
        .background {
            ZStack {
                PanelBackdrop()
                Color(nsColor: .windowBackgroundColor).opacity(0.46)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onHover { hovering in
            onHoverChanged(hovering)
        }
    }

    private func statColumn(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CardWindowHoverTracker: NSViewRepresentable {
    let metricIndex: Int
    let meter: Meter

    func makeNSView(context: Context) -> HoverTrackingView {
        let view = HoverTrackingView()
        view.metricIndex = metricIndex
        view.meter = meter
        return view
    }

    func updateNSView(_ nsView: HoverTrackingView, context: Context) {
        nsView.metricIndex = metricIndex
        nsView.meter = meter
    }

    final class HoverTrackingView: NSView {
        var metricIndex: Int = 0
        weak var meter: Meter?
        private var trackingArea: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            guard let meter else { return }
            let idx = metricIndex
            let win = window
            Task { @MainActor in
                HoverChartController.shared.cardHovered(metric: idx, in: win, meter: meter)
            }
        }

        override func mouseExited(with event: NSEvent) {
            let idx = metricIndex
            Task { @MainActor in
                HoverChartController.shared.cardExited(metric: idx)
            }
        }
    }
}
