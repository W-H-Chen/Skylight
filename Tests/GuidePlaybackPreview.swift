import SwiftUI
import AppKit

// Exercise the actual TimelineView in one persistent window. Rendering a
// fresh ImageRenderer per sample cannot reproduce retained clipping defects.
private final class HiddenPanel: NSPanel {
    override var occlusionState: NSWindow.OcclusionState { .visible }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@main struct GuidePlaybackPreview {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        _ = NSApp.setActivationPolicy(.prohibited)
        NSApp.finishLaunching()
        try FileManager.default.createDirectory(atPath: "build/validation40", withIntermediateDirectories: true)
        let guide = WelcomeGuide(layout: TabLayout(), hasNotch: true)
        let rect = CGRect(x: 0, y: 0, width: 550, height: 546)
        let host = NSHostingView(rootView: WelcomeGuideView(guide: guide, finish: { _ in }).frame(width: rect.width, height: rect.height))
        let panel = HiddenPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.contentView = host
        panel.setFrameOrigin(NSPoint(x: -32000, y: -32000))
        panel.orderBack(nil)
        defer { panel.close() }
        func capture(_ name: String) throws {
            host.layoutSubtreeIfNeeded()
            panel.display()
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1100, pixelsHigh: 1092, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = rect.size
            host.cacheDisplay(in: rect, to: rep)
            let path = URL(fileURLWithPath: "build/validation40/live-\(name).png")
            try rep.representation(using:.png, properties:[:])!.write(to: path)
        }
        if CommandLine.arguments.contains("--click") {
            while guide.step != .conversation { guide.move(1) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.7))
            func click(_ point: CGPoint) {
                // Delivered directly to this hidden window only.
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                        context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                    panel.sendEvent(event)
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.65))
            }
            try capture("before-click")
            click(CGPoint(x: 178, y: 275))
            try capture("second-task")
            click(CGPoint(x: 91, y: 348))
            try capture("sidebar")
            click(CGPoint(x: 44, y: 452))
            try capture("return")
            return
        }
        let timing: [[Double]] = [
            [0.5], [2.32, 2.70, 3.65, 4.52, 5.55, 7.96, 8.70], [1.46, 3.22], [1.16],
            [0.55, 1.95, 2.99, 4.94, 6.5, 9.70], [], [], [0.4, 4.65, 6.95], [0.84, 2.05, 3.55], [0.83, 2.0, 4.3], [0.86, 4.2, 6.15]
        ]
        for (i,times) in timing.enumerated() {
            if i != 0 { guide.move(1) }
            let start = Date()
            RunLoop.current.run(until:start.addingTimeInterval(0.18))
            for (j,t) in times.enumerated() {
                RunLoop.current.run(until:start.addingTimeInterval(t))
                try capture("\(i)-\(j)")
            }
        }
        guide.move(-1)
        RunLoop.current.run(until:Date().addingTimeInterval(0.82))
        try capture("reverse")
        RunLoop.current.run(until:Date().addingTimeInterval(1.14))
        try capture("back")
    }
}
