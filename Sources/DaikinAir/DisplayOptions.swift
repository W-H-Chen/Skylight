import AppKit
import Combine
import SwiftUI

enum MenuReading: String, CaseIterable, Identifiable {
    case iconOnly, co2, tvoc, particulate, climate, traffic

    static func preference(_ value: String?) -> Self {
        value.flatMap(Self.init(rawValue:)) ?? .iconOnly
    }

    var id: Self { self }
    var title: String {
        switch self {
        case .iconOnly: return L10n.t("仅显示图标", "Icon Only")
        case .co2: return "CO₂"
        case .tvoc: return "TVOC"
        case .particulate: return "PM2.5 / PM10"
        case .climate: return L10n.t("温度 / 湿度", "Temp / Humidity")
        case .traffic: return L10n.t("实时网速", "Live Speed")
        }
    }

    var metrics: [Int] {
        switch self {
        case .co2: return [0]
        case .tvoc: return [5]
        case .particulate: return [1, 2]
        case .climate: return [3, 4]
        case .iconOnly, .traffic: return []
        }
    }

    func lines(_ display: DeviceDisplay, trafficDownBps: Double = 0, trafficUpBps: Double = 0) -> [String] {
        if self == .traffic {
            return [
                "↓ " + TrafficFormatter.compactSpeed(trafficDownBps),
                "↑ " + TrafficFormatter.compactSpeed(trafficUpBps)
            ]
        }
        return metrics.map { index in
            let number = display.readings.indices.contains(index) ? display.readings[index].number : nil
            let value: String
            if let number {
                switch index {
                case 3: value = String(format: "%.1f°", number)
                case 4: value = String(format: "%.0f%%", number)
                default: value = String(format: "%.0f", number)
                }
            } else {
                value = "—"
            }
            return titles[index] + " " + value
        }
    }
}

struct SkylightMenuBarGlyph: View {
    var ribbon = true
    var size: CGFloat = 15
    var body: some View {
        Canvas { context, bounds in
            context.scaleBy(x: bounds.width / 18, y: bounds.height / 18)
            if ribbon {
                context.translateBy(x: 9, y: 9)
                var fold = Path()
                fold.move(to: CGPoint(x: -4.9, y: -1.4))
                fold.addCurve(to: CGPoint(x: 0, y: -9), control1: CGPoint(x: -3.2, y: -3.1), control2: CGPoint(x: -4.2, y: -9))
                fold.addCurve(to: CGPoint(x: 3.5, y: -6), control1: CGPoint(x: 1.9, y: -9), control2: CGPoint(x: 3.3, y: -7.8))
                fold.addCurve(to: CGPoint(x: -1.1, y: -5.1), control1: CGPoint(x: 2.3, y: -7.9), control2: CGPoint(x: 0.4, y: -7.6))
                fold.addCurve(to: CGPoint(x: -4.9, y: -1.4), control1: CGPoint(x: -2.2, y: -3.3), control2: CGPoint(x: -3.3, y: -1.7))
                for _ in 0..<6 {
                    context.fill(fold, with: .foreground)
                    context.rotate(by: .degrees(60))
                }
                return
            }
            let stroke = StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)
            var arch = Path()
            arch.move(to: CGPoint(x: 2, y: 10))
            arch.addLine(to: CGPoint(x: 2, y: 8.5))
            arch.addCurve(to: CGPoint(x: 16, y: 8.5),
                          control1: CGPoint(x: 2, y: -0.83), control2: CGPoint(x: 16, y: -0.83))
            arch.addLine(to: CGPoint(x: 16, y: 10))
            context.stroke(arch, with: .foreground, style: stroke)
            context.fill(Path(ellipseIn: CGRect(x: 6.6, y: 5.1, width: 4.8, height: 4.8)), with: .foreground)
            var air = Path()
            air.move(to: CGPoint(x: 1.5, y: 13.5))
            air.addCurve(to: CGPoint(x: 16.5, y: 12.8),
                         control1: CGPoint(x: 7, y: 10), control2: CGPoint(x: 11, y: 16.3))
            air.move(to: CGPoint(x: 4, y: 16.4))
            air.addCurve(to: CGPoint(x: 13.5, y: 16.6),
                         control1: CGPoint(x: 7, y: 14.8), control2: CGPoint(x: 10, y: 17.5))
            context.stroke(air, with: .foreground, style: stroke)
        }
        .frame(width: size, height: size)
    }
}

enum MenuMark: Hashable {
    case hidden, dot, mono, on, off
    static func resolve(show: Bool, status: Bool, active: Bool) -> Self {
        if !show { return status && active ? .dot : .hidden }
        return status ? (active ? .on : .off) : .mono
    }
    var template: Bool { self == .mono || self == .hidden }
}

@MainActor
enum SkylightStatusArtwork {
    static let compactWidth: CGFloat = 10
    private struct Key: Hashable { let mark: MenuMark; let ribbon: Bool; let compact: Bool }
    private static var cache: [Key:NSImage] = [:]
    static func image(_ mark: MenuMark, ribbon: Bool, compact: Bool) -> NSImage {
        let key = Key(mark: mark, ribbon: ribbon, compact: compact)
        if let image = cache[key] { return image }
        let tint: Color = mark == .mono ? .black : (mark == .off ? .red : Color(red: 0.19, green: 0.84, blue: 0.42))
        let side: CGFloat = compact ? compactWidth : 20
        let renderer = ImageRenderer(content: SkylightMenuBarGlyph(ribbon: ribbon, size: compact ? 10 : 18)
            .foregroundStyle(tint).frame(width: side, height: side))
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(systemSymbolName: "sun.horizon", accessibilityDescription: "Skylight") ?? NSImage()
        image.isTemplate = !compact && mark.template
        cache[key] = image
        return image
    }
}

struct MenuReadingLabel: View {
    var choice: MenuReading
    var display: DeviceDisplay
    let lines: [String]

