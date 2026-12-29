// Build the tour artwork from the same AppKit and SwiftUI trees as the app.
// Hidden windows, synthetic data, no desktop capture, credentials or collectors.
import SwiftUI
import AppKit

@main struct GuideAssets {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        _ = NSApp.setActivationPolicy(.prohibited)
        NSApp.finishLaunching()
        let lang = L10n.current.rawValue
        let output = URL(fileURLWithPath: "build/validation411/assets", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let suite = "Skylight.GuideAssets." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = QuotaMonitor(defaults: defaults, fetch: { _,_ in .failure(.missingTool) }, read: { _ in .ready([]) },
                                   accountRunner: { _,_,_,_ in .failure(.cancelled) }, permission: { _ in false },
                                   delivery: { _,_,_ in false }, listenForChanges: false)
        // Offscreen AppKit snapshots cannot composite the backdrop behind Liquid Glass.
        UserDefaults.standard.register(defaults: ["awakeCardStyle": "normal"])
        let samples = GuideSamples()
        let work = CodexProfile(id: UUID(), label: L10n.t("工作", "Work"), connected: true, enabled: true)
        var pro = samples.quota
        pro.plan = "Pro"
        pro.groups[0].windows[0].remaining = 12
        pro.groups[0].windows[1].remaining = 56
        pro.resets = nil
        var options = QuotaOptions()
        options.setInterval(-1, for: .codex)
        options.setInterval(60, for: work.target)
        // Apply the example order before seeding static readings so no scheduled
        // check can replace them with the unavailable-tool fixture.
        monitor.arrange(.quotaFirst)
        monitor.preview([.codex: .init(snapshot: samples.quota)], tasks: Array(samples.tasks.prefix(2)),
                        extra: [(work, .init(snapshot: pro))], config: options)
        var air = samples.air
        air.detail = ConnectionChannel.lan.statusTitle + " · 09:41:00"
        for metric in air.readings.indices {
            let value = air.readings[metric].number!
            for j in -288...0 {
                let wave = sin(Double(j) * 0.06) + 0.25 * sin(Double(j) * 0.3)
                let scale = [65.0,1,1,0.4,1,10][metric]
                air.history[metric].samples.append(Sample(id: samples.start.addingTimeInterval(Double(j) * 300), value: value + scale * wave, segment: 0))
            }
        }
        func prepare(_ window: NSWindow) {
            window.appearance = NSAppearance(named: .aqua)
            window.setFrameOrigin(NSPoint(x: -32000,y: -32000))
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
        }
        func save(_ view: NSView, _ name: String) {
            view.layoutSubtreeIfNeeded()
            view.window?.display()
            let size = view.bounds.size
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = size
            view.cacheDisplay(in: view.bounds, to: rep)
            // Behind-window glass is transparent in an offscreen panel. Supply
            // a light backing and the actual selected segment label in that cutout.
            let paper = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: rep.pixelsWide, pixelsHigh: rep.pixelsHigh,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            paper.size = size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: paper)
            NSColor(white: 0.81, alpha: 1).setFill()
            NSRect(origin: .zero, size: size).fill()
            func selection(_ child: NSView) {
                if let control = child as? NSSegmentedControl, control.selectedSegment >= 0,
                   let title = control.label(forSegment: control.selectedSegment) {
                    let text = title as NSString
                    let rect = control.convert(control.bounds, to: nil)
                    let pitch = (rect.width - 4) / CGFloat(control.segmentCount)
                    let center = rect.minX + 2 + (CGFloat(control.selectedSegment) + 0.5) * pitch
                    let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.black]
                    let dim = text.size(withAttributes: attr)
                    text.draw(at: CGPoint(x: center - dim.width / 2, y: rect.midY - dim.height / 2), withAttributes: attr)
                }
                child.subviews.forEach(selection)
            }
            selection(view)
            NSGraphicsContext.current!.cgContext.draw(rep.cgImage!, in: CGRect(origin: .zero, size: size))
            NSGraphicsContext.restoreGraphicsState()
            let url = output.appendingPathComponent("\(lang)-\(name).png")
            try! paper.representation(using: .png, properties: [:])!.write(to: url)
            print(name, size)
        }
        func captureTrend(_ meter: Meter, focused: Bool) {
            let view = HoverMetricSideView(meter: meter, model: HoverChartModel(), onHoverChanged: { _ in })
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.guideChartFocus, focused)
                .environment(\.colorScheme, .light).environment(\.displayScale, 2)
            let host = NSHostingView(rootView: view)
            let window = NSPanel(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.contentView = host
            prepare(window)
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))
            save(host, focused ? "trend-point" : "trend")
            window.contentView = nil
            window.close()
        }
        for tab in [AppTab.air, .quota, .awake, .traffic] {
            let meter = Meter(previewTab: tab, monitor: monitor, display: air, guideSample: true)
            meter.tabLayout = TabLayout()
            if tab == .awake {
                meter.awake.diagnostics.preview(AwakeCheck(own: [], disabled: false, date: samples.start, lowPower: false))
                meter.awake.diagnostics.history.preview(.events([]))
                meter.awake.diagnostics.apply([])
            }
            if tab == .traffic { meter.traffic.previewTraffic() }
            let view = Panel(meter: meter, openMainWindow: {}).fixedSize(horizontal: false, vertical: true)
                .background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, .light).environment(\.displayScale, 2)
            let host = NSHostingView(rootView: view)
            let window = NSPanel(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.contentView = host
            prepare(window)
            for _ in 0..<6 {
                host.layoutSubtreeIfNeeded()
                window.setContentSize(host.fittingSize)
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            save(host, String(describing: tab))
            if tab == .awake {
                meter.awake.previewCountdown()
                meter.awake.diagnostics.preview(AwakeCheck(own: [.system], disabled: false, date: samples.start, lowPower: false))
                RunLoop.current.run(until: Date().addingTimeInterval(0.45))
                window.setContentSize(host.fittingSize)
                RunLoop.current.run(until: Date().addingTimeInterval(0.15))
                save(host, "awake-on")
            }
            window.contentView = nil
            window.close()
            if tab == .air {
                captureTrend(meter, focused: false)
                captureTrend(meter, focused: true)
                let dashboard = MainWindow()
                dashboard.captureFixture = { window in
                    prepare(window)
                    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
                    window.contentMinSize = NSSize(width: 904, height: 742)
                    window.setFrame(CGRect(x: -32000, y: -32000, width: 904, height: 742), display: true)
                    RunLoop.current.run(until: Date().addingTimeInterval(0.5))
                    print("window frames", window.frame, window.contentView!.frame)
                    save(window.contentView!.superview!, "window")
                    window.close()
                }
                dashboard.open(meter: meter)
            }
        }
    }
}
