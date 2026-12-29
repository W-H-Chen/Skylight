import SwiftUI

/// This is a draft of navigation preferences only. A walkthrough never
/// connects a service, starts a monitor, or requests system permissions.
@MainActor
final class WelcomeGuide: ObservableObject, Identifiable {
    enum Step: Int, CaseIterable {
        case welcome, notch, conversation, edge, air, orb, island, menuAir, awake, traffic, quota, dashboard, tabs

        var menuTab: AppTab? {
            switch self {
            case .menuAir: return .air
            case .awake: return .awake
            case .traffic: return .traffic
            case .quota: return .quota
            default: return nil
            }
        }

        var stopTime: Double? {
            if self == .welcome || self == .conversation { return poster }
            return menuTab.map(GuideMenuAction.end)
        }

        var title: String {
            switch self {
            case .welcome: return L10n.t("欢迎使用 Skylight", "Welcome to Skylight")
            case .notch: return L10n.t("抬眼看进度，横滑看空气", "Swipe from tasks to air")
            case .conversation: return L10n.t("点一下，回到这条对话", "Jump back to the conversation")
            case .edge: return L10n.t("外接屏幕也可选从顶部展开", "Open from the top on external displays")
            case .dashboard: return L10n.t("独立窗口", "Separate Window")
            case .air: return L10n.t("该通通风了", "Time for fresh air")
            case .orb: return L10n.t("把水晶球带到另一块屏幕", "Take the orb to any display")
            case .island: return L10n.t("灵动岛上的实时活动", "Live Activities on Mac")
            case .quota: return L10n.t("哪个账号还有额度？", "Which account has room?")
            case .menuAir: return L10n.t("在菜单栏查看空气", "Check air from the menu bar")
            case .awake: return L10n.t("让 Mac 暂时保持唤醒", "Keep your Mac awake")
            case .traffic: return L10n.t("流量监控", "Traffic Monitor")
            case .tabs: return L10n.t("选好常用的标签", "Choose your tabs")
            }
        }

        func caption(hasNotch: Bool) -> String {
            switch self {
            case .welcome:
                return L10n.t("写代码时瞄一眼 AI 任务，开会时留意房间里的 CO₂。\n网速、常醒和订阅额度也都在菜单栏。",
                              "Check on AI tasks while you work or keep an eye on CO₂ during a call. Speed, Awake and quota live in the menu bar too.")
            case .notch:
                let start = hasNotch
                    ? L10n.t("鼠标悬停展开刘海。", "Hover over the notch. ")
                    : L10n.t("带刘海的 Mac 可以悬停展开面板。", "On a Mac with a notch, hover to open it. ")
                return start + L10n.t("滚动看任务，点按回到 Codex。双指横滑看空气。任务标题默认隐藏。",
                                      "Scroll through tasks. Click one to open it in Codex. Swipe sideways or click Air to switch.")
            case .conversation:
                return L10n.t("在刘海的 AI 页点按任务，就能在 Codex 中打开对应的对话。这里可以试点一条示例任务。",
                              "Click a task on the AI page to open its conversation in Codex. Try a sample task here.")
            case .edge:
                return L10n.t("在「活动 → 灵动显示」打开顶部把手。用外接显示器或无刘海屏幕时，把指针移到屏幕顶边正中，贴边停留约半秒。",
                              "Enable the top handle in Activity → Dynamic Display. On a display without a notch, rest the pointer against the top center edge for half a second.")
            case .dashboard:
                return L10n.t("点菜单栏小窗右上角的四格按钮，打开独立窗口。拖动窗口边缘调整大小，点空气指标查看历史趋势。",
                              "Click the grid button in the menu panel to open a separate window. Resize it or click an air reading to explore its history.")
            case .air:
                return L10n.t("在「设置 → 活动 → 连接」通过局域网或云端接入大金传感器。读数超出设定范围时，对应的数字会泛起淡黄色的光。",
                              "Connect your Daikin sensor over LAN or cloud in Settings → Activity → Connection. A soft yellow glow marks readings outside your range.")
            case .orb:
                return L10n.t("在「活动 → 灵动显示」开启悬浮球。长按拖动，点按展开，右键可暂时隐藏。点「AI」或「空气」，也能双指横滑切页。",
                              "In Activity → Dynamic Display, enable the orb. Hold to drag, click to open or right-click to hide. Click AI or Air, or swipe sideways to switch pages.")
            case .island:
                return L10n.t("在「活动 → 灵动显示」开启实时活动。macOS 27.3 起，系统可在灵动岛或菜单栏显示任务数、额度和提醒，隐藏对话内容。",
                              "On macOS 27.3 or later, enable Live Activities in Activity → Dynamic Display. See counts, quota and alerts in the Dynamic Island or menu bar. Chats stay private.")
            case .quota:
                return L10n.t("可添加多个 Codex 账号，分别设置刷新频率。也可以查看当前 Antigravity 账号的额度。",
                              "Add multiple Codex accounts and set a refresh interval for each. You can also check quota for the current Antigravity account.")
            case .menuAir:
                return L10n.t("点「空气」里的读数卡片，查看 24 小时走势。把指针移到曲线上，就能看到当时的读数。",
                              "Click a reading in Air to see its 24-hour trend. Move the pointer over the curve to check a specific time and value.")
            case .awake:
                return L10n.t("下载文件或演示时，在「常醒」选好时长，再点「开启」。倒计时结束后，Mac 会恢复原来的睡眠设置。",
                              "For a download or presentation, choose a duration in Awake and click Start. Your usual sleep settings resume when the timer ends.")
            case .traffic:
                return L10n.t("在「流量」查看实时下载和上传速度。向下滚动到「活跃应用」，就能看到哪些应用在用网。",
                              "See live download and upload speeds in Traffic. Scroll down to Active Apps to see which apps are using the network.")
            case .tabs:
                return L10n.t("至少保留一个标签。隐藏标签不会关掉监测或移除账号。以后可以在「设置 → 其他」重新选择和排序。",
                              "Keep at least one tab. Hiding a tab leaves monitoring and accounts intact. Change your selection or order in Settings → Other.")
            }
        }
    }

