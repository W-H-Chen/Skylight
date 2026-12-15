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

private struct AwakeTimerPillButton: View {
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

private struct AwakeToggleItem: View {
    let title: String
    var subtitle: String? = nil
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
                    .disabled(disabled)
            }
            if let subtitle, !subtitle.isEmpty {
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

            if expanded {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        timerCard
                        shortcutCard
                    }
                    .frame(maxWidth: .infinity, alignment: .top)

                    VStack(alignment: .leading, spacing: 14) {
                        sleepAndScreenCard
                        systemBehaviorCard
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
            ui.customMinutesDraft = String(awake.customMinutes)
            awake.refreshAccessibilityStatus()
            Task { await awake.refreshHelperStatus() }
        }
        .onDisappear {
            awake.stopRecordingHotkey()
        }
    }

    // MARK: - Hero Status Card

    private var heroStatusCard: some View {
        let statusTint = awake.ledState.color
        return VStack(alignment: .leading, spacing: expanded ? 12 : 9) {
            HStack(alignment: .center, spacing: expanded ? 14 : 10) {
                AwakeLEDDot(state: awake.ledState, size: expanded ? 12 : 10)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(L10n.t("常醒", "Awake"))
                            .font(expanded ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
                        Text(awake.statusBadgeTitle)
                            .font(.system(size: expanded ? 11.5 : 10.5, weight: .semibold))
                            .foregroundStyle(awake.isActive ? statusTint : .secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(
                                (awake.isActive ? statusTint : Color.secondary).opacity(0.13),
                                in: Capsule()
                            )
                            .lineLimit(1)
                    }
                    if expanded {
                        Text(triggerSummaryLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if expanded {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(awake.formattedCountdown)
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(awake.isActive ? .primary : .secondary)
                        Text(awake.remainingSeconds == nil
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

            if awake.closedLidEnabled && !awake.helperAuthorized {
                inlineNoticeStrip(
                    color: warningAmber,
                    symbol: "lock.shield",
                    text: L10n.t(
                        "合盖不休眠需一次管理员授权安装受限助手，授权后即可免密无感切换。",
                        "Closed-lid keep-awake requires a one-time admin authorization for the scoped helper."
                    ),
                    buttonTitle: L10n.t("一键授权", "Authorize"),
                    loading: awake.helperBusy
                ) {
                    awake.installClosedLidHelper()
                }
            }

            if awake.isCapsLockTriggerActive && awake.preventUppercaseEnabled && !awake.accessibilityGranted {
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
        parts.append(L10n.t("刘海左上角图标", "Notch Top-Left Icon"))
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
                Text(awake.timerPreset == .off
                     ? L10n.t("不限时长 ∞", "Unlimited ∞")
                     : awake.formattedCountdown)
                    .font(.system(size: expanded ? 12.5 : 11.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(awake.isActive ? activeGreen : .secondary)
            }

            if expanded {
                Text(L10n.t("设定时间结束后，将自动关闭常醒并恢复正常休眠（合盖状态会自动休眠）。",
                            "Automatically turns off Awake when the timer ends and sleeps if lid is closed."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: columns, spacing: expanded ? 8 : 6) {
                ForEach(presets) { preset in
                    AwakeTimerPillButton(
                        title: preset.title,
                        isSelected: awake.timerPreset == preset,
                        compact: !expanded
                    ) {
                        withAnimation(.easeOut(duration: 0.14)) {
                            awake.timerPreset = preset
                            if preset == .custom {
                                ui.customMinutesDraft = String(awake.customMinutes)
                            }
                        }
                    }
                }
            }

            if awake.timerPreset == .custom {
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
        }
        .padding(expanded ? 15 : 12)
        .awakeCardSurface(cornerRadius: expanded ? 16 : 12, style: cardStyle)
    }

    private func commitCustomMinutes() {
        let trimmed = ui.customMinutesDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if let mins = Int(trimmed), mins > 0 {
            awake.customMinutes = min(1440, mins)
            ui.customMinutesDraft = String(awake.customMinutes)
        } else {
            ui.customMinutesDraft = String(awake.customMinutes)
        }
    }

    // MARK: - Sleep & Screen Card (Expanded)

    private var sleepAndScreenCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(L10n.t("休眠与屏幕控制", "Sleep & Screen"))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if awake.helperAuthorized {
                    Button(L10n.t("移除授权", "Revoke")) {
                        awake.uninstallClosedLidHelper()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .disabled(awake.helperBusy)
                }
            }

            AwakeToggleItem(
                title: L10n.t("合盖不休眠", "Keep Awake with Lid Closed"),
                subtitle: L10n.t(
                    "无外接显示器合盖时仍保持运行（未开屏幕保护时会自动熄屏防发烫）；退出应用自动恢复正常休眠。",
                    "Keeps Mac running with lid closed without an external display; automatically sleeps backlight and restores normal sleep on quit."
                ),
                badgeText: awake.helperAuthorized
                    ? L10n.t("已授权", "Authorized")
                    : L10n.t("需授权", "Auth Needed"),
                badgeColor: awake.helperAuthorized ? activeGreen : warningAmber,
                isOn: $awake.closedLidEnabled
            )

            Divider().opacity(0.42)

            keepScreenAwakeSection(compact: false)
        }
        .padding(15)
        .awakeCardSurface(cornerRadius: 16, style: cardStyle)
    }

    @ViewBuilder
    private func keepScreenAwakeSection(compact: Bool) -> some View {
        let screenBinding = Binding<Bool>(
            get: { awake.keepScreenAwakeEnabled },
            set: { newValue in
                withAnimation(.easeInOut(duration: 0.18)) {
                    awake.keepScreenAwakeEnabled = newValue
                }
            }
        )
        let idleDimBinding = Binding<Bool>(
            get: { awake.idleDimBuiltInEnabled },
            set: { newValue in
                withAnimation(.easeInOut(duration: 0.18)) {
                    awake.idleDimBuiltInEnabled = newValue
                }
            }
        )

        AwakeToggleItem(
            title: L10n.t("保持不熄屏、不锁屏", "Keep Screen Awake & Unlocked"),
            subtitle: compact ? nil : L10n.t(
                "常醒开启时阻止显示器熄灭与超时自动锁屏；合盖时自动将内建屏亮度降至最低并在开盖后恢复。",
                "Prevents display sleep and idle auto-lock while Awake is on; auto-dims built-in panel when closed."
            ),
            isOn: screenBinding
        )

        if awake.keepScreenAwakeEnabled {
            VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                VStack(alignment: .leading, spacing: 3.5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(L10n.t("空闲时调暗内建屏背光", "Dim Built-In Display When Idle"))
                            .font(.system(size: compact ? 12.5 : 13, weight: .medium))
                        if awake.isIdleDimmed {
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
                    if !compact {
                        Text(L10n.t(
                            "空闲达到设定时间后仅调暗 MacBook 内建屏（外接显示器始终常亮），移动鼠标或按键立即恢复原亮度。",
                            "Dims only the MacBook built-in panel after being idle (external displays stay fully bright), restoring immediately on input."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if awake.idleDimBuiltInEnabled {
                    VStack(alignment: .leading, spacing: compact ? 8 : 9) {
                        // Brightness slider (0% - 100%)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(L10n.t("空闲目标亮度", "Idle Brightness"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                let pct = Int((awake.idleDimTargetBrightness * 100).rounded())
                                Text(pct == 0
                                     ? L10n.t("0%（关闭背光）", "0% (Backlight Off)")
                                     : "\(pct)%")
                                    .font(.caption.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundStyle(pct == 0 ? activeGreen : .secondary)
                            }
                            Slider(value: $awake.idleDimTargetBrightness, in: 0...1)
                                .tint(activeGreen)
                        }

                        // Idle delay input + unit dropdown (matching Settings -> Polling Interval style)
                        HStack(spacing: 8) {
                            Text(L10n.t("空闲时间", "Idle After"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 4)
                            TextField("3", text: $awake.idleDimDelayText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 56)
                                .multilineTextAlignment(.trailing)
                            LiquidGlassMenuDropdown(
                                title: awake.idleDimDelayUnit.title,
                                fontSize: 12.5,
                                minWidth: 46,
                                horizontalPadding: 8
                            ) {
                                ForEach(AwakeIdleTimeUnit.allCases) { unit in
                                    Button {
                                        awake.idleDimDelayUnit = unit
                                    } label: {
                                        if awake.idleDimDelayUnit == unit {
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

                if !compact {
                    AwakeToggleItem(
                        title: L10n.t("开盖时自动锁屏", "Lock Screen When Lid Opens"),
                        subtitle: L10n.t(
                            "合盖运行后重新掀开盖子时立即锁屏保护隐私。",
                            "Immediately locks the Mac when opening the lid after closed-lid work."
                        ),
                        isOn: $awake.lockOnLidOpen
                    )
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
            get: { awake.shortcutTriggerEnabled },
            set: { newValue in
                withAnimation(.easeInOut(duration: 0.18)) {
                    awake.shortcutTriggerEnabled = newValue
                }
            }
        )

        AwakeToggleItem(
            title: L10n.t("快捷键开关", "Keyboard Shortcut"),
            subtitle: compact ? nil : L10n.t(
                "开启后可用键盘快捷方式随时开关常醒（默认 Caps Lock，也可切换为自定义组合键）。",
                "Enable keyboard toggling for Awake (defaults to Caps Lock, or switch to a custom shortcut)."
            ),
            isOn: triggerBinding
        )

        if awake.shortcutTriggerEnabled {
            VStack(alignment: .leading, spacing: compact ? 9 : 11) {
                HStack(spacing: 10) {
                    if !compact {
                        Text(L10n.t("按键方式", "Trigger Key"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                    }
                    AwakeShortcutModeSwitcher(selection: $awake.shortcutMode, compact: compact)
                        .frame(maxWidth: compact ? .infinity : 210)
                }

                if awake.shortcutMode == .capsLock {
                    AwakeToggleItem(
                        title: L10n.t("防止大写转换", "Prevent All-Caps Typing"),
                        subtitle: compact ? nil : L10n.t(
                            "开启 Caps Lock 时阻止输入变大写（Shift 仍可大写；密码框自动临时避让）。需要辅助功能权限。",
                            "Prevents uppercase letters when Caps Lock is on (Shift still works; auto-pauses in password fields)."
                        ),
                        badgeText: awake.accessibilityGranted
                            ? (compact ? nil : L10n.t("已授权", "Ready"))
                            : L10n.t("需权限", "Access"),
                        badgeColor: awake.accessibilityGranted ? activeGreen : errorRed,
                        isOn: $awake.preventUppercaseEnabled
                    )

                    AwakeToggleItem(
                        title: L10n.t("防 Caps Lock 同步关闭", "Ignore Remote Caps Lock Off"),
                        subtitle: compact ? nil : L10n.t(
                            "合盖时，即使远程连接等导致 Caps Lock 关闭，也会自动恢复并保持常醒。",
                            "Keeps Awake active while lid is closed even if remote sessions clear Caps Lock."
                        ),
                        isOn: $awake.preventCapsLockSyncOff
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
                    : (awake.customHotkey?.displayString ?? L10n.t("未设置", "Not Set"))
            )
            .font(.system(size: 12.5, weight: awake.customHotkey != nil ? .semibold : .regular, design: .rounded))
            .foregroundStyle(
                awake.isRecordingHotkey
                    ? activeGreen
                    : (awake.customHotkey != nil ? .primary : .secondary)
            )
            .lineLimit(1)

            Spacer(minLength: 4)

            if awake.customHotkey != nil && !awake.isRecordingHotkey {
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
                    awake.startRecordingHotkey()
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

            AwakeToggleItem(
                title: L10n.t("在菜单栏显示 LED 状态灯", "Menu Bar LED Indicator"),
                subtitle: L10n.t(
                    "在顶部状态栏显示常醒绿 / 灰指示灯。",
                    "Shows a color-coded Awake LED status dot in the menu bar."
                ),
                isOn: $awake.showMenuBarLED
            )

            AwakeToggleItem(
                title: L10n.t("保持热点连接", "Keep Hotspot Connected"),
                subtitle: L10n.t(
                    "检测到手机个人热点时每分钟轻探活一次，防止空闲自动断开（普通 Wi-Fi 零开销）。",
                    "Sends a lightweight periodic probe when on a phone hotspot to prevent idle drops."
                ),
                badgeText: awake.hotspotGateway != nil ? L10n.t("保活中", "Active") : nil,
                badgeColor: activeGreen,
                isOn: $awake.keepHotspotEnabled
            )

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
            AwakeToggleItem(
                title: L10n.t("合盖不休眠", "Closed-Lid Awake"),
                badgeText: awake.helperAuthorized ? L10n.t("已授权", "Ready") : L10n.t("需授权", "Auth"),
                badgeColor: awake.helperAuthorized ? activeGreen : warningAmber,
                isOn: $awake.closedLidEnabled
            )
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

            if ui.showPopoverAdvanced {
                Divider()
                    .opacity(0.42)
                    .padding(.horizontal, 12)

                VStack(alignment: .leading, spacing: 10) {
                    shortcutControlSection(compact: true)

                    Divider().opacity(0.4)

                    AwakeToggleItem(
                        title: L10n.t("菜单栏 LED 状态灯", "Menu Bar LED"),
                        isOn: $awake.showMenuBarLED
                    )
                    AwakeToggleItem(
                        title: L10n.t("保持热点连接", "Keep Hotspot Connected"),
                        badgeText: awake.hotspotGateway != nil ? L10n.t("保活中", "Active") : nil,
                        badgeColor: activeGreen,
                        isOn: $awake.keepHotspotEnabled
                    )
                    if awake.keepScreenAwakeEnabled {
                        AwakeToggleItem(
                            title: L10n.t("开盖时自动锁屏", "Lock on Lid Open"),
                            isOn: $awake.lockOnLidOpen
                        )
                    }
                    Divider().opacity(0.4)
                    cliSkillPlaceholderRow
                }
                .padding(12)
                .transition(.opacity)
            }
        }
        .awakeCardSurface(cornerRadius: 12, style: cardStyle)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
