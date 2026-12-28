// SwiftUI layout fixtures only. Never open the production app or contact a CLI.
import AppKit
import SwiftUI

@main
struct QuotaPreview {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let lang = L10n.current.rawValue
        let root = URL(fileURLWithPath: "build/validation38-50", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "Skylight.QuotaPreview." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = QuotaMonitor(defaults: defaults, fetch: { _,_ in .failure(.missingTool) }, read: { _ in .ready([]) },
                                   accountRunner: { _,_,_ in .failure(.cancelled) }, permission: { _ in false },
                                   delivery: { _,_,_ in false }, listenForChanges: false)
        let meter = Meter(previewTab: .quota, monitor: monitor)
        let now = Date()
        let tasks = [
            CodexActivity(id: "a", start: now.addingTimeInterval(-39), updated: now, step: .running,
                          title: L10n.t("检查充电站调度结果", "Check charging station schedules"),
                          progress: L10n.t("正在核对周末的负荷曲线和电价数据。", "Comparing weekend loads with the tariff data.")),
            CodexActivity(id: "b", start: now.addingTimeInterval(-156), updated: now, step: .editing,
                          title: L10n.t("为菜单栏添加深色模式", "Add dark mode to the menu bar"),
                          progress: L10n.t("对照浅色和深色预览，检查长文本与多任务显示。", "Comparing both themes with long task descriptions and multiple running sessions."))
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
            let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
            var size = host.fittingSize
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.isReleasedWhenClosed = false
            window.contentView = host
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
            let bitmap = host.bitmapImageRepForCachingDisplay(in: rect)!
            host.cacheDisplay(in: rect, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("\(lang)-\(name).png"))
            print(lang, name, size)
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
        try panel(air, name: "menu-air", dark: false)
        try panel(Meter(previewTab: .awake, monitor: monitor), name: "menu-awake", dark: true)
        try panel(Meter(previewTab: .traffic, monitor: monitor), name: "menu-traffic", dark: false)
        let settings = Meter(previewTab: .settings, monitor: monitor)
        settings.settingsCategory = .appearance
        try panel(settings, name: "menu-appearance", dark: false)
        settings.settingsCategory = .other
        try panel(settings, name: "menu-other", dark: true)
        let presentation = NotchPresentation()
        presentation.expanded = true
        presentation.showReadings = true
        func notch(_ page: NotchPage, _ name: String, style: NotchStyle = .black) throws {
            let geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                         cutout: 668...844, height: 32, style: style,
                                         page: page, taskCount: monitor.activity?.tasks.count ?? 0)
            let view = NotchContent(meter: air, awake: air.awake, presentation: presentation,
                                    geometry: geometry, refractionRegion: nil)
                .frame(width: geometry.window.width, height: geometry.window.height)
                .background(LinearGradient(colors: [Color(red: 0.30, green: 0.50, blue: 0.62), Color(red: 0.74, green: 0.82, blue: 0.78)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
            try render(view, "notch-" + name, dark: true)
        }
        try notch(.air, "air")
        try notch(.ai, "two")
        let work = CodexProfile(id: UUID(), label: L10n.t("工作", "Work"), connected: true, enabled: true)
        let study = CodexProfile(id: UUID(), label: L10n.t("研究", "Research"), connected: true, enabled: true)
        var full = codex
        full.plan = "Pro"
        full.groups[0].windows[0].remaining = 9
        full.groups[0].windows[1].remaining = 55
        full.resets = QuotaResets(count: 0, expiries: [])
        var rules = QuotaOptions()
        rules.minutes = -1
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
        try render(CodexProfilesView(monitor: monitor, adding: true)
            .frame(width: 356).fixedSize(horizontal: false, vertical: true).padding(16)
            .background(Color(nsColor: .windowBackgroundColor)), "add", dark: true)
        monitor.preview(readings, tasks: tasks)
        try notch(.ai, "gradient", style: .gradient)
        try notch(.ai, "liquid", style: .liquid)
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
        let sample = QuotaSnapshot(provider: .claude, plan: "Max",
                                   groups: [QuotaGroup(name: nil, windows: google.groups[0].windows)], updatedAt: now)
        monitor.preview([.codex: .init(snapshot: codex), .claude: .init(snapshot: sample),
                         .antigravity: .init(snapshot: google), .copilot: .init(error: .unavailable)], tasks: tasks)
        try dashboard("four", width: 760, expanded: true, dark: false)
        let extra = CodexActivity(id: "long", start: now.addingTimeInterval(-90000), updated: now, step: .searching,
                                  title: String(repeating: "Long title ", count: 12),
                                  progress: String(repeating: "Progress ", count: 15))
        monitor.preview(readings, tasks: [extra] + tasks)
        try notch(.ai, "long")
        try dashboard("long", width: 309, expanded: false, dark: false)
    }
}