    static let key = "welcomeGuideCompleted.v1"
    private static let hintKey = "welcomeGuide.tabHintPending"
    static func scheduleTabHint(in defaults: UserDefaults) {
        if defaults.object(forKey: hintKey) == nil { defaults.set(true, forKey: hintKey) }
    }

    static func consumeTabHint(in defaults: UserDefaults) -> Bool {
        guard defaults.bool(forKey: hintKey) else { return false }
        defaults.set(false, forKey: hintKey)
        return true
    }

    static func shouldOffer(in defaults: UserDefaults) -> Bool {
        if defaults.bool(forKey: key) { return false }
        // Don't put a tour between an existing installation and its controls.
        let priorSettings = ["topTabLayout", "selectedSensor", "lanEndpoints", "sensorURL", "lastCloudUsername",
                             "quotaProviders", "quotaProfiles.v1", "refreshInterval", "notchStyle", "airMonitoringEnabled"]
        return !priorSettings.contains { defaults.object(forKey: $0) != nil }
    }

    let original: TabLayout
    let hasNotch: Bool
    let display: GuideDisplay
    let samples = GuideSamples()
    @Published private(set) var draft: TabLayout
    private(set) var previousTab: AppTab?
    @Published private(set) var step: Step = .welcome

    init(layout: TabLayout, hasNotch: Bool, display: GuideDisplay? = nil) {
        original = layout
        draft = layout
        self.hasNotch = hasNotch
        self.display = display ?? GuideDisplay(camera: true)
    }

    let steps = Step.allCases
    var index: Int { steps.firstIndex(of: step) ?? 0 }
    var isLast: Bool { step == steps.last }

    func toggle(_ tab: AppTab) {
        guard step == .tabs else { return }
        draft.toggle(tab)
    }

    func move(_ offset: Int) {
        guard offset == 1 || offset == -1 else { return }
        let position = index + offset
        guard steps.indices.contains(position) else { return }
        previousTab = step.menuTab
        step = steps[position]
    }

    func finish(apply: Bool, current: TabLayout, defaults: UserDefaults) -> TabLayout {
        defaults.set(true, forKey: Self.key)
        guard apply else { return current }
        // The other window can still reorder tabs or change visibility.
        // Merge only choices the user actually changed, showing before hiding.
        let changed = original.hidden.symmetricDifference(draft.hidden)
        var result = current
        for tab in draft.visible where changed.contains(tab) && result.hidden.contains(tab) { result.toggle(tab) }
        for tab in draft.order where changed.contains(tab) && draft.hidden.contains(tab) && !result.hidden.contains(tab) {
            result.toggle(tab)
        }
        return result
    }
}


@MainActor
private final class GuidePlayback: ObservableObject {
    @Published var visible = false
    @Published var currentStep = WelcomeGuide.Step.welcome
    @Published var paused = false
    @Published var still: Double?
    @Published var finished = false
    @Published var slide: GuideSlide?
    private var start = Date()
    private var offset = 0.0

    func time(_ date: Date) -> Double { offset + max(0, date.timeIntervalSince(start)) }

