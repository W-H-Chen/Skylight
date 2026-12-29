import AppKit
import SwiftUI

extension AwakeLEDState {
    var color: Color {
        switch self {
        case .off: return Color.secondary.opacity(0.45)
        case .active: return Color(red: 0.22, green: 0.78, blue: 0.45)
        case .warning: return Color(red: 0.94, green: 0.65, blue: 0.18)
        case .error: return Color(red: 0.92, green: 0.34, blue: 0.33)
        }
    }
}

struct AwakeLEDDot: View {
    let state: AwakeLEDState
    var size: CGFloat = 10
    var glow: Bool = true

    var body: some View {
        ZStack {
            if glow && state != .off {
                Circle()
                    .fill(state.color.opacity(0.32))
                    .frame(width: size * 1.9, height: size * 1.9)
                    .blur(radius: size * 0.28)
            }
            Circle()
                .fill(state.color)
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(state == .off ? 0.14 : 0.38), lineWidth: 0.7)
                )
        }
        .frame(width: size * 1.5, height: size * 1.5)
    }
}

@MainActor
private final class AwakeHoverFlag: ObservableObject {
    @Published var hovering = false
}

struct AwakeTimerPillButton: View {
    let title: String
    let isSelected: Bool
    let compact: Bool
    let action: () -> Void
    @StateObject private var hover = AwakeHoverFlag()

    private let activeTint = Color(red: 0.22, green: 0.78, blue: 0.45)

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: compact ? 11.5 : 12.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                .foregroundStyle(isSelected ? activeTint : Color.primary.opacity(hover.hovering ? 0.95 : 0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, compact ? 6.5 : 8)
                .background {
                    RoundedRectangle(cornerRadius: compact ? 9 : 10, style: .continuous)
                        .fill(
                            isSelected
                                ? activeTint.opacity(0.16)
                                : Color.primary.opacity(hover.hovering ? 0.08 : 0.045)
                        )
                }
                .overlay {
                    RoundedRectangle(cornerRadius: compact ? 9 : 10, style: .continuous)
                        .strokeBorder(
                            isSelected
                                ? activeTint.opacity(0.45)
                                : Color.primary.opacity(hover.hovering ? 0.14 : 0.08),
                            lineWidth: isSelected ? 1.1 : 0.75
                        )
                }
                .contentShape(RoundedRectangle(cornerRadius: compact ? 9 : 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.12)) {
                hover.hovering = inside
            }
        }
    }
}

private struct AwakeShortcutModeSwitcher: View {
    @Binding var selection: AwakeShortcutMode
    var compact: Bool = false

    private let activeTint = Color(red: 0.22, green: 0.78, blue: 0.45)

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AwakeShortcutMode.allCases) { mode in
                let selected = selection == mode
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selection = mode
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode == .capsLock ? "capslock" : "command")
                            .font(.system(size: compact ? 10 : 11, weight: .semibold))
                        Text(mode.title)
                            .font(.system(size: compact ? 11.5 : 12, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selected ? activeTint : Color.primary.opacity(0.75))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, compact ? 5 : 6)
                    .padding(.horizontal, 8)
                    .background {
                        if selected {
                            Capsule()
                                .fill(activeTint.opacity(0.16))
                                .overlay(
                                    Capsule().strokeBorder(activeTint.opacity(0.42), lineWidth: 0.9)
                                )
                        } else {
                            Capsule().fill(Color.clear)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.055), in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
        )
    }
}

struct AwakeActionPillButton: View {
    let title: String
    var symbol: String? = nil
    var prominent: Bool = false
    var tint: Color = Color(red: 0.22, green: 0.78, blue: 0.45)
    var loading: Bool = false
    var compact: Bool = false
    let action: () -> Void

    var body: some View {
        let label = HStack(spacing: 5) {
            if loading {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.72)
                    .frame(width: 12, height: 12)
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 11 : 12, weight: .semibold))
            }
            Text(title)
                .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 6 : 10)
        .padding(.vertical, compact ? 2 : 3.5)

        if prominent {
            if #available(macOS 26.0, *) {
                Button(action: action) { label }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.capsule)
                    .tint(tint)
                    .disabled(loading)
            } else if #available(macOS 14.0, *) {
                Button(action: action) { label }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(tint)
                    .disabled(loading)
            } else {
                Button(action: action) { label }
                    .buttonStyle(.borderedProminent)
                    .clipShape(Capsule())
                    .tint(tint)
                    .disabled(loading)
            }
        } else {
            if #available(macOS 26.0, *) {
                Button(action: action) { label }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .disabled(loading)
            } else if #available(macOS 14.0, *) {
                Button(action: action) { label }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .disabled(loading)
            } else {
                Button(action: action) { label }
                    .buttonStyle(.bordered)
                    .clipShape(Capsule())
                    .disabled(loading)
            }
        }
    }
}

struct AwakeInfo: View {
    let message: String
    var body: some View {
        Image(systemName: "info.circle").font(.system(size: 12))
            .foregroundStyle(.secondary).frame(width: 18, height: 18)
            .background(HelpAnchor(message: message))
            .accessibilityElement(children: .ignore).accessibilityLabel(message)
    }

