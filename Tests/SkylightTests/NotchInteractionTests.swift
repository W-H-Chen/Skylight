import AppKit
import Foundation
import os

@MainActor
func testNotchNavigation() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let id = "00000000-0000-4000-8000-00000000000a"
    precondition(CodexConversation.link(for: id.uppercased())?.absoluteString == "codex://threads/" + id)
    for invalid in ["", "new", "/new", "settings", id + "?prompt=ignore", id + "#part", "file:///tmp", id + " ", String(id.dropLast()) + "/"] {
        precondition(CodexConversation.link(for: invalid) == nil)
    }
    precondition(!CodexConversation.isOfficialApp(URL(fileURLWithPath: "/bin/cat")))
    let active = CodexActivity(id: id, start: now, updated: now, step: .working, title: "First", progress: "Checking")
    var done = active
    done.completedAt = now
    let newer = CodexActivity(id: id, start: now.addingTimeInterval(1), updated: now.addingTimeInterval(1),
                              step: .working, title: nil, progress: nil)
    let suite = "Skylight.Home." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    precondition(PanelHome.load(defaults) == .ai)
    defaults.set(true, forKey: "notchFollowTasks")
    precondition(PanelHome.load(defaults) == .tasks)
    defaults.set("air", forKey: "panelHome")
    precondition(PanelHome.load(defaults) == .air)
    var nav = NotchNavigation()
    precondition(nav.opening(home: .ai, showAI: true, activityEnabled: false, sample: nil) == .ai)
    nav.choose(.air, tasks: [active])
    precondition(nav.opening(home: .ai, showAI: true, activityEnabled: true, sample: .ready([])) == .ai)
    precondition(nav.opening(home: .ai, showAI: false, activityEnabled: true, sample: .ready([active])) == .air)
    precondition(nav.opening(home: .air, showAI: true, activityEnabled: true, sample: .ready([active])) == .air)
    nav.choose(.ai, tasks: [active])
    precondition(nav.opening(home: .air, showAI: true, activityEnabled: true, sample: nil) == .air)
    precondition(!nav.shouldFollow(.ready([active])))
    precondition(nav.opening(home: .tasks, showAI: true, activityEnabled: true, sample: nil) == .air)
    precondition(!nav.shouldFollow(nil) && nav.shouldFollow(.ready([active])))
    precondition(!nav.shouldFollow(.ready([active])))
    nav.choose(.air, tasks: [active])
    precondition(nav.opening(home: .tasks, showAI: true, activityEnabled: true, sample: .ready([active.withoutText()])) == .air)
    precondition(nav.opening(home: .tasks, showAI: true, activityEnabled: true, sample: .ready([newer])) == .ai)
    precondition(nav.opening(home: .tasks, showAI: true, activityEnabled: true, sample: .ready([done])) == .air)
    precondition(nav.opening(home: .tasks, showAI: true, activityEnabled: false, sample: .ready([active])) == .air)
    var swipe = NotchSwipe()
    precondition(swipe.change(dx: -48, dy: 1, at: 0, phase: .began, momentum: false, page: .ai, aiFirst: true) == .air)
    precondition(swipe.change(dx: 48, dy: 1, at: 1, phase: .began, momentum: false, page: .air, aiFirst: true) == .ai)
    precondition(swipe.change(dx: 48, dy: 0, at: 2, phase: .began, momentum: false, page: .ai, inverted: false, aiFirst: true) == .air)
    print("PASS: AI default, legacy automatic mode, hidden AI, reopens and reversed page order")
    var display = DeviceDisplay(name: "Test")
    precondition(display.notchTimestampText.isEmpty)
    display.updatedAt = now
    precondition(display.notchTimestampText == QuotaClock.absolute(now))
    let screen = CGRect(x: -1800, y: -200, width: 1512, height: 982)
    testNotchHandle(screen)
    testNotchAirWarning()
    for style in NotchStyle.allCases {
        let air = NotchGeometry(screen: screen, cutout: -1132 ... -956, height: 32, style: style, page: .air)
        let ai = NotchGeometry(screen: screen, cutout: -1132 ... -956, height: 32, style: style, page: .ai, taskCount: 2)
        var hover = NotchHover()
        hover.setExpanded(true)
        let edge = CGPoint(x: ai.surface.minX + 30, y: ai.cutout.midY)
        precondition(ai.stay.contains(edge) && !air.stay.contains(edge))
        hover.resized(from: ai, to: air, pointer: edge)
        for t in [0.2, 0.8, 2, 10] {
            precondition(hover.update(at: t, point: edge, geometry: air) == nil && hover.expanded)
        }
        let left = CGPoint(x: edge.x - 20, y: edge.y)
        precondition(hover.update(at: 11, point: left, geometry: air) == nil)
        precondition(hover.update(at: 11.5, point: left, geometry: air) == false)
        let presentation = NotchPresentation()
        presentation.show(ai, animated: false)
        for i in 0..<21 {
            let target = i.isMultiple(of: 2) ? air : ai
            presentation.show(target, animated: true)
            precondition(presentation.departing?.page != target.page && presentation.layout?.page == target.page)
        }
        presentation.finishSlide()
        precondition(presentation.layout?.page == .air && presentation.departing == nil)
        presentation.show(ai, animated: false)
        precondition(presentation.layout?.page == .ai && presentation.departing == nil)
    }
    print("PASS: conversation route allowlist, time-only header, manual follow override, shoulder shrink and rapid reversals")
}