    var body: some View {
        Group {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines.indices, id: \.self) { index in
                    Text(lines[index])
                        .font(.system(size: lines.count == 1 ? 12 : 9, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                }
            }
        }
        .opacity((choice != .traffic && display.stale) ? 0.62 : 1)
        .accessibilityLabel(lines.joined(separator: "，") + ((choice != .traffic && display.stale) ? L10n.t("，离线", ", Offline") : ""))
    }
}

enum NotchStyle: String, CaseIterable, Identifiable {
    case black, gradient, liquid

    var id: Self { self }
    var title: String {
        switch self {
        case .black: return L10n.t("风格 1 · 纯黑", "Style 1 · Pure Black")
        case .gradient: return L10n.t("风格 2 · 渐变", "Style 2 · Gradient")
        case .liquid: return L10n.t("风格 3 · 液态玻璃", "Style 3 · Liquid Glass")
        }
    }
}

enum NotchPage: Equatable {
    case air, ai
}

struct NotchGeometry {
    static let shoulder: CGFloat = 11
    static let liquidCorner: CGFloat = 28

    let cutout: CGRect
    let surface: CGRect
    let window: CGRect
    let entry: CGRect
    let stay: CGRect
    let style: NotchStyle
    let page: NotchPage

    init(screen: CGRect, cutout: ClosedRange<CGFloat>, height: CGFloat, style: NotchStyle = .gradient,
         page: NotchPage = .air, taskCount: Int = 0) {
        self.style = style
        self.page = page
        self.cutout = CGRect(x: cutout.lowerBound, y: screen.maxY - height,
                             width: cutout.upperBound - cutout.lowerBound, height: height)
        let extraRim: CGFloat = style == .liquid ? 8 : 0
        let width = (page == .air ? max(312, self.cutout.width + 24) : max(426, self.cutout.width + 188)) + 2 * extraRim
        let aiHeight: CGFloat = taskCount <= 0 ? 116 : (taskCount == 1 ? 132 : 174)
        let extensionHeight: CGFloat = (page == .air ? 108 : aiHeight) + extraRim
        surface = CGRect(x: self.cutout.midX - width / 2, y: self.cutout.minY - extensionHeight,
                         width: width, height: height + extensionHeight)
        window = CGRect(x: surface.minX - 44, y: surface.minY - 52,
                        width: surface.width + 88, height: surface.height + 52)
        entry = self.cutout.insetBy(dx: -7, dy: -6)
        stay = surface.insetBy(dx: -6, dy: -8)
    }
}

private enum NotchInkHalo {
    // Soft radial gradient with bilinear interpolation looks identical at 1x while cutting CPU & RAM 4x.
    static let scale: CGFloat = 1

    @MainActor private static var cache: [HaloKey: CGImage] = [:]
    @MainActor private static var cacheOrder: [HaloKey] = []

    private struct HaloKey: Hashable {
        let width: Int
        let height: Int
        let cutoutW: Int
        let cutoutH: Int
        let quantizedAmount: Int
    }

    @MainActor
    static func cached(size: CGSize, cutout: CGSize, amount: Double) -> CGImage? {
        let clamped = min(1.0, max(0.0, amount))
        guard clamped > 0.002 else { return nil }
        let quantized = Int((clamped * 100).rounded())
        let key = HaloKey(
            width: Int((size.width * scale).rounded(.up)),
            height: Int((size.height * scale).rounded(.up)),
            cutoutW: Int((cutout.width * 10).rounded()),
            cutoutH: Int((cutout.height * 10).rounded()),
            quantizedAmount: quantized
        )
        if let existing = cache[key] { return existing }
        guard let built = image(size: size, cutout: cutout, amount: Double(quantized) / 100.0) else { return nil }
        if cacheOrder.count >= 16, let evicted = cacheOrder.first {
            cacheOrder.removeFirst()
            cache.removeValue(forKey: evicted)
        }
        cache[key] = built
        cacheOrder.append(key)
        return built
    }

    static func image(size: CGSize, cutout: CGSize, amount: Double) -> CGImage? {
        let clamped = min(1.0, max(0.0, amount))
        guard clamped > 0.002 else { return nil }
        let pixelWidth = Int((size.width * scale).rounded(.up))
        let pixelHeight = Int((size.height * scale).rounded(.up))
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }

        let corner: CGFloat = 10
        let flatHalfWidth = max(0, cutout.width / 2 - corner)
        let baseFeather = max(1, (size.height - cutout.height) * 0.86)
        // Proportional scaling: 50% (0.5) = 1.0x original range; 0%..100% scales X & Y spread in lockstep.
        let proportional = CGFloat(clamped * 2.0)
        let feather = max(0.5, baseFeather * proportional)
        let innerSpan = feather * 0.74
        let outerSpan = feather * 1.20

        let fadeT = CGFloat(min(1.0, clamped / 0.12))
        let masterOpacity = fadeT * fadeT * (3.0 - 2.0 * fadeT)

        // 16-bit RGBA64 (65,536 gray levels per channel) + C2-continuous dual-quintic curve for rich, band-free black-to-gray gradations.
        var pixels = [UInt16](repeating: 0, count: pixelWidth * pixelHeight * 4)
        for row in 0..<pixelHeight {
            let y = (CGFloat(row) + 0.5) / scale
            let down = max(0, y - cutout.height + corner)
            for col in 0..<pixelWidth {
                let x = (CGFloat(col) + 0.5) / scale - size.width / 2
                let out = max(0, abs(x) - flatHalfWidth)
                let rawDist = max(0, hypot(out * 1.16, down) - corner)

                let p1 = min(1.0, rawDist / innerSpan)
                let s1 = 1.0 - p1 * p1 * p1 * (p1 * (6.0 * p1 - 15.0) + 10.0)

                let p2 = min(1.0, rawDist / outerSpan)
                let s2 = 1.0 - p2 * p2 * p2 * (p2 * (6.0 * p2 - 15.0) + 10.0)

                let opacity = masterOpacity * (0.56 * s1 + 0.44 * s2)
                let dither = (CGFloat(((row * 73 + col * 37) & 15)) / 15.0 - 0.5) / 65535.0
                let finalAlpha = min(1.0, max(0.0, opacity + dither))
                pixels[(row * pixelWidth + col) * 4 + 3] = UInt16((finalAlpha * 65535.0).rounded())
            }
        }
        let data = pixels.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let bitmapInfo = CGBitmapInfo(
            rawValue: CGBitmapInfo.byteOrder16Little.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        )
        return CGImage(width: pixelWidth, height: pixelHeight, bitsPerComponent: 16, bitsPerPixel: 64,
                       bytesPerRow: pixelWidth * 8, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: bitmapInfo, provider: provider, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent)
    }
}

