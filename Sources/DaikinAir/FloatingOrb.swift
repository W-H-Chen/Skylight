import AppKit
import Combine
import SwiftUI

struct OrbPosition: Codable, Equatable {
    static let size: CGFloat = 36
    let display: UInt32
    let x: CGFloat
    let y: CGFloat

    init(_ point: CGPoint, on display: UInt32, in visible: CGRect) {
        self.display = display
        x = (point.x - visible.minX) / max(1, visible.width)
        y = (point.y - visible.minY) / max(1, visible.height)
    }

    func point(in visible: CGRect) -> CGPoint {
        CGPoint(x: visible.minX + visible.width * x, y: visible.minY + visible.height * y)
    }

    static func fit(center: CGPoint, size: CGSize, in visible: CGRect) -> CGRect {
        let w = min(size.width, visible.width)
        let h = min(size.height, visible.height)
        return CGRect(x: max(visible.minX, min(visible.maxX - w, (center.x - w/2).rounded())),
                      y: max(visible.minY, min(visible.maxY - h, (center.y - h/2).rounded())),
                      width: w, height: h)
    }

    @MainActor
    static func move(_ button: NSPanel, to center: CGPoint, in visible: CGRect) -> CGRect {
        let rect = fit(center: center, size: button.frame.size, in: visible)
        button.setFrameOrigin(rect.origin)
        return button.frame
    }

    static func card(near orb: CGRect, size: CGSize, in visible: CGRect) -> CGRect {
        let below = orb.minY - visible.minY
        let above = visible.maxY - orb.maxY
        var center = CGPoint(x: orb.midX, y: orb.midY)
        if max(below, above) >= size.height + 8 {
            center.y = below >= above ? orb.minY - 8 - size.height/2 : orb.maxY + 8 + size.height/2
        } else {
            center.x = orb.midX > visible.midX ? orb.minX - 8 - size.width/2 : orb.maxX + 8 + size.width/2
        }
        return fit(center: center, size: size, in: visible)
    }
}

struct OrbPress {
    static let delay = 0.28
    let start: CGPoint
    let time: TimeInterval
    private(set) var dragging = false

    mutating func action(_ point: CGPoint, at now: TimeInterval) -> Action {
        let held = now - time >= Self.delay
        let distance = hypot(point.x - start.x, point.y - start.y)
        // A drag often starts before the hold animation, especially on a
        // trackpad. Once it starts, returning to the origin is still a drag.
        if distance >= (held ? 1 : 4) { dragging = true }
        if dragging { return .drag }
        return held ? .hold : .tap
    }
    enum Action { case tap, hold, drag }
}

// Animate just the logo. Removing the moving branch tears down the
// repeating animation instead of leaving a hidden timeline running.
private struct OrbLogo: View {
    let rotating: Bool
    @MainActor private final class Motion: ObservableObject { @Published var turn = false }
    @StateObject private var motion = Motion()

    var body: some View {
        Group {
            if let icon = AppIconChoice.night.image {
                Image(nsImage: icon).resizable().interpolation(.high)
                    .frame(width: 36, height: 36)
                    .clipShape(Circle().inset(by: 5))
            } else {
                SkylightMenuBarGlyph(size: 21)
                    .foregroundStyle(AngularGradient(colors: [.blue, .purple, .pink, .yellow, .cyan, .blue], center: .center))
            }
        }
        .rotationEffect(.degrees(motion.turn ? 360 : 0))
        .onAppear {
            if rotating {
                withAnimation(.linear(duration: 5).repeatForever(autoreverses: false)) { motion.turn = true }
            }
        }
    }
}

struct CrystalOrb: View {
    var lifted = false
    var spinning = false
    var sampleAngle: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        ZStack {
            if opaque {
                Circle().fill(Color(red: 0.1, green: 0.19, blue: 0.26))
            } else if #available(macOS 26, *) {
                Circle().fill(.clear).glassEffect(.regular, in: .circle)
            } else {
                Circle().fill(.ultraThinMaterial)
            }
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(red: 0.04, green: 0.06, blue: 0.12).opacity(0.93),
                                                      Color(red: 0.11, green: 0.15, blue: 0.25).opacity(0.87),
                                                      .indigo.opacity(0.18)],
                                             center: .center, startRadius: 4, endRadius: 18))
                OrbLogo(rotating: spinning && !reduce)
                    .id(spinning && !reduce)
                    .rotationEffect(.degrees(reduce ? 0 : sampleAngle))
                    .blendMode(.screen)
            }.compositingGroup()
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.1), .white.opacity(0.6)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            Capsule().fill(.white.opacity(0.65)).frame(width: 9, height: 1.5)
                .rotationEffect(.degrees(-21)).offset(x: -5, y: -13)
        }
        .frame(width: OrbPosition.size, height: OrbPosition.size)
        .scaleEffect(lifted && !reduce ? 0.9 : 1)
        .animation(reduce ? nil : .easeOut(duration: 0.14), value: lifted)
        .accessibilityHidden(true)
    }
}

