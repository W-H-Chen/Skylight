// Run as a separate -D SKYLIGHT_TEST target. Never start the production app or its monitors.
import SwiftUI
import AppKit
import os

@main
struct AwakePreview {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let lang = L10n.current.rawValue
        let suite = "Skylight.Preview." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let awake = AwakeManager(defaults: prefs)
        let ext = awake.external
        let panel = DisplaySnapshot.Screen(id: 1, builtIn: true, active: true)
        let screen = DisplaySnapshot.Screen(id: 3, builtIn: false, active: true)
        var current = DisplaySnapshot(screens: [panel, screen])
        ext.snapshot = { current }
        ext.supported = { true }
        ext.canSwitch = { true }
        ext.prepare = { true }
        ext.onKeepChange = { _ in true }
        ext.setPanel = { _, on in
            current = DisplaySnapshot(screens: on ? [panel, screen] : [screen])
            return true
        }
        ext.refresh()
        awake.receiveSleepSample(true)
        awake.diagnostics.apply([
            SleepRequest(id: 900001, process: "com.apphousekitchen.aldente-pro", effects: [.sleep, .display]),
            SleepRequest(id: 900002, process: "Very long app name for preview", effects: [.display, .video]),
            SleepRequest(id: 900003, process: "Browser", effects: [.idle])
        ])
        awake.editing.mode = .lock
        awake.editing.keepHotspotEnabled = true
        awake.editing.closedLidEnabled = true
        awake.editing.idleDimBuiltInEnabled = true
        awake.setActive(true)
        let now = Date(timeIntervalSince1970: 1798084574)
        awake.hotspot.preview(.reply(.received, now))
        awake.diagnostics.preview(AwakeCheck(own: [.system], disabled: true, date: now, lowPower: true))
        awake.diagnostics.history.preview(.events([
            SleepEvent(id: 1798083071, cause: .lid),
            SleepEvent(id: 1798082471, cause: .software(1269), possibleSender: "com.apphousekitchen.aldente-pro"),
            SleepEvent(id: 1798071403, cause: .software(1270))
        ]))
        func render<V: View>(_ view: V, _ scenario: String, dark: Bool = false) throws {
            let host = NSHostingView(rootView: view)
            let size = host.fittingSize
            let rect = NSRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            host.frame = rect
            host.layoutSubtreeIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in: rect)!
            host.cacheDisplay(in: rect, to: rep)
            let dest = URL(fileURLWithPath: "build/validation37/\(lang)-\(scenario).png")
            try rep.representation(using: .png, properties: [:])!.write(to: dest)
            print(lang, scenario, size)
        }
        func statusPanel(_ expanded: Bool, _ scenario: String, dark: Bool) throws {
            let review = SleepDiagnosticsView(awake: awake, diagnostics: awake.diagnostics, display: ext, showAll: expanded)
                .padding(12).awakeCardSurface(cornerRadius: 13, style: .normal)
                .frame(width: 309).padding(12).background(Color(nsColor: .windowBackgroundColor))
            try render(review, scenario, dark: dark)
        }
        try statusPanel(false, "status", dark: false)
        try statusPanel(true, "detail", dark: true)
        awake.hotspot.preview(.reply(.silent, now))
        awake.diagnostics.preview(AwakeCheck(own: [], disabled: false, date: now, lowPower: false))
        try statusPanel(false, "fail", dark: false)
        awake.hotspot.preview(.reply(.received, now))
        awake.diagnostics.preview(AwakeCheck(own: [.system], disabled: true, date: now, lowPower: true))
        for scenario in ["ready", "active", "wide", "locked", "unsupported"] {
            if scenario == "active" {
                awake.setActive(false)
                ext.begin()
                try render(DisplayConfirmation(controller: ext, name: "External Display").background(Color(nsColor: .windowBackgroundColor)), "preview")
                ext.proceed()
                ext.check()
                try render(DisplayConfirmation(controller: ext, name: "External Display").background(Color(nsColor: .windowBackgroundColor)), "confirm")
                ext.confirm()
                ext.setKeepOn(true)
                precondition(ext.keepOn)
                awake.previewActivity(true)
                awake.keyboard.preview(.dark)
                awake.diagnostics.preview(AwakeCheck(own: [.system, .display], disabled: true, date: now, lowPower: false))
                let stressRows = awake.diagnostics.apps.map(\.request)
                let chat = SleepRequest.sample().requests?.first { $0.process == "ChatGPT" }
                awake.diagnostics.apply([
                    SleepRequest(id: 900001, process: "com.apphousekitchen.aldente-pro", effects: [.sleep, .display]),
                    chat ?? SleepRequest(id: 900002, process: "ChatGPT", effects: [.idle])
                ])
                let preview = VStack(spacing: 10) {
                    SleepDiagnosticsView(awake: awake, diagnostics: awake.diagnostics, display: ext)
                        .padding(12).awakeCardSurface(cornerRadius: 13, style: .normal)
                    ExternalControls(awake: awake, display: ext, expanded: false, style: .normal)
                }.frame(width: 309).padding(12).background(Color(nsColor: .windowBackgroundColor))
                try render(preview, "summary")
                awake.diagnostics.apply(stressRows)
            }
            if scenario == "locked" {
                awake.setActive(true)
                awake.receiveSleepSample(false)
                awake.diagnostics.preview(AwakeCheck(own: [.system], disabled: false, date: now, lowPower: false))
                awake.diagnostics.apply([])
                awake.diagnostics.history.preview(.events([]))
                precondition(!ext.keepOn)
            }
            if scenario == "unsupported" {
                ext.stop()
                ext.check()
                ext.supported = { false }
                ext.refresh()
                awake.diagnostics.apply(nil)
                awake.keyboard.preview(.restoreFailed)
                awake.diagnostics.preview(AwakeCheck(own: nil, disabled: nil, date: now, lowPower: false))
                awake.diagnostics.history.preview(.unavailable)
            }
            let wide = scenario == "wide"
            let width: CGFloat = wide ? 590 : 309
            let view = AwakeDashboardView(awake: awake, expanded: wide, cardStyle: .normal)
                .frame(width: width).fixedSize(horizontal: false, vertical: true)
                .padding(10).background(Color(nsColor: .windowBackgroundColor))
            try render(view, scenario, dark: wide)
        }
        ext.supported = { true }
        ext.refresh()
        awake.editing.mode = .unlocked
        awake.editing.closedLidEnabled = false
        awake.editing.idleDimTargetBrightness = 0
        awake.previewActivity(true)
        awake.keyboard.preview(.normal, last: now.addingTimeInterval(-40))
        awake.diagnostics.apply([
            SleepRequest(id: 900001, process: "com.apphousekitchen.aldente-pro", effects: [.sleep, .display])
        ])
        awake.diagnostics.history.preview(.events([
            SleepEvent(id: 1798082471, cause: .software(1269), possibleSender: "com.apphousekitchen.aldente-pro")
        ]))
        awake.diagnostics.preview(AwakeCheck(own: [.system], disabled: false, date: now, lowPower: true))
        let compact = VStack(spacing: 10) {
            SleepDiagnosticsView(awake: awake, diagnostics: awake.diagnostics, display: ext, showAll: true)
                .padding(12).awakeCardSurface(cornerRadius: 13, highlighted: true, style: .normal)
            ExternalControls(awake: awake, display: ext, expanded: false, style: .normal)
        }.frame(width: 309).padding(12).background(Color(nsColor: .windowBackgroundColor))
        try render(compact, "unlocked")
        awake.hotspot.preview(.lost(now.addingTimeInterval(20)))
        awake.diagnostics.preview(AwakeCheck(own: [], disabled: false, date: now.addingTimeInterval(20), lowPower: false))
        awake.previewActivity(false)
        try statusPanel(true, "lost", dark: false)
        let historyStart = ProcessInfo.processInfo.systemUptime
        let history = PowerHistoryReader.read()
        print("Read-only day history in ms:", (ProcessInfo.processInfo.systemUptime - historyStart) * 1000, history?.map { ($0.id, $0.label) } as Any)
        // Exercise the same queue QoS used by the keyboard controller, with no
        // real setters enabled in this test target.
        let keyboardRead = OSAllocatedUnfairLock<Bool?>(initialState: nil)
        DispatchQueue(label: "local.skylight.keyboard-probe", qos: .userInitiated).async {
            let available = KeyboardDriver()?.read()?.valid == true
            keyboardRead.withLock { $0 = available }
        }
        let deadline = Date(timeIntervalSinceNow: 3)
        while keyboardRead.withLock({ $0 }) == nil && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
        }
        print("Worker keyboard read only:", keyboardRead.withLock { $0 } as Any)
        print("Hotspot route recognized (no ping):", HotspotRoute.current() != nil)
        let readings = (0..<100).map { _ -> Double in
            let start = ProcessInfo.processInfo.systemUptime
            _ = SleepRequest.sample()
            return (ProcessInfo.processInfo.systemUptime - start)*1000
        }.sorted()
        print("Sample milliseconds mean / p50 / p95:", readings.reduce(0, +)/100, readings[49], readings[94])
        let rows = SleepRequest.readAssertions() ?? [:]
        for (pid, entries) in rows where entries.contains(where: { $0["AssertName"] as? String == AwakeRequests.systemName }) {
            let apps = SleepRequest.parse(rows, ownPID: pid.int32Value)
            precondition(!apps.contains(where: { $0.id == pid.int32Value }))
            let receipt = AwakeRequests.parse(rows, pid: pid.int32Value)
            print("Existing instance read-only · idle/display, excluded from peers:", receipt?.contains(.system) as Any, receipt?.contains(.display) as Any, true)
        }
        let actual = SleepRequest.sample()
        let apps = actual.requests?.map { SleepApp($0) } ?? []
        print("Read only:", actual.disabled as Any, apps.map { ($0.name, $0.icon != nil, $0.request.effects.label) })
        print("Supported:", DisplayTransaction.available, "pair:", DisplaySnapshot.current()?.candidate as Any)
    }
}