@MainActor
func testWelcomeGuide() {
    for bounds in [CGRect(x: 0, y: 64, width: 1512, height: 888),
                   CGRect(x: -1920, y: -122, width: 1920, height: 1041),
                   CGRect(x: 1512, y: 130, width: 490, height: 420)] {
        let frame = GuideWindow.centeredFrame(in: bounds)
        precondition(bounds.contains(frame))
        precondition(abs(frame.midX - bounds.midX) <= 0.5 && abs(frame.midY - bounds.midY) <= 0.5)
    }
    for language in AppLanguage.allCases {
        for name in ["air", "quota", "window", "traffic", "awake", "awake-on", "trend", "trend-point"] {
            let url = URL(fileURLWithPath: "Resources/Guide/\(language.rawValue)-\(name).png")
            let image = NSBitmapImageRep(data: try! Data(contentsOf: url))!
            if name.hasPrefix("trend") {
                precondition(image.pixelsWide == 712 && image.pixelsHigh == 684)
            } else {
                if name != "window" { precondition(image.pixelsWide == (language == .zh ? 852 : 916)) }
                precondition(image.pixelsWide >= 720 && image.pixelsHigh >= 800)
            }
        }
    }
    let delegate = IslandDelegate()
    var launches = 0
    delegate.afterLaunch { launches += 1 }
    precondition(launches == 0)
    let finished = Notification(name: NSApplication.didFinishLaunchingNotification)
    delegate.applicationDidFinishLaunching(finished)
    delegate.applicationDidFinishLaunching(finished)
    precondition(launches == 1)
    delegate.afterLaunch { launches += 1 }
    precondition(launches == 2)
    for display in [GuideDisplay(camera: true),
                    GuideDisplay(camera: true, size: CGSize(width: 1728, height: 1117)),
                    GuideDisplay(camera: false)] {
        let cutout = display.cutout
        let overview = display.zoom(0)
        precondition(display.size.width * overview > 460 && display.size.height * overview > 260)
        precondition(display.zoom(1) == 1)
        var last = GuideNotchMotion(seconds: 0)
        var openingFrames = 0
        for frame in 1...600 {
            let motion = GuideNotchMotion(seconds: Double(frame) / 60)
            if motion.open > last.open { openingFrames += 1 }
            precondition(abs(motion.open - last.open) < 0.06)
            precondition(abs(motion.air - last.air) < 0.04)
            if motion.air > 0 { precondition(motion.open == 1 && motion.reveal == 1) }
            last = motion
        }
        precondition(openingFrames >= 51 && last.open == 0)
        precondition(GuideNotchMotion(seconds: 3.5).scroll == 1)
        precondition(GuideNotchMotion(seconds: 6).air == 1 && GuideNotchMotion(seconds: 8.5).air == 0)
        precondition(GuideNotchMotion(seconds: 0, airOnly: true).air == 1)
        if !display.base.edgeHandle {
            precondition(display.panel(open: 0, air: 0) == cutout)
            precondition(display.panel(open: 0, air: 1) == cutout)
        }
        for i in 0...20 {
            for j in 0...20 {
                let panel = display.panel(open: CGFloat(i) / 20, air: CGFloat(j) / 20)
                precondition(panel.minY == 0 && abs(panel.midX - cutout.midX) < 0.001)
                precondition(panel.width * display.zoom(1) <= 460)
                precondition((panel.height + GuideDisplay.bezel - 6) * display.zoom(1) + 1 < 260)
                if !display.base.edgeHandle { precondition(panel.contains(cutout)) }
            }
        }
    }
    print("PASS: walkthrough panel remains attached at every sampled size, 14-inch, 16-inch and edge handle")

    for t in [0.1, 1.8, 3.0, 4.2, 6, 7.9, 8.26, 9.4] {
        let start = GuideNotchMotion(seconds: t)
        let slide = GuideSlide(from: start, toAir: start.air < 0.5)
        let first = slide.frame(at: slide.start)
        precondition(first.air == start.air && first.open == start.open && first.scroll == start.scroll)
        let last = slide.frame(at: slide.end)
        precondition(last.air == (slide.toAir ? 1 : 0) && last.open == 1 && last.reveal == 1)
        let mid = slide.frame(at: slide.start + 0.3)
        let reverse = GuideSlide(from: mid, toAir: !slide.toAir)
        precondition(reverse.frame(at: reverse.start).air == mid.air)
    }
    print("PASS: manual slide starts from current geometry and can reverse without flashing")

    let suite = "Skylight.GuideTest." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    precondition(WelcomeGuide.shouldOffer(in: defaults))
    defaults.set(["codex"], forKey: "quotaProviders")
    precondition(!WelcomeGuide.shouldOffer(in: defaults))
    defaults.removeObject(forKey: "quotaProviders")
    let layout = TabLayout([3, 1, 5, -2])
    let menu = WelcomeGuide(layout: layout, hasNotch: true)
    precondition(menu.steps == [.welcome, .notch, .conversation, .edge, .air, .orb, .island, .menuAir, .awake, .traffic, .quota, .dashboard, .tabs])
    precondition(menu.steps.compactMap(\.menuTab) == [.air, .awake, .traffic, .quota])
    let tabs = TabLayout.defaults
    for (from, to) in [(2,1), (1,3), (3,0), (0,3), (3,1), (1,2)] {
        var last = Double(from)
        for frame in 0...180 {
            let t = Double(frame) / 60
            let motion = GuideMenuMotion(from: tabs[from], to: tabs[to], seconds: t)
            precondition(abs(last - motion.position) < 0.04 * Double(abs(to - from)))
            if t <= 0.45 { precondition(motion.position == Double(from) && motion.change == 0) }
            if t > GuideMenuMotion.duration {
                precondition(motion.pointer == 0 && motion.press == 0 && motion.position == Double(to) && motion.change == 1)
            }
            last = motion.position
        }
        let late = GuideMenuMotion(from: tabs[from], to: tabs[to], seconds: 20.6)
        precondition(late.position == Double(to) && late.pointer == 0 && late.change == 1)
    }
    for frame in 0...600 {
        let t = Double(frame) / 60
        let focus = GuideAirFocus(seconds: t)
        if focus.warning > 0 { precondition(focus.amount == 1) }
        if t <= 1 || t >= 9.6 {
            precondition(focus.scale == 1 && focus.offset(in: menu.display) == .zero)
        }
        if t >= 3.65 && t <= 7.35 { precondition(focus.warning == 1) }
        if t >= 2.85 && t <= 3.05 { precondition(focus.amount == 1 && focus.warning == 0) }
        if t <= GuideMenuMotion.duration {
            for tab in tabs {
                let action = GuideMenuAction(tab: tab, seconds: t)
                precondition(action.trend == 0 && action.enabled == 0 && action.scroll == 0 && action.pointer == 0)
            }
        }
    }
    for tab in tabs {
        let final = GuideMenuAction(tab: tab, seconds: GuideMenuAction.end(tab))
        precondition(final.pointer == 0 && final.scroll == 0 && final.trend == 0)
        precondition(final.enabled == (tab == .awake ? 1 : 0))
    }
    let trend = GuideMenuAction(tab: .air, seconds: 4.6)
    precondition(trend.trend == 1 && trend.tooltip == 1 && trend.selected == 1)
    precondition(GuideMenuAction(tab: .traffic, seconds: 4.2).scroll == 181)
    precondition(GuideMenuAction(tab: .quota, seconds: 4.2).scroll == 192)
    precondition(menu.samples.tasks.allSatisfy { CodexConversation.link(for: $0.id) == nil })
    precondition(WelcomeGuide.Step.edge.title == L10n.t("外接屏幕也可选从顶部展开", "Open from the top on external displays"))
    print("PASS: one-shot four-tab drags, reverse navigation, CO2 focus and isolated Codex sample links")
    menu.move(-1)
    menu.toggle(.air)
    precondition(menu.step == .welcome && menu.index == 0 && menu.draft == layout)
    for expected in menu.steps.dropFirst() {
        let previous = menu.step.menuTab
        menu.move(1)
        precondition(menu.previousTab == previous)
        precondition(menu.step == expected && menu.draft == layout)
    }
    menu.toggle(.quota)
    menu.toggle(.traffic)
    menu.toggle(.air)
    precondition(menu.draft.visible == [.air])
    menu.move(1)
    precondition(menu.step == .tabs && menu.isLast)
    menu.move(-1)
    precondition(menu.step == .dashboard && menu.draft.visible == [.air])
    precondition(menu.finish(apply: false, current: layout, defaults: defaults) == layout)
    precondition(!WelcomeGuide.shouldOffer(in: defaults))
    let replay = WelcomeGuide(layout: layout, hasNotch: false)
    precondition(replay.steps == menu.steps)
    precondition(WelcomeGuide.Step.notch.caption(hasNotch: false) != WelcomeGuide.Step.notch.caption(hasNotch: true))
    for _ in replay.steps.dropFirst() { replay.move(1) }
    replay.toggle(.awake)
    replay.toggle(.traffic)
    replay.move(-1)
    replay.move(1)
    var concurrent = layout
    concurrent.move(.quota, by: -2)
    let next = replay.finish(apply: true, current: concurrent, defaults: defaults)
    precondition(next.order == concurrent.order && next.visible == [.quota, .air, .awake])
    precondition(Set(defaults.persistentDomain(forName: suite)?.keys.map { $0 } ?? []) == [WelcomeGuide.key])
    WelcomeGuide.scheduleTabHint(in: defaults)
    precondition(WelcomeGuide.consumeTabHint(in: defaults))
    WelcomeGuide.scheduleTabHint(in: defaults)
    precondition(!WelcomeGuide.consumeTabHint(in: defaults))
    print("PASS: welcome guide skip, repeat, minimum selection, no-notch steps and concurrent tab ordering")
}