// Give the AppKit view ownership of the entire press sequence, including
// first clicks while another app is frontmost. Glass subviews only draw.
final class OrbControl: NSView {
    private let glass = NSHostingView(rootView: CrystalOrb())
    var toggle: (() -> Void)?
    var move: ((_ center: CGPoint, _ pointer: CGPoint, _ released: Bool) -> Void)?
    var showOptions: ((NSEvent) -> Void)?
    private var press: OrbPress?
    private var offset = CGPoint.zero
    private var hold: Task<Void, Never>?

    override init(frame: NSRect) {
        super.init(frame: frame)
        glass.sizingOptions = []
        glass.frame = bounds
        glass.autoresizingMask = [.width, .height]
        addSubview(glass)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { nil }
    override var mouseDownCanMoveWindow: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { toggle?(); return true }

    func setSpinning(_ spinning: Bool) {
        if glass.rootView.spinning != spinning { glass.rootView.spinning = spinning }
    }

    private func lift() {
        if !glass.rootView.lifted { glass.rootView.lifted = true }
    }

    func cancel() {
        hold?.cancel()
        hold = nil
        press = nil
        if glass.rootView.lifted { glass.rootView.lifted = false }
    }

    override func rightMouseDown(with event: NSEvent) {
        cancel()
        showOptions?(event)
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        guard let window else { return }
        cancel()
        let p = window.convertPoint(toScreen: event.locationInWindow)
        offset = CGPoint(x: window.frame.midX - p.x, y: window.frame.midY - p.y)
        press = OrbPress(start: p, time: event.timestamp)
        hold = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(OrbPress.delay)) } catch { return }
            self?.lift()
        }
    }

    override func mouseDragged(with event: NSEvent) { handle(event, releasing: false) }
    override func mouseUp(with event: NSEvent) { handle(event, releasing: true) }

    private func handle(_ event: NSEvent, releasing: Bool) {
        guard let window else { cancel(); return }
        let p = window.convertPoint(toScreen: event.locationInWindow)
        let action = press?.action(p, at: event.timestamp)
        if releasing { cancel() }
        if action == .drag {
            if !releasing { lift() }
            move?(CGPoint(x: p.x + offset.x, y: p.y + offset.y), p, releasing)
        } else if action == .tap && releasing { toggle?() }
    }
}

struct OrbCard: View {
    @ObservedObject var meter: Meter
    @ObservedObject var presentation: NotchPresentation
    let initial: NotchGeometry

    var body: some View {
        let layout = presentation.layout ?? initial
        NotchContent(meter: meter, awake: meter.awake, presentation: presentation,
                     initialGeometry: initial, refractionRegion: nil).pages
            .frame(width: layout.surface.width, height: layout.surface.height, alignment: .top)
            .background(LinearGradient(colors: [Color(white: 0.035), Color(white: 0.115)],
                                       startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.16)))
            .environment(\.colorScheme, .dark)
    }
}

private extension NSScreen {
    var orbID: UInt32 { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
}

@MainActor
final class FloatingOrb: NSObject {
    private static let key = "crystalOrbPosition"
    private weak var meter: Meter?
    private var tokens = Set<AnyCancellable>()
    private var openWindow: (() -> Void)?
    private var button: NotchPanel?
    private var visibility: AnyCancellable?
    private var card: NotchPanel?
    private var presentation = NotchPresentation()
    private var monitors: [Any] = []
    private var asleep = false
    private var navigation = NotchNavigation()
    private var swipe = NotchSwipe()
    private var trim: Task<Void, Never>?

    deinit {
        MainActor.assumeIsolated {
            hide()
            meter?.quota.observeOrbMotion(false)
            button?.orderOut(nil)
        }
    }

