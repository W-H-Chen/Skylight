import Foundation
import os

@MainActor private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<200 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
    precondition(condition())
}

@MainActor func testAwakeStatus() async {
    let suite = "Skylight.Status.Tests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    await testKeyboard(defaults)
    await testHotspot()
    await testSleepHistory()
    await testReceipts(defaults)
}

/// Exercise the Objective-C ABI used by the private driver without touching any real devices.
private final class SimulatedKeyboardClient: NSObject {
    private var value: Float = 0.37
    @objc func copyKeyboardBacklightIDs() -> NSArray { [NSNumber(value: 1), NSNumber(value: UInt64(0x2_1234_5678))] }
    @objc(isKeyboardBuiltIn:) func builtIn(_ id: UInt64) -> Bool { id == 0x2_1234_5678 }
    @objc(brightnessForKeyboard:) func brightness(_ id: UInt64) -> Float { builtIn(id) ? value : -1 }
    @objc(backlightLevelForKeyboard:) func level(_ id: UInt64) -> Float { builtIn(id) ? value : -1 }
    @objc(setBrightness:fadeSpeed:commit:forKeyboard:)
    func set(_ level: Float, speed: Int32, commit: Bool, id: UInt64) -> Bool {
        guard builtIn(id), !commit, speed == 0 else { return false }
        value = level
        return true
    }
}
@MainActor private func testKeyboard(_ defaults: UserDefaults) async {
    precondition(KeyboardDriver(simulated: NSObject.self) == nil)
    let bridge = KeyboardDriver(simulated: SimulatedKeyboardClient.self)!
    let key: UInt64 = 0x2_1234_5678
    precondition(bridge.read() == KeyboardSample(id: key, brightness: 0.37, level: 0.37))
    precondition(!bridge.write(id: 1, brightness: 0) && !bridge.write(id: key, brightness: .nan))
    precondition(bridge.write(id: key, brightness: 0) && bridge.read()?.isDark == true)
    precondition(bridge.write(id: key, brightness: 0.37) && bridge.read()?.brightness == 0.37)
    let model = AwakeManager(defaults: defaults)
    precondition(model.followKeyboardLight && model.editing.protectVideo)
    for battery in [true, false] {
        model.editingBattery = battery
        precondition(model.editing.protectVideo)
        var legacy = model.editing
        legacy.videoProtection = nil
        precondition(legacy.protectVideo)
    }
    model.editingBattery = model.battery
    model.editing.protectVideo = false
    precondition(!AwakeManager(defaults: defaults).editing.protectVideo)
    model.editing.protectVideo = true
    model.followKeyboardLight = false
    precondition(!AwakeManager(defaults: defaults).followKeyboardLight)
    model.followKeyboardLight = true
    model.idleDimBuiltInEnabled = true
    model.testDimmer.readOverride = { 0.8 }
    model.testDimmer.writeOverride = { _ in true }
    precondition(model.testDimmer.dim(to: 0, animated: true))
    precondition(!model.isIdleDimmed && model.testDimmer.isDimmed)
    model.idleDimBuiltInEnabled = false
    precondition(!model.testDimmer.isDimmed && !model.testDimmer.isBlack)
    for flags in 0..<64 {
        let enabled = flags & 1 != 0, active = flags & 2 != 0, asleep = flags & 4 != 0
        let zero = flags & 8 != 0, external = flags & 16 != 0
        let closed = flags & 32 != 0
        let dark = AwakeManager.muteKeyboard(enabled: enabled, active: active, screenAsleep: asleep, panelBlack: zero, external: external, lidClosed: closed)
        precondition(dark == (enabled && (external || (active && (zero || asleep || closed)))))
    }

    var panel: Float = 0.8
    var events = [Bool]()
    var writable = true
    let dimmer = BuiltInDisplayDimmer(defaults: defaults)
    var tick = 20.0
    dimmer.now = { tick }
    dimmer.onBlackChanged = { events.append($0) }
    dimmer.readOverride = { panel }
    dimmer.writeOverride = { value in
        if writable { panel = value }
        return writable
    }
    precondition(dimmer.dim(to: 0, preview: true) && panel > 0 && events.isEmpty)
    precondition(dimmer.dim(to: 0.1) && panel == 0.1 && events.isEmpty)
    writable = false
    precondition(!dimmer.dim(to: 0) && events.isEmpty)
    writable = true
    precondition(dimmer.problem == .dim && !dimmer.applied)
    for _ in 0..<50 { precondition(!dimmer.dim(to: 0) && panel == 0.1) }
    tick += 5
    precondition(dimmer.dim(to: 0) && events == [true] && panel == 0)
    precondition(dimmer.applied && dimmer.problem == nil)
    for _ in 0..<100 { precondition(dimmer.dim(to: 0) && events == [true]) }
    writable = false
    precondition(!dimmer.restore() && events == [true] && dimmer.problem == .restore)
    writable = true
    precondition(dimmer.restore() && events == [true, false] && panel == 0.8)
    panel = 0.001
    precondition(dimmer.dim(to: 0, preview: true) && !dimmer.isBlack)
    precondition(dimmer.dim(to: 0) && dimmer.isBlack && panel == 0)
    precondition(dimmer.restore() && !dimmer.isBlack && panel == 0.001)
    panel = 0.73
    precondition(dimmer.dim(to: 0, animated: true))
    precondition(dimmer.restore() && panel == 0.73 && !dimmer.isBlack)
    precondition(events == [true,false,true,false]) // cancelled fade never mutes

    precondition(!KeyboardSample(id: 1, brightness: .nan, level: 0).valid)
    precondition(!KeyboardSample(id: 0, brightness: 0.1, level: 0).valid)
    precondition(!KeyboardSample(id: 1, brightness: 0.1, level: 1.1).valid)
    var value: KeyboardSample?
    var writes = [Float]()
    var ignoreWrite = false
    let id: UInt64 = 0x1000_0000_0042
    func session() -> KeyboardLightSession {
        let session = KeyboardLightSession(defaults: defaults)
        session.readOverride = { value }
        session.writeOverride = { key, brightness in
            precondition(key == id)
            writes.append(brightness)
            if writable && !ignoreWrite {
                value = KeyboardSample(id: id, brightness: brightness, level: brightness)
            }
            return writable
        }
        return session
    }
    let driver = session()
    precondition(driver.darken() == .unavailable && writes.isEmpty)
    value = KeyboardSample(id: id, brightness: 0, level: 0)
    precondition(driver.darken() == .dark && driver.restore() == .normal && writes.isEmpty)
    value = KeyboardSample(id: id, brightness: 0, level: 0.15)
    precondition(driver.darken() == .unconfirmed && writes.isEmpty)
    value = KeyboardSample(id: id, brightness: 0.004, level: 0.154)
    precondition(driver.darken() == .checking && driver.verify() == .dark && writes == [0])
    precondition(driver.darken() == .dark && writes == [0])
    precondition(session().restore() == .normal && writes == [0, 0.004]) // crash + relaunch
    precondition(session().restore() == .normal && writes.count == 2)
    value = KeyboardSample(id: id, brightness: 0.46, level: 0.2)
    precondition(driver.darken() == .checking)
    value = KeyboardSample(id: id, brightness: 0.78, level: 0.25)
    precondition(driver.restore() == .normal && writes.count == 3) // manual change takes priority
    precondition(driver.darken() == .checking)
    value = KeyboardSample(id: id+1, brightness: 0, level: 0)
    precondition(driver.restore() == .normal && writes.count == 4)
    value = KeyboardSample(id: id, brightness: 0.31, level: 0.22)
    writable = false
    precondition(driver.darken() == .unconfirmed && driver.restore() == .normal && writes.count == 5)
    writable = true
    ignoreWrite = true
    precondition(driver.darken() == .checking && driver.verify() == .unconfirmed)
    precondition(driver.restore() == .normal && writes.count == 6)
    ignoreWrite = false
    precondition(driver.darken() == .checking && driver.verify() == .dark)
    writable = false
    precondition(driver.restore() == .restoreFailed)
    writable = true
    precondition(session().restore() == .normal && writes.last == 0.31 && value?.brightness == 0.31)
    precondition(driver.darken() == .checking && driver.verify() == .dark)
    ignoreWrite = true
    precondition(driver.restore() == .restoring && driver.verifyRestore() == .restoreFailed)
    ignoreWrite = false
    precondition(driver.restore() == .normal && value?.brightness == 0.31)
    // The write is acknowledged before its value is observable, then input
    // wakes the display. The restoration must win over a pending zero.
    ignoreWrite = true
    precondition(driver.darken() == .checking)
    let before = writes.count
    precondition(driver.restore() == .normal && writes.count == before + 1 && writes.last == 0.31)
    let hardware = OSAllocatedUnfairLock(initialState: [Float(0.004)])
    let fake = KeyboardLightSession(defaults: defaults)
    fake.readOverride = {
        let value = hardware.withLock { $0.last! }
        return KeyboardSample(id: id, brightness: value, level: value)
    }
    fake.writeOverride = { uid, level in
        precondition(uid == id)
        hardware.withLock { $0.append(level) }
        return true
    }
    let controller = KeyboardBacklight(testSession: fake)
    for _ in 0..<20 { controller.sync(dark: true) }
    await eventually { controller.state == .dark }
    precondition(hardware.withLock { $0 } == [0.004, 0])
    controller.sync(dark: false)
    await eventually { controller.state == .normal }
    precondition(hardware.withLock { $0 } == [0.004, 0, 0.004] && controller.lastCheck?.confirmed == true)
    controller.sync(dark: true)
    controller.sync(dark: false)
    await eventually { hardware.withLock { $0.count } == 5 && controller.state == .normal }
    try? await Task.sleep(for: .milliseconds(650))
    precondition(controller.state == .normal && hardware.withLock { $0.last } == 0.004)
    controller.sync(dark: true)
    await eventually { controller.state == .checking }
    controller.shutdown()
    precondition(hardware.withLock { $0.last } == 0.004)
    let noHardware = KeyboardBacklight(defaults: defaults)
    noHardware.sync(dark: true)
    await eventually { noHardware.state == .unavailable }
    noHardware.sync(dark: false)
    await eventually { noHardware.state == .normal }
    noHardware.shutdown()
    print("PASS: keyboard gate matrix, failed panel writes, zero vs preview, fade cancellation, original Float, no driver, manual override, different keyboard and restart recovery")
}