@MainActor
func testActivityLifecycle() async {
    let suite = "Skylight.ActivityLifecycle." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["claude", "gemini", "copilot", "cursor"], forKey: "quotaProviders")
    defaults.set(true, forKey: "codexActivityText")
    let reference = Date()
    let task = CodexActivity(id: "mock", start: reference, updated: reference, step: .working,
                             title: "Synthetic title", progress: "Synthetic progress", persistent: true)
    let state = OSAllocatedUnfairLock(initialState: task)
    let readByCodex = OSAllocatedUnfairLock(initialState: false)
    let monitor = QuotaMonitor(defaults: defaults, fetch: { _, _ in preconditionFailure("Unexpected third-party call") },
        read: { details in
            if details { Thread.sleep(forTimeInterval: 0.030) }
            if readByCodex.withLock({ $0 }) { return .ready([]) }
            let sample = state.withLock { $0 }
            return .ready([details ? sample : sample.withoutText()])
        }, permission: { _ in preconditionFailure() }, delivery: { _, _, _ in preconditionFailure() }, listenForChanges: false)
    precondition(monitor.providers.isEmpty && monitor.targets.isEmpty && !monitor.fetching)
    func waitForSample(_ test: () -> Bool) async {
        for _ in 0..<240 {
            if test() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        precondition(test())
    }
    monitor.setNotch(.air)
    await waitForSample { monitor.activity?.tasks == [task.withoutText()] }
    for _ in 0..<8 {
        monitor.setNotch(.ai)
        precondition(monitor.dashboardActivity == nil)
        monitor.setNotch(.air)
        precondition(monitor.activity?.tasks == [task.withoutText()])
    }
    monitor.setNotch(.ai)
    await waitForSample { monitor.dashboardActivity?.tasks == [task] }
    precondition(monitor.localBusy)
    monitor.setNotch(.air)
    precondition(monitor.activity?.tasks == [task.withoutText()])
    state.withLock { $0.sleepingUntil = reference.addingTimeInterval(1800) }
    monitor.setNotch(.ai)
    await waitForSample { monitor.dashboardActivity?.tasks.first?.sleepingUntil != nil }
    precondition(!monitor.localBusy)
    monitor.setNotch(.air)
    state.withLock { $0.sleepingUntil = nil; $0.completedAt = Date() }
    monitor.setNotch(.ai)
    await waitForSample { monitor.dashboardActivity?.tasks.first?.completedAt != nil }
    precondition(!monitor.localBusy)
    // No click in Skylight. Simulate the user reading the conversation directly
    // in Codex, and wait for the next regular foreground sample.
    readByCodex.withLock { $0 = true }
    for _ in 0..<60 {
        if monitor.dashboardActivity == .ready([]) { break }
        try? await Task.sleep(for: .milliseconds(100))
    }
    precondition(monitor.dashboardActivity == .ready([]) && monitor.activity == .ready([]))
    print("PASS: external read removes a completed row and task count while the AI notch stays open")
    readByCodex.withLock { $0 = false }
    monitor.pause("display", true)
    precondition(monitor.activity == nil && monitor.dashboardActivity == nil)
    monitor.pause("display", false)
    monitor.setDetails(false)
    await waitForSample { monitor.activity?.tasks.count == 1 }
    try? await Task.sleep(for: .milliseconds(60))
    precondition(monitor.activity?.tasks.first?.title == nil && monitor.activity?.tasks.first?.progress == nil)
    monitor.setNotch(nil)
    precondition(monitor.activity == nil && !monitor.needsActivity)
    print("PASS: legacy provider inertness, delayed task metadata, privacy on reversal, read-only idle states and sleep")
}

