// Full wall-clock test of the production Timer and worker queue. All inputs are
// synthetic. No installed client, personal database or notification center is used.
import Foundation
import os

@main
struct QuotaTiming {
    struct Event: Sendable {
        let input: QuotaRequest
        let time: TimeInterval
    }

    @MainActor static func main() throws {
        let suite = "Skylight.QuotaTiming." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let profiles = ["Idle", "Hourly", "Manual"].map {
            CodexProfile(id: UUID(), label: $0, connected: true, enabled: true)
        }
        let idle = profiles[0].target, hourly = profiles[1].target, manual = profiles[2].target
        var rules = QuotaOptions()
        rules.setInterval(-1, for: .codex)
        rules.setInterval(-1, for: idle)
        rules.setInterval(60, for: hourly)
        rules.setInterval(0, for: manual)
        defaults.set(try JSONEncoder().encode(profiles), forKey: "quotaProfiles.v1")
        defaults.set(try JSONEncoder().encode(rules), forKey: QuotaOptions.key)
        defaults.set(["codex"], forKey: "quotaProviders")
        let events = OSAllocatedUnfairLock(initialState: [Event]())
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let start = ProcessInfo.processInfo.systemUptime
        let monitor = QuotaMonitor(defaults: defaults, fetch: { input, _ in
            let count = events.withLock { collection -> Int in
                collection.append(Event(input: input, time: ProcessInfo.processInfo.systemUptime - start))
                return collection.filter { $0.input.target == input.target }.count
            }
            if input.target == .codex && count == 3 { return .failure(.timeout) }
            let window = QuotaWindow(minutes: 300, remaining: 1, resetsAt: nil)
            return .success(QuotaSnapshot(provider: .codex, groups: [.init(name: nil, windows: [window])],
                                          updatedAt: Date(), accountMarker: input.target.hashValue))
        }, read: { details in
            precondition(!details)
            reads.withLock { $0 += 1 }
            return .ready([CodexActivity(id: "synthetic", start: Date(), updated: Date(), step: .working,
                                         title: nil, progress: nil)])
        }, accountRunner: { _,_,_,_ in preconditionFailure() }, permission: { _ in preconditionFailure() },
           delivery: { _,_,_ in preconditionFailure() }, listenForChanges: false)
        func calls(_ target: QuotaTarget) -> [Event] {
            events.withLock { $0.filter { $0.input.target == target } }
        }
        func run(until seconds: Double) {
            let remainder = seconds - (ProcessInfo.processInfo.systemUptime - start)
            if remainder > 0 { RunLoop.main.run(until: Date().addingTimeInterval(remainder)) }
        }
        run(until: 1)
        let first = monitor.states[.codex]?.updatedAt
        precondition(monitor.localBusy && first != nil && calls(.codex).count == 1 && calls(manual).isEmpty)
        run(until: 7)
        let latest = monitor.states[.codex]?.updatedAt
        precondition(latest! > first! && calls(.codex).count == 2)
        run(until: 12)
        let active = calls(.codex)
        precondition(active.count == 3 && active.dropFirst().allSatisfy { $0.input.reuse && $0.input.brief })
        precondition(zip(active, active.dropFirst()).allSatisfy { (4.95...6.8).contains($1.time - $0.time) })
        precondition(monitor.states[.codex]?.error == .timeout && monitor.states[.codex]?.updatedAt == latest)
        precondition(calls(idle).count == 1 && calls(hourly).count == 1 && calls(manual).isEmpty)
        precondition((2...4).contains(reads.withLock { $0 }))
        print("PASS: 12s run, local at", active.map { String(format: "%.2fs", $0.time) },
              "idle 1, hourly 1, visible-only 0, timestamp preserved on failure")
        monitor.setInterval(0, for: .codex)
        precondition(!monitor.localBusy)
        monitor.setVisible(.menu, true)
        run(until: 12.5)
        monitor.refresh(hourly)
        run(until: 13)
        monitor.refresh(hourly)
        run(until: 13.3)
        precondition(calls(.codex).count == 3 && calls(idle).count == 1 && calls(hourly).count == 2 && calls(manual).count == 1)
        monitor.setVisible(.menu, false)
        let stopped = reads.withLock { $0 }
        run(until: 19)
        precondition(reads.withLock { $0 } == stopped && calls(.codex).count == 3 && calls(hourly).count == 2)
        monitor.pause("quit", true)
        print("PASS: manual refresh is per-target and debounced, changing local policy stops background task checks")
    }
}