@MainActor private func testHotspot() async {
    let phone = HotspotRoute(interface: "en0", addresses: ["127.0.0.1","172.20.10.4"], gateway: "172.20.10.1")!
    precondition(phone.source == "172.20.10.4")
    precondition(phone.pingArguments == ["-n","-c","1","-W","1000","-t","2","-b","en0","-m","1","-S","172.20.10.4","172.20.10.1"])
    for subnet in ["192.168.43.", "192.168.137."] {
        precondition(HotspotRoute(interface: "en12", addresses: [subnet+"2"], gateway: subnet+"1") != nil)
    }
    for address in ["172.20.10.1", "172.20.10.2\n","172.20.10.2 -c 2","192.168.43.4",
                    "172.20.10.02", "172.20.10.0", "172.20.10.255", "172.20.10.999", "172.20.10.-1"] {
        precondition(HotspotRoute(interface: "en0", addresses: [address], gateway: phone.gateway) == nil)
    }
    for interface in ["utun2", "en1/other", "en", "enA", "lo0", "en123456789"] {
        precondition(HotspotRoute(interface: interface, addresses: [phone.source], gateway: phone.gateway) == nil)
    }
    precondition(HotspotRoute(interface: "en0", addresses: ["192.168.1.7"], gateway: "192.168.1.1") == nil)
    precondition(HotspotRoute.Reply(status: 0) == .received && HotspotRoute.Reply(status: 2) == .silent)
    precondition(HotspotRoute.Reply(status: -2) == .failed && HotspotRoute.Reply(status: 1) == .failed)

    let route = OSAllocatedUnfairLock<HotspotRoute?>(initialState: nil)
    let count = OSAllocatedUnfairLock(initialState: 0)
    let monitor = HotspotMonitor()
    var uptime = 0.0
    monitor.now = { uptime }
    monitor.current = { @Sendable in route.withLock { $0 } }
    monitor.probe = { @Sendable path in
        precondition(path == phone)
        count.withLock { $0 += 1 }
        return .received
    }
    monitor.setEnabled(true)
    await eventually { monitor.status == .notDetected }
    precondition(count.withLock { $0 } == 0)
    route.withLock { $0 = phone }
    monitor.check()
    await eventually { if case .reply(.received, _) = monitor.status { return true }; return false }
    precondition(count.withLock { $0 } == 1)
    precondition(monitor.lastResponse != nil && monitor.lastFailure == nil)
    uptime = 3
    monitor.pathChanged()
    monitor.check()
    await eventually { if case .reply(.received, _) = monitor.status { return true }; return false }
    precondition(count.withLock { $0 } == 1)
    uptime = 4
    monitor.setEnabled(false)
    monitor.setEnabled(true)
    try? await Task.sleep(for: .milliseconds(30))
    precondition(count.withLock { $0 } == 1)
    uptime = 60
    monitor.probe = { @Sendable _ in .silent }
    monitor.check()
    await eventually { if case .reply(.silent, _) = monitor.status { return true }; return false }
    precondition(monitor.status.warning && monitor.lastFailure != nil)
    route.withLock { $0 = nil }
    monitor.check()
    await eventually { if case .lost = monitor.status { return true }; return false }
    route.withLock { $0 = phone }
    uptime += 60
    monitor.probe = { @Sendable _ in
        count.withLock { $0 += 1 }
        route.withLock { $0 = nil }
        return .received
    }
    monitor.check()
    await eventually { monitor.status == .checking }
    precondition(count.withLock { $0 } == 2)
    route.withLock { $0 = phone }
    uptime += 60
    let entered = OSAllocatedUnfairLock(initialState: false)
    let resume = DispatchSemaphore(value: 0)
    monitor.probe = { @Sendable _ in
        entered.withLock { $0 = true }
        _ = resume.wait(timeout: .now() + 2)
        return .received
    }
    monitor.check()
    await eventually { entered.withLock { $0 } }
    for _ in 0..<20 { monitor.check() }
    monitor.setEnabled(false)
    resume.signal()
    try? await Task.sleep(for: .milliseconds(50))
    precondition(monitor.status == .off && !monitor.enabled)
    print("PASS: hotspot route validation, no probes on normal network, response, errors, throttle, route switch, stale response and stop")
}