    // A passive child window keeps the menu open and never steals focus or mouse events.
    private struct HelpAnchor: NSViewRepresentable {
        let message: String
        func makeNSView(context: Context) -> AnchorView { AnchorView() }
        func updateNSView(_ view: AnchorView, context: Context) {
            if view.message != message { view.dismiss(); view.message = message }
        }
        static func dismantleNSView(_ view: AnchorView, coordinator: ()) { view.dismiss() }
    }

    final class AnchorView: NSView {
        var message = ""
        private var pending: Task<Void, Never>?
        private var bubble: NSPanel?
        private var area: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let area { removeTrackingArea(area) }
            let tracking = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                          owner: self, userInfo: nil)
            area = tracking
            addTrackingArea(tracking)
        }
        override func mouseEntered(with event: NSEvent) {
            dismiss()
            pending = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
                self?.present()
            }
        }
        override func mouseExited(with event: NSEvent) { dismiss() }
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            dismiss()
            super.viewWillMove(toWindow: newWindow)
        }
        func dismiss() {
            pending?.cancel()
            pending = nil
            NotificationCenter.default.removeObserver(self)
            if let bubble {
                bubble.parent?.removeChildWindow(bubble)
                bubble.orderOut(nil)
                self.bubble = nil
            }
        }
        @objc private func hide(_ notification: Notification) { dismiss() }
        private func present() {
            guard let window, window.isVisible,
                  visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) else { return }
            let bounds = (window.screen?.visibleFrame ?? window.frame).insetBy(dx: 8, dy: 8)
            guard bounds.width >= 100, bounds.height >= 40 else { return }
            let anchor = window.convertToScreen(convert(self.bounds, to: nil))
            let host = NSHostingView(rootView: Text(message).font(.callout).lineSpacing(2)
                .frame(width: min(242, bounds.width - 24), alignment: .leading)
                .fixedSize(horizontal: false, vertical: true).padding(12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)))
            let size = host.fittingSize
            let below = anchor.minY - size.height - 6
            let origin = CGPoint(x: max(bounds.minX, min(anchor.midX - size.width / 2, bounds.maxX - size.width)),
                                 y: below >= bounds.minY ? below : min(bounds.maxY - size.height, anchor.maxY + 6))
            let panel = NSPanel(contentRect: CGRect(origin: origin, size: size),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.ignoresMouseEvents = true
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true
            panel.appearance = effectiveAppearance
            panel.contentView = host
            bubble = panel
            window.addChildWindow(panel, ordered: .above)
            for name in [NSWindow.willCloseNotification, NSWindow.didResignKeyNotification,
                         NSWindow.didChangeOcclusionStateNotification, NSWindow.willMoveNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(hide(_:)), name: name, object: window)
            }
            if let clip = enclosingScrollView?.contentView {
                NotificationCenter.default.addObserver(self, selector: #selector(hide(_:)), name: NSView.boundsDidChangeNotification, object: clip)
            }
        }
    }
}

struct AwakeToggleItem: View {
    let title: String
    var subtitle: String? = nil
    var inline: Bool = false
    var badgeText: String? = nil
    var badgeColor: Color = .secondary
    @Binding var isOn: Bool
    var disabled: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3.5) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(disabled ? .secondary : .primary)
                if let subtitle, !inline, !subtitle.isEmpty { AwakeInfo(message: subtitle) }
                if let badgeText, !badgeText.isEmpty {
                    Text(badgeText)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.13), in: Capsule())
                }
                Spacer(minLength: 8)
                Toggle("", isOn: $isOn)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel(title)
                    .disabled(disabled)
            }
            if let subtitle, inline, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

@MainActor
private final class AwakeViewState: ObservableObject {
    let ownerID = UUID()
    @Published var customMinutesDraft: String = ""
    @Published var showPopoverAdvanced = false
}

struct AwakeCardSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    var highlighted: Bool = false
    let style: PopoverBackgroundStyle

    private let activeAccent = Color(red: 0.22, green: 0.78, blue: 0.45)

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch style {
        case .liquid:
            if #available(macOS 26.0, *) {
                content
                    .background {
                        shape.fill(highlighted ? activeAccent.opacity(0.08) : Color.primary.opacity(0.015))
                    }
                    .glassEffect(.regular, in: shape)
                    .overlay {
                        if highlighted {
                            shape.strokeBorder(activeAccent.opacity(0.35), lineWidth: 1)
                        }
                    }
            } else {
                content
                    .background {
                        shape.fill(highlighted ? activeAccent.opacity(0.10) : Color.primary.opacity(0.04))
                    }
                    .overlay {
                        shape.strokeBorder(
                            highlighted ? activeAccent.opacity(0.34) : Color.primary.opacity(0.08),
                            lineWidth: 1
                        )
                    }
            }
        case .blur:
            content
                .background {
                    ZStack {
                        shape.fill(.thinMaterial)
                        if highlighted {
                            shape.fill(activeAccent.opacity(0.09))
                        }
                    }
                }
                .overlay {
                    shape.strokeBorder(
                        highlighted ? activeAccent.opacity(0.36) : Color.primary.opacity(0.10),
                        lineWidth: 0.9
                    )
                }
        case .normal:
            content
                .background {
                    shape.fill(
                        highlighted
                            ? Color(nsColor: .controlBackgroundColor).opacity(0.96)
                            : Color(nsColor: .controlBackgroundColor).opacity(0.86)
                    )
                    .overlay {
                        if highlighted {
                            shape.fill(activeAccent.opacity(0.06))
                        }
                    }
                }
                .overlay {
                    shape.strokeBorder(
                        highlighted ? activeAccent.opacity(0.36) : Color.primary.opacity(0.10),
                        lineWidth: 0.9
                    )
                }
        }
    }
}