    func setPlaying(_ play: Bool) {
        if play {
            start = Date()
            offset = still ?? 0
            still = nil
        } else if still == nil {
            still = time(Date())
        }
    }

    func switchExample(reduced: Bool) {
        let t = still ?? (reduced ? WelcomeGuide.Step.notch.poster : time(Date()))
        let current = slide?.frame(at: t) ?? GuideNotchMotion(seconds: t)
        let next = GuideSlide(from: current, toAir: !(slide?.toAir ?? (current.air >= 0.5)))
        if reduced {
            slide = nil
            paused = true
            still = next.end
            return
        }
        offset = next.start
        start = Date()
        still = paused ? offset : nil
        slide = next
        paused = false
    }

    func rewind(to step: WelcomeGuide.Step) {
        currentStep = step
        slide = nil
        finished = false
        start = Date()
        offset = 0
        still = nil
    }
}

struct WelcomeGuideView: View {
    @ObservedObject var guide: WelcomeGuide
    let finish: (Bool) -> Void
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var playback = GuidePlayback()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    #if SKYLIGHT_TEST
    var accessibilityPreview = false
    var showPoster = false
    var sampleSecond: Double?
    private var reduced: Bool { reduceMotion || accessibilityPreview }
    private var opaque: Bool { reduceTransparency || accessibilityPreview }
    private var staticScene: Bool { reduced || showPoster || sampleSecond != nil }
    #else
    private var reduced: Bool { reduceMotion }
    private var opaque: Bool { reduceTransparency }
    private var staticScene: Bool { reduced }
    #endif

    private var playing: Bool { !staticScene && !playback.paused && !playback.finished && playback.visible && !guide.isLast }
    private struct Stop: Equatable {
        let step: WelcomeGuide.Step
        let end: Double
    }
    private var stop: Stop? {
        guard playing, playback.currentStep == guide.step, let end = guide.step.stopTime ?? playback.slide?.end else { return nil }
        return Stop(step: guide.step, end: end)
    }
    private var transition: Animation? { reduced ? nil : .easeInOut(duration: 0.32) }