struct NotchHover {
    private static let dwell = 0.13
    private static let leaveDelay = 0.34
    private(set) var expanded = false
    private var transitionAt: TimeInterval?

    mutating func setExpanded(_ value: Bool) {
        expanded = value
        transitionAt = nil
    }

    mutating func update(at time: TimeInterval, point: CGPoint, geometry: NotchGeometry) -> Bool? {
        let inside = (expanded ? geometry.stay : geometry.entry).contains(point)
        guard inside != expanded else {
            transitionAt = nil
            return nil
        }
        guard let start = transitionAt else {
            transitionAt = time
            return nil
        }
        guard time - start >= (expanded ? Self.leaveDelay : Self.dwell) else { return nil }
        expanded = inside
        transitionAt = nil
        return expanded
    }
}

struct NotchSwipe {
    private var horizontal: CGFloat = 0
    private var vertical: CGFloat = 0
    private var consumed = false
    private var last: TimeInterval?

    mutating func change(dx: CGFloat, dy: CGFloat, at time: TimeInterval, phase: NSEvent.Phase,
                         momentum: Bool, page: NotchPage, inverted: Bool = true) -> NotchPage? {
        guard !momentum else { return nil }
        if phase.contains(.began) || last.map({ time - $0 > 0.28 }) != false {
            horizontal = 0
            vertical = 0
            consumed = false
        }
        last = time
        guard !consumed, !phase.contains(.ended), !phase.contains(.cancelled) else { return nil }
        // Match the physical swipe in the help text with either scrolling preference.
        horizontal += inverted ? dx : -dx
        vertical += abs(dy)
        if vertical >= 18 && vertical > abs(horizontal) { consumed = true }
        guard abs(horizontal) >= 34, abs(horizontal) > vertical * 1.6, !consumed else { return nil }
        consumed = true
        let destination: NotchPage = horizontal < 0 ? .ai : .air
        return destination != page ? destination : nil
    }
}

private final class NotchPanel: NSPanel {
    var handleScroll: ((NSEvent) -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, event.hasPreciseScrollingDeltas, handleScroll?(event) == true { return }
        super.sendEvent(event)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchClickThroughHostingView<Content: View>: NSHostingView<Content> {
    var surfaceSize: CGSize = .zero
    var surfaceXInset: CGFloat = 0

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        let activeRect: CGRect
        if isFlipped {
            activeRect = CGRect(x: surfaceXInset, y: 0, width: surfaceSize.width, height: surfaceSize.height)
        } else {
            activeRect = CGRect(
                x: surfaceXInset,
                y: bounds.height - surfaceSize.height,
                width: surfaceSize.width,
                height: surfaceSize.height
            )
        }
        guard activeRect.contains(local) else { return nil }
        return super.hitTest(point)
    }
}

@MainActor
final class NotchPresentation: ObservableObject {
    @Published var expanded = false
    @Published var showReadings = false
    @Published var windowNumber: Int?
    var switchPage: ((NotchPage) -> Void)?
    var openQuota: (() -> Void)?
}

@MainActor
final class NotchDisplay: ObservableObject {
    private weak var meter: Meter?
    private var panel: NotchPanel?
    private var config: AnyCancellable?
    private var editingSub: AnyCancellable?
    private var tasksSub: AnyCancellable?
    private var pageSub: AnyCancellable?
    private var swipe = NotchSwipe()
    private var followOnOpen = false
    private var preferredPage: NotchPage = .air
    private var returnGrace: TimeInterval = 0
    private var screens: AnyCancellable?
    private var timer: Timer?
    private var revealTask: Task<Void, Never>?
    private var hideTask: Task<Void, Never>?
    private var geometry: NotchGeometry?
    private var refractionRegion: NotchRefractionRegion?
    private var hover = NotchHover()
    private let presentation = NotchPresentation()

    deinit {
        MainActor.assumeIsolated {
            timer?.invalidate()
            revealTask?.cancel()
            hideTask?.cancel()
            meter?.quota.setNotch(nil)
        }
    }

