import Foundation
import os

@MainActor private final class MockScreens {
    let controller: ExternalDisplayController
    let panel = DisplaySnapshot.Screen(id: 1, builtIn: true, active: true)
    let monitor = DisplaySnapshot.Screen(id: 3, builtIn: false, active: true)
    var tick = 0.0
    var configuration: DisplaySnapshot?
    var operations: [Bool] = []
    var keep: [Bool] = []
    var disableOK = true
    var restoreOK = true
    var canKeep = true

    init(_ controller: ExternalDisplayController) {
        self.controller = controller
        configuration = DisplaySnapshot(screens: [panel, monitor])
        controller.snapshot = { [unowned self] in self.configuration }
        controller.now = { [unowned self] in self.tick }
        controller.supported = { true }
        controller.prepare = { true }
        controller.canSwitch = { true }
        controller.setPanel = { [unowned self] pair, enable in
            precondition(pair.panel == self.panel.id && pair.external == self.monitor.id)
            self.operations.append(enable)
            if enable ? self.restoreOK : self.disableOK {
                self.configuration = DisplaySnapshot(screens: enable ? [self.panel, self.monitor] : [self.monitor])
                return true
            }
            return false
        }
        controller.onKeepChange = { [unowned self] value in self.keep.append(value); return self.canKeep }
    }

    func activate() {
        controller.begin()
        precondition(controller.phase == .preview)
        controller.proceed()
        precondition(controller.phase == .switching && operations.last == false)
        controller.check()
        precondition(controller.phase == .confirming)
        controller.confirm()
        precondition(controller.phase == .active && !controller.keepOn)
    }
}