extension View {
    func awakeCardSurface(cornerRadius: CGFloat, highlighted: Bool = false, style: PopoverBackgroundStyle) -> some View {
        modifier(AwakeCardSurfaceModifier(cornerRadius: cornerRadius, highlighted: highlighted, style: style))
    }
}

struct AwakeDashboardView: View {
    @ObservedObject var awake: AwakeManager
    @ObservedObject private var l10n = L10n.shared
    let expanded: Bool
    let cardStyle: PopoverBackgroundStyle

    @StateObject private var ui = AwakeViewState()

    private let activeGreen = Color(red: 0.22, green: 0.78, blue: 0.45)
    private let warningAmber = Color(red: 0.94, green: 0.65, blue: 0.18)
    private let errorRed = Color(red: 0.92, green: 0.34, blue: 0.33)

    var body: some View {
        let _ = l10n.language
        VStack(alignment: .leading, spacing: expanded ? 14 : 10) {
            heroStatusCard
            LiquidGlassSegmentedBar(items: [
                .init(title: L10n.t("使用电源供电时", "Power Adapter"), value: false),
                .init(title: L10n.t("使用电池供电时", "Battery"), value: true)
            ], selection: $awake.editingBattery, roleKind: .valueSelection)
            .frame(height: 30)
            .onChange(of: awake.editingBattery) { _ in
                ui.customMinutesDraft = String(awake.editing.customMinutes)
            }
            .onChange(of: awake.editing.customMinutes) { newValue in
                let text = String(newValue)
                if ui.customMinutesDraft != text {
                    ui.customMinutesDraft = text
                }
            }
            if awake.editingBattery != awake.battery {
                Text(L10n.t("正在编辑备用配置，切换供电后生效。", "Editing the inactive profile. Applies on power change."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            if expanded {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        timerCard
                        systemBehaviorCard
                        shortcutCard
                    }
                    .frame(maxWidth: .infinity, alignment: .top)

                    VStack(alignment: .leading, spacing: 14) {
                        sleepAndScreenCard
                        popoverAdvancedSection
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            } else {
                timerCard
                compactQuickModeCard
                popoverAdvancedSection
            }
        }
        .onAppear {
            awake.registerDashboardAppeared()
            ui.customMinutesDraft = String(awake.editing.customMinutes)
            #if !SKYLIGHT_TEST
            awake.refreshAccessibilityStatus()
            awake.refreshLockAlertStatus()
            Task { await awake.refreshHelperStatus() }
            #endif
        }
        .onDisappear {
            awake.registerDashboardDisappeared(owner: ui.ownerID)
        }
    }

    // MARK: - Hero Status Card

    private var heroStatusCard: some View {
        let statusTint = awake.ledState.color
        return VStack(alignment: .leading, spacing: expanded ? 12 : 9) {
            HStack(alignment: .center, spacing: expanded ? 14 : 10) {
                let powerLabel = awake.battery ? L10n.t("电池供电", "Battery") : L10n.t("电源供电", "Power Adapter")
                Image(systemName: awake.battery ? "battery.100" : "powerplug.fill")
                    .font(.system(size: expanded ? 17 : 14, weight: .semibold))
                    .foregroundStyle(awake.isActive ? activeGreen : Color.secondary)
                    .frame(width: expanded ? 26 : 21)
                    .help(powerLabel)
                    .accessibilityLabel(powerLabel)

                VStack(alignment: .leading, spacing: 3) {
                    let title = Text(L10n.t("常醒", "Awake"))
                        .font(expanded ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
                    let badge = Text(awake.statusBadgeTitle)
                        .font(.system(size: expanded ? 11.5 : 10.5, weight: .semibold))
                        .foregroundStyle(awake.keepingAwake ? statusTint : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background((awake.keepingAwake ? statusTint : Color.secondary).opacity(0.13),
                                    in: RoundedRectangle(cornerRadius: 9))
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { title; badge }.fixedSize()
                        VStack(alignment: .leading, spacing: 3) {
                            title
                            badge.fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if expanded {
                        Text(triggerSummaryLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if expanded && awake.isActive {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(awake.formattedCountdown)
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(awake.isActive ? .primary : .secondary)
                        Text(awake.stopOnClose ? L10n.t("触发后关闭", "Stop on close") : awake.remainingSeconds == nil
                             ? L10n.t("持续防睡眠", "Until turned off")
                             : L10n.t("剩余时间", "Remaining"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.trailing, 6)
                } else if awake.isActive {
                    Text(awake.formattedCountdown)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(activeGreen)
                        .padding(.trailing, 2)
                }

                AwakeActionPillButton(
                    title: awake.isActive ? L10n.t("关闭", "Turn Off") : L10n.t("开启", "Turn On"),
                    symbol: awake.isActive ? "moon.zzz.fill" : "bolt.fill",
                    prominent: !awake.isActive,
                    tint: activeGreen,
                    compact: !expanded
                ) {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        awake.toggle(source: .ui)
                    }
                }
            }

            let needsAccessibility = (awake.isCapsLockTriggerActive && awake.preventUppercaseEnabled)
                || (awake.editing.shortcutTriggerEnabled && awake.editing.shortcutMode == .capsLock && awake.editing.preventUppercaseEnabled)
            if needsAccessibility && !awake.accessibilityGranted {
                inlineNoticeStrip(
                    color: errorRed,
                    symbol: "hand.raised.fill",
                    text: L10n.t(
                        "「防止大写转换」需要授予辅助功能权限，否则开启 Caps Lock 时仍会输入大写。",
                        "\"Prevent All-Caps Typing\" requires Accessibility permission."
                    ),
                    buttonTitle: L10n.t("前往授权", "Grant Access"),
                    loading: false
                ) {
                    awake.requestAccessibilityPermission()
                }
            }

            if !awake.helperError.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(errorRed)
                    Text(awake.helperError)
                        .font(.caption)
                        .foregroundStyle(errorRed)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider().opacity(0.42)
            SleepDiagnosticsView(awake: awake, diagnostics: awake.diagnostics, display: awake.external)
        }
        .padding(expanded ? 16 : 12)
        .awakeCardSurface(cornerRadius: expanded ? 16 : 13, highlighted: awake.isActive, style: cardStyle)
    }

    private var triggerSummaryLine: String {
        var parts: [String] = []
        if awake.isCapsLockTriggerActive {
            parts.append("Caps Lock")
        } else if awake.isCustomHotkeyTriggerActive, let hotkey = awake.customHotkey {
            parts.append(hotkey.displayString)
        }
        parts.append(L10n.t("界面开关", "UI Toggle"))
        parts.append(L10n.t("灵动显示中的常醒图标", "Awake in Dynamic Display"))
        return L10n.t("触发方式：", "Triggers: ") + parts.joined(separator: " · ")
    }

    private func inlineNoticeStrip(
        color: Color,
        symbol: String,
        text: String,
        buttonTitle: String,
        loading: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color)
            Text(text)
                .font(.caption)
                .foregroundStyle(.primary.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            AwakeActionPillButton(
                title: buttonTitle,
                prominent: false,
                tint: color,
                loading: loading,
                compact: true,
                action: action
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(color.opacity(0.24), lineWidth: 0.75)
        )
    }

    // MARK: - Timer Card

    private var timerCard: some View {
        let presets = AwakeTimerPreset.allCases
        let columns = Array(repeating: GridItem(.flexible(), spacing: expanded ? 8 : 6), count: 4)
        return VStack(alignment: .leading, spacing: expanded ? 10 : 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.t("定时关闭", "Auto-Off Timer"))
                    .font(expanded ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                Spacer()
                let isEditingActiveProfile = awake.editingBattery == awake.battery
                let timerReadout: String = {
                    if isEditingActiveProfile && awake.stopOnClose {
                        return L10n.t("本次合盖", "Next Close")
                    }
                    if awake.editing.timerPreset == .off {
                        return L10n.t("不限时长 ∞", "Unlimited ∞")
                    }
                    if isEditingActiveProfile {
                        return awake.formattedCountdown
                    }
                    return awake.editing.timerPreset == .custom
                        ? "\(awake.editing.customMinutes)m"
                        : awake.editing.timerPreset.title
                }()
                Text(timerReadout)
                    .font(.system(size: expanded ? 12.5 : 11.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isEditingActiveProfile && awake.isActive ? activeGreen : .secondary)
            }

            if expanded {
                Text(L10n.t("设定时间结束后，将自动关闭常醒并恢复正常休眠，由系统决定是否休眠。",
                            "Automatically turns off Awake when the timer ends and lets macOS manage sleep."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: columns, spacing: expanded ? 8 : 6) {
                ForEach(presets) { preset in
                    AwakeTimerPillButton(
                        title: preset.title,
                        isSelected: !(awake.editingBattery == awake.battery && awake.stopOnClose) && awake.editing.timerPreset == preset,
                        compact: !expanded
                    ) {
                        withAnimation(.easeOut(duration: 0.14)) {
                            awake.selectTimer(preset)
                            if preset == .custom {
                                ui.customMinutesDraft = String(awake.editing.customMinutes)
                            }
                        }
                    }
                }
            }

            if awake.editing.timerPreset == .custom && !(awake.editingBattery == awake.battery && awake.stopOnClose) {
                HStack(spacing: 8) {
                    Text(L10n.t("自定义时长", "Custom Duration"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    TextField("45", text: $ui.customMinutesDraft)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 62)
                        .multilineTextAlignment(.trailing)
                        .onSubmit { commitCustomMinutes() }
                    Text(L10n.t("分钟", "min"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    AwakeActionPillButton(title: L10n.t("应用", "Apply"), compact: true) {
                        commitCustomMinutes()
                    }
                }
                .padding(.top, 2)
            }
            AwakeTimerPillButton(title: L10n.t("合盖关闭常醒，恢复系统默认睡眠", "Stop Awake on Lid Close, Restore System Sleep"),
                                 isSelected: awake.stopOnClose, compact: !expanded) {
                awake.toggleLidTimer()
            }.frame(maxWidth: .infinity)
        }
        .padding(expanded ? 15 : 12)
        .awakeCardSurface(cornerRadius: expanded ? 16 : 12, style: cardStyle)
    }

    private func commitCustomMinutes() {
        let filtered = ui.customMinutesDraft.filter { $0.isASCII && $0.isNumber }
        if let mins = Int(filtered), mins > 0 {
            awake.editing.customMinutes = min(1440, mins)
            ui.customMinutesDraft = String(awake.editing.customMinutes)
        } else {
            ui.customMinutesDraft = String(awake.editing.customMinutes)
        }
    }

    // MARK: - Sleep & Screen Card (Expanded)

    @ViewBuilder private var lidControls: some View {
        let legacy = awake.authorization == .legacy
        let pending = awake.authorization == .pending
        AwakeToggleItem(
            title: L10n.t("合盖不休眠", "Closed-Lid Awake"),
            badgeText: awake.stopOnClose ? nil
                : (awake.helperAuthorized ? L10n.t("已授权", "Authorized") : L10n.t("未授权", "Unauthorized")),
            badgeColor: awake.helperAuthorized ? activeGreen : warningAmber,
            isOn: Binding(get: { !awake.stopOnClose && awake.helperAuthorized && awake.editing.closedLidEnabled },
                          set: { if !awake.stopOnClose && awake.helperAuthorized { awake.editing.closedLidEnabled = $0 } })
        )
        .disabled(awake.stopOnClose || awake.helperBusy || !awake.helperAuthorized)
        .opacity((awake.stopOnClose || !awake.helperAuthorized) ? 0.55 : 1)
        if !awake.stopOnClose && !awake.helperAuthorized {
            inlineNoticeStrip(
                color: warningAmber, symbol: "lock.shield",
                text: legacy ? L10n.t("检测到旧版或需更新的合盖授权，请更新后继续使用。", "Update lid helper authorization to continue.")
                    : pending ? L10n.t("请在系统设置中允许后台服务。", "Allow the background service in System Settings.")
                    : L10n.t("合盖不休眠需要系统授权\n授权一次即可使用，可随时移除。", "Closed-lid mode needs system access.\nAuthorize once, revoke anytime."),
                buttonTitle: legacy ? L10n.t("更新授权", "Update") : pending ? L10n.t("系统设置", "Settings") : L10n.t("授权", "Authorize"),
                loading: awake.helperBusy
            ) { awake.installClosedLidHelper() }
        }
        if !awake.authorizationError.isEmpty {
            Text(awake.authorizationError).font(.caption).foregroundStyle(errorRed)
                .fixedSize(horizontal: false, vertical: true)
        }
        if awake.helperInstalled {
            Button(L10n.t("移除授权", "Revoke")) { awake.uninstallClosedLidHelper() }
                .buttonStyle(.link).font(.caption).disabled(awake.helperBusy)
        }
    }

    private var sleepAndScreenCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(L10n.t("休眠与屏幕控制", "Sleep & Screen"))
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }
            lidControls
            AwakeToggleItem(
                title: L10n.t("开盖时自动锁屏", "Lock on Lid Open"),
                subtitle: L10n.t("开启后开盖立即锁屏；关闭且启用合盖不休眠时，合盖仅关闭背光并保持不锁屏（仅建议在安全环境关闭）。", "Locks immediately on lid open. When off with Closed-Lid Awake enabled, closing dims backlight without locking (trusted environments only)."),
                inline: true, isOn: $awake.editing.lockOnLidOpen
            )
            if awake.lockAlertsUnavailable && awake.isActive && (awake.editing.lockOnLidOpen || awake.editing.mode == .lock) {
                Text(L10n.t("锁屏失败通知未授权（不影响锁屏本身），可在系统设置中允许通知。", "Lock-failure alerts need Notification permission (locking itself still works)."))
                    .font(.caption).foregroundStyle(.orange)
            }
            if awake.lockUnconfirmed {
                Text(L10n.t("未能确认锁屏，请按 ⌃⌘Q 手动锁定。", "Lock unconfirmed. Press ⌃⌘Q to lock."))
                    .font(.caption).foregroundStyle(.orange)
            }

            Divider().opacity(0.42)

            keepScreenAwakeSection(compact: false)
        }
        .padding(15)
        .awakeCardSurface(cornerRadius: 16, style: cardStyle)
    }

    @ViewBuilder
    private func keepScreenAwakeSection(compact: Bool) -> some View {
        let dimPaused = awake.currentDimPaused || awake.editing.mode == .bright
        let idleDimBinding = Binding<Bool>(
            get: { awake.editing.idleDimBuiltInEnabled && !dimPaused },
            set: { newValue in
                withAnimation(.easeInOut(duration: 0.18)) {
                    awake.editing.idleDimBuiltInEnabled = newValue
                }
            }
        )

        LiquidGlassSegmentedBar(items: AwakeManager.ScreenMode.allCases.map {
            .init(title: $0.title, value: $0)
        }, selection: $awake.editing.mode, controlSize: .small, distribution: .fillProportionally, roleKind: .valueSelection)
        .frame(height: 29)
        switch awake.editing.mode {
        case .system:
            VStack(alignment: .leading, spacing: 4) {
                Text([true,false].map { battery in
                    let source = battery ? L10n.t("电池供电", "Battery") : L10n.t("电源供电", "Power adapter")
                    guard let n = awake.sleepMinutes[battery] else { return source + L10n.t(" · 未读取", " · Unavailable") }
                    return source + (n == 0 ? L10n.t(" · 从不自动熄屏", " · Never sleep display") :
                        L10n.t(" · 空闲 \(n) 分钟后关闭屏幕", " · Display off after \(n) min"))
                }.joined(separator: "\n"))
                Text(L10n.t("关屏后是否锁屏遵循 macOS「系统设置 → 锁定屏幕」中的要求输入密码延迟。",
                            "Whether turning off the display locks the screen follows macOS System Settings → Lock Screen password delay."))
                    .foregroundStyle(.secondary.opacity(0.85))
            }
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            .task { await awake.refreshDisplayTimes() }
        case .lock:
                        HStack(spacing: 8) {
                            Text(L10n.t("空闲后锁屏", "Lock After"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 4)
                            TextField("5", text: Binding(get: { awake.editing.lockText }, set: { awake.editing.lockText = String($0.filter { $0.isASCII && $0.isNumber }.prefix(5)) }))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 56)
                                .multilineTextAlignment(.trailing)
                            LiquidGlassMenuDropdown(
                                title: awake.editing.lockUnit.title,
                                fontSize: 12.5,
                                minWidth: 46,
                                horizontalPadding: 8
                            ) {
                                ForEach(AwakeIdleTimeUnit.allCases) { unit in
                                    Button {
                                        awake.editing.lockUnit = unit
                                    } label: {
                                        if awake.editing.lockUnit == unit {
                                            Label(unit.title, systemImage: "checkmark")
                                        } else {
                                            Text(unit.title)
                                        }
                                    }
                                }
                            }
                        }
            Text(L10n.t("实际空闲 \(awake.editing.delay) 秒后请求锁屏，最长 24 小时。系统策略可能提前锁屏。", "Lock requested after \(awake.editing.delay) idle seconds, up to 24 hours. System policy can lock earlier.")).font(.caption).foregroundStyle(.secondary)
        case .unlocked:
            Text(L10n.t("暂缓自动锁屏，仍可手动锁屏和调暗内建屏。", "Pause idle locking. Manual lock and dimming remain available.")).font(.caption).foregroundStyle(.secondary)
        case .bright:
            Text(L10n.t("保持亮屏期间暂停空闲调暗。", "Idle dimming is paused.")).font(.caption).foregroundStyle(.secondary)
        }
        Divider().opacity(0.4)
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                VStack(alignment: .leading, spacing: 3.5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(L10n.t("空闲时调暗内建屏背光", "Dim Built-In Display When Idle"))
                            .font(.system(size: compact ? 12.5 : 13, weight: .medium))
                        AwakeInfo(message: L10n.t("只调暗内建屏，移动鼠标或按键即可恢复。调到 0% 时，可在高级设置中让键盘背光同步熄灭。", "Dims only the built-in display. Move the pointer or press a key to restore it. At 0%, keyboard lighting can turn off too. See Advanced Settings."))
                        if awake.isIdleDimmed && awake.editingBattery == awake.battery {
                            Text(L10n.t("已调暗", "Dimmed"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(activeGreen)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(activeGreen.opacity(0.14), in: Capsule())
                        }
                        Spacer(minLength: 6)
                        Toggle("", isOn: idleDimBinding)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    if awake.currentDimPaused {
                        Text(L10n.t("仅外屏期间暂停，原设置已保留。", "Paused in external-only mode. Your setting is saved."))
                            .font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                }

                if awake.editing.idleDimBuiltInEnabled && !dimPaused {
                    VStack(alignment: .leading, spacing: compact ? 8 : 9) {
                        // Brightness slider (0% - 100%)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(L10n.t("空闲目标亮度", "Idle Brightness"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                let pct = Int((awake.editing.idleDimTargetBrightness * 100).rounded())
                                Text(pct == 0
                                     ? L10n.t("0%（关闭背光）", "0% (Backlight Off)")
                                     : "\(pct)%")
                                    .font(.caption.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundStyle(pct == 0 ? activeGreen : .secondary)
                            }
                            BrightnessStops(value: $awake.editing.idleDimTargetBrightness)
                                .frame(height: 25)
                        }

                        // Idle delay input + unit dropdown (matching Settings -> Polling Interval style)
                        HStack(spacing: 8) {
                            Text(L10n.t("空闲时间", "Idle After"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 4)
                            TextField("3", text: $awake.editing.idleDimDelayText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 56)
                                .multilineTextAlignment(.trailing)
                            LiquidGlassMenuDropdown(
                                title: awake.editing.idleDimDelayUnit.title,
                                fontSize: 12.5,
                                minWidth: 46,
                                horizontalPadding: 8
                            ) {
                                ForEach(AwakeIdleTimeUnit.allCases) { unit in
                                    Button {
                                        awake.editing.idleDimDelayUnit = unit
                                    } label: {
                                        if awake.editing.idleDimDelayUnit == unit {
                                            Label(unit.title, systemImage: "checkmark")
                                        } else {
                                            Text(unit.title)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.7)
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

        }
        .disabled(dimPaused)
        .opacity(dimPaused ? 0.48 : 1)
    }

    // MARK: - Unified Shortcut Trigger Card (Expanded)

    private var shortcutCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            shortcutControlSection(compact: false)
        }
        .padding(15)
        .awakeCardSurface(cornerRadius: 16, style: cardStyle)
    }

    @ViewBuilder
    private func shortcutControlSection(compact: Bool) -> some View {
        let triggerBinding = Binding<Bool>(
            get: { awake.editing.shortcutTriggerEnabled },
            set: { newValue in
                withAnimation(.easeInOut(duration: 0.18)) {
                    awake.editing.shortcutTriggerEnabled = newValue
                }
            }
        )

        AwakeToggleItem(
            title: L10n.t("快捷键开关", "Keyboard Shortcut"),
            subtitle: L10n.t(
                "开启后可用键盘快捷方式随时开关常醒（默认 Caps Lock，也可切换为自定义组合键）。",
                "Enable keyboard toggling for Awake (defaults to Caps Lock, or switch to a custom shortcut)."
            ),
            isOn: triggerBinding
        )

        if awake.editing.shortcutTriggerEnabled {
            VStack(alignment: .leading, spacing: compact ? 9 : 11) {
                HStack(spacing: 10) {
                    if !compact {
                        Text(L10n.t("按键方式", "Trigger Key"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                    }
                    AwakeShortcutModeSwitcher(selection: $awake.editing.shortcutMode, compact: compact)
                        .frame(maxWidth: compact ? .infinity : 210)
                }

                if awake.editing.shortcutMode == .capsLock {
                    AwakeToggleItem(
                        title: L10n.t("防止大写转换", "Prevent All-Caps Typing"),
                        subtitle: L10n.t(
                            "开启 Caps Lock 时阻止输入变大写（Shift 仍可大写；密码框自动临时避让）。需要辅助功能权限。",
                            "Prevents uppercase letters when Caps Lock is on (Shift still works; auto-pauses in password fields)."
                        ),
                        badgeText: awake.accessibilityGranted
                            ? (compact ? nil : L10n.t("已授权", "Ready"))
                            : L10n.t("需权限", "Access"),
                        badgeColor: awake.accessibilityGranted ? activeGreen : errorRed,
                        isOn: $awake.editing.preventUppercaseEnabled
                    )

                    AwakeToggleItem(
                        title: L10n.t("防 Caps Lock 同步关闭", "Ignore Remote Caps Lock Off"),
                        subtitle: L10n.t(
                            "合盖时，即使远程连接等导致 Caps Lock 关闭，也会自动恢复并保持常醒。",
                            "Keeps Awake active while lid is closed even if remote sessions clear Caps Lock."
                        ),
                        isOn: $awake.editing.preventCapsLockSyncOff
                    )
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        if !compact {
                            Text(L10n.t(
                                "使用自定义全局组合键开关常醒，不影响 Caps Lock 原有功能（如中英文切换）。",
                                "Toggle Awake with a custom global shortcut without affecting Caps Lock."
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        hotkeyRecorderRow
                        if !awake.hotkeyError.isEmpty {
                            Text(awake.hotkeyError)
                                .font(.caption)
                                .foregroundStyle(errorRed)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.leading, compact ? 8 : 10)
            .padding(.top, 2)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(activeGreen.opacity(0.32))
                    .frame(width: 2)
                    .padding(.vertical, 2)
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var hotkeyRecorderRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "keyboard")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(awake.isRecordingHotkey ? activeGreen : .secondary)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(awake.isRecordingHotkey ? activeGreen.opacity(0.14) : Color.primary.opacity(0.06))
                )

            Text(
                awake.isRecordingHotkey
                    ? L10n.t("请按下组合键（Esc 取消）…", "Press shortcut (Esc to cancel)…")
                    : (awake.editing.hotkey?.displayString ?? L10n.t("未设置", "Not Set"))
            )
            .font(.system(size: 12.5, weight: awake.editing.hotkey != nil ? .semibold : .regular, design: .rounded))
            .foregroundStyle(
                awake.isRecordingHotkey
                    ? activeGreen
                    : (awake.editing.hotkey != nil ? .primary : .secondary)
            )
            .lineLimit(1)

            Spacer(minLength: 4)

            if awake.editing.hotkey != nil && !awake.isRecordingHotkey {
                Button {
                    awake.clearCustomHotkey()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(L10n.t("清除快捷键", "Clear Shortcut"))
            }

            AwakeActionPillButton(
                title: awake.isRecordingHotkey ? L10n.t("取消", "Cancel") : L10n.t("录入", "Record"),
                compact: true
            ) {
                if awake.isRecordingHotkey {
                    awake.stopRecordingHotkey()
                } else {
                    awake.startRecordingHotkey(owner: ui.ownerID)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    awake.isRecordingHotkey ? activeGreen.opacity(0.55) : Color.primary.opacity(0.08),
                    lineWidth: 0.85
                )
        )
    }

    // MARK: - System Behavior & Future CLI Card (Expanded)

    private var systemBehaviorCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(L10n.t("系统行为与扩展", "System Behavior & Extras"))
                .font(.subheadline.weight(.semibold))

            Group {
                AwakeToggleItem(
                    title: L10n.t("在菜单栏显示常醒状态", "Menu Bar Awake Icon"),
                    subtitle: L10n.t(
                        "常醒开启时图标为绿色，关闭时为红色。隐藏读数旁图标后，仅常醒开启时显示绿点。",
                        "Green when on, red when off. Hidden icons show only a green dot while active."
                    ),
                    isOn: $awake.editing.showMenuBarLED
                )
            }

            HotspotControls(awake: awake, monitor: awake.hotspot)

            Divider().opacity(0.42)

            cliSkillPlaceholderRow
        }
        .padding(15)
        .awakeCardSurface(cornerRadius: 16, style: cardStyle)
    }

    private var cliSkillPlaceholderRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "terminal")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Skylight CLI & Skill")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.75))
                    Text(L10n.t("后续加入", "Planned"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                }
                Text(L10n.t("预留位置：后续版本可加入命令行与 AI Agent 自动控制常醒。",
                            "Reserved: CLI & AI Agent skill support planned for a future update."))
                    .font(.caption2)
                    .foregroundStyle(.secondary.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), style: StrokeStyle(lineWidth: 0.75, dash: [4, 3]))
        )
    }

    // MARK: - Compact Popover Controls

    private var compactQuickModeCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            lidControls
            AwakeToggleItem(
                title: L10n.t("开盖时自动锁屏", "Lock on Lid Open"),
                subtitle: L10n.t("开启后开盖立即锁屏；关闭且启用合盖不休眠时，合盖仅关闭背光并保持不锁屏（仅建议在安全环境关闭）。", "Locks immediately on lid open. When off with Closed-Lid Awake enabled, closing dims backlight without locking (trusted environments only)."),
                inline: true, isOn: $awake.editing.lockOnLidOpen
            )
            if awake.lockAlertsUnavailable && awake.isActive && (awake.editing.lockOnLidOpen || awake.editing.mode == .lock) {
                Text(L10n.t("锁屏失败通知未授权（不影响锁屏本身），可在系统设置中允许通知。", "Lock-failure alerts need Notification permission (locking itself still works)."))
                    .font(.caption).foregroundStyle(.orange)
            }
            if awake.lockUnconfirmed {
                Text(L10n.t("未能确认锁屏，请按 ⌃⌘Q 手动锁定。", "Lock unconfirmed. Press ⌃⌘Q to lock."))
                    .font(.caption).foregroundStyle(.orange)
            }
            Divider().opacity(0.4)
            keepScreenAwakeSection(compact: true)
        }
        .padding(12)
        .awakeCardSurface(cornerRadius: 12, style: cardStyle)
    }

    private var popoverAdvancedSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    ui.showPopoverAdvanced.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Text(L10n.t("高级设置", "Advanced Settings"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.88))
                    Spacer()
                    Image(systemName: ui.showPopoverAdvanced ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !ui.showPopoverAdvanced {
                ExternalStatus(display: awake.external) { ui.showPopoverAdvanced = true }
                KeyboardRecoveryNotice(light: awake.keyboard)
            }
            if ui.showPopoverAdvanced {
                Divider()
                    .opacity(0.42)
                    .padding(.horizontal, 12)

                VStack(alignment: .leading, spacing: 10) {
                    ExternalControls(awake: awake, display: awake.external, expanded: expanded, style: cardStyle, embedded: true)
                    Divider().opacity(0.4)
                    KeyboardControls(awake: awake, light: awake.keyboard)
                    Divider().opacity(0.4)
                    AwakeToggleItem(
                        title: L10n.t("观看视频时暂停空闲计时", "Pause Idle Timer During Video"),
                        subtitle: L10n.t("识别到视频防熄屏请求后，暂停空闲调暗和定时锁屏。无人观看时继续播放也会延后锁屏。", "Video display requests pause dimming and timed locking, even during unattended playback."),
                        isOn: $awake.editing.protectVideo
                    )
                    if awake.countThroughVideo && awake.editingBattery == awake.battery {
                        Text(L10n.t("本次已选择播放视频也计时，原配置已保留。", "This session counts video time. Your preference is saved."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !expanded {
                        Divider().opacity(0.4)
                        AwakeToggleItem(
                            title: L10n.t("菜单栏常醒状态", "Menu Bar Awake Icon"),
                            isOn: $awake.editing.showMenuBarLED
                        )
                        HotspotControls(awake: awake, monitor: awake.hotspot)
                        Divider().opacity(0.4)
                        cliSkillPlaceholderRow
                        Divider().opacity(0.4)
                        shortcutControlSection(compact: true)
                    }
                }
                .padding(12)
                .transition(.opacity)
            }
        }
        .awakeCardSurface(cornerRadius: 12, style: cardStyle)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct BrightnessStops: NSViewRepresentable {
    @Binding var value: Double
    func makeCoordinator() -> Coordinator { Coordinator(value: $value) }
    func makeNSView(context: Context) -> NSSlider {
        let control = NSSlider(value: value * 10, minValue: 0, maxValue: 10,
                               target: context.coordinator, action: #selector(Coordinator.change(_:)))
        control.numberOfTickMarks = 11
        control.allowsTickMarkValuesOnly = true
        control.tickMarkPosition = .below
        control.isContinuous = true
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return control
    }
    func updateNSView(_ view: NSSlider, context: Context) {
        context.coordinator.value = $value
        view.setAccessibilityLabel(L10n.t("空闲目标亮度", "Idle Brightness"))
        view.setAccessibilityValueDescription(String(Int((value * 100).rounded())) + "%")
        if view.doubleValue != (value * 10).rounded() { view.doubleValue = (value * 10).rounded() }
    }
    @MainActor final class Coordinator: NSObject {
        var value: Binding<Double>
        init(value: Binding<Double>) { self.value = value }
        @objc func change(_ sender: NSSlider) {
            let snapped = sender.doubleValue.rounded() / 10
            if abs(value.wrappedValue - snapped) > 0.0001 {
                value.wrappedValue = snapped
            }
        }
    }
}