    func connect(_ meter: Meter, openQuota: @escaping () -> Void) {
        self.meter = meter
        presentation.switchPage = { [weak self] page in self?.choose(page) }
        presentation.openQuota = { [weak self] in
            self?.hover.setExpanded(false)
            self?.close()
            openQuota()
        }
        tasksSub = meter.quota.$activity.map { $0?.tasks.count }.removeDuplicates()
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.syncTasks() }
        pageSub = meter.$notchShowQuota.removeDuplicates().receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                if !enabled {
                    self.preferredPage = .air
                    self.followOnOpen = false
                    self.resize(.air)
                }
                self.updateSampling()
            }
        config = meter.$notchEnabled.removeDuplicates().combineLatest(meter.$notchStyle.removeDuplicates())
            .sink { [weak self] enabled, style in
                self?.configure(enabled: enabled, style: style)
            }
        editingSub = meter.$activeTab.removeDuplicates()
            .combineLatest(meter.$settingsCategory.removeDuplicates(), meter.$notchPreview.removeDuplicates())
            .sink { [weak self] _, _, _ in
                Task { @MainActor in self?.syncEditingPreview() }
            }
        screens = NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self, weak meter] _ in
                guard let meter else { return }
                self?.configure(enabled: meter.notchEnabled, style: meter.notchStyle)
            }
    }

    static var screen: NSScreen? {
        NSScreen.screens.first {
            $0.safeAreaInsets.top > 0 && $0.auxiliaryTopLeftArea != nil && $0.auxiliaryTopRightArea != nil
        }
    }

    private var isSettingsPreviewActive: Bool {
        guard let meter, meter.notchPreview, meter.activeTab == .settings else { return false }
        let hasVisibleWindow = NSApp.windows.contains { window in
            window !== panel && window.isVisible && window.canBecomeKey
        }
        guard hasVisibleWindow else { return false }
        return meter.settingsCategory == .appearance
    }

    private func syncEditingPreview() {
        guard let geometry else { return }
        if isSettingsPreviewActive {
            if !hover.expanded || panel?.isVisible != true {
                hover.setExpanded(true)
                open(in: geometry)
            }
        } else if hover.expanded && !geometry.stay.contains(NSEvent.mouseLocation) {
            hover.setExpanded(false)
            close()
        } else {
            trackPointer()
        }
    }

    private func configure(enabled: Bool, style: NotchStyle) {
        meter?.quota.setNotch(nil)
        followOnOpen = false
        swipe = NotchSwipe()
        returnGrace = 0
        timer?.invalidate()
        timer = nil
        revealTask?.cancel()
        revealTask = nil
        hideTask?.cancel()
        hideTask = nil
        panel?.orderOut(nil)
        panel = nil
        hover = NotchHover()
        presentation.expanded = false
        presentation.showReadings = false
        presentation.windowNumber = nil
        geometry = nil
        refractionRegion = nil
        guard enabled, let screen = Self.screen,
              let left = screen.auxiliaryTopLeftArea?.maxX,
              let right = screen.auxiliaryTopRightArea?.minX, right > left else { return }
        let geometry = NotchGeometry(screen: screen.frame, cutout: left...right, height: screen.safeAreaInsets.top,
                                     style: style)
        self.geometry = geometry
        if style == .liquid { refractionRegion = NotchRefractionRegion(screen: screen, surface: geometry.surface) }
        schedulePointerTimer(fast: false)
        if isSettingsPreviewActive {
            hover.setExpanded(true)
            open(in: geometry, immediate: true)
        }
    }

    private var timerFast = false

    private func schedulePointerTimer(fast: Bool) {
        if timer?.isValid == true && timerFast == fast { return }
        timer?.invalidate()
        timerFast = fast
        let interval = fast ? (1.0 / 12.0) : 0.35
        let newTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.trackPointer()
            }
        }
        newTimer.tolerance = fast ? 0.012 : 0.08
        RunLoop.main.add(newTimer, forMode: .common)
        self.timer = newTimer
    }

    private func trackPointer() {
        guard let geometry else { return }
        if isSettingsPreviewActive {
            schedulePointerTimer(fast: false)
            if !hover.expanded || panel?.isVisible != true {
                hover.setExpanded(true)
                open(in: geometry)
            }
            return
        }
        let point = NSEvent.mouseLocation
        let nearTop = hover.expanded || point.y >= geometry.entry.minY - 120
        schedulePointerTimer(fast: nearTop)
        if hover.expanded && ProcessInfo.processInfo.systemUptime < returnGrace { return }
        guard let opening = hover.update(at: ProcessInfo.processInfo.systemUptime,
                                         point: point, geometry: geometry) else { return }
        if opening { open(in: geometry) } else { close() }
    }

    private func updateSampling() {
        guard let meter else { return }
        guard hover.expanded, meter.notchShowQuota, let geometry else {
            meter.quota.setNotch(nil)
            return
        }
        meter.quota.setNotch(geometry.page == .ai ? .ai : .air)
    }

    private func syncTasks() {
        guard let meter, hover.expanded, meter.notchShowQuota else { return }
        if followOnOpen, let sample = meter.quota.activity {
            followOnOpen = false
            if !sample.tasks.isEmpty { resize(.ai) }
        } else if geometry?.page == .ai { resize(.ai) }
    }

    private func choose(_ page: NotchPage) {
        guard hover.expanded, meter?.notchShowQuota == true else { return }
        preferredPage = page
        followOnOpen = false
        resize(page)
    }

    private func scroll(_ event: NSEvent) -> Bool {
        guard hover.expanded, let geometry, let panel, meter?.notchShowQuota == true,
              geometry.surface.contains(panel.convertPoint(toScreen: event.locationInWindow)) else { return false }
        if let page = swipe.change(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY, at: event.timestamp,
                                   phase: event.phase, momentum: !event.momentumPhase.isEmpty, page: geometry.page,
                                   inverted: event.isDirectionInvertedFromDevice) {
            choose(page)
            return true
        }
        return false
    }

    private func resize(_ page: NotchPage) {
        guard let meter, let screen = Self.screen, let old = geometry else { return }
        let next = NotchGeometry(screen: screen.frame, cutout: old.cutout.minX...old.cutout.maxX,
                                 height: old.cutout.height, style: old.style, page: page,
                                 taskCount: meter.quota.activity?.tasks.count ?? 0)
        guard next.surface != old.surface || old.page != page else { return }
        geometry = next
        if old.page == .ai && page == .air {
            // The back button can be just outside the narrower air surface.
            returnGrace = ProcessInfo.processInfo.systemUptime + 0.5
        }
        updateSampling()
        guard let panel, let host = panel.contentView as? NotchClickThroughHostingView<NotchContent> else { return }
        host.surfaceSize = next.surface.size
        host.surfaceXInset = next.surface.minX - next.window.minX
        host.rootView = NotchContent(meter: meter, awake: meter.awake, presentation: presentation, geometry: next,
                                     refractionRegion: refractionRegion)
        panel.setFrame(next.window, display: true, animate: false)
        host.layoutSubtreeIfNeeded()
    }

    private func open(in initial: NotchGeometry, immediate: Bool = false) {
        hideTask?.cancel()
        hideTask = nil
        guard let meter else { return }
        swipe = NotchSwipe()
        returnGrace = 0
        let page = meter.notchShowQuota ? preferredPage : .air
        followOnOpen = page == .air && meter.notchShowQuota && meter.notchFollowTasks &&
            meter.quota.activityEnabled && !isSettingsPreviewActive
        resize(page)
        updateSampling()
        syncTasks()
        let geometry = self.geometry ?? initial
        let wasVisible = panel?.isVisible == true
        if panel == nil {
            let panel = NotchPanel(contentRect: geometry.window, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.ignoresMouseEvents = true
            panel.handleScroll = { [weak self] in self?.scroll($0) ?? false }
            let hosting = NotchClickThroughHostingView(rootView: NotchContent(
                meter: meter, awake: meter.awake, presentation: presentation, geometry: geometry,
                refractionRegion: refractionRegion
            ))
            hosting.surfaceXInset = geometry.surface.minX - geometry.window.minX
            hosting.surfaceSize = geometry.surface.size
            hosting.sizingOptions = []
            panel.contentView = hosting
            panel.setFrame(geometry.window, display: false)
            self.panel = panel
        }
        panel?.ignoresMouseEvents = false
        panel?.orderFrontRegardless()
        if let num = panel?.windowNumber, num > 0 {
            presentation.windowNumber = num
        }
        panel?.contentView?.layoutSubtreeIfNeeded()
        let reduceMotion = immediate || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        revealTask?.cancel()
        revealTask = nil
        if !wasVisible && !reduceMotion {
            // Let the first collapsed frame reach the window before starting the morph.
            revealTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(18))
                guard !Task.isCancelled else { return }
                self?.reveal(reduceMotion: false)
            }
        } else {
            reveal(reduceMotion: reduceMotion)
        }
    }

    private func reveal(reduceMotion: Bool) {
        withAnimation(reduceMotion ? nil : .timingCurve(0.20, 0.78, 0.28, 1, duration: 0.30)) {
            presentation.expanded = true
        }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.17).delay(0.075)) {
            presentation.showReadings = true
        }
    }

    private func close() {
        followOnOpen = false
        meter?.quota.setNotch(nil)
        panel?.ignoresMouseEvents = true
        revealTask?.cancel()
        revealTask = nil
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? nil : .easeIn(duration: 0.10)) {
            presentation.showReadings = false
        }
        withAnimation(reduceMotion ? nil : .timingCurve(0.45, 0, 0.72, 0.32, duration: 0.24)) {
            presentation.expanded = false
        }
        if reduceMotion {
            panel?.orderOut(nil)
        } else {
            hideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(260))
                guard !Task.isCancelled else { return }
                self?.panel?.orderOut(nil)
            }
        }
    }
}

