import AppKit
import os

@MainActor
func testIsland() async throws {
    let now = Date()
    let task = CodexActivity(id: "private-id", start: now, updated: now, step: .working,
                             title: "private-title", progress: "private-progress")
    var sleeping = task
    sleeping.sleepingUntil = now.addingTimeInterval(100)
    var done = task
    done.completedAt = now
    let counts = IslandCounts([task, sleeping, done], at: now)
    precondition(counts.running == 1 && counts.sleeping == 1 && counts.resume == sleeping.sleepingUntil)
    var display = DeviceDisplay(name: "private-name")
    display.channel = .lan
    display.stale = false
    display.readings[0] = Reading(text: "private-value", number: 1800)
    let quota = QuotaSnapshot(provider: .codex, plan: "private-plan", groups: [
        .init(name: "private-name", windows: [.init(minutes: 300, remaining: 87),
                                            .init(minutes: 10080, remaining: 64, resetsAt: now)])], updatedAt: now)
    let live = IslandState.project(counts, local: .init(snapshot: quota), air: display, enabled: true,
                                   deadline: now.addingTimeInterval(300), now: now)
    precondition(live.relevant && live.fiveHour == "87%" && live.weekly == nil)
    precondition(live.warning?.contains("1800 ppm") == true && live.warningCount == 1)
    let payload = try JSONEncoder().encode(live)
    precondition(payload.count < 4096 && !String(decoding: payload, as: UTF8.self).contains("private"))
    let decoded = try JSONDecoder().decode(IslandState.self, from: payload)
    precondition(live == decoded)
    precondition(IslandDelegate.tab(live.url!) == .quota)
    for url in ["https://air", "skylight-live://quota?execute=1", "skylight-live://awake/on", "skylight-live://settings"] {
        precondition(IslandDelegate.tab(URL(string: url)!) == nil)
    }
    let airFirst = IslandState.project(counts, local: nil, air: display, enabled: true,
                                       deadline: nil, now: now, home: .air)
    precondition(airFirst.destination == "air" && airFirst.compact == "1" && !airFirst.leadsWithTasks)
    precondition(live.leadsWithTasks && live.compact == "2")
    display.stale = true
    let stale = IslandState.project(counts, local: .init(snapshot: quota), air: display, enabled: true,
                                    deadline: now, now: now.addingTimeInterval(660))
    precondition(stale.fiveHour == nil && stale.warning == nil && stale.awakeUntil == nil)
    precondition(!IslandState.project(IslandCounts([done]), local: nil, air: display,
                                      enabled: false, deadline: nil, now: now).relevant)
    print("PASS: island counts, privacy, timers, warning, expired quota and URL allowlist")

    for screen in [CGRect(x: -1440, y: -150, width: 1440, height: 875), CGRect(x: 50, y: 10, width: 960, height: 590)] {
        for x in [screen.minX - 8, screen.midX, screen.maxX + 8] {
            for y in [screen.minY - 8, screen.midY, screen.maxY + 8] {
                let rect = OrbPosition.fit(center: CGPoint(x: x, y: y), size: CGSize(width: 36, height: 36), in: screen)
                let center = CGPoint(x: rect.midX, y: rect.midY)
                let saved = OrbPosition(center, on: 99, in: screen)
                let restored = try JSONDecoder().decode(OrbPosition.self, from: JSONEncoder().encode(saved))
                precondition(screen.contains(rect) && restored.display == 99)
                precondition(abs(restored.point(in: screen).x - center.x) < 0.01)
                for size in [CGSize(width: 312, height: 146), CGSize(width: 426, height: 244)] {
                    let card = OrbPosition.card(near: rect, size: size, in: screen)
                    precondition(screen.contains(card) && !rect.intersects(card))
                }
            }
        }
    }
    var press = OrbPress(start: .zero, time: 2)
    precondition(press.action(.zero, at: 2.14) == .tap)
    precondition(press.action(CGPoint(x: 12, y: 0), at: 2.4) == .drag)
    var early = OrbPress(start: .zero, time: 2)
    precondition(early.action(CGPoint(x: 12, y: 0), at: 2.1) == .drag && early.action(.zero, at: 3) == .drag)
    var held = OrbPress(start: .zero, time: 2)
    precondition(held.action(CGPoint(x: 2, y: 0), at: 2.05) == .tap)
    precondition(held.action(.zero, at: 2.4) == .hold)
    precondition(held.action(CGPoint(x: 1, y: 0), at: 2.5) == .drag)
    print("PASS: orb tap, hold, direct drag, return to origin, display corners and position persistence")

    let suite = "Skylight.Island." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let monitor = QuotaMonitor(defaults: defaults, fetch: { _, _ in preconditionFailure() },
                               read: { details in precondition(!details); return .ready([task.withoutText()]) },
                               listenForChanges: false)
    monitor.observeIsland(true)
    for _ in 0..<150 {
        if monitor.islandCounts.running > 0 { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    precondition(monitor.islandCounts.running == 1 && monitor.activity == nil && !monitor.needsQuota)
    monitor.pause("display", true)
    precondition(monitor.islandCounts.running == 0)
    monitor.pause("display", false)
    monitor.observeIsland(false)
    let fixture = OSAllocatedUnfairLock(initialState: [task])
    let motion = QuotaMonitor(defaults: defaults, fetch: { _, _ in preconditionFailure("Orb fetched quota") },
                              read: { details in
        precondition(!details)
        return .ready(fixture.withLock { $0.map { $0.withoutText() } })
    }, listenForChanges: false)
    for session in [[task], [sleeping], [done], [done, task], []] {
        fixture.withLock { $0 = session }
        motion.observeOrbMotion(true)
        for _ in 0..<150 {
            if motion.islandCounts == IslandCounts(session, at: now) && !session.isEmpty { break }
            try await Task.sleep(for: .milliseconds(3))
        }
        precondition(motion.localBusy == session.contains(where: { $0.working(at: now) }))
        precondition(!motion.needsActivity && !motion.needsQuota && motion.activity == nil)
        motion.observeOrbMotion(false)
        precondition(!motion.localBusy)
    }
    motion.observeOrbMotion(true)
    motion.setActivityEnabled(false)
    precondition(!motion.localBusy && !motion.needsActivity)
    motion.observeOrbMotion(false)
    print("PASS: orb motion tracks running only, no dashboard or quota activation")
    monitor.setOrb(.ai)
    monitor.setNotch(.air)
    monitor.setNotch(nil)
    precondition(monitor.needsQuota && monitor.needsActivity)
    monitor.setNotch(.ai)
    monitor.setOrb(nil)
    precondition(monitor.needsQuota)
    monitor.setNotch(nil)
    precondition(!monitor.needsQuota && !monitor.needsActivity && monitor.islandCounts.running == 0)
    print("PASS: anonymous island monitoring, display sleep and independent orb / notch lifetimes")
}