@MainActor private func testSleepHistory() async {
    let events = SleepEvent.parse("""
    1798082471|Entering Sleep state due to 'Software Sleep pid=1269':TCPKeepAlive=active
    1798083071|Entering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active
    1798083652|Entering Sleep state due to 'Maintenance Sleep':TCPKeepAlive=active
    1798084574|Entering Sleep state due to 'Sleep Service Back to Sleep':TCPKeepAlive=active
    1798084601|Entering Sleep state due to 'Idle Sleep'
    1798084602|Entering Sleep state due to 'Low Battery Sleep'
    1798084603|Entering Sleep state due to 'Thermal Emergency Sleep'
    1798084604|Entering Sleep state due to 'Software Sleep pid=-1'
    1798084605|Entering Sleep state due to 'Unknown Private Detail'
    1798084605|An unrelated private message
    broken|Entering Sleep state due to 'Software Sleep pid=1269'
    -1|Entering Sleep state due to 'Software Sleep pid=1269'
    """)
    precondition(events.map(\.cause) == [.software(1269), .lid, .idle, .power, .thermal, .software(nil), .other])
    let event = events[0]
    let record = "1798082441|1269|com.apphousekitchen.aldente-pro"
    precondition(event.correlate(record) == "com.apphousekitchen.aldente-pro")
    precondition(event.correlate(record + "\n" + record) == "com.apphousekitchen.aldente-pro")
    precondition(event.correlate(record + "\n1798082460|1269|different") == nil)
    for invalid in ["1798082472|1269|future", "1798082350|1269|expired", "1798082441|1268|mismatch",
                    "1798082441|1269|/private/record", "1798082441|1269|-", "1798082441|1269|foo|bar"] {
        precondition(event.correlate(invalid) == nil)
    }
    precondition(!events.last!.label.contains("Private"))
    let history = SleepHistory()
    let samples = OSAllocatedUnfairLock(initialState: 0)
    history.read = { @Sendable in samples.withLock { $0 += 1 }; return events }
    history.show(true)
    await eventually { history.report == .events(events) }
    for _ in 0..<100 { history.refresh(); history.show(false); history.show(true) }
    precondition(samples.withLock { $0 } == 1)
    history.show(false)
    let gateway = HotspotStatus.reply(.received, Date())
    history.willSleep(awake: true, hotspot: gateway)
    history.didWake()
    precondition(history.lastInterruption?.gateway == gateway && samples.withLock { $0 } == 1)
    history.read = { @Sendable in samples.withLock { $0 += 1 }; return nil }
    history.show(true)
    await eventually { history.report == .unavailable }
    precondition(samples.withLock { $0 } == 2)
    history.show(false)
    print("PASS: software/lid/idle/battery/thermal sleep, PID time windows, untrusted and ambiguous identities, history cache, hidden wake and unavailable log")
}