private func testNotchHandle(_ screen: CGRect) {
    func flat(_ active: Bool) -> NotchGeometry? {
        NotchGeometry.target(frame: screen, safeTop: 0, left: nil, right: nil,
                             native: false, handles: active, style: .liquid)
    }
    precondition(flat(false) == nil)
    precondition(NotchGeometry.target(frame: screen, safeTop: 32, left: -1132, right: -956,
                                      native: false, handles: true, style: .liquid) == nil)
    precondition(NotchGeometry.target(frame: screen, safeTop: 32, left: nil, right: nil,
                                      native: true, handles: true, style: .liquid) == nil)
    let edge = flat(true)!
    let point = CGPoint(x: screen.midX, y: screen.maxY)
    precondition(edge.edgeHandle && edge.acceptsEntry(point))
    precondition(edge.gripFrame.maxY == screen.maxY && edge.gripFrame.midX == screen.midX)
    precondition(edge.acceptsEntry(CGPoint(x: screen.midX, y: screen.maxY - 1)))
    for offset in [-22.0, -2, -1.1, 1] {
        precondition(!edge.acceptsEntry(CGPoint(x: screen.midX, y: screen.maxY + offset)))
    }
    precondition(!edge.acceptsEntry(CGPoint(x: screen.midX - 56, y: screen.maxY)))
    let menu = CGPoint(x: screen.midX, y: screen.maxY - 12)
    var hover = NotchHover()
    precondition(hover.update(at: 0, point: point, geometry: edge, dragging: true) == nil && !hover.awaitingEntry)
    precondition(hover.update(at: 1, point: point, geometry: edge) == nil && hover.awaitingEntry)
    precondition(hover.update(at: 1.3, point: menu, geometry: edge) == nil && !hover.awaitingEntry)
    precondition(hover.update(at: 2, point: point, geometry: edge) == nil)
    let shifted = CGPoint(x: point.x + 20, y: point.y)
    precondition(hover.update(at: 2.6, point: shifted, geometry: edge) == nil)
    precondition(hover.update(at: 3, point: shifted, geometry: edge) == nil)
    precondition(hover.update(at: 3.1, point: shifted, geometry: edge) == true)
    let ai = edge.resized(page: .ai, tasks: 5, hasQuota: false)
    precondition(ai.edgeHandle && ai.screenFrame == screen && ai.entry == edge.entry)
    precondition(ai.surface.maxY == screen.maxY && ai.surface.midX == screen.midX)
    precondition(hover.update(at: 4, point: menu, geometry: ai) == nil && hover.expanded)
    precondition(hover.update(at: 5, point: .zero, geometry: ai) == nil)
    precondition(hover.update(at: 5.4, point: .zero, geometry: ai) == false)
    print("PASS: opt-in edge handle, top boundary, movement, drag, menu exclusion and external page resizing")
}

private func testNotchAirWarning() {
    var display = DeviceDisplay(name: "Test")
    display.channel = .lan
    display.stale = false
    for (index, value) in [1001.0, 61, 121, 18, 61, 301].enumerated() {
        display.readings[index].number = value
        precondition(display.notchWarning(at: index, enabled: true)?.tone == .caution)
        precondition(display.notchWarning(at: index, enabled: false) == nil)
    }
    display.readings[0].number = 1000
    precondition(display.notchWarning(at: 0, enabled: true) == nil)
    display.readings[0].number = 1600
    display.channel = .mqtt
    precondition(display.notchWarning(at: 0, enabled: true)?.tone == .high)
    display.stale = true
    precondition(display.notchWarning(at: 0, enabled: true) == nil)
    display.stale = false
    display.channel = .offline
    precondition(display.notchWarning(at: 0, enabled: true) == nil)
    display.channel = .lan
    display.readings[0].missing = true
    precondition(display.notchWarning(at: 0, enabled: true) == nil)
    display.readings[0] = Reading()
    precondition(display.notchWarning(at: 0, enabled: true) == nil)
    print("PASS: six notch warning grades, normal, disabled, stale, offline and missing data")
}
