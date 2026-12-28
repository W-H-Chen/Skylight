// Optional wall-clock integration check. No windows, power writes or display transactions.
import Foundation
import os

@main struct DiagnosticsTiming {
    @MainActor static func runFadeTest() {
        let name = "Skylight.FadeTest." + UUID().uuidString
        let settings = UserDefaults(suiteName: name)!
        defer { settings.removePersistentDomain(forName: name) }
        let panel = BuiltInDisplayDimmer(defaults: settings)
        var level: Float = 0.87
        var writes = 0
        var accepted = true
        let hardware = OSAllocatedUnfairLock(initialState: [Float(0.004)])
        let driver = KeyboardLightSession(defaults: settings)
        driver.readOverride = {
            let level = hardware.withLock { $0.last! }
            return KeyboardSample(id: 6789, brightness: level, level: level == 0 ? 0 : 0.154)
        }
        driver.writeOverride = { id, value in
            precondition(id == 6789)
            hardware.withLock { $0.append(value) }
            return true
        }
        let lights = KeyboardBacklight(testSession: driver)
        panel.onBlackChanged = { lights.sync(dark: $0) }
        panel.readOverride = { level }
        panel.writeOverride = { new in
            writes += 1
            if accepted { level = new }
            return accepted
        }
        precondition(panel.dim(to: 0, animated: true, preview: true))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1))
        precondition(level > 0 && level < 0.87 && !panel.isBlack && hardware.withLock { $0.count } == 1)
        precondition(panel.dim(to: 0, animated: true))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.24))
        precondition(level > 0 && hardware.withLock { $0.count } == 1)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.5))
        precondition(panel.isBlack && level == 0 && lights.state == .dark)
        precondition(panel.restore(animated: true))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.55))
        precondition(level == 0.87 && !panel.isBlack && lights.state == .normal)
        precondition(hardware.withLock { $0 } == [0.004, 0, 0.004])
        let before = writes
        accepted = false
        precondition(panel.dim(to: 0, animated: true))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
        precondition(writes == before + 1 && panel.problem == .dim && !panel.isBlack)
        precondition(!panel.dim(to: 0, animated: true) && hardware.withLock { $0.count } == 3)
        lights.shutdown()
        print("PASS: animated preview, zero, keyboard readback, wake and fault throttling", before, "panel writes, 2 keyboard writes")
    }

    @MainActor static func main() async throws {
        runFadeTest()
        let diagnostics = SleepDiagnostics()
        let first = UUID(), second = UUID()
        let clock = ProcessInfo.processInfo.systemUptime
        let samples = OSAllocatedUnfairLock(initialState: [Double]())
        diagnostics.read = { @Sendable in
            samples.withLock { $0.append(ProcessInfo.processInfo.systemUptime - clock) }
            return SleepSample(requests: [], disabled: false, own: [])
        }
        diagnostics.show(first, visible: true)
        diagnostics.show(second, visible: true)
        try await Task.sleep(for: .seconds(1))
        for _ in 0..<100 { diagnostics.refresh() }
        diagnostics.show(first, visible: false)
        try await Task.sleep(for: .seconds(11))
        diagnostics.show(second, visible: false)
        let active = samples.withLock { $0 }
        print("Two dashboards then one:", active)
        precondition(active.count == 2 && active[1] - active[0] >= 9.9)
        try await Task.sleep(for: .seconds(12))
        diagnostics.refresh()
        precondition(samples.withLock { $0 } == active)
        diagnostics.show(second, visible: true)
        try await Task.sleep(for: .seconds(1))
        diagnostics.show(second, visible: false)
        let final = samples.withLock { $0 }
        precondition(final.count == 3 && final[2] >= 24)
        print("After 12 s hidden and reopening:", final)
        let privateChecks = OSAllocatedUnfairLock(initialState: [Double]())
        let fixes = OSAllocatedUnfairLock(initialState: [AwakeRequests]())
        diagnostics.readOwn = { @Sendable in
            privateChecks.withLock { $0.append(ProcessInfo.processInfo.systemUptime - clock) }
            return []
        }
        diagnostics.onRepair = { request in
            fixes.withLock { $0.append(request) }
            return true
        }
        diagnostics.expect([.system])
        diagnostics.setGuarding(true)
        try await Task.sleep(for: .seconds(36))
        diagnostics.setGuarding(false)
        let ownTimes = privateChecks.withLock { $0 }
        print("Guard only:", ownTimes)
        precondition((2...3).contains(ownTimes.count) && ownTimes[1] - ownTimes[0] >= 29.9)
        precondition(fixes.withLock { $0 } == [[.system]])
        precondition(samples.withLock { $0 } == final)
        try await Task.sleep(for: .seconds(5))
        precondition(privateChecks.withLock { $0 } == ownTimes)
        diagnostics.shutdown()
        print("PASS: one shared sampler, manual throttle, no hidden app/history scans, 30 s repair checks and explicit stop")
    }
}