@MainActor private func testReceipts(_ defaults: UserDefaults) async {
    let pid: pid_t = 4001
    let key = NSNumber(value: pid)
    let system: [String:Any] = ["AssertType":"PreventUserIdleSystemSleep", "AssertName":AwakeRequests.systemName, "AssertLevel":255]
    let display: [String:Any] = ["AssertionTrueType":"NoDisplaySleepAssertion", "AssertName":AwakeRequests.displayName, "AssertLevel":255]
    let off = ["AssertType":"PreventUserIdleDisplaySleep", "AssertName":AwakeRequests.displayName, "AssertLevel":0] as [String:Any]
    let other = ["AssertType":"PreventUserIdleSystemSleep", "AssertName":"Foreign", "AssertLevel":255] as [String:Any]
    precondition(AwakeRequests.parse([key:[system, display]], pid: pid) == [.system,.display])
    precondition(AwakeRequests.parse([key:[off, system]], pid: pid) == [.system])
    precondition(AwakeRequests.parse([key:[other, display]], pid: pid) == [.display])
    precondition(AwakeRequests.parse([key:[system, display]], pid: pid+1) == [])
    precondition(AwakeRequests.parse([:], pid: pid) == nil)
    precondition(AwakeRequests.parse([key:[["AssertName":AwakeRequests.displayName]]], pid: pid) == nil)
    var old = off
    old["AssertPID"] = pid
    old["AssertionId"] = 42
    func decision(_ properties: [String:Any]?) -> AwakeRequests.Recovery {
        AwakeRequests.recovery(id: 42, name: AwakeRequests.displayName, owner: pid, properties: properties)
    }
    precondition(decision(nil) == .acquire && decision(old) == .replaceInactive)
    for (key, value) in ["AssertName":"unrelated", "AssertPID":pid+1, "AssertionId":43, "AssertLevel":255] as [String:Any] {
        var wrong = old
        wrong[key] = value
        precondition(decision(wrong) == .skip)
        wrong.removeValue(forKey: key)
        precondition(decision(wrong) == .skip)
    }
    let goal: AwakeRequests = [.system, .display]
    var policy = RepairPolicy()
    precondition(policy.record(required: goal, observed: [.display]).isEmpty)
    precondition(policy.record(required: goal, observed: [.system]).isEmpty)
    precondition(policy.record(required: goal, observed: nil).isEmpty)
    precondition(policy.record(required: goal, observed: []).isEmpty)
    precondition(policy.record(required: goal, observed: [.system]) == [.display])
    policy.attempted()
    precondition(policy.record(required: goal, observed: []).isEmpty)
    precondition(policy.record(required: goal, observed: []) == goal)
    policy.attempted()
    for _ in 0..<50 { precondition(policy.record(required: goal, observed: []).isEmpty) }
    for mask in 0..<64 {
        let allowed = AwakeManager.mayRepair(awake: mask & 1 != 0, lidOpen: mask & 2 != 0,
            unlocked: mask & 4 != 0, cool: mask & 8 != 0, powerOK: mask & 16 != 0, stopping: mask & 32 != 0)
        precondition(allowed == (mask == 31))
    }

    let check = SleepDiagnostics()
    check.readOwn = { @Sendable in [] }
    var fixes: [AwakeRequests] = []
    check.onRepair = { missing in fixes.append(missing); return true }
    check.setGuarding(true)
    precondition(!check.guarding)
    check.expect(goal)
    check.setGuarding(true)
    check.considerRepair([])
    check.willSleep()
    check.considerRepair([])
    check.didWake()
    check.considerRepair([])
    precondition(fixes.isEmpty)
    check.considerRepair([.display])
    precondition(fixes == [[.system]] && check.repairCount == 1)
    check.considerRepair([])
    check.expect([.system])
    check.considerRepair([])
    precondition(fixes.count == 1)
    check.considerRepair([])
    precondition(fixes == [[.system],[.system]] && !check.guarding && check.repairCount == 2)
    check.setGuarding(true)
    precondition(!check.guarding)
    check.expect([])
    precondition(check.repairCount == 0 && !check.guarding)
    check.shutdown()

    let model = AwakeManager(defaults: defaults)
    model.editing.mode = .lock
    model.editing.protectVideo = true
    model.editing.idleDimBuiltInEnabled = true
    model.setActive(true)
    precondition(model.requestedAssertions == [.system] && model.videoMayPauseLock && model.videoMayPauseDim)
    model.setCountThroughVideo(true)
    precondition(!model.videoMayPauseLock && !model.videoMayPauseDim && model.editing.protectVideo)
    model.receivePower("Battery Power")
    precondition(!model.countThroughVideo)
    model.receivePower("AC Power")
    precondition(model.videoMayPauseLock && model.videoMayPauseDim)
    model.setCountThroughVideo(true)
    model.editing.mode = .bright
    precondition(!model.countThroughVideo && model.requestedAssertions == goal)
    model.setActive(false)
    precondition(!model.countThroughVideo && !model.diagnostics.guarding && model.requestedAssertions.isEmpty)
    print("PASS: named active receipts, guard safety matrix, consecutive misses, wake, bounded self-repair, inactive session, video and power profile transitions")
}