private struct NotchSilhouette: Shape {
    var shoulder: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(shoulder, radius) }
        set { shoulder = newValue.first; radius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let shoulder = min(shoulder, rect.width / 6, rect.height / 3)
        let radius = min(radius, rect.height / 2, rect.width / 2 - shoulder)
        let left = rect.minX + shoulder
        let right = rect.maxX - shoulder
        let tangent = radius * 0.5522847498
        let shoulderTangent = shoulder * 0.5522847498
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addCurve(to: CGPoint(x: right, y: rect.minY + shoulder),
                      control1: CGPoint(x: rect.maxX - shoulderTangent, y: rect.minY),
                      control2: CGPoint(x: right, y: rect.minY + shoulder - shoulderTangent))
        path.addLine(to: CGPoint(x: right, y: rect.maxY - radius))
        path.addCurve(to: CGPoint(x: right - radius, y: rect.maxY),
                      control1: CGPoint(x: right, y: rect.maxY - radius + tangent),
                      control2: CGPoint(x: right - radius + tangent, y: rect.maxY))
        path.addLine(to: CGPoint(x: left + radius, y: rect.maxY))
        path.addCurve(to: CGPoint(x: left, y: rect.maxY - radius),
                      control1: CGPoint(x: left + radius - tangent, y: rect.maxY),
                      control2: CGPoint(x: left, y: rect.maxY - radius + tangent))
        path.addLine(to: CGPoint(x: left, y: rect.minY + shoulder))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY),
                      control1: CGPoint(x: left, y: rect.minY + shoulder - shoulderTangent),
                      control2: CGPoint(x: rect.minX + shoulderTangent, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

private struct LiquidUniformBlur: NSViewRepresentable {
    let silhouette: NotchSilhouette

    func makeNSView(context: Context) -> UniformSurfaceBlurView {
        let view = UniformSurfaceBlurView()
        view.blendingMode = .behindWindow
        view.material = .fullScreenUI
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        view.silhouette = silhouette
        return view
    }

    func updateNSView(_ view: UniformSurfaceBlurView, context: Context) {
        view.silhouette = silhouette
    }
}

private final class UniformSurfaceBlurView: NSVisualEffectView {
    var silhouette = NotchSilhouette(shoulder: 0, radius: 5) {
        didSet {
            if oldValue.shoulder != silhouette.shoulder || oldValue.radius != silhouette.radius {
                needsLayout = true
            }
        }
    }
    private var maskSize = CGSize.zero
    private var maskShoulder: CGFloat = -1
    private var maskRadius: CGFloat = -1

    override func layout() {
        super.layout()
        let size = bounds.size
        guard size.width > 0, size.height > 0,
              size != maskSize || silhouette.shoulder != maskShoulder || silhouette.radius != maskRadius else { return }
        maskSize = size
        maskShoulder = silhouette.shoulder
        maskRadius = silhouette.radius
        let shape = silhouette
        maskImage = NSImage(size: size, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.white.cgColor)
            context.addPath(shape.path(in: rect).cgPath)
            context.fillPath()
            return true
        }
    }
}