    func connect(_ meter: Meter, openWindow: @escaping () -> Void, openQuota: @escaping () -> Void) {
        self.meter = meter
        self.openWindow = openWindow
        meter.resetOrb = { [weak self] in
            UserDefaults.standard.removeObject(forKey: Self.key)
            self?.configure()
        }
        presentation.switchPage = { [weak self] in self?.choose($0) }
        presentation.openQuota = { [weak self] in self?.hide(); openQuota() }
        meter.$orbEnabled.combineLatest(meter.quota.$suspended, meter.$orbHiddenOn)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.configure() }.store(in: &tokens)
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {
            NotificationCenter.default.publisher(for: name).receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    if self?.meter?.orbHiddenOn != nil { self?.configure() }
                }.store(in: &tokens)
        }
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.configure() }.store(in: &tokens)
        meter.$animateOrb.combineLatest(meter.quota.$localBusy, meter.quota.$activityEnabled)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.syncMotion() }.store(in: &tokens)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.syncMotion() }.store(in: &tokens)
        meter.$notchShowQuota.combineLatest(meter.quota.$activity.map { $0?.tasks.count }.removeDuplicates(),
                                             meter.quota.$enabled, meter.quota.$profiles)
            .combineLatest(meter.quota.$displayPreferences)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.update() }.store(in: &tokens)
    }

    func setAsleep(_ asleep: Bool) { self.asleep = asleep; configure() }

    private func makePanel(_ frame: CGRect) -> NotchPanel {
        let window = NotchPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hidesOnDeactivate = false
        window.hasShadow = true
        window.isMovable = false
        return window
    }

    private func syncMotion() {
        guard let meter else { return }
        let enabled = meter.animateOrb && meter.orbEnabled && meter.quota.activityEnabled &&
            !asleep && !meter.quota.suspended && meter.orbHiddenOn == nil &&
            button?.occlusionState.contains(.visible) == true && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        meter.quota.observeOrbMotion(enabled)
        (button?.contentView as? OrbControl)?.setSpinning(enabled && meter.quota.localBusy)
    }

    private func configure() {
        hide()
        visibility = nil
        defer { syncMotion() }
        (button?.contentView as? OrbControl)?.cancel()
        button?.orderOut(nil)
        button = nil
        guard let meter, meter.orbEnabled, !meter.quota.suspended, !asleep,
              let primary = NSScreen.screens.first else { return }
        if let hidden = meter.orbHiddenOn {
            if Calendar.current.isDateInToday(hidden) { return }
            meter.orbHiddenOn = nil
            return
        }
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(OrbPosition.self, from: $0) }
        let match = NSScreen.screens.first { $0.orbID == saved?.display }
        let visible = (match ?? primary).visibleFrame
        let point = match.flatMap { _ in saved?.point(in: visible) } ?? CGPoint(x: visible.maxX - 40, y: visible.midY)
        let panel = makePanel(frame(point, in: visible))
        let host = OrbControl(frame: CGRect(origin: .zero, size: panel.frame.size))
        host.setAccessibilityLabel(L10n.t("Skylight 悬浮球", "Skylight orb"))
        host.toolTip = L10n.t("点按展开或收起，拖动移位，右键打开菜单", "Click to toggle, drag to move, right-click for options")
        host.toggle = { [weak self] in self?.toggle() }
        host.move = { [weak self] in self?.move($0, pointer: $1, released: $2) }
        host.showOptions = { [weak self, weak host] event in
            guard let self, let host else { return }
            self.hide()
            NSMenu.popUpContextMenu(self.optionsMenu(), with: event, for: host)
        }
        panel.contentView = host
        button = panel
        visibility = NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification, object: panel)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.syncMotion() }
        panel.orderFrontRegardless()
    }

    private func frame(_ point: CGPoint, in visible: CGRect) -> CGRect {
        OrbPosition.fit(center: point, size: CGSize(width: OrbPosition.size, height: OrbPosition.size), in: visible)
    }

    private func move(_ point: CGPoint, pointer: CGPoint, released: Bool) {
        guard let button, let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) })
                ?? button.screen else { return }
        if card != nil { hide() }
        let rect = OrbPosition.move(button, to: point, in: screen.visibleFrame)
        if released {
            let saved = OrbPosition(CGPoint(x: rect.midX, y: rect.midY), on: screen.orbID, in: screen.visibleFrame)
            if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: Self.key) }
        }
    }

    func optionsMenu() -> NSMenu {
        let menu = NSMenu(title: L10n.t("悬浮球", "Crystal Orb"))
        func add(_ title: String, _ symbol: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.target = self
            menu.addItem(item)
        }
        add(L10n.t("打开 Skylight", "Open Skylight"), "macwindow", #selector(openApp))
        menu.addItem(.separator())
        add(L10n.t("今日内隐藏", "Hide for Today"), "eye.slash", #selector(hideToday))
        add(L10n.t("停用悬浮球", "Disable Orb"), "minus.circle", #selector(disableOrb))
        add(L10n.t("悬浮球设置…", "Orb Settings…"), "gearshape", #selector(openSettings))
        return menu
    }

    @objc private func openApp() {
        if let meter, meter.editing { meter.setActiveTab(meter.returnTab, animated: false) }
        openWindow?()
    }

    @objc private func hideToday() { meter?.orbHiddenOn = Date() }
    @objc private func disableOrb() { meter?.orbEnabled = false }

    @objc private func openSettings() {
        guard let meter else { return }
        meter.settingsCategory = .activity
        meter.activitySection = .display
        meter.setActiveTab(.settings, animated: false)
        openWindow?()
    }

    private func layout(_ page: NotchPage, on screen: NSScreen, meter: Meter) -> NotchGeometry {
        NotchGeometry(screen: screen.visibleFrame, cutout: 0...64, height: 38, style: .black, page: page,
                      taskCount: meter.quota.activity?.tasks.count ?? 0, hasQuota: !meter.quota.targets.isEmpty, quotaRows: meter.quota.notchRows)
    }

    private func toggle() {
        if card != nil { hide(); return }
        guard let meter, let button, let screen = button.screen else { return }
        swipe = NotchSwipe()
        let page = navigation.opening(home: meter.panelHome, showAI: meter.notchShowQuota,
                                      activityEnabled: meter.quota.activityEnabled, sample: meter.quota.activity)
        let geometry = layout(page, on: screen, meter: meter)
        presentation.show(geometry, animated: false)
        presentation.expanded = true
        presentation.showReadings = true
        let frame = OrbPosition.card(near: button.frame, size: geometry.surface.size, in: screen.visibleFrame)
        let window = makePanel(frame)
        window.hasShadow = meter.notchShadow
        window.handleScroll = { [weak self] in self?.scroll($0) ?? false }
        let host = NSHostingView(rootView: OrbCard(meter: meter, presentation: presentation, initial: geometry))
        host.sizingOptions = []
        window.contentView = host
        card = window
        meter.quota.setOrb(meter.notchShowQuota ? geometry.page : nil)
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animate { window.alphaValue = 0 }
        window.orderFrontRegardless()
        if animate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.17
                window.animator().alphaValue = 1
            }
        }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let local = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            if event.window !== self?.button && event.window !== self?.card { self?.hide() }
            return event
        }) { monitors.append(local) }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            self?.hide()
        }) { monitors.append(global) }
    }

    private func scroll(_ e: NSEvent) -> Bool {
        guard let page = presentation.layout?.page, meter?.notchShowQuota == true else { return false }
        if let next = swipe.change(dx: e.scrollingDeltaX, dy: e.scrollingDeltaY, at: e.timestamp, phase: e.phase,
                                   momentum: !e.momentumPhase.isEmpty, page: page, inverted: e.isDirectionInvertedFromDevice,
                                   aiFirst: meter?.panelHome == .ai) {
            choose(next)
        }
        return swipe.capturesScroll
    }

    private func choose(_ page: NotchPage) {
        guard let meter, meter.notchShowQuota, page != presentation.layout?.page else { return }
        navigation.choose(page, tasks: meter.quota.activity?.tasks ?? [])
        update(page)
        if meter.notchHaptics && presentation.layout?.page == page {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private func update(_ requested: NotchPage? = nil) {
        guard let card, let button, let screen = button.screen, let meter, let current = presentation.layout else { return }
        if !meter.notchShowQuota { navigation = NotchNavigation() }
        let page = meter.notchShowQuota ? requested ?? (navigation.shouldFollow(meter.quota.activity) ? .ai : current.page) : .air
        meter.quota.setOrb(meter.notchShowQuota ? page : nil)
        let next = layout(page, on: screen, meter: meter)
        guard next.page != current.page || next.surface.size != current.surface.size else { return }
        let frame = OrbPosition.card(near: button.frame, size: next.surface.size, in: screen.visibleFrame)
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        trim?.cancel()
        presentation.show(next, animated: animate)
        if animate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = NotchPresentation.pageDuration
                card.animator().setFrame(frame, display: true)
            }
            trim = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(NotchPresentation.pageDuration + 0.04)) } catch { return }
                self?.presentation.finishSlide()
            }
        } else { card.setFrame(frame, display: true) }
    }

    private func hide() {
        guard let card else { return }
        trim?.cancel()
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        card.orderOut(nil)
        card.contentView = nil
        self.card = nil
        presentation.showReadings = false
        presentation.expanded = false
        presentation.show(nil, animated: false)
        meter?.quota.setOrb(nil)
    }
}