@MainActor func testDisplays() async {
    typealias Screen = DisplaySnapshot.Screen
    let controller = ExternalDisplayController()
    let sim = MockScreens(controller)
    let builtIn = sim.panel
    let monitor = sim.monitor
    for screens in [[], [builtIn], [monitor],
                    [builtIn, Screen(id: 3, builtIn: false, active: false)],
                    [builtIn, Screen(id: 3, builtIn: false, active: true, asleep: true)],
                    [builtIn, Screen(id: 3, builtIn: false, active: true, mirrored: true)],
                    [Screen(id: 1, builtIn: true, active: true, mirrored: true), monitor]] {
        sim.configuration = DisplaySnapshot(screens: screens)
        controller.begin()
        controller.proceed()
        precondition(controller.phase == .off && sim.operations.isEmpty)
    }
    let normal = DisplaySnapshot(screens: [builtIn, monitor])
    sim.configuration = normal
    controller.supported = { false }
    controller.begin()
    precondition(controller.phase == .off)
    controller.supported = { true }
    controller.begin()
    sim.configuration = nil
    controller.proceed()
    precondition(controller.phase == .off && sim.operations.isEmpty)
    sim.configuration = normal
    controller.begin()
    sim.tick += 30
    controller.proceed()
    precondition(controller.phase == .off && sim.operations.isEmpty)
    controller.prepare = { false }
    controller.begin()
    controller.proceed()
    precondition(controller.phase == .off && sim.operations.isEmpty)
    controller.prepare = { true }
    sim.disableOK = false
    controller.begin()
    controller.proceed()
    precondition(controller.phase == .off && !controller.message.isEmpty)
    sim.disableOK = true
    controller.begin()
    controller.proceed()
    controller.check()
    sim.tick += 16
    controller.confirm()
    controller.check()
    precondition(controller.phase == .off && sim.operations.suffix(2) == [false, true])
    controller.begin()
    controller.proceed()
    sim.configuration = normal // CG can report the previous topology briefly after commit.
    controller.stop()
    controller.check()
    precondition(controller.phase == .off && sim.operations.suffix(2) == [false, true])
    precondition(AwakeManager.dimIdle(3600, uptime: 301, restoredAt: 300) == 1)
    precondition(AwakeManager.dimIdle(2, uptime: 320, restoredAt: 300) == 2)
    precondition(AwakeManager.dimIdle(3600, uptime: 100, restoredAt: nil) == 3600)
    sim.activate()
    sim.canKeep = false
    controller.setKeepOn(true)
    precondition(!controller.keepOn && sim.keep == [true, false])
    sim.canKeep = true
    controller.setKeepOn(true)
    controller.setKeepOn(true)
    precondition(controller.keepOn && sim.keep == [true, false, true])
    sim.configuration = DisplaySnapshot(screens: [Screen(id: 4, builtIn: false, active: true)])
    controller.check()
    precondition(!controller.keepOn && sim.keep.last == false && sim.operations.last == true)
    controller.check()
    precondition(controller.phase == .off)
    sim.activate()
    sim.configuration = DisplaySnapshot(screens: [Screen(id: 3, builtIn: false, active: false, asleep: true)])
    controller.check()
    precondition(controller.phase == .active)
    sim.configuration = normal
    controller.check()
    precondition(controller.phase == .off && sim.operations.last == false)
    sim.activate()
    sim.restoreOK = false
    let before = sim.operations.count
    controller.lidClosed()
    for _ in 0..<20 { sim.tick += 1; controller.lidClosed(); controller.check() }
    precondition(controller.phase == .failed && sim.operations.count - before == 3)
    sim.restoreOK = true
    controller.recoverOrCheck()
    controller.check()
    precondition(controller.phase == .off)
    sim.activate()
    controller.setKeepOn(true)
    controller.canSwitch = { false }
    controller.check()
    precondition(!controller.keepOn && controller.phase == .active)
    controller.mustRestore = { true }
    controller.check()
    controller.check()
    precondition(controller.phase == .off)
    controller.mustRestore = { false }
    controller.canSwitch = { true }
    sim.activate()
    controller.shutdown()
    precondition(sim.operations.last == true && !controller.keepOn)
    print("PASS: display preflight, timeout, explicit approval, unplug, failed restoration, bounded retries, lock, heat and shutdown")

    let suite = "Skylight.Display.Tests." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    let awake = AwakeManager(defaults: prefs)
    let displays = MockScreens(awake.external)
    displays.activate()
    awake.external.setKeepOn(true)
    precondition(awake.displayHeld && !awake.isActive)
    awake.editing.mode = .lock
    precondition(awake.externalWillYieldToLock && awake.keepingAwake && awake.currentDimPaused)
    awake.setActive(true)
    precondition(!awake.external.keepOn && awake.idleLockActive)
    awake.setActive(false)
    awake.editing.mode = .system
    awake.setActive(true)
    awake.external.setKeepOn(true)
    awake.editingBattery = true
    awake.editing.mode = .lock
    precondition(!awake.currentDimPaused && awake.external.keepOn)
    awake.receivePower("Battery Power")
    precondition(awake.idleLockActive && !awake.external.keepOn)
    awake.receivePower("AC Power")
    precondition(!awake.external.keepOn)
    awake.external.setKeepOn(true)
    awake.setActive(false, source: .timer)
    precondition(!awake.external.keepOn && awake.external.phase == .active)
    awake.receiveLidSample(true)
    awake.external.check()
    precondition(awake.external.phase == .off)
    awake.receiveSleepSample(true)
    precondition(awake.externalSleepWarning)
    awake.helperError = "other error"
    awake.receiveSleepSample(false)
    precondition(!awake.externalSleepWarning && awake.helperError == "other error")
    precondition(AwakeManager(defaults: prefs).external.phase == .off)
    print("PASS: external session independent of Awake, lock precedence, timer, lid, warning recovery and no persistence")

    let rows: [NSNumber:[[String:Any]]] = [
        1: [["AssertType":"PreventUserIdleSystemSleep", "Process Name":"Skylight"]],
        2: [["AssertType":"NoIdleSleepAssertion", "Process Name":"Browser"]],
        3: [["AssertType":"NoDisplaySleepAssertion", "Process Name":"IINA", "AssertName":"Playback"],
            ["AssertType":"PreventSystemSleep", "Process Name":"IINA", "AssertLevel":255]],
        4: [["AssertType":"PreventSystemSleep", "AssertLevel":0]],
        5: [["AssertType":"UserIsActive"]],
        6: [["AssertType":"PreventUserIdleSystemSleep", "Process Name":"powerd", "AssertName":"Powerd - Prevent sleep while display is on"]],
        7: [["AssertionTrueType":"PreventUserIdleDisplaySleep", "Process Name":"AlDente", "AssertName":"Keep on"]]
    ]
    let parsed = SleepRequest.parse(rows, ownPID: 1)
    precondition(parsed.map(\.id) == [3,7,2])
    precondition(parsed[0].effects == [.sleep,.display,.video] && parsed[2].effects == [.idle])
    precondition(SleepImpact.evaluate(parsed[0].effects, holdingDisplay: false, videoLock: true, videoDim: true) == [.sleep,.display,.lockAndDim])
    precondition(SleepImpact.evaluate(parsed[1].effects, holdingDisplay: true, videoLock: true, videoDim: true).isEmpty)
    precondition(SleepImpact.evaluate(parsed[2].effects, holdingDisplay: false, videoLock: true, videoDim: true) == [.idle])
    let samples = OSAllocatedUnfairLock(initialState: 0)
    let diagnostics = SleepDiagnostics()
    diagnostics.read = { @Sendable in
        samples.withLock { $0 += 1 }
        return SleepSample(requests: [], disabled: true, own: [])
    }
    let a = UUID(), b = UUID()
    diagnostics.show(a, visible: true)
    diagnostics.show(b, visible: true)
    for _ in 0..<100 where !diagnostics.sampled { try? await Task.sleep(for: .milliseconds(10)) }
    precondition(diagnostics.sampled && !diagnostics.unavailable)
    for _ in 0..<100 { diagnostics.refresh() }
    diagnostics.show(a, visible: false)
    diagnostics.show(b, visible: false)
    diagnostics.refresh()
    precondition(samples.withLock { $0 } == 1)
    diagnostics.apply(nil)
    precondition(diagnostics.unavailable && diagnostics.apps.isEmpty)
    print("PASS: own PID, aliases, excluded and disabled requests, effects, two windows, refresh throttling, failed read")
}