private struct NotchLiquidSurface: View {
    let silhouette: NotchSilhouette
    let geometry: NotchGeometry
    let refractedPicture: CGImage?
    let refractionScale: CGFloat
    let darkening: Double
    let blur: Double
    let haloAmount: Double
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { viewport in
            ZStack(alignment: .top) {
                if reduceTransparency {
                    Color(red: 0.12, green: 0.15, blue: 0.18)
                } else if let picture = refractedPicture {
                    Image(decorative: picture, scale: refractionScale)
                        .resizable()
                        .frame(width: geometry.surface.width, height: geometry.surface.height)
                        .frame(width: viewport.size.width, height: viewport.size.height, alignment: .top)
                } else {
                    // Uniform fallback (no artificial white border or bottom brightening) when Screen Recording is not yet authorized.
                    if blur > 0.005 {
                        LiquidUniformBlur(silhouette: silhouette)
                            .opacity(min(1.0, pow(blur, 0.75)))
                    }
                    Color.black.opacity(min(1.0, max(0.0, darkening)))
                }
                if !reduceTransparency,
                   let halo = NotchInkHalo.cached(size: geometry.surface.size, cutout: geometry.cutout.size,
                                                  amount: haloAmount) {
                    Image(decorative: halo, scale: NotchInkHalo.scale)
                        .resizable()
                        .frame(width: geometry.surface.width, height: geometry.surface.height)
                        .frame(width: viewport.size.width, height: viewport.size.height, alignment: .top)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct NotchBackdrop: View {
    let style: NotchStyle
    let silhouette: NotchSilhouette
    let geometry: NotchGeometry
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if style == .black {
                Color.black
            } else {
                GeometryReader { viewport in
                    let seam = min(1, geometry.cutout.height / max(1, viewport.size.height))
                    let transition = 1 - seam
                    ZStack {
                        if reduceTransparency {
                            Color(red: 0.12, green: 0.15, blue: 0.18)
                        } else {
                            NotchBlur(silhouette: silhouette)
                            RadialGradient(
                                colors: [Color(red: 0.48, green: 0.73, blue: 0.94).opacity(0.21), .clear],
                                center: UnitPoint(x: 0.63, y: 0.80), startRadius: 4, endRadius: 110
                            )
                        }
                        LinearGradient(stops: tintStops(seam: seam, transition: transition),
                                       startPoint: .top, endPoint: .bottom)
                        silhouette.stroke(
                            LinearGradient(stops: [
                                .init(color: .clear, location: seam),
                                .init(color: .white.opacity(0.10), location: seam + transition * 0.65),
                                .init(color: .white.opacity(0.27), location: 1)
                            ], startPoint: .top, endPoint: .bottom),
                            lineWidth: 1
                        )
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func tintStops(seam: CGFloat, transition: CGFloat) -> [Gradient.Stop] {
        return [
            .init(color: .black, location: 0),
            .init(color: .black, location: seam),
            .init(color: .black.opacity(0.73), location: seam + transition * 0.23),
            .init(color: Color(red: 0.035, green: 0.055, blue: 0.077).opacity(0.46),
                  location: seam + transition * 0.66),
            .init(color: Color(red: 0.05, green: 0.08, blue: 0.11).opacity(0.32), location: 1)
        ]
    }
}

private struct NotchBlur: NSViewRepresentable {
    let silhouette: NotchSilhouette

    func makeNSView(context: Context) -> SurfaceBlurView {
        let view = SurfaceBlurView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        view.silhouette = silhouette
        return view
    }

    func updateNSView(_ view: SurfaceBlurView, context: Context) {
        view.silhouette = silhouette
    }
}

private final class SurfaceBlurView: NSVisualEffectView {
    var silhouette = NotchSilhouette(shoulder: 0, radius: 5) {
        didSet {
            if oldValue.shoulder != silhouette.shoulder || oldValue.radius != silhouette.radius {
                needsLayout = true
            }
        }
    }
    private var maskSize = CGSize.zero
    private var maskShoulder: CGFloat = -1
    private var maskRadius: CGFloat = -1

    override func layout() {
        super.layout()
        let size = bounds.size
        guard size.width > 0, size.height > 0,
              size != maskSize || silhouette.shoulder != maskShoulder || silhouette.radius != maskRadius else { return }
        maskSize = size
        maskShoulder = silhouette.shoulder
        maskRadius = silhouette.radius
        let shape = silhouette
        maskImage = NSImage(size: size, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let colors = [0.94, 0.82, 0.56].map { NSColor.white.withAlphaComponent($0).cgColor }
            guard let mask = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: colors as CFArray, locations: [0, 0.55, 1]) else { return false }
            context.addPath(shape.path(in: rect).cgPath)
            context.clip()
            context.drawLinearGradient(mask, start: CGPoint(x: rect.midX, y: rect.minY),
                                       end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
            return true
        }
    }
}

private struct NotchDepthShadow: View {
    let silhouette: NotchSilhouette

    var body: some View {
        ZStack {
            silhouette.fill(.black)
                .shadow(color: .black.opacity(0.45), radius: 19, x: 0, y: 13)
            silhouette.fill(.black)
                .shadow(color: .black.opacity(0.33), radius: 6, x: 0, y: 5)
            silhouette.fill(.black)
                .blendMode(.destinationOut)
        }
        .compositingGroup()
        .accessibilityHidden(true)
    }
}

private struct RefractionTaskKey: Equatable {
    let active: Bool
    let windowNumber: Int?
    let retryToken: Int
}

@MainActor
private final class NotchShoulderHoverState: ObservableObject {
    @Published var hovering = false
}

private struct NotchAwakeShoulderButton: View {
    @ObservedObject var awake: AwakeManager
    let fallbackAccent: Color
    @StateObject private var hoverState = NotchShoulderHoverState()

    var body: some View {
        let active = awake.isActive
        let ledColor = awake.ledState.color
        let fgColor: Color = active ? ledColor : (hoverState.hovering ? .white : fallbackAccent.opacity(0.92))
        let bgColor: Color = active
            ? ledColor.opacity(hoverState.hovering ? 0.28 : 0.18)
            : Color.white.opacity(hoverState.hovering ? 0.14 : 0.0)
        let borderColor: Color = active
            ? ledColor.opacity(0.45)
            : Color.white.opacity(hoverState.hovering ? 0.20 : 0.0)

        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                awake.toggle(source: .notch)
            }
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(active ? ledColor : Color.white.opacity(hoverState.hovering ? 0.45 : 0.24))
                    .frame(width: 5.5, height: 5.5)
                    .shadow(color: active ? ledColor.opacity(0.85) : .clear, radius: 3)
                Text(L10n.t("常醒", "Awake")).lineLimit(1).minimumScaleFactor(0.72)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(fgColor)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(bgColor, in: Capsule())
            .overlay(Capsule().strokeBorder(borderColor, lineWidth: 0.7))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoverState.hovering = hovering
            }
        }
        .help(
            active
                ? L10n.t("常醒已开启（点击关闭）", "Awake is On (Click to Turn Off)")
                : L10n.t("常醒已关闭（点击开启）", "Awake is Off (Click to Turn On)")
        )
    }
}

struct NotchContent: View {
    @ObservedObject var meter: Meter
    @ObservedObject var awake: AwakeManager
    @ObservedObject var presentation: NotchPresentation
    let geometry: NotchGeometry
    let refractionRegion: NotchRefractionRegion?
    @StateObject private var refractionFrames = NotchRefractionFrames()
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let accent = Color(red: 0.50, green: 0.85, blue: 0.74)

    var body: some View {
        let expanded = presentation.expanded
        let radius: CGFloat = geometry.style == .liquid ? NotchGeometry.liquidCorner : 19
        let shape = NotchSilhouette(shoulder: expanded ? NotchGeometry.shoulder : 0,
                                    radius: expanded ? radius : 5)
        // Keep screen sampling confined to the existing air surface. The wider AI page
        // uses the same native blur fallback even when Screen Recording is authorized.
        let refractionActive = geometry.page == .air && geometry.style == .liquid && !reduceTransparency && presentation.showReadings
        let glassParams = LiquidGlassParameters(darkening: meter.liquidDarkening, blur: meter.liquidBlur)
        let captureKey = RefractionTaskKey(active: refractionActive,
                                           windowNumber: presentation.windowNumber,
                                           retryToken: meter.refractionRetryToken)
        ZStack(alignment: .top) {
            if geometry.style == .liquid {
                NotchLiquidSurface(
                    silhouette: shape,
                    geometry: geometry,
                    refractedPicture: refractionActive ? refractionFrames.picture : nil,
                    refractionScale: refractionRegion?.scale ?? 2,
                    darkening: meter.liquidDarkening,
                    blur: meter.liquidBlur,
                    haloAmount: meter.liquidHalo
                )
            } else {
                NotchBackdrop(style: geometry.style, silhouette: shape, geometry: geometry)
            }
            Group {
                if geometry.page == .ai {
                    NotchQuotaView(monitor: meter.quota, geometry: geometry, presentation: presentation,
                                   canOpenQuota: meter.tabLayout.visible.contains(.quota))
                        .background(Color.black.opacity(geometry.style == .black ? 0 : 0.36))
                } else {
                    let display = meter.displayed
                    VStack(spacing: 3) {
                        shoulders(display)
                        readings(display)
                    }
                }
            }
                .frame(width: geometry.surface.width, height: geometry.surface.height, alignment: .top)
                .offset(y: presentation.showReadings ? 0 : -5)
                .opacity(presentation.showReadings ? 1 : 0)
        }
        .frame(width: expanded ? geometry.surface.width : max(1, geometry.cutout.width - 4),
               height: expanded ? geometry.surface.height : max(1, geometry.cutout.height - 2),
               alignment: .top)
        .clipShape(shape)
        .background {
            if meter.notchShadow {
                NotchDepthShadow(silhouette: shape)
                    .opacity(expanded ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: glassParams) { newParams in
            refractionFrames.updateParameters(newParams, region: refractionRegion)
        }
        .task(id: captureKey) {
            await refractionFrames.update(
                active: refractionActive,
                region: refractionRegion,
                excludedWindowNumber: presentation.windowNumber,
                parameters: glassParams,
                retryToken: meter.refractionRetryToken
            )
        }
    }

    private func shoulders(_ display: DeviceDisplay) -> some View {
        let onlineGreen = Color(red: 0.28, green: 0.87, blue: 0.50)
        let offlineRed = Color(red: 1.0, green: 0.38, blue: 0.36)
        let badgeColor = display.channel == .offline ? offlineRed : onlineGreen
        return HStack(spacing: 0) {
            NotchAwakeShoulderButton(awake: awake, fallbackAccent: accent)
                .frame(maxWidth: .infinity)
            Color.clear.frame(width: geometry.cutout.width)
            NotchAirStatus(monitor: meter.quota, title: display.channel.notchTitle, color: badgeColor,
                           canSwitch: meter.notchShowQuota, select: { presentation.switchPage?(.ai) })
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, NotchGeometry.shoulder + 4)
        .frame(height: geometry.cutout.height)
    }

    private func readings(_ display: DeviceDisplay) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(display.name.isEmpty ? L10n.t("室内空气", "Indoor Air") : display.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                if meter.notchShowTraffic {
                    NotchTrafficTicker(traffic: meter.traffic)
                        .layoutPriority(1)
                }
                if !display.notchTimestampText.isEmpty {
                    Text(display.notchTimestampText)
                        .font(.system(size: 9, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.50))
                        .lineLimit(1)
                        .layoutPriority(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3),
                      alignment: .leading, spacing: 7) {
                ForEach([1, 2, 0, 3, 4, 5], id: \.self) { index in
                    let parts = display.readings[index].text.split(separator: " ", maxSplits: 1)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(titles[index]).font(.system(size: 9)).foregroundStyle(.white.opacity(0.62))
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(String(parts.first ?? "—")).font(.system(size: 14, weight: .semibold, design: .rounded))
                            if parts.count == 2 {
                                Text(String(parts[1])).font(.system(size: 9)).foregroundStyle(.white.opacity(0.66))
                            }
                        }
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .opacity(display.stale ? 0.68 : 1)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.68), radius: 2, y: 1)
        .padding(.horizontal, geometry.style == .liquid ? 30 : 26)
    }
}

private struct NotchTrafficTicker: View {
    @ObservedObject var traffic: TrafficManager

    var body: some View {
        if traffic.monitoringEnabled {
            HStack(spacing: 4) {
                Text("↓" + TrafficFormatter.compactSpeed(traffic.liveDownloadBps))
                    .foregroundStyle(Color(red: 0.56, green: 0.78, blue: 1.0))
                Text("↑" + TrafficFormatter.compactSpeed(traffic.liveUploadBps))
                    .foregroundStyle(Color(red: 1.0, green: 0.78, blue: 0.45))
            }
            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(.white.opacity(0.10), in: Capsule())
        }
    }
}

struct MenuBarStatusLabel: View {
    @ObservedObject var meter: Meter
    @ObservedObject var awake: AwakeManager
    let traffic: TrafficManager

    var body: some View {
        if meter.menuReading == .iconOnly {
            let mark = MenuMark.resolve(show: true, status: awake.showMenuBarLED, active: awake.keepingAwake)
            Image(nsImage: SkylightStatusArtwork.image(mark, ribbon: meter.ribbonIcon, compact: false))
                .renderingMode(mark.template ? .template : .original)
                .accessibilityLabel("Skylight · " + awake.statusBadgeTitle)
        } else if meter.menuReading == .traffic {
            MenuBarTrafficStatusLabel(meter: meter, awake: awake, traffic: traffic)
        } else {
            MenuReadingImage(
                choice: meter.menuReading,
                display: meter.displayed,
                ribbon: meter.ribbonIcon, mark: .resolve(show: meter.showReadingIcon, status: awake.showMenuBarLED, active: awake.keepingAwake)
            )
        }
    }
}

private struct MenuBarTrafficStatusLabel: View {
    @ObservedObject var meter: Meter
    @ObservedObject var awake: AwakeManager
    @ObservedObject var traffic: TrafficManager

    var body: some View {
        MenuReadingImage(
            choice: .traffic,
            display: meter.displayed,
            ribbon: meter.ribbonIcon, mark: .resolve(show: meter.showReadingIcon, status: awake.showMenuBarLED, active: awake.keepingAwake),
            trafficDownBps: traffic.liveDownloadBps,
            trafficUpBps: traffic.liveUploadBps
        )
    }
}

struct MenuReadingImage: View {
    let choice: MenuReading
    let display: DeviceDisplay
    let ribbon: Bool
    let mark: MenuMark
    var trafficDownBps: Double = 0
    var trafficUpBps: Double = 0

    @MainActor
    private enum Cache {
        struct Key: Equatable {
            let lines: [String]
            let stale: Bool
            let ribbon: Bool
            let mark: MenuMark
        }
        static var key: Key?
        static var image: NSImage?
    }

    var body: some View {
        let lines = choice.lines(display, trafficDownBps: trafficDownBps, trafficUpBps: trafficUpBps)
        let isStale = choice == .traffic ? false : display.stale
        let currentKey = Cache.Key(lines: lines, stale: isStale, ribbon: ribbon, mark: mark)
        Group {
            if let bitmap = cachedBitmap(for: currentKey) {
                Image(nsImage: bitmap).renderingMode(mark.template ? .template : .original)
            } else {
                Text(lines.joined(separator: " · "))
            }
        }
        .accessibilityLabel(lines.joined(separator: "，") + (isStale ? L10n.t("，离线", ", Offline") : ""))
    }

    private func cachedBitmap(for key: Cache.Key) -> NSImage? {
        if Cache.key == key, let existing = Cache.image {
            return existing
        }
        let label = MenuReadingLabel(choice: choice, display: display, lines: key.lines)
        let renderer = ImageRenderer(content: label.foregroundStyle(.black).fixedSize())
        renderer.scale = 2
        guard let baseBitmap = renderer.nsImage else { return nil }
        baseBitmap.isTemplate = true

        let finalImage: NSImage
        if key.mark != .hidden,
           let baseCG = baseBitmap.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let iconWidth: CGFloat = key.mark == .dot ? 6 : SkylightStatusArtwork.compactWidth
            let glyph = key.mark == .dot ? nil : SkylightStatusArtwork.image(key.mark, ribbon: key.ribbon, compact: true)
            let spacing: CGFloat = 4
            let totalSize = NSSize(
                width: ceil(iconWidth + spacing + baseBitmap.size.width),
                height: max(18, ceil(baseBitmap.size.height))
            )
            let composed = NSImage(size: totalSize, flipped: false) { rect in
                guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

                let box = CGRect(x: 0, y: floor(rect.midY - iconWidth / 2), width: iconWidth, height: iconWidth)
                if let glyph { glyph.draw(in: box) }
                else { ctx.setFillColor(NSColor.systemGreen.cgColor); ctx.fillEllipse(in: box) }
                let readingRect = CGRect(
                    x: iconWidth + spacing,
                    y: (rect.height - baseBitmap.size.height) * 0.5,
                    width: baseBitmap.size.width,
                    height: baseBitmap.size.height
                )
                ctx.saveGState()
                ctx.clip(to: readingRect, mask: baseCG)
                ctx.setFillColor(NSColor.labelColor.cgColor)
                ctx.fill(readingRect)
                ctx.restoreGState()
                return true
            }
            composed.isTemplate = key.mark.template
            finalImage = composed
        } else {
            finalImage = baseBitmap
        }

        Cache.key = key
        Cache.image = finalImage
        return finalImage
    }
}
