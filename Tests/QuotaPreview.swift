// SwiftUI layout fixtures only. Never open the production app or contact a CLI.
import AppKit
import ImageIO
import SwiftUI

// Offscreen fixtures opt in to visible-window animations without showing a panel.
private final class GlowPreviewPanel: NSPanel {
    override var occlusionState: NSWindow.OcclusionState { .visible }
}

@main
struct QuotaPreview {
    @MainActor static func testOrbEvents(_ monitor: QuotaMonitor, root: URL, lang: String) throws {
        let area = CGRect(x: -32600, y: -32600, width: 900, height: 700)
        let panel = NotchPanel(contentRect: CGRect(x: -32100, y: -32200, width: 36, height: 36),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.alphaValue = 0
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        let control = OrbControl(frame: CGRect(origin: .zero, size: panel.frame.size))
        panel.contentView = control
        panel.orderBack(nil)
        defer { panel.close() }
        control.layoutSubtreeIfNeeded()
        precondition(control.hitTest(CGPoint(x: 18, y: 18)) === control)
        var taps = 0, menus = 0, drops = 0
        control.toggle = { taps += 1 }
        control.showOptions = { _ in menus += 1 }
        control.move = { [weak panel] center, _, released in
            guard let panel else { return }
            _ = OrbPosition.move(panel, to: center, in: area)
            if released { drops += 1 }
        }

        // Coordinates are absolute offsets from a deliberately off-centre
        // grab. Dispatch the events to this invisible NSPanel only.
        let initial = panel.frame
        func send(_ type: NSEvent.EventType, _ time: Double, _ dx: CGFloat = 0, _ dy: CGFloat = 0,
                  flags: NSEvent.ModifierFlags = []) {
            let pointer = CGPoint(x: initial.minX + 11 + dx, y: initial.minY + 19 + dy)
            let event = NSEvent.mouseEvent(with: type, location: panel.convertPoint(fromScreen: pointer),
                modifierFlags: flags, timestamp: time, windowNumber: panel.windowNumber, context: nil,
                eventNumber: 1, clickCount: 1, pressure: 1)!
            panel.sendEvent(event)
        }
        send(.leftMouseDown, 1)
        send(.leftMouseUp, 1.1)
        send(.leftMouseDown, 2)
        send(.leftMouseDragged, 2.08, 9, 5)
        precondition(panel.frame == initial.offsetBy(dx: 9, dy: 5))
        send(.leftMouseDragged, 2.4, 74, -96)
        send(.leftMouseUp, 2.5, 74, -96)
        precondition(panel.frame == initial.offsetBy(dx: 74, dy: -96))
        send(.leftMouseDown, 3, 74, -96)
        RunLoop.current.run(until: Date().addingTimeInterval(OrbPress.delay + 0.04))
        send(.leftMouseDragged, 3.4, 73, -96)
        precondition(panel.frame == initial.offsetBy(dx: 73, dy: -96))
        send(.leftMouseDragged, 3.5, -95, 126)
        send(.leftMouseUp, 3.6, -95, 126)
        precondition(panel.frame == initial.offsetBy(dx: -95, dy: 126))
        send(.rightMouseDown, 4, -95, 126)
        send(.rightMouseUp, 4.1, -95, 126)
        send(.leftMouseDown, 5, -95, 126, flags: .control)
        send(.leftMouseUp, 5.1, -95, 126, flags: .control)
        precondition(taps == 1 && drops == 2 && menus == 2)
        print("PASS: offscreen orb moved from", initial.origin, "to", panel.frame.origin,
              "including fast drag, long press, right-click and control-click")

        let settings = Meter(previewTab: .settings, monitor: monitor)
        let orb = FloatingOrb()
        orb.setAsleep(true) // Never put a real orb on the user's desktop.
        var opens = 0
        orb.connect(settings, openWindow: { opens += 1 }, openQuota: { preconditionFailure() })
        let menu = orb.optionsMenu()
        precondition(menu.items.count == 5 && menu.items[1].isSeparatorItem)
        precondition(menu.items.filter { !$0.isSeparatorItem }.allSatisfy { $0.image != nil && $0.target === orb })
        let titles = menu.items.map(\.title).joined(separator: "\n")
        try titles.write(to: root.appendingPathComponent("\(lang)-orb-menu.txt"), atomically: true, encoding: .utf8)
        menu.performActionForItem(at: 4)
        precondition(opens == 1 && settings.activitySection == .display && settings.settingsCategory == .activity)
        menu.performActionForItem(at: 0)
        precondition(opens == 2 && !settings.editing)
        let enabled = settings.orbEnabled, hidden = settings.orbHiddenOn
        defer { settings.orbEnabled = enabled; settings.orbHiddenOn = hidden }
        settings.orbEnabled = true
        menu.performActionForItem(at: 2)
        precondition(settings.orbEnabled && settings.orbHiddenOn.map(Calendar.current.isDateInToday) == true)
        menu.performActionForItem(at: 3)
        precondition(!settings.orbEnabled && settings.orbHiddenOn == nil)
        print("PASS: native menu labels, icons, settings route, open, hide today and disable")
    }

    @MainActor static func testOrbMotion(_ meter: Meter, root: URL, lang: String) throws {
        guard lang == "zh", !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        precondition(AppIconChoice.night.image != nil)
        let rect = CGRect(x: 0, y: 0, width: 88, height: 72)
        let window = GlowPreviewPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                      backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.setFrameOrigin(CGPoint(x: -32000, y: -32000))
        let host = NSView(frame: rect)
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor(calibratedRed: 0.30, green: 0.44, blue: 0.55, alpha: 1).cgColor
        let orb = OrbControl(frame: CGRect(x: 26, y: 18, width: 36, height: 36))
        host.addSubview(orb)
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        func frame() -> NSBitmapImageRep {
            host.layoutSubtreeIfNeeded()
            window.display()
            CATransaction.flush()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: rect)!
            host.cacheDisplay(in: rect, to: bitmap)
            return bitmap
        }
        func pixels(_ frame: NSBitmapImageRep) -> [UInt8] {
            let s = CGFloat(frame.pixelsWide) / rect.width
            return (26..<46).flatMap { y in
                (34..<54).map { x -> UInt8 in
                    let color = frame.colorAt(x: Int(CGFloat(x)*s), y: Int(CGFloat(y)*s))!.usingColorSpace(.sRGB)!
                    return UInt8(clamping: Int(255 * color.greenComponent))
                }
            }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        let idle = frame()
        let output = root.appendingPathComponent("zh-orb-motion.gif")
        let gif = CGImageDestinationCreateWithURL(output as CFURL, "com.compuserve.gif" as CFString, 62, nil)!
        CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        func add(_ bitmap: NSBitmapImageRep, _ seconds: Double) {
            CGImageDestinationAddImage(gif, bitmap.cgImage!, [kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: seconds]] as CFDictionary)
        }
        add(idle, 0.5)
        orb.setSpinning(true)
        let start = Date()
        var samples = Set<[UInt8]>()
        for i in 1...60 {
            RunLoop.current.run(until: start.addingTimeInterval(Double(i) / 12))
            let f = frame()
            samples.insert(pixels(f))
            add(f, 1.0 / 12)
            if i == 3 || i == 19 {
                try f.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("orb-\(i).png"))
            }
        }
        orb.setSpinning(false)
        RunLoop.current.run(until: Date().addingTimeInterval(0.20))
        let stopped = frame()
        add(stopped, 0.8)
        precondition(CGImageDestinationFinalize(gif))
        RunLoop.current.run(until: Date().addingTimeInterval(0.24))
        print("Orb samples", samples.count)
        precondition(samples.count > 15 && pixels(stopped) == pixels(frame()))
        print("PASS: orb logo rotates while active, then stops")
    }

    // Record the same live TimelineView and page transitions that users see.
    @MainActor static func recordGuide(root: URL, lang: String) throws {
        let guide = WelcomeGuide(layout: TabLayout(), hasNotch: true)
        let size = NSSize(width: 460, height: 495)
        let rect = NSRect(origin: .zero, size: size)
        let host = NSHostingView(rootView: WelcomeGuideView(guide: guide, finish: { _ in })
            .frame(width: size.width, height: size.height))
        let panel = GlowPreviewPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.contentView = host
        panel.setFrameOrigin(NSPoint(x: -32000, y: -32000))
        panel.orderBack(nil)
        defer { panel.close() }
        let clips: [(String, Double)] = [("intro", 5), ("swipe", 10), ("conversation", 5), ("edge", 4), ("alert", 10),
                                        ("orb", 10), ("island", 7), ("menu-air", 2), ("awake", 4), ("traffic", 4), ("quota", 4), ("dashboard", 10)]
        for (clip, duration) in clips {
            let count = Int(duration * 10)
            let output = root.appendingPathComponent("\(lang)-tour-\(clip).gif")
            let gif = CGImageDestinationCreateWithURL(output as CFURL, "com.compuserve.gif" as CFString, count, nil)!
            CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            let start = Date()
            for i in 0..<count {
                try autoreleasepool {
                    RunLoop.current.run(until: start.addingTimeInterval(0.05 + Double(i) * 0.1))
                    host.layoutSubtreeIfNeeded()
                    panel.display()
                    let rep = host.bitmapImageRepForCachingDisplay(in: rect)!
                    host.cacheDisplay(in: rect, to: rep)
                    if i % 5 == 0 {
                        try rep.representation(using: .png, properties: [:])!.write(
                            to: root.appendingPathComponent("\(lang)-tour-\(clip)-\(i).png"))
                    }
                    CGImageDestinationAddImage(gif, rep.cgImage!,
                        [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary)
                }
            }
            precondition(CGImageDestinationFinalize(gif))
            print("Recorded", clip, count, "frames")
            guide.move(1)
        }
    }

    @MainActor static func main() throws {
        _ = NSApplication.shared
        _ = NSApp.setActivationPolicy(.prohibited)
        NSApp.finishLaunching()
        let lang = L10n.current.rawValue
        let root = URL(fileURLWithPath: "build/validation411", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if CommandLine.arguments.contains("--tour-motion") { return try recordGuide(root: root, lang: lang) }
        let suite = "Skylight.QuotaPreview." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = QuotaMonitor(defaults: defaults, fetch: { _,_ in .failure(.missingTool) }, read: { _ in .ready([]) },
                                   accountRunner: { _,_,_,_ in .failure(.cancelled) }, permission: { _ in false },
                                   delivery: { _,_,_ in false }, listenForChanges: false)
        try testOrbEvents(monitor, root: root, lang: lang)
        let meter = Meter(previewTab: .quota, monitor: monitor)
        let now = Date()
        let tasks = [
            CodexActivity(id: "00000000-0000-4000-8000-00000000000a", start: now.addingTimeInterval(-39), updated: now, step: .running,
                          title: L10n.t("检查充电站调度结果", "Check charging station schedules"),
                          progress: L10n.t("正在核对周末的负荷曲线和电价数据。", "Comparing weekend loads with the tariff data.")),
            CodexActivity(id: "00000000-0000-4000-8000-00000000000b", start: now.addingTimeInterval(-156), updated: now, step: .editing,
                          title: L10n.t("为菜单栏添加深色模式", "Add dark mode to the menu bar"),
                          progress: L10n.t("对照浅色和深色预览，检查长文本与多任务显示。", "Comparing both themes with long task descriptions and multiple running sessions."), persistent: true)
        ]
        let codex = QuotaSnapshot(provider: .codex, plan: "Plus", groups: [.init(name: nil, windows: [
            QuotaWindow(minutes: 300, remaining: 84, resetsAt: now.addingTimeInterval(7340)),
            QuotaWindow(minutes: 10080, remaining: 38, resetsAt: now.addingTimeInterval(282240))
        ])], resets: QuotaResets(count: 2, expiries: [now.addingTimeInterval(450000)]), updatedAt: now)
        let google = QuotaSnapshot(provider: .antigravity, plan: "Google AI Pro", groups: [
            .init(name: "Gemini", windows: [
                QuotaWindow(minutes: 300, remaining: 59, resetsAt: now.addingTimeInterval(5430)),
                QuotaWindow(minutes: 10080, remaining: 21, resetsAt: now.addingTimeInterval(376000))
            ]),
            .init(name: "Claude · GPT", windows: [
                QuotaWindow(minutes: 300, remaining: 89, resetsAt: now.addingTimeInterval(1430)),
                QuotaWindow(minutes: 10080, remaining: 67, resetsAt: now.addingTimeInterval(212000))
            ])
        ], updatedAt: now)
        let readings: [QuotaProvider: ProviderState] = [.codex: ProviderState(snapshot: codex), .antigravity: ProviderState(snapshot: google)]
        func render<V: View>(_ view: V, _ name: String, dark: Bool = false, fitting: Bool = false) throws {
            let appearance = NSApp.appearance
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            defer { NSApp.appearance = appearance }
            let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
            host.wantsLayer = true
            var size = host.fittingSize
            let initial = NSRect(origin: .zero, size: size)
            let mask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
            let window = name == "notch-warning"
                ? GlowPreviewPanel(contentRect: initial, styleMask: mask, backing: .buffered, defer: false)
                : NSPanel(contentRect: initial, styleMask: mask, backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.ignoresMouseEvents = true
            window.alphaValue = 0
            window.setFrameOrigin(NSPoint(x: -32000, y: -32000))
            window.orderBack(nil)
            for _ in 0..<(fitting ? 5 : 2) {
                host.frame = NSRect(origin: .zero, size: size)
                host.layoutSubtreeIfNeeded()
                RunLoop.current.run(until: Date().addingTimeInterval(0.025))
                size = host.fittingSize
                window.setContentSize(size)
            }
            let rect = NSRect(origin: .zero, size: size)
            host.frame = rect
            host.layoutSubtreeIfNeeded()
            window.display()
            CATransaction.flush()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: rect)!
            host.cacheDisplay(in: rect, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("\(lang)-\(name).png"))
            print(lang, name, size)
            if name == "notch-warning", lang == "zh", !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let output = root.appendingPathComponent("zh-notch-glow.gif")
                let gif = CGImageDestinationCreateWithURL(output as CFURL, "com.compuserve.gif" as CFString, 40, nil)!
                CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
                var light = [CGFloat]()
                let start = Date()
                for i in 0..<40 {
                    RunLoop.current.run(until: start.addingTimeInterval(Double(i) * 3.3 / 40))
                    window.display()
                    let sample = host.bitmapImageRepForCachingDisplay(in: rect)!
                    host.cacheDisplay(in: rect, to: sample)
                    let scale = CGFloat(sample.pixelsWide) / size.width
                    var sum: CGFloat = 0
                    for y in stride(from: 72, through: 95, by: 2) {
                        for x in stride(from: 283, through: 346, by: 2) {
                            let c = sample.colorAt(x: Int(CGFloat(x) * scale), y: Int(CGFloat(y) * scale))!.usingColorSpace(.sRGB)!
                            sum += c.redComponent
                        }
                    }
                    light.append(sum)
                    if [0, 20, 39].contains(i) {
                        try sample.representation(using: .png, properties: [:])!
                            .write(to: root.appendingPathComponent("zh-glow-\(i).png"))
                    }
                    CGImageDestinationAddImage(gif, sample.cgImage!, [kCGImagePropertyGIFDictionary: [
                        kCGImagePropertyGIFDelayTime: 0.08]] as CFDictionary)
                }
                precondition(CGImageDestinationFinalize(gif))
                precondition(light[20] > light[0] + 1 && light[20] > light[39] + 1)
                print("PASS: text glow rises and falls", light[0], light[20], light[39])
            }
            if name == "notch-warning" || name == "notch-warning-stale" {
                let scale = CGFloat(bitmap.pixelsWide) / size.width
                func creamYellowPixels(_ x: Range<Int>, _ y: Range<Int>) -> Int {
                    var count = 0
                    for row in y {
                        for col in x {
                            let color = bitmap.colorAt(x: Int(CGFloat(col) * scale), y: Int(CGFloat(row) * scale))!
                                .usingColorSpace(.sRGB)!
                            if color.redComponent > 0.78 && color.greenComponent > 0.72 &&
                               color.blueComponent > 0.44 && color.greenComponent - color.blueComponent > 0.16 &&
                               color.redComponent > color.greenComponent {
                                count += 1
                            }
                        }
                    }
                    return count
                }
                let fresh = name == "notch-warning"
                precondition((creamYellowPixels(280..<345, 76..<96) > 10) == fresh)
                precondition((creamYellowPixels(72..<130, 111..<131) > 10) == fresh)
                precondition((creamYellowPixels(278..<345, 111..<131) > 10) == fresh)
                precondition(creamYellowPixels(72..<128, 76..<96) == 0)
                print("PASS: warning text color", name)
            }
            window.contentView = nil
            window.close()
        }

        func dashboard(_ name: String, width: CGFloat, expanded: Bool, dark: Bool) throws {
            try render(QuotaDashboard(monitor: monitor, expanded: expanded, style: .normal)
                .frame(width: width).fixedSize(horizontal: false, vertical: true).padding(16)
                .background(Color(nsColor: .windowBackgroundColor)), name, dark: dark)
        }
        monitor.preview(readings, tasks: tasks)
        try render(Panel(meter: meter, openMainWindow: {}).fixedSize(horizontal: false, vertical: true)
            .background(Color(nsColor: .windowBackgroundColor)), "menu", fitting: true)
        try dashboard("quota", width: 389, expanded: false, dark: false)
        try dashboard("wide", width: 810, expanded: true, dark: true)
        try dashboard("minimum", width: 590, expanded: true, dark: false)
        monitor.preview([.codex: .init(error: .signIn), .antigravity: .init(error: .missingTool)], tasks: [], details: false)
        try dashboard("error", width: 309, expanded: false, dark: true)
        monitor.preview([:], tasks: [], details: false)
        try dashboard("setup", width: 389, expanded: false, dark: false)
        monitor.preview(readings, tasks: tasks)
        var display = DeviceDisplay(name: L10n.t("书房", "Study"))
        display.channel = .lan
        display.stale = false
        display.updatedAt = now
        display.readings = ["635 ppm", "3 µg/m³", "7 µg/m³", "24.6 °C", "51 %", "12 ppb"].map { Reading(text: $0) }
        let air = Meter(previewTab: .air, monitor: monitor, display: display)
        func panel(_ object: Meter, name: String, dark: Bool) throws {
            try render(Panel(meter: object, openMainWindow: {}).fixedSize(horizontal: false, vertical: true)
                .background(Color(nsColor: .windowBackgroundColor)), name, dark: dark, fitting: true)
        }
        func segmented(in parent: NSView) -> NSSegmentedControl? {
            if let control = parent as? NSSegmentedControl { return control }
            for child in parent.subviews {
                if let control = segmented(in: child) { return control }
            }
            return nil
        }

        // Drive AppKit tracking only inside the hidden fixture window. No
        // global event tap, external UI automation or Accessibility required.
        func testNavigation() {
            let host = NSHostingView(rootView: Panel(meter: air, openMainWindow: {}))
            let rect = NSRect(origin: .zero, size: host.fittingSize)
            let window = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.ignoresMouseEvents = true
            window.alphaValue = 0
            window.setFrameOrigin(NSPoint(x: -32000, y: -32000))
            window.orderBack(nil)
            host.layoutSubtreeIfNeeded()
            window.display()
            RunLoop.current.run(until: Date().addingTimeInterval(0.06))
            guard let control = segmented(in: host) else { fatalError("Mode control missing") }
            let airIndex = air.tabLayout.visible.firstIndex(of: .air)!
            let quotaIndex = air.tabLayout.visible.firstIndex(of: .quota)!
            precondition(control.segmentCount == 4 && control.selectedSegment == airIndex)
            precondition(control.frame.width >= control.intrinsicContentSize.width)
            func move(from: Int, to: Int) {
                let w = control.bounds.width / CGFloat(control.segmentCount)
                func event(_ type: NSEvent.EventType, _ t: CGFloat) -> NSEvent {
                    let x = (CGFloat(from) + 0.5 + CGFloat(to - from) * t) * w
                    let point = control.convert(CGPoint(x: x, y: control.bounds.midY), to: nil)
                    return NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, eventNumber: Int(10 * t), clickCount: 1, pressure: 1)!
                }
                if from != to {
                    for i in 1...8 { NSApp.postEvent(event(.leftMouseDragged, CGFloat(i) / 8), atStart: false) }
                }
                NSApp.postEvent(event(.leftMouseUp, 1), atStart: false)
                window.sendEvent(event(.leftMouseDown, 0))
                while let other = NSApp.nextEvent(matching: [.leftMouseUp, .leftMouseDragged], until: Date(),
                                                  inMode: .default, dequeue: true) {
                    window.sendEvent(other)
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.32))
                precondition(control.selectedSegment == to && air.activeTab == air.tabLayout.visible[to])
                precondition(segmented(in: host) === control)
            }
            move(from: airIndex, to: quotaIndex)
            move(from: airIndex, to: airIndex)
            move(from: quotaIndex, to: quotaIndex)
            move(from: quotaIndex, to: airIndex)
            print("PASS: native menu segment clicks and drag from Air to Quota and back")
            window.contentView = nil
            window.close()
        }
        func testPanelDrag() {
            let host = NSHostingView(rootView: QuotaPanelEditor(monitor: monitor, style: .normal, visible: true)
                .frame(width: 330).fixedSize(horizontal: false, vertical: true))
            let window = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.alphaValue = 0
            window.setFrameOrigin(NSPoint(x: -32000, y: -32000))
            window.orderBack(nil)
            defer { window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            window.display()
            RunLoop.current.run(until: Date().addingTimeInterval(0.08))
            func drag(_ from: CGFloat, _ to: CGFloat) {
                for i in 0...9 {
                    let y = from + (to - from) * min(1, CGFloat(i) / 8)
                    let type: NSEvent.EventType = i == 0 ? .leftMouseDown : (i == 9 ? .leftMouseUp : .leftMouseDragged)
                    let point = NSPoint(x: 296, y: host.bounds.height - y)
                    let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, eventNumber: i, clickCount: 1, pressure: 1)!
                    window.sendEvent(event)
                    RunLoop.current.run(until: Date().addingTimeInterval(0.016))
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.24))
            }
            precondition(monitor.panels == .activityFirst)
            drag(25, 87)
            precondition(monitor.panels == .quotaFirst, "Drag down did not reorder sections")
            drag(87, 25)
            precondition(monitor.panels == .activityFirst, "Drag up did not reorder sections")
            print("PASS: section editor drag down and up")
        }
        func testHoverHelp() {
            final class Fixture: NSPanel {
                override var mouseLocationOutsideOfEventStream: NSPoint { NSPoint(x: 9, y: 9) }
            }
            let window = Fixture(contentRect: NSRect(x: -32000, y: -32000, width: 320, height: 200),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            let anchor = AwakeInfo.AnchorView(frame: NSRect(x: 0, y: 0, width: 18, height: 18))
            anchor.message = "Fixture"
            window.contentView!.addSubview(anchor)
            window.orderBack(nil)
            defer { window.contentView = nil; window.close() }
            func event(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.enterExitEvent(with: type, location: NSPoint(x: 9, y: 9), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, trackingNumber: 1, userData: nil)!
            }
            anchor.mouseEntered(with: event(.mouseEntered))
            anchor.mouseExited(with: event(.mouseExited))
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            precondition(window.childWindows?.first == nil)
            anchor.mouseEntered(with: event(.mouseEntered))
            RunLoop.current.run(until: Date().addingTimeInterval(0.28))
            precondition(window.childWindows?.first?.isVisible == true && window.childWindows?.first?.ignoresMouseEvents == true)
            anchor.mouseExited(with: event(.mouseExited))
            precondition(window.childWindows?.first == nil)
            print("PASS: hover enter, early cancellation, passive help and exit")
        }
        func testProviderSelection() {
            for notch in [false, true] {
                let host = NSHostingView(rootView: QuotaProviderPicker(monitor: monitor, notch: notch))
                let window = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                     styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                window.alphaValue = 0
                window.setFrameOrigin(NSPoint(x: -32000, y: -32000))
                window.orderBack(nil)
                defer { window.contentView = nil; window.close() }
                host.layoutSubtreeIfNeeded()
                window.display()
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
                for choice in [QuotaProvider.antigravity, .codex] {
                    let point = NSPoint(x: host.bounds.width * (choice == .codex ? 0.25 : 0.75), y: host.bounds.midY)
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        window.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                            context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
                    }
                    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
                    precondition(monitor.selectedProvider(notch: notch) == choice)
                    precondition(monitor.selectedProvider(notch: !notch) == .codex)
                }
            }
            print("PASS: independent provider icon clicks and return")
        }
        if CommandLine.arguments.contains("--picker") { testProviderSelection(); return }
        if CommandLine.arguments.contains("--hover") { testHoverHelp(); return }
        if CommandLine.arguments.contains("--drag") { testPanelDrag(); return }
        try panel(Meter(previewTab: .air, monitor: monitor), name: "no-sensor", dark: false)
        try render(QuotaPanelEditor(monitor: monitor, style: .normal, visible: false)
            .frame(width: 330).padding(16).background(Color(nsColor: .windowBackgroundColor)), "edit-panels")
        let tip = Meter(previewTab: .settings, monitor: monitor)
        tip.settingsCategory = .other
        tip.showingTabHint = true
        try panel(tip, name: "tab-hint", dark: false)
        try panel(air, name: "menu-air", dark: false)
        testNavigation()
        try panel(Meter(previewTab: .awake, monitor: monitor), name: "menu-awake", dark: true)
        try panel(Meter(previewTab: .awake, monitor: monitor), name: "menu-awake-light", dark: false)
        try panel(Meter(previewTab: .traffic, monitor: monitor), name: "menu-traffic", dark: false)
        let settings = Meter(previewTab: .settings, monitor: monitor)
        settings.settingsCategory = .activity
        settings.activitySection = .display
        try panel(settings, name: "menu-display", dark: true)
        settings.activitySection = .connection
        try panel(settings, name: "menu-connection", dark: false)
        settings.settingsCategory = .appearance
        try panel(settings, name: "menu-appearance", dark: false)
        let status = MenuBarQuotaStatusLabel(monitor: monitor, display: display, ribbon: true, mark: .mono)
        try render(status.fixedSize().padding(8).background(Color(nsColor: .windowBackgroundColor)), "quota-status")
        try render(status.fixedSize().padding(8).background(Color(nsColor: .windowBackgroundColor)), "quota-status-dark", dark: true)
        precondition(!monitor.needsQuota && !monitor.needsActivity)
        settings.appearanceSection = .notch
        try panel(settings, name: "menu-notch", dark: true)
        settings.notchPreview = true
        settings.appearanceSection = .general
        precondition(!settings.notchPreview)
        try panel(settings, name: "menu-general", dark: false)
        settings.appearanceSection = .menuBar
        settings.settingsCategory = .other
        try panel(settings, name: "menu-other", dark: true)
        settings.settingsCategory = .about
        try panel(settings, name: "menu-about", dark: false)
        guard FileManager.default.fileExists(atPath: "Resources/Guide/\(lang)-air.png") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "Run the guide preview from the project root."])
        }
        let tutorial = WelcomeGuide(layout: TabLayout(), hasNotch: true)
        try render(MenuPanel(meter: air, open: {}), "welcome-menu", fitting: true)
        try render(WelcomeGuideView(guide: tutorial, finish: { _ in }, showPoster: true)
            .frame(width: 400, height: 310), "welcome-small", dark: true)
        for step in tutorial.steps {
            precondition(tutorial.step == step)
            let card = WelcomeGuideView(guide: tutorial, finish: { _ in }, showPoster: true)
            try render(card.frame(width: 460, height: 495), "guide-\(step.rawValue)", dark: false)
            try render(card.frame(width: 550, height: 550), "guide-wide-\(step.rawValue)", dark: true)
            if step == .tabs {
                try render(card.frame(width: 400, height: 310), "guide-small", dark: true)
            }
            if step == .notch {
                // A hidden window holds the opening frame before playback.
                let overview = WelcomeGuideView(guide: tutorial, finish: { _ in })
                try render(overview.frame(width: 460, height: 495), "guide-laptop")
                try render(overview.frame(width: 400, height: 310), "guide-laptop-small", dark: true)
                let large = WelcomeGuide(layout: TabLayout(), hasNotch: true,
                                         display: GuideDisplay(camera: true, size: CGSize(width: 1728, height: 1117)))
                large.move(1)
                try render(WelcomeGuideView(guide: large, finish: { _ in }).frame(width: 550, height: 550),
                           "guide-laptop-16", dark: true)
                let handle = WelcomeGuide(layout: TabLayout(), hasNotch: false)
                while handle.step != .edge { handle.move(1) }
                let reduced = WelcomeGuideView(guide: handle, finish: { _ in }, accessibilityPreview: true)
                try render(reduced.frame(width: 400, height: 310), "guide-handle", dark: true)
            }
            tutorial.move(1)
        }

        let presentation = NotchPresentation()
        presentation.expanded = true
        presentation.showReadings = true
        func notch(_ page: NotchPage, _ name: String, style: NotchStyle = .black,
                   source: Meter? = nil, width: CGFloat = 176, hover: String? = nil, edge: Bool = false) throws {
            let air = source ?? air
            let geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                         cutout: (756 - width / 2)...(756 + width / 2), height: 32, style: style,
                                         page: page, taskCount: monitor.activity?.tasks.count ?? 0,
                                         hasQuota: !monitor.targets.isEmpty, quotaRows: monitor.notchRows, edgeHandle: edge)
            let view = NotchContent(meter: air, awake: air.awake, presentation: presentation,
                                    initialGeometry: geometry, refractionRegion: nil)
                .environment(\.previewHoveredTask, hover)
                .frame(width: geometry.window.width, height: geometry.window.height)
                .background(LinearGradient(colors: [Color(red: 0.30, green: 0.50, blue: 0.62), Color(red: 0.74, green: 0.82, blue: 0.78)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
            try render(view, "notch-" + name, dark: true)
        }
        monitor.preview(readings, tasks: tasks)
        try notch(.ai, "switch")
        monitor.notchProvider = .antigravity
        try notch(.ai, "antigravity", edge: true)
        monitor.displayPreferences = .init(showAll: false)
        monitor.dashboardProvider = .antigravity
        try dashboard("provider", width: 309, expanded: false, dark: false)
        monitor.displayPreferences = .init(showAll: true, dynamicAll: true)
        try notch(.ai, "all")
        monitor.displayPreferences.compact = true
        try render(QuotaPanelEditor(monitor: monitor, style: .normal, visible: false)
            .frame(width: 295).padding(16).background(Color(nsColor: .windowBackgroundColor)), "menu-settings")
        try render(DynamicQuotaOptions(monitor: monitor)
            .frame(width: 309).padding(16).background(Color(nsColor: .windowBackgroundColor)), "dynamic-settings")
        settings.storageBreakdown = StorageBreakdown(airBytes: 3565158, airRows: 17580, trafficAppsBytes: 2726298,
                                                     trafficAppsRows: 946, trafficHostsBytes: 542720, trafficHostsRows: 141)
        try render(BackupView(meter: settings, selected: [.general, .display, .quota, .air, .trafficApps])
            .background(Color(nsColor: .windowBackgroundColor)), "backup")
        try render(BackupView(meter: settings).background(Color(nsColor: .windowBackgroundColor)), "backup-dark", dark: true)
        try notch(.ai, "compact")
        try dashboard("compact", width: 309, expanded: false, dark: true)
        let extras = (1...5).map { i in
            (CodexProfile(id: UUID(), label: "Demo Account \(i)", connected: true, enabled: true), ProviderState(snapshot: codex))
        }
        monitor.preview(readings, tasks: tasks, extra: extras)
        precondition(monitor.notchRows == 4)
        try notch(.ai, "compact-scroll")
        monitor.preview(readings, tasks: tasks)
        monitor.displayPreferences = .init()
        monitor.notchProvider = .codex
        monitor.dashboardProvider = .codex
        if CommandLine.arguments.contains("--controls") { return }
        try notch(.air, "air")
        var liquid = display
        liquid.name = "DAIKIN · DEMO"
        liquid.readings = ["883 ppm", "5 µg/m³", "5 µg/m³", "18.0 °C", "52.3 %", "1420 ppb"].map { Reading(text: $0) }
        try notch(.air, "air-liquid", style: .liquid, source: Meter(previewTab: .air, monitor: monitor, display: liquid))
        var alert = liquid
        alert.readings = [Reading(text: "1280 ppm", number: 1280), Reading(text: "5 µg/m³", number: 5),
                          Reading(text: "12 µg/m³", number: 12), Reading(text: "18.0 °C", number: 18),
                          Reading(text: "52.3 %", number: 52.3), Reading(text: "1420 ppb", number: 1420)]
        let sample = Meter(previewTab: .air, monitor: monitor, display: alert)
        for page in [NotchPage.air, .ai] {
            let active = NotchPresentation()
            let layout = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1200, height: 800),
                                       cutout: 0...64, height: 38, style: .black, page: page, taskCount: 2)
            active.show(layout, animated: false)
            active.showReadings = true
            active.expanded = true
            let demo = VStack(alignment: .trailing, spacing: 8) {
                CrystalOrb().shadow(radius: 3).padding(.trailing, 12)
                OrbCard(meter: sample, presentation: active, initial: layout)
                    .shadow(color: .black.opacity(0.26), radius: 8, y: 4)
            }.padding(22).background(LinearGradient(colors: [.init(red: 0.23, green: 0.45, blue: 0.64),
                                                              .init(red: 0.66, green: 0.81, blue: 0.76)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
            try render(demo, page == .air ? "orb-air" : "orb-ai", dark: true)
        }
        try testOrbMotion(sample, root: root, lang: lang)
        let projection = IslandState.project(IslandCounts(tasks, at: now), local: readings[.codex], air: alert,
                                              enabled: true, deadline: now.addingTimeInterval(3480), now: now)
        try render(IslandDetails(state: projection, stale: false).frame(width: 320)
            .padding(14).background(.black, in: RoundedRectangle(cornerRadius: 22)), "island-details", dark: true)
        try notch(.air, "warning", style: .liquid, source: sample)
        try notch(.air, "warning-black", style: .black, source: sample)
        try notch(.air, "edge", style: .gradient, source: sample, width: 108, edge: true)
        try notch(.ai, "edge-ai", style: .gradient, source: sample, width: 108, edge: true)
        try render(NotchEdgeGrip().frame(width: 400, height: 48, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor)), "edge-grip")
        alert.stale = true
        try notch(.air, "warning-stale", style: .liquid, source: Meter(previewTab: .air, monitor: monitor, display: alert))
        var emptyDevice = DeviceDisplay(name: "")
        emptyDevice.channel = .offline
        try notch(.air, "no-sensor", source: Meter(previewTab: .air, monitor: monitor, display: emptyDevice))
        monitor.preview(readings, tasks: [tasks[0]])
        try notch(.air, "one-air", style: .gradient)
        monitor.preview(readings, tasks: tasks)
        var cloud = display
        cloud.channel = .mqtt
        try notch(.air, "cloud", style: .gradient, source: Meter(previewTab: .air, monitor: monitor, display: cloud))
        cloud.channel = .offline
        cloud.stale = true
        cloud.name = String(repeating: L10n.t("极长设备名", "Very long sensor name"), count: 4)
        try notch(.air, "offline", style: .liquid,
                  source: Meter(previewTab: .air, monitor: monitor, display: cloud), width: 216)
        try notch(.ai, "two")
        // Use the same published geometry and SwiftUI transaction as a click or swipe.
        // The hidden panel is as large as both endpoints throughout the transition.
        func pageMotion() throws {
            let test = NotchPresentation()
            test.expanded = true
            test.showReadings = true
            func geometry(_ page: NotchPage) -> NotchGeometry {
                NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1512, height: 982),
                              cutout: 668...844, height: 32, style: .black, page: page, taskCount: 2)
            }
            let first = geometry(.air), second = geometry(.ai)
            test.show(first, animated: false)
            let size = first.window.union(second.window).size
            let rect = NSRect(origin: .zero, size: size)
            let rootView = NotchContent(meter: air, awake: air.awake, presentation: test,
                                        initialGeometry: first, refractionRegion: nil)
                .environment(\.colorScheme, .dark)
                .frame(width: size.width, height: size.height)
                .background(LinearGradient(colors: [Color(red: 0.30, green: 0.50, blue: 0.62),
                                                   Color(red: 0.74, green: 0.82, blue: 0.78)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
            let host = NSHostingView(rootView: rootView)
            host.wantsLayer = true
            let window = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.setFrameOrigin(NSPoint(x: -32000, y: -32000))
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderBack(nil)
            defer { window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            window.display()
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            var clips: [(NSBitmapImageRep, Double)] = []
            for (name, destination) in [("forward", second), ("reverse", first)] {
                test.show(destination, animated: true)
                let start = Date()
                var frames: [(NSBitmapImageRep, Double)] = []
                for i in 0...18 {
                    RunLoop.current.run(until: start.addingTimeInterval(Double(i) / 50))
                    host.layoutSubtreeIfNeeded()
                    window.display()
                    let bitmap = host.bitmapImageRepForCachingDisplay(in: rect)!
                    host.cacheDisplay(in: rect, to: bitmap)
                    frames.append((bitmap, Date().timeIntervalSince(start)))
                }
                test.finishSlide()
                // Keep encoding and pixel sampling out of the animation path.
                var widths: [Int] = []
                for (i, frame) in frames.enumerated() {
                    let bitmap = frame.0
                    let y = Int(23 * CGFloat(bitmap.pixelsHigh) / size.height)
                    let edge = (0..<(bitmap.pixelsWide / 2)).first { x in
                        guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                        return c.blueComponent < 0.20 && c.redComponent < 0.20
                    } ?? 0
                    widths.append(bitmap.pixelsWide - 2 * edge)
                    let delay = i == 0 ? 0.95 : (i == frames.count - 1 ? 0.06 : max(0.02, frames[i+1].1 - frame.1))
                    clips.append((bitmap, delay))
                    try bitmap.representation(using: .png, properties: [:])!
                        .write(to: root.appendingPathComponent("\(lang)-\(name)-\(i).png"))
                }
                print("motion", name, widths)
                precondition(widths.first != widths.last && Set(widths).count > 2)
            }
            let output = root.appendingPathComponent("\(lang)-notch-motion.gif")
            let gif = CGImageDestinationCreateWithURL(output as CFURL, "com.compuserve.gif" as CFString, clips.count, nil)!
            CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for (frame, duration) in clips {
                CGImageDestinationAddImage(gif, frame.cgImage!, [
                    kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: duration]
                ] as CFDictionary)
            }
            precondition(CGImageDestinationFinalize(gif))
            test.show(second, animated: false)
            precondition(test.layout?.surface == second.surface)
            test.show(nil, animated: false)
            precondition(test.layout == nil)
        }
        if lang == "zh" { try pageMotion() }
        let work = CodexProfile(id: UUID(), label: L10n.t("工作", "Work"), connected: true, enabled: true)
        let study = CodexProfile(id: UUID(), label: L10n.t("研究", "Research"), connected: true, enabled: true)
        var full = codex
        full.plan = "Pro"
        full.groups[0].windows[0].remaining = 9
        full.groups[0].windows[1].remaining = 55
        full.resets = QuotaResets(count: 0, expiries: [])
        var rules = QuotaOptions()
        rules.setInterval(-1, for: .codex)
        rules.setInterval(-1, for: study.target)
        rules.burnAlerts = true
        rules.lowAlerts = true
        rules.setInterval(60, for: work.target)
        let low = QuotaNotice(reason: .low, window: full.groups[0].windows[0], group: nil, drop: nil,
                              measuredAt: now, resets: 0, isCodex: true)
        var earlier = codex
        earlier.updatedAt = now.addingTimeInterval(-257)
        monitor.preview([.codex: .init(snapshot: full, notice: low)], tasks: tasks,
                        extra: [(work, .init(snapshot: earlier))], config: rules)
        try panel(meter, name: "multi", dark: false)
        try dashboard("multi-wide", width: 810, expanded: true, dark: true)
        try notch(.ai, "accounts")
        let long = CodexProfile(id: UUID(), label: "Parallel research group", connected: true, enabled: true)
        rules.setInterval(1439, for: long.target)
        monitor.preview([.codex: .init(snapshot: full, notice: low)], tasks: [], extra: [
            (work, .init(error: .timeout, lastSuccess: now.addingTimeInterval(-90000))),
            (long, .init(snapshot: earlier))], config: rules)
        try dashboard("intervals", width: 309, expanded: false, dark: true)
        try dashboard("intervals-wide", width: 1010, expanded: true, dark: false)
        monitor.preview([:], tasks: tasks, extra: [(work, .init(snapshot: full, notice: low)), (study, .init(snapshot: codex))], config: rules)
        try notch(.ai, "work")
        try render(QuotaControls(monitor: monitor, style: .normal, expanded: true)
            .frame(width: 389).fixedSize(horizontal: false, vertical: true).padding(16)
            .background(Color(nsColor: .windowBackgroundColor)), "alerts", dark: false)
        try render(QuotaControls(monitor: monitor, style: .normal, expanded: true)
            .frame(width: 306).fixedSize(horizontal: false, vertical: true).padding(16)
            .background(Color(nsColor: .windowBackgroundColor)), "alerts-compact", dark: true)
        try render(CodexProfilesView(monitor: monitor, configuring: .constant(true))
            .frame(width: 356).fixedSize(horizontal: false, vertical: true).padding(16)
            .background(Color(nsColor: .windowBackgroundColor)), "add", dark: true)
        monitor.preview(readings, tasks: tasks)
        try notch(.ai, "gradient", style: .gradient)
        try notch(.ai, "liquid", style: .liquid)
        let sleeper = CodexActivity(id: "00000000-0000-4000-8000-00000000000c", start: now.addingTimeInterval(-500),
            updated: now, step: .working, title: L10n.t("等待下一次构建", "Wait for the next build"), progress: nil,
            persistent: true, sleepingUntil: now.addingTimeInterval(3868))
        let done = CodexActivity(id: "00000000-0000-4000-8000-00000000000d", start: now.addingTimeInterval(-960),
            updated: now.addingTimeInterval(-320), step: .working, title: L10n.t("整理版本说明", "Draft release notes"),
            progress: nil, completedAt: now.addingTimeInterval(-320))
        monitor.preview([.codex: .init(snapshot: codex)], tasks: [sleeper, done])
        try notch(.ai, "sleep-unread", style: .liquid)
        try dashboard("sleep-unread", width: 389, expanded: false, dark: false)
        func finished(_ id: String, secondsAgo: Double, title: String) -> CodexActivity {
            let end = now.addingTimeInterval(-secondsAgo)
            return CodexActivity(id: id, start: end.addingTimeInterval(-95), updated: end, step: .working,
                                 title: title, progress: nil, completedAt: end)
        }
        let hour = finished("00000000-0000-4000-8000-00000000000f", secondsAgo: 4100,
                            title: L10n.t("校对空气质量周报", "Review weekly air report"))
        let day = finished("00000000-0000-4000-8000-000000000010", secondsAgo: 90100,
                           title: L10n.t("整理设备列表", "Organize devices"))
        monitor.preview([:], tasks: [done, hour, day])
        try notch(.ai, "completed", style: .liquid)
        monitor.preview([:], tasks: [done, day])
        try notch(.ai, "after-read", style: .liquid)
        monitor.preview([:], tasks: tasks)
        try notch(.ai, "activity-only", style: .black)
        monitor.preview([:], tasks: tasks + [sleeper])
        try notch(.ai, "three", style: .liquid)
        try notch(.ai, "hover-static", style: .gradient, hover: tasks[1].id)
        let middle = CodexActivity(id: "00000000-0000-4000-8000-00000000000e", start: now.addingTimeInterval(-180),
            updated: now, step: .working, title: L10n.t("检查仪表盘布局", "Review dashboard layout"),
            progress: L10n.t("核对中英文界面的边距和文字对齐。", "Checking spacing in both languages."))
        monitor.preview([:], tasks: tasks + [middle, sleeper, done])
        try notch(.ai, "scroll-compact", style: .liquid)
        func testTaskScroll() throws {
            let layout = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                       cutout: 668...844, height: 32, style: .liquid,
                                       page: .ai, taskCount: 5, hasQuota: false)
            let state = NotchPresentation()
            state.expanded = true
            state.showReadings = true
            state.show(layout, animated: false)
            let size = layout.window.size
            let rect = NSRect(origin: .zero, size: size)
            let view = NotchContent(meter: air, awake: air.awake, presentation: state,
                                    initialGeometry: layout, refractionRegion: nil)
                .environment(\.colorScheme, .dark)
                .frame(width: size.width, height: size.height)
                .background(LinearGradient(colors: [Color(red: 0.30, green: 0.50, blue: 0.62),
                                                   Color(red: 0.74, green: 0.82, blue: 0.78)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
            let host = NSHostingView(rootView: view.environment(\.previewHoveredTask, nil))
            let window = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.setFrameOrigin(NSPoint(x: -32000, y: -32000))
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderBack(nil)
            defer { window.contentView = nil; window.close() }
            func settle() {
                host.layoutSubtreeIfNeeded()
                window.display()
                RunLoop.current.run(until: Date().addingTimeInterval(0.14))
            }
            func nativeScroller(_ node: NSView) -> NSScrollView? {
                if let scroll = node as? NSScrollView { return scroll }
                for child in node.subviews {
                    if let found = nativeScroller(child) { return found }
                }
                return nil
            }
            settle()
            guard let scroll = nativeScroller(host), let document = scroll.documentView else {
                preconditionFailure("No native vertical task scroller")
            }
            let viewport = scroll.contentView
            let distance = document.bounds.height - viewport.bounds.height
            precondition(abs(viewport.bounds.height - NotchGeometry.scrollHeight) < 1)
            precondition(abs(distance - 2 * NotchGeometry.rowStride) < 1 && !scroll.hasHorizontalScroller)
            func checkHover(_ task: CodexActivity, row: Int, name: String) throws {
                let plain = frame()
                let offset = viewport.bounds.origin
                host.rootView = view.environment(\.previewHoveredTask, task.id)
                settle()
                let hovered = frame()
                try hovered.representation(using: .png, properties: [:])!
                    .write(to: root.appendingPathComponent("\(lang)-notch-hover-\(name).png"))
                let left = Int((size.width - layout.surface.width) / 2 + layout.contentInset - NotchGeometry.taskSidePadding)
                let right = Int(size.width) - left - 1
                let top = Int(layout.cutout.height + 4 + NotchGeometry.hintHeight
                    + 2 * NotchGeometry.sectionSpacing(hasQuota: false) - NotchGeometry.taskTopPadding)
                    + row * Int(NotchGeometry.rowStride)
                let bottom = top + Int(NotchGeometry.taskHeight) - 1
                func change(_ x: Int, _ y: Int) -> CGFloat {
                    color(hovered, x, y).redComponent - color(plain, x, y).redComponent
                }
                // Both vertical sides light up, all four corner pixels stay
                // clear. Check against an unhovered frame of the same row.
                for y in [top + 1, bottom - 1] {
                    precondition(change(Int(size.width / 2), y) > 0.05, "Hover edge obscured by clipping or fade")
                }
                for x in [left + 2, right - 2] {
                    precondition(change(x, top + 19) > 0.03, "Hover side clipped")
                    for y in [top + 2, bottom - 2] {
                        precondition(abs(change(x, y)) < 0.02, "Square hover corner")
                    }
                }
                host.rootView = view.environment(\.previewHoveredTask, nil)
                settle()
                precondition(nativeScroller(host) === scroll && viewport.bounds.origin == offset)
                print("PASS: rounded task hover", name)
            }
            try checkHover(tasks[0], row: 0, name: "first")
            try checkHover(tasks[1], row: 1, name: "middle")
            viewport.scroll(to: NSPoint(x: 0, y: 0.5 * NotchGeometry.rowStride))
            scroll.reflectScrolledClipView(viewport)
            settle()
            try frame().representation(using: .png, properties: [:])!
                .write(to: root.appendingPathComponent("\(lang)-notch-scroll-middle.png"))
            viewport.scroll(to: NSPoint(x: 0, y: distance))
            scroll.reflectScrolledClipView(viewport)
            settle()
            precondition(viewport.bounds.origin.y > 70 && state.layout?.page == .ai)
            let bitmap = host.bitmapImageRepForCachingDisplay(in: rect)!
            host.cacheDisplay(in: rect, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!
                .write(to: root.appendingPathComponent("\(lang)-notch-scroll-bottom.png"))
            try checkHover(done, row: 2, name: "last")
            // A fresh sample for the same tasks must not reset the scroll position.
            var changed = sleeper
            changed.sleepingUntil = now.addingTimeInterval(2_700)
            monitor.preview([:], tasks: tasks + [middle, changed, done])
            settle()
            precondition(viewport.bounds.origin.y > 70 && nativeScroller(host) === scroll)
            viewport.scroll(to: .zero)
            scroll.reflectScrolledClipView(viewport)
            settle()
            precondition(viewport.bounds.origin.y < 1)
            print("PASS: reached last task, retained scroll position on refresh and returned to top")

            func frame() -> NSBitmapImageRep {
                host.layoutSubtreeIfNeeded()
                window.display()
                let bitmap = host.bitmapImageRepForCachingDisplay(in: rect)!
                host.cacheDisplay(in: rect, to: bitmap)
                return bitmap
            }
            func color(_ image: NSBitmapImageRep, _ x: Int, _ y: Int) -> NSColor {
                let sx = CGFloat(image.pixelsWide) / size.width
                let sy = CGFloat(image.pixelsHigh) / size.height
                return image.colorAt(x: Int(CGFloat(x) * sx), y: Int(CGFloat(y) * sy))!.usingColorSpace(.sRGB)!
            }
            // All three captions should be above the fade, with the same
            // visual clearance as the side inset at either scroll endpoint.
            let bottom = Int(layout.surface.height)
            let left = Int((size.width - layout.surface.width) / 2 + layout.contentInset)
            let margin = Int(NotchGeometry.margin(for: layout.style))
            let stride = Int(NotchGeometry.rowStride)
            for sample in [frame(), bitmap] {
                for row in 0..<3 {
                    let baseline = bottom - margin - row * stride
                    let hasCaption = (baseline - 8...baseline).contains { y in
                        (left + 23...left + 90).contains { x in color(sample, x, y).greenComponent > 0.45 }
                    }
                    precondition(hasCaption, "Missing task caption")
                }
                for y in (bottom - margin + 3)..<(bottom - 1) {
                    precondition(!(left...left + 90).contains { x in color(sample, x, y).greenComponent > 0.4 })
                }
            }
            print("PASS: three visible task captions with a clear bottom margin at both endpoints")
            // Colored desktop fixture should still be visible at both lower
            // corners. The center at the same height belongs to the notch.
            let low = Int(layout.surface.height) - 6
            precondition(color(bitmap, 48, low).blueComponent > 0.3)
            precondition(color(bitmap, Int(size.width) - 48, low).blueComponent > 0.3)
            precondition(color(bitmap, Int(size.width / 2), low).blueComponent < 0.22)

            if lang == "zh" && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                // Sample the indicator regions in real SwiftUI frames. Only
                // synthetic data in this non-activating test host is captured.
                var animation = [NSBitmapImageRep]()
                let start = Date()
                for i in 0..<48 {
                    RunLoop.current.run(until: start.addingTimeInterval(Double(i) / 20))
                    if i >= 25 {
                        let x = min(1, Double(i - 25) / 10)
                        viewport.scroll(to: NSPoint(x: 0, y: distance * x * x * (3 - 2 * x)))
                        scroll.reflectScrolledClipView(viewport)
                    }
                    animation.append(frame())
                }
                for center in [76, 118] {
                    let samples = animation.prefix(24).map { image -> Int in
                        var hash = Hasher()
                        for y in center-6...center+6 {
                            for x in 75...92 {
                                hash.combine(Int(color(image, x, y).redComponent * 255))
                            }
                        }
                        return hash.finalize()
                    }
                    print("indicator", center, "distinct samples", Set(samples).count)
                    precondition(Set(samples).count > 3)
                }
                let output = root.appendingPathComponent("\(lang)-notch-tasks.gif")
                let gif = CGImageDestinationCreateWithURL(output as CFURL, "com.compuserve.gif" as CFString,
                                                          animation.count, nil)!
                CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
                for (i, frame) in animation.enumerated() {
                    CGImageDestinationAddImage(gif, frame.cgImage!, [kCGImagePropertyGIFDictionary: [
                        kCGImagePropertyGIFDelayTime: i == animation.count - 1 ? 0.6 : 0.05]] as CFDictionary)
                }
                precondition(CGImageDestinationFinalize(gif))
            }
            let compactAir = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                           cutout: 668...844, height: 32, style: .liquid, page: .air)
            for i in 0..<9 {
                let toAir = i.isMultiple(of: 2)
                let rows = tasks + [middle, sleeper, done]
                monitor.preview([:], tasks: toAir ? rows.map { $0.withoutText() } : rows, details: !toAir)
                state.show(toAir ? compactAir : layout, animated: true)
                RunLoop.current.run(until: Date().addingTimeInterval(0.045))
            }
            RunLoop.current.run(until: Date().addingTimeInterval(NotchPresentation.pageDuration + 0.05))
            state.finishSlide()
            settle()
            precondition(state.layout?.page == .air && nativeScroller(host) == nil)
            let finalFrame = frame()
            precondition(color(finalFrame, 85, 115).blueComponent > 0.32)
            try finalFrame.representation(using: .png, properties: [:])!
                .write(to: root.appendingPathComponent("\(lang)-notch-reversals.png"))
            print("PASS: rounded AI surface and nine interrupted page changes settle on Air without an old task list")
        }
        try testTaskScroll()
        monitor.preview([.codex: .init(snapshot: codex)], tasks: tasks + [sleeper, done])
        try notch(.ai, "scroll-full", style: .gradient)
        monitor.preview([.antigravity: .init(snapshot: google)], tasks: [tasks[0]])
        try notch(.ai, "one")
        monitor.preview([.codex: .init(snapshot: codex)], tasks: [])
        try notch(.ai, "empty")
        try notch(.air, "idle")
        monitor.preview([:], tasks: [])
        try notch(.ai, "setup")
        var limited = codex
        limited.groups = [QuotaGroup(name: nil, windows: [QuotaWindow(minutes: 10080, remaining: 7,
                                                                     resetsAt: now.addingTimeInterval(90_000))])]
        limited.plan = "Pro"
        limited.resets = nil
        let anonymous = CodexActivity(id: "t", start: now.addingTimeInterval(-40000), updated: now,
                                      step: .running, title: nil, progress: nil)
        monitor.preview([.codex: .init(snapshot: limited)], tasks: [anonymous], details: false)
        try notch(.ai, "single-limit")
        try panel(meter, name: "private", dark: true)
        monitor.preview([.codex: .init(snapshot: codex), .antigravity: .init(error: .unavailable)], tasks: tasks)
        try dashboard("unavailable", width: 760, expanded: true, dark: false)
        func manage(_ width: CGFloat, _ name: String, dark: Bool = false) throws {
            try render(CodexProfilesView(monitor: monitor, configuring: .constant(true))
                .frame(width: width).fixedSize(horizontal: false, vertical: true).padding(16)
                .background(Color(nsColor: .windowBackgroundColor)), name, dark: dark)
        }
        let exampleGroup = L10n.t("工作", "Work")
        var other = CodexProfile(id: UUID(), label: L10n.t("开发账号", "Development"), connected: true, enabled: true)
        other.labels = AccountLabels(name: other.label, group: exampleGroup, tags: [L10n.t("开发", "Dev"), "Swift"])
        other.hint = "ab•••e@…"
        other.signedInAt = now.addingTimeInterval(-86400*4)
        var personal = CodexProfile(id: UUID(), label: L10n.t("账号 2", "Account 2"), connected: true, enabled: true)
        personal.hint = "sa•••y@…"
        personal.signedInAt = now
        personal.group = L10n.t("个人", "Personal")
        personal.tags = [L10n.t("写作", "Writing")]
        var weekly = codex
        weekly.plan = "Pro"
        weekly.groups[0].windows.removeFirst()
        rules.setInterval(60, for: other.target)
        rules.setInterval(-1, for: personal.target)
        monitor.preview([.codex: .init(snapshot: codex)], tasks: tasks,
                        extra: [(other, .init(snapshot: earlier)), (personal, .init(snapshot: weekly))], config: rules)
        try manage(810, "accounts")
        try manage(359, "accounts-small", dark: true)
        try manage(275, "accounts-minimum")
        try render(AccountLabelsEditor(monitor: monitor, target: other.target, finish: {})
            .frame(width: 292).fixedSize(horizontal: false, vertical: true).padding(16)
            .background(Color(nsColor: .windowBackgroundColor)), "organize", dark: false)
        try dashboard("labels", width: 810, expanded: true, dark: false)
        try dashboard("labels-small", width: 309, expanded: false, dark: true)
        try render(AccountFilterMenu(monitor: monitor, selection: .constant(.group(exampleGroup)))
            .frame(width: 309).fixedSize(horizontal: false, vertical: true).padding(16)
            .background(Color(nsColor: .windowBackgroundColor)), "filtered")
        var lengthy = other
        lengthy.labels = AccountLabels(name: String(repeating: "W", count: 24),
            group: String(repeating: "W", count: 16), tags: (1...6).map { "\(String(repeating: "X", count: 11))\($0)" })
        monitor.preview([:], tasks: [], extra: [(lengthy, .init(snapshot: weekly)), (personal, .init(error: .signIn))])
        try manage(275, "accounts-long", dark: true)
        try dashboard("labels-long", width: 309, expanded: false, dark: false)
        // A synthetic prompt exercises the inline device sign-in UI.
        let pending = QuotaMonitor(defaults: defaults, fetch: { _,_ in preconditionFailure() },
                                   read: { _ in .ready([]) }, accountRunner: { _,_,stopped,show in
            show(CodexDevicePrompt(url: CodexDevicePrompt.page.absoluteString, code: "TEST-CODE")!)
            for _ in 0..<300 where !stopped() { Thread.sleep(forTimeInterval: 0.01) }
            return .failure(.cancelled)
        }, listenForChanges: false)
        pending.addProfile(method: .deviceCode)
        let until = Date().addingTimeInterval(2)
        while pending.devicePrompt == nil && Date() < until {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        precondition(pending.devicePrompt != nil)
        try render(CodexProfilesView(monitor: pending, configuring: .constant(true))
            .frame(width: 275).fixedSize(horizontal: false, vertical: true).padding(16)
            .background(Color(nsColor: .windowBackgroundColor)), "device", dark: true)
        pending.cancelLogin()
        precondition(pending.devicePrompt == nil)
        let extra = CodexActivity(id: "long", start: now.addingTimeInterval(-90000), updated: now, step: .searching,
                                  title: String(repeating: "Long title ", count: 12),
                                  progress: String(repeating: "Progress ", count: 15))
        monitor.preview(readings, tasks: [extra] + tasks)
        try notch(.ai, "long")
        try dashboard("long", width: 309, expanded: false, dark: false)
    }
}