    var body: some View {
        let _ = l10n.language
        GeometryReader { proxy in
            let short = proxy.size.height < 435
            let top: CGFloat = short ? 36 : 54
            let bottom: CGFloat = (short ? 129 : 181) + (guide.index == 0 ? 22 : 0)
            let height = max(110, proxy.size.height - top - bottom)
            ZStack(alignment: .top) {
                GuideBackdrop()
                    .blur(radius: guide.step == .welcome ? 0 : 11)
                    .background(Color(red: 0.04, green: 0.055, blue: 0.13))
                scene
                    .id(guide.step.menuTab == nil ? guide.step : .menuAir)
                    .transition(.opacity.combined(with: .scale(scale: reduced ? 1 : 0.96)))
                    .frame(width: 460, height: 260)
                    .scaleEffect(min(proxy.size.width / 460, height / 260))
                    .frame(width: proxy.size.width, height: height)
                    .padding(.top, top)
                let fade = LinearGradient(colors: [.clear, .black, .black],
                                          startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.67))
                ZStack {
                    if !opaque { Rectangle().fill(.ultraThinMaterial) }
                    LinearGradient(colors: [.init(red: 0.18, green: 0.22, blue: 0.38).opacity(opaque ? 1 : 0.5),
                                            .init(red: 0.045, green: 0.055, blue: 0.115)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .mask(fade).frame(height: bottom + (short ? 22 : 53))
                .frame(maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false)
                VStack(spacing: 0) {
                    header.frame(height: top)
                    Spacer(minLength: 0)
                    footer(short: short).frame(height: bottom)
                }.padding(.horizontal, short ? 13 : 20)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
            .background(VisibilityProbe(visible: $playback.visible).allowsHitTesting(false))
            .onChange(of: guide.step) { playback.rewind(to: $0) }
            .onChange(of: playing) { playback.setPlaying($0) }
            .task(id: stop) {
                guard let stop else { return }
                let end = stop.end
                let remaining = max(0, end - playback.time(Date()))
                do { try await Task.sleep(nanoseconds: UInt64(remaining * 1e9)) }
                catch { return }
                guard !Task.isCancelled, guide.step == stop.step else { return }
                if guide.step.stopTime != nil {
                    playback.still = end
                    playback.finished = true
                } else if playback.slide?.end == end {
                    playback.still = end
                    playback.paused = true
                    playback.slide = nil
                }
            }
            .onDisappear { playback.visible = false }
        }
    }

    private func move(_ offset: Int) {
        let next = guide.index + offset
        let samePanel = guide.step.menuTab != nil && guide.steps.indices.contains(next) && guide.steps[next].menuTab != nil
        withAnimation(samePanel ? nil : transition) { guide.move(offset) }
    }

    @ViewBuilder private var scene: some View {
        if guide.isLast {
            GuideTabPicker(reduced: reduced, guide: guide)
        } else {
            let step = guide.step
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !playing)) { context in
                let initial = staticScene || playback.paused || playback.finished ? step.poster : 0
                // A transition can draw before onChange rewinds the previous page.
                let elapsed = playing ? playback.time(context.date) : (playback.still ?? initial)
                let time = step == playback.currentStep || staticScene ? elapsed : (playback.paused ? step.poster : 0)
                #if SKYLIGHT_TEST
                let sample = sampleSecond ?? time
                #else
                let sample = time
                #endif
                GuideScene(step: step, display: guide.display, samples: guide.samples, seconds: sample,
                           manual: step == .notch ? playback.slide : nil, previousTab: guide.previousTab)
                    .allowsHitTesting(step == .conversation)
            }
            .accessibilityHidden(step != .conversation)
            .overlay {
                if step == .notch {
                    Button {
                        playback.switchExample(reduced: reduced)
                    } label: {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.t("切换任务和空气示例", "Switch task and air previews"))
                    .help(L10n.t("点按切换任务和空气示例", "Click to switch between tasks and air"))
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if guide.index > 0 {
                Button { move(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 29, height: 29)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel(L10n.t("上一步", "Back"))
                .keyboardShortcut(.leftArrow, modifiers: [])
            }
            if !guide.isLast && !reduced {
                Button {
                    if playback.finished { playback.rewind(to: guide.step) } else { playback.paused.toggle() }
                } label: {
                    Image(systemName: playback.finished ? "arrow.counterclockwise" : playback.paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 11)).frame(width: 29, height: 29)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel(playback.finished ? L10n.t("重播", "Replay") : playback.paused ? L10n.t("播放演示", "Play demo") : L10n.t("暂停演示", "Pause demo"))
            }
            if guide.index > 0 && !guide.isLast {
                Text(L10n.t("演示", "Demo")).foregroundStyle(.white.opacity(0.78)).font(.caption)
            }
            Spacer()
            if guide.index > 0 { skipButton(height: 30) }
        }.font(.system(size: 13, weight: .semibold)).buttonStyle(.plain)
    }

    private func skipButton(height: CGFloat) -> some View {
        Button { finish(false) } label: {
            Text(L10n.t("跳过引导", "Skip tour"))
                .font(.system(size: height > 30 ? 15 : 13, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.85)
                .padding(.horizontal, 15).frame(minWidth: guide.index == 0 ? 110 : 0, minHeight: height)
                .background(.white.opacity(0.16), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.32)))
                .contentShape(Capsule())
        }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
    }

    private func footer(short: Bool) -> some View {
        VStack(spacing: short ? 3 : 7) {
            Text(guide.step.title).font(.system(size: short ? 20 : 27, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.78).accessibilityAddTraits(.isHeader)
            Text(guide.step.caption(hasNotch: guide.hasNotch))
                .font(.system(size: short ? 12 : 14)).lineSpacing(short ? 1 : 3)
                .multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.84))
                .lineLimit(3).minimumScaleFactor(0.8).padding(.horizontal, short ? 0 : 8)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(guide.steps, id: \.rawValue) { step in
                    let selected = guide.step == step
                    Capsule().fill(.white.opacity(selected ? 1 : 0.35))
                        .frame(width: selected ? 17 : 6, height: 6)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(guide.index + 1) / \(guide.steps.count)")
            .padding(.bottom, short ? 3 : 7)
            HStack(spacing: 12) {
                if guide.index == 0 { skipButton(height: short ? 30 : 40) }
                Button {
                    if guide.isLast { finish(true) } else { move(1) }
                } label: {
                    Text(guide.isLast ? L10n.t("完成", "Done")
                         : guide.index == 0 ? L10n.t("开始体验", "Take a tour") : L10n.t("继续", "Continue"))
                        .font(.system(size: short ? 13 : 15, weight: .semibold))
                        .foregroundStyle(Color(red: 0.05, green: 0.08, blue: 0.16))
                        .frame(maxWidth: 206).frame(height: short ? 30 : 40)
                        .background(.white, in: Capsule()).contentShape(Capsule())
                }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
            }
            if guide.index == 0 {
                Text(GuideWindow.replayHint).font(.caption).foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center).minimumScaleFactor(0.85)
            }
        }.padding(.bottom, short ? 8 : 19)
    }
}

private struct GuideTabPicker: View {
    let reduced: Bool
    @ObservedObject var guide: WelcomeGuide

    var body: some View {
        VStack(spacing: 10) {
            ForEach(guide.draft.order) { tab in
                let shown = !guide.draft.hidden.contains(tab)
                Button { withAnimation(reduced ? nil : .easeInOut(duration: 0.24)) { guide.toggle(tab) } } label: {
                    HStack(spacing: 14) {
                        Image(systemName: tab.symbol).frame(width: 25).foregroundStyle(tab.guideTint)
                        Text(tab.title)
                        Spacer()
                        Image(systemName: shown ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(shown ? Color.mint : Color.white.opacity(0.6))
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .padding(.horizontal, 18).frame(width: 344, height: 46)
                    .background(.white.opacity(shown ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.2)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(shown && guide.draft.visible.count == 1)
                .accessibilityAddTraits(shown ? .isSelected : [])
            }
        }
    }
}

/// A menu extra can start without ever opening a popover. The welcome
/// window has its own lifetime so closing the menu cannot cancel the tour.
@MainActor
final class GuideWindow: NSObject, NSWindowDelegate {
    private final class Card: NSPanel {
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { close() }
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
               event.charactersIgnoringModifiers == "w" {
                close()
                return true
            }
            return super.performKeyEquivalent(with: event)
        }
    }
    static var replayHint: String {
        L10n.t("可随时在「设置 → 关于」中重新查看引导", "Replay the tour anytime in Settings → About.")
    }

    private var hint: NSPanel?
    private var hideHint: Task<Void, Never>?

    private func dismissHint() {
        hideHint?.cancel()
        hideHint = nil
        hint?.orderOut(nil)
        hint = nil
    }

    private func showHint(on screen: NSScreen) {
        dismissHint()
        let bounds = screen.visibleFrame
        let size = CGSize(width: min(410, bounds.width), height: 52)
        let frame = CGRect(x: bounds.midX - size.width / 2, y: bounds.minY + 44, width: size.width, height: size.height)
        let banner = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        banner.isOpaque = false
        banner.hidesOnDeactivate = false
        banner.backgroundColor = .clear
        banner.ignoresMouseEvents = true
        banner.level = .floating
        banner.contentView = NSHostingView(rootView:
            Label(Self.replayHint, systemImage: "arrow.counterclockwise")
                .font(.callout).padding(.horizontal, 18).padding(.vertical, 11)
                .background(.regularMaterial, in: Capsule()).frame(width: size.width, height: size.height))
        hint = banner
        banner.orderFrontRegardless()
        hideHint = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
            self?.dismissHint()
        }
    }

    private var panel: NSPanel?
    private var completion: ((Bool) -> Void)?

    static func centeredFrame(in bounds: CGRect) -> CGRect {
        let width = min(550, max(1, bounds.width - 32))
        let height = min((width * 260 / 460).rounded() + 235, max(1, bounds.height - 32))
        return CGRect(x: floor(bounds.midX - width / 2), y: floor(bounds.midY - height / 2),
                      width: width, height: height)
    }

    func present(meter: Meter) {
        dismissHint()
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        if let panel {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let camera = NotchDisplay.screen.flatMap { GuideDisplay(screen: $0) }
        let guide = WelcomeGuide(layout: meter.tabLayout, hasNotch: camera != nil, display: camera)
        let frame = Self.centeredFrame(in: screen.visibleFrame)
        let card = Card(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        card.title = guide.step.title
        card.isFloatingPanel = false
        card.hidesOnDeactivate = false
        card.isReleasedWhenClosed = false
        card.isMovableByWindowBackground = true
        card.isOpaque = false
        card.backgroundColor = .clear
        card.hasShadow = true
        card.delegate = self
        panel = card
        completion = { [weak meter] apply in
            guard let meter else { return }
            let next = guide.finish(apply: apply, current: meter.tabLayout, defaults: .standard)
            if next != meter.tabLayout { meter.tabLayout = next }
        }
        let root = WelcomeGuideView(guide: guide) { [weak self] apply in
            self?.finish(apply)
            self?.panel?.close()
        }
        .frame(width: frame.width, height: frame.height)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.16)))
        card.contentView = NSHostingView(rootView: root)
        card.setFrame(frame, display: false)
        NSApp.activate(ignoringOtherApps: true)
        card.makeKeyAndOrderFront(nil)
    }

    private func finish(_ apply: Bool) {
        guard let action = completion else { return }
        completion = nil
        action(apply)
        if !apply, let screen = panel?.screen { showHint(on: screen) }
    }

    func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPanel, closed === panel else { return }
        finish(false)
        closed.contentView = nil
        panel = nil
    }
}
