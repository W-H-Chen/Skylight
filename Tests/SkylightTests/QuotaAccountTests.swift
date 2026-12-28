import Foundation
import Darwin
import os

private let instant = Date(timeIntervalSince1970: 1_800_000_000)
private func example(_ left: Double, _ time: Date, _ reset: Date? = nil, marker: Int? = 1) -> QuotaSnapshot {
    QuotaSnapshot(provider: .codex, plan: "Test", groups: [
        QuotaGroup(name: nil, windows: [QuotaWindow(minutes: 300, remaining: left, resetsAt: reset)])
    ], resets: .init(count: 2, expiries: []), updatedAt: time, accountMarker: marker)
}

@MainActor func testQuotaAccounts() async throws {
    testPolicy()
    testAlertRules()
    try testHomeIsolation()
    try testProfileChannel()
    try await testPool()
    try await testWake()
    await testAccountLifecycle()
    await testBackgroundPolicy()
    try await testIndependentSchedules()
    await testRemovalFence()
}

private func testPolicy() {
    var options = QuotaOptions()
    precondition(!options.background && !options.wantsNotifications && !options.includeOthers)
    options.minutes = 9999999
    precondition(options.validated().minutes == 0)
    options.minutes = -1
    precondition(options.adaptive && options.background(for: .codex) && !options.background(for: .antigravity))
    var state = ProviderState()
    var now = instant
    func receive(_ left: Double, _ reset: Date? = nil, active: Bool = false) {
        let sample = example(left, now, reset)
        state.schedule.received(sample, replacing: state.snapshot, active: active, now: now)
        state.snapshot = sample
        state.attempted = now
    }
    func deadline(_ running: Bool = false, provider: QuotaProvider = .codex, visible: Bool = false) -> Double? {
        state.schedule.deadline(provider: provider, options: options, visible: visible,
                                running: running, state: state, now: now)?.timeIntervalSince(now)
    }
    receive(85)
    for wait in [300.0, 3600, 7200, 18000, 43200, 86400, 86400] {
        precondition(deadline() == wait)
        now.addTimeInterval(30)
        receive(85)
        precondition(deadline() == wait - 30)
        now.addTimeInterval(wait - 30)
        receive(85)
    }
    precondition(deadline(visible: true) == 86400)
    now.addTimeInterval(12)
    state.schedule.activityChanged(at: now)
    precondition(deadline(true) == 0)
    for (left, expected) in [(100.0,60.0),(26,60),(25,30),(10.01,30),(10,15),(1.01,15),(1,5),(0,5)] {
        receive(left, active: true)
        precondition(deadline(true) == expected)
        now.addTimeInterval(expected)
    }
    now.addTimeInterval(200)
    state.schedule.activityChanged(at: now)
    receive(0)
    precondition(deadline() == 300)
    now.addTimeInterval(300)
    receive(0)
    precondition(deadline() == 3600)
    now.addTimeInterval(3600)
    receive(90)
    precondition(deadline() == 300 && state.schedule.level == 0)
    receive(90, now.addingTimeInterval(21))
    precondition(deadline(true) == 22)
    now.addTimeInterval(25)
    receive(80)
    options.minutes = 17
    precondition(deadline(true) == 1020 && deadline() == 1020)
    options.minutes = 1
    precondition(deadline(provider: .antigravity) == nil)
    options.includeOthers = true
    precondition(deadline(provider: .antigravity) == 300)
    state.error = .signIn
    precondition(deadline() == nil && deadline(visible: true) == 300)
    state.error = .timeout
    for seconds in [60.0,300,900,1800,3600,3600] {
        state.schedule.failed()
        precondition(deadline() == seconds)
    }
    state.running = true
    precondition(deadline() == nil)
    let end = now.addingTimeInterval(180000)
    precondition(QuotaClock.remaining(end, from: now) == "2d2h")
    precondition(QuotaClock.remaining(now.addingTimeInterval(7320), from: now) == "2h2m")
    precondition(QuotaClock.remaining(now.addingTimeInterval(20), from: now) == "<1m")
    precondition(QuotaClock.absolute(end).count == 16 && QuotaClock.reset(end, from: now).contains(QuotaClock.absolute(end)))
    precondition(QuotaText.lastUpdate(now, now: now).count == 8)
    precondition(QuotaText.lastUpdate(now, now: end).count == 11)
    state.schedule.restart(from: now)
    now.addTimeInterval(300)
    receive(80)
    precondition(state.schedule.level == 1)
    print("PASS: virtual idle ladder through 24h twice, Codex 60/30/15/5s, activity, retry, reset and fixed intervals")
}

private func testAlertRules() {
    var rules = QuotaOptions()
    rules.lowAlerts = true
    rules.burnAlerts = true
    var tracker = QuotaAlertTracker()
    func observe(_ offset: Double, left: Double, reset: Date? = nil, marker: Int? = 1) -> QuotaNotice? {
        let date = instant.addingTimeInterval(offset)
        return tracker.observe(example(left, date, reset, marker: marker), options: rules, now: date)
    }
    precondition(observe(0, left: 70) == nil)
    precondition(observe(40, left: 66) == nil)
    let burst = observe(580, left: 59)
    precondition(burst?.reason == .fast && burst?.drop == 11)
    precondition(observe(590, left: 45) == nil)
    precondition(observe(594, left: 30) == nil)
    precondition(observe(600, left: 10)?.reason == .low)
    precondition(observe(605, left: 9) == nil)
    precondition(observe(610, left: 0)?.reason == .empty)
    precondition(observe(620, left: 0) == nil)
    precondition(observe(630, left: 98) == nil)
    precondition(observe(650, left: 25, marker: 2) == nil)
    precondition(observe(1260, left: 14, marker: 2) == nil)
    let reset = instant.addingTimeInterval(2000)
    let warning = observe(1280, left: 7, reset: reset, marker: 2)
    precondition(warning?.reason == .low && warning?.resets == 2)
    precondition(warning?.text(at: instant).contains(QuotaClock.absolute(reset)) == true)
    precondition(observe(1300, left: 7, reset: reset.addingTimeInterval(1), marker: 2) == nil)
    precondition(observe(2100, left: 0, reset: reset, marker: 2) == nil)
    var current = example(8, instant)
    current.groups[0].windows.append(.init(minutes: 10080, remaining: 0, resetsAt: reset))
    var fresh = QuotaAlertTracker()
    let notice = fresh.observe(current, options: rules, now: instant)
    precondition(notice?.reason == .empty && notice?.window.minutes == 10080)
    precondition(fresh.observe(current, options: rules, now: instant) == nil)
    var stale = QuotaAlertTracker()
    precondition(stale.observe(current, options: rules, now: reset) == nil)
    var mixed = QuotaAlertTracker()
    var lowOnly = rules
    lowOnly.burnAlerts = false
    precondition(mixed.observe(example(8, instant), options: lowOnly, now: instant)?.reason == .low)
    mixed.reconfigure(from: lowOnly, to: rules)
    precondition(mixed.observe(example(8, instant), options: rules, now: instant) == nil)
    precondition(mixed.observe(example(7, instant.addingTimeInterval(35)), options: rules,
                               now: instant.addingTimeInterval(35)) == nil)
    var higher = rules
    higher.lowPercent = 15
    mixed.reconfigure(from: rules, to: higher)
    precondition(mixed.observe(example(7, instant.addingTimeInterval(35)), options: higher,
                               now: instant.addingTimeInterval(35)) == nil)
    print("PASS: account and reset boundaries, measured drops, ten-minute cutoff, deduplication, low and empty escalation")
}

private func tempFolder() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuotaTest-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return root
}

private func testHomeIsolation() throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let homes = CodexHomes(support: root)
    let a = UUID(), b = UUID()
    let empty = try homes.location(a)
    precondition(empty == nil && CodexHomes.arguments.contains(#"cli_auth_credentials_store="keyring""#))
    guard let first = try homes.location(a, create: true), let second = try homes.location(b, create: true)
    else { preconditionFailure("Invalid profile storage") }
    precondition(first != second && first.lastPathComponent == a.uuidString)
    let fm = FileManager.default
    let attrs = try fm.attributesOfItem(atPath: first.path)
    precondition((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    expectFailure(.profileStorage) { try homes.remove(a, expected: second) }
    try fm.setAttributes([.posixPermissions: 0o750], ofItemAtPath: first.path)
    expectFailure(.profileStorage) { _ = try homes.location(a) }
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: first.path)
    let redirected = first.appendingPathComponent("auth.json")
    try fm.createSymbolicLink(at: redirected, withDestinationURL: second)
    expectFailure(.profileStorage) { _ = try homes.location(a) }
    try fm.removeItem(at: redirected)
    try homes.remove(a, expected: first)
    try fm.createSymbolicLink(at: first, withDestinationURL: second)
    expectFailure(.profileStorage) { _ = try homes.location(a) }
    let kept = try homes.location(b)
    precondition(kept == second)
    precondition(CodexProfile.cleaned("  work   mac  ") == "work mac")
    precondition(CodexProfile.cleaned("test@example.invalid") == "" && CodexProfile.cleaned("sk-private") == "")
    print("PASS: private per-account directories, symlink and permission refusal, isolated removal and safe aliases")
}

private let greeting = #"""
    IFS= read -r init || exit 2
    case "$init" in *'"method":"initialize"'*) ;; *) exit 3;; esac
    printf '{"id":1,"result":{}}\n'
    IFS= read -r started || exit 4
    test "$started" = '{"method":"initialized"}' || exit 5
    """# + "\n"

private func mockChannel(_ commands: String, home: URL?) throws -> CodexChannel {
    try CodexChannel(URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", greeting + commands], home: home)
}

private func testProfileChannel() throws {
    let home = try tempFolder()
    defer { try? FileManager.default.removeItem(at: home) }
    let url = "https://auth.openai.com/oauth/authorize?redirect_uri=http%3A%2F%2F127.0.0.1%3A1455%2Fauth%2Fcallback"
    for replaced in ["evil.invalid", "auth.openai.com.evil.invalid", "u@auth.openai.com", "chatgpt.com:8000"] {
        precondition(CodexAccounts.loginURL(url.replacingOccurrences(of: "auth.openai.com", with: replaced)) == nil)
    }
    precondition(CodexAccounts.loginURL(url.replacingOccurrences(of: "127.0.0.1", with: "evil.invalid")) == nil)
    precondition(CodexAccounts.loginURL(url.replacingOccurrences(of: "https:", with: "http:")) == nil)
    precondition(CodexAccounts.loginURL(url) != nil)
    let request = #"""
        test -n "$CODEX_HOME" && test "$CODEX_HOME" != "$HOME/.codex" || exit 10
        IFS= read -r login || exit 11
        test "$login" = '{"method":"account/login/start","params":{"type":"chatgpt"},"id":2}' || exit 12
        printf '%s\n' '{"id":2,"result":{"type":"chatgpt","authUrl":"\#(url)","loginId":"one"}}'
        """# + "\n"
    let channel = try mockChannel(request + #"""
        printf '%s\n' '{"method":"account/login/completed","params":{"loginId":"other","success":false}}'
        printf '%s\n' '{"method":"account/login/completed","params":{"loginId":"one","success":true}}'
        IFS= read -r logout || exit 13
        test "$logout" = '{"method":"account/logout","id":3}' || exit 14
        printf '{"id":3,"result":{}}\n'
        """#, home: home)
    defer { channel.close() }
    try channel.initialize(cancelled: { false })
    var opened = 0
    try channel.login(timeout: 1, cancelled: { false }) { link in
        opened += 1
        return link == CodexAccounts.loginURL(url)
    }
    precondition(opened == 1)
    try channel.logout(cancelled: { false })
    let blocked = try mockChannel("read more", home: nil)
    defer { blocked.close() }
    expectFailure(.profileStorage) { try blocked.login(cancelled: { false }, open: { _ in preconditionFailure() }) }
    expectFailure(.profileStorage) { try blocked.logout(cancelled: { false }) }
    let failure = try mockChannel(request + "read cancel", home: home)
    defer { failure.close() }
    try failure.initialize(cancelled: { false })
    expectFailure(.signInFailed) { try failure.login(cancelled: { false }, open: { _ in false }) }
    let cancelled = try mockChannel(request + "read cancel", home: home)
    defer { cancelled.close() }
    try cancelled.initialize(cancelled: { false })
    var requested = false
    expectFailure(.cancelled) {
        try cancelled.login(timeout: 1, cancelled: { requested }, open: { _ in requested = true; return true })
    }
    print("PASS: simulated official browser handoff, callback allow-list, matching login ID, cancel and logout isolation")
}

private func testPool() async throws {
    let counter = OSAllocatedUnfairLock(initialState: 0)
    let account = QuotaTarget.profile(UUID())
    let pool = CodexPool(timeout: 0.25) { target in
        counter.withLock { $0 += 1 }
        let amount = target == account ? 7 : 60
        return try mockChannel(#"""
            counter=1
            while IFS= read -r read; do
                counter=$((counter+1))
                case "$read" in *'"method":"account/rateLimits/read"'*) ;; *) exit 5;; esac
                printf '{"id":%d,"result":{"rateLimits":{"primary":{"usedPercent":%d,"windowDurationMins":300}}}}\n' "$counter" "\#(amount)"
            done
            """#, home: nil)
    }
    func fetch(_ target: QuotaTarget, brief: Bool = false) throws -> Double? {
        let item = try pool.read(QuotaRequest(target: target, reuse: true, brief: brief), cancelled: { false })
        return item.groups.first?.windows.first?.remaining
    }
    for target in [account, .codex, .codex, account] {
        let value = try fetch(target)
        precondition(value == (target == account ? 93 : 40))
    }
    precondition(counter.withLock { $0 } == 2)
    pool.discard(except: [account])
    _ = try fetch(account, brief: true)
    precondition(counter.withLock { $0 } == 2)
    _ = try fetch(.codex)
    precondition(counter.withLock { $0 } == 3)
    try await Task.sleep(for: .milliseconds(480))
    _ = try fetch(account)
    precondition(counter.withLock { $0 } == 4)
    pool.discard()
    print("PASS: per-account stdio connection reuse, distinct reports, selective invalidation and idle release")
}

@MainActor private func eventually(_ condition: @MainActor () -> Bool, line: UInt = #line) async {
    for _ in 0..<500 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
    precondition(condition(), "Timed out waiting for state", line: line)
}

@MainActor private func testWake() async throws {
    let root = try tempFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appendingPathComponent("state_5.sqlite")
    try Data("fixture".utf8).write(to: file)
    var signals = 0
    let watcher = QuotaWake()
    watcher.arm(directory: root) { signals += 1 }
    precondition(watcher.armed)
    for _ in 0..<10 { try Data("event".utf8).write(to: file) }
    await eventually { signals == 1 }
    precondition(!watcher.armed)
    watcher.arm(directory: root) { signals += 1 }
    watcher.stop()
    try Data().write(to: file)
    try await Task.sleep(for: .milliseconds(80))
    precondition(signals == 1)
    print("PASS: actual one-shot task metadata wake on a temporary fixture, coalescing and stop")
}

@MainActor private func testAccountLifecycle() async {
    let name = "Skylight.MockLogin." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let logins = OSAllocatedUnfairLock(initialState: [UUID]())
    let removed = OSAllocatedUnfairLock(initialState: [UUID]())
    let hold = OSAllocatedUnfairLock(initialState: false)
    let monitor = QuotaMonitor(defaults: defaults, fetch: { input, _ in
        let n = input.target.profileID?.hashValue ?? 0
        return .success(example(input.target == .codex ? 88 : 13, Date(), marker: n))
    }, read: { _ in .ready([]) }, accountRunner: { action, id, stop in
        if action == .signIn {
            logins.withLock { $0.append(id) }
            for _ in 0..<100 where hold.withLock({ $0 }) && !stop() { usleep(5000) }
            // Simulate a callback arriving after cancellation.
        } else { removed.withLock { $0.append(id) } }
        return .success(())
    }, listenForChanges: false)
    monitor.setVisible(.menu, true)
    monitor.setEnabled(.codex, true)
    let first = monitor.addProfile(label: "A")!
    await eventually { monitor.states[.profile(first)]?.snapshot != nil && monitor.states[.codex]?.snapshot != nil }
    precondition(monitor.addProfile(label: "a") == nil && monitor.addProfile(label: "local account") == nil)
    let second = monitor.addProfile(label: "B")!
    await eventually { monitor.states[.profile(second)]?.snapshot != nil }
    precondition(monitor.targets == [.codex, .profile(first), .profile(second)])
    precondition(monitor.states[.codex]?.snapshot?.ordinary.first?.remaining == 88)
    precondition(monitor.states[.profile(second)]?.snapshot?.ordinary.first?.remaining == 13)
    monitor.rename(second, label: "Renamed")
    monitor.setProfile(second, enabled: false)
    precondition(monitor.states[.profile(second)] == nil)
    monitor.setEnabled(.codex, false)
    precondition(monitor.targets == [.profile(first)] && monitor.states[.codex] == nil)
    monitor.manage(.remove, id: UUID())
    precondition(monitor.managing == nil)
    monitor.manage(.remove, id: first)
    await eventually { monitor.managing == nil }
    precondition(removed.withLock { $0 } == [first] && monitor.profiles.count == 1)
    monitor.setProfile(second, enabled: true)
    hold.withLock { $0 = true }
    let third = monitor.addProfile(label: "Interrupted")!
    await eventually { logins.withLock { $0.contains(third) } }
    monitor.cancelLogin()
    hold.withLock { $0 = false }
    await eventually { monitor.states[.profile(second)]?.snapshot != nil }
    precondition(monitor.targets == [.profile(second)])
    let saved = QuotaMonitor(defaults: defaults, fetch: { _,_ in preconditionFailure() }, listenForChanges: false)
    precondition(saved.alias(.profile(second)) == "Renamed" && saved.targets == [.profile(second)])
    precondition(!saved.profiles[1].connected && !saved.profiles[1].enabled)
    precondition(Set(defaults.persistentDomain(forName: name)!.keys).isSubset(of: ["quotaProviders", "quotaProfiles.v1"]))
    let metadata = String(decoding: defaults.data(forKey: "quotaProfiles.v1")!, as: UTF8.self)
    precondition(!metadata.contains("token") && !metadata.contains("email") && !metadata.contains("remaining"))
    monitor.setVisible(.menu, false)
    print("PASS: two managed accounts and local login, rename, pause, remove, interrupted login, relaunch and metadata-only preferences")
}

@MainActor private func testBackgroundPolicy() async {
    let name = "Skylight.MockBackground." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let calls = OSAllocatedUnfairLock(initialState: [QuotaTarget]())
    let reads = OSAllocatedUnfairLock(initialState: [Bool]())
    let notifications = OSAllocatedUnfairLock(initialState: [QuotaNotice]())
    let monitor = QuotaMonitor(defaults: defaults, fetch: { input, _ in
        calls.withLock { $0.append(input.target) }
        return .success(example(input.target == .codex ? 7 : 80, Date()))
    }, read: { details in
        reads.withLock { $0.append(details) }
        return .ready([CodexActivity(id: "task", start: instant, updated: instant, step: .working,
                                    title: details ? "Temporary" : nil, progress: nil)])
    }, permission: { _ in true }, delivery: { notice, _, _ in
        notifications.withLock { $0.append(notice) }
        return true
    }, listenForChanges: false)
    monitor.setEnabled(.codex, true)
    monitor.setEnabled(.antigravity, true)
    monitor.setDetails(true)
    precondition(calls.withLock { $0.isEmpty } && reads.withLock { $0.isEmpty })
    monitor.changeOptions { $0.minutes = -1; $0.lowAlerts = true }
    await eventually { monitor.localBusy && notifications.withLock { !$0.isEmpty } }
    precondition(!monitor.needsQuota && monitor.activity == nil)
    precondition(reads.withLock { $0 == [false] } && calls.withLock { $0 == [.codex] })
    precondition(notifications.withLock { $0.first?.reason == .low })
    monitor.setVisible(.window, true)
    await eventually { monitor.activity?.tasks.first?.title != nil && monitor.states[.antigravity]?.snapshot != nil }
    monitor.pause("display", true)
    await eventually { monitor.activity == nil && reads.withLock { $0.last == false } }
    precondition(!monitor.needsQuota && !monitor.needsActivity && monitor.localBusy)
    precondition(monitor.nextRefresh(.antigravity, now: Date()) == nil && monitor.nextRefresh(.codex, now: Date()) != nil)
    monitor.pause("display", false)
    await eventually { monitor.activity?.tasks.first?.title != nil }
    monitor.setVisible(.window, false)
    await eventually { monitor.activity == nil && reads.withLock { $0.last == false } }
    precondition(monitor.nextRefresh(.antigravity, now: Date()) == nil && monitor.nextRefresh(.codex, now: Date()) != nil)
    monitor.pause("sleep", true)
    precondition(monitor.states.isEmpty && !monitor.localBusy && monitor.nextRefresh(.codex, now: Date()) == nil)
    monitor.pause("sleep", false)
    await eventually { monitor.states[.codex]?.snapshot != nil }
    precondition(notifications.withLock { $0.count == 1 })
    monitor.changeOptions { $0.minutes = 37; $0.includeOthers = true }
    await eventually { monitor.states[.antigravity]?.snapshot != nil }
    precondition(!monitor.localBusy)
    let fixed = monitor.nextRefresh(.codex, now: Date())!
    precondition(abs(fixed.timeIntervalSinceNow - 37 * 60) < 10)
    let count = calls.withLock { $0.count }
    monitor.pause("display", true)
    monitor.pause("session", true)
    monitor.pause("sleep", true)
    monitor.pause("sleep", false)
    precondition(monitor.suspended && monitor.states.isEmpty)
    monitor.pause("session", false)
    monitor.pause("display", false)
    precondition(monitor.nextRefresh(.codex, now: Date()) == fixed && calls.withLock { $0.count } == count)
    monitor.changeOptions { $0.minutes = 0; $0.lowAlerts = false }
    precondition(monitor.nextRefresh(.codex, now: Date()) == nil && !monitor.options.wantsNotifications)
    let preferences = QuotaMonitor(defaults: defaults, fetch: { _,_ in preconditionFailure() },
                                   permission: { _ in false }, delivery: { _,_,_ in preconditionFailure() }, listenForChanges: false)
    precondition(preferences.options == monitor.options)
    preferences.changeOptions { $0.lowAlerts = true }
    await eventually { preferences.notificationsBlocked }
    print("PASS: background opt-in and provider scoping, anonymous detection, fixed schedule, sleep, denied and delivered notification stubs")
}

@MainActor private func testIndependentSchedules() async throws {
    let name = "Skylight.MockIntervals." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    // Settings from the global-only format must continue to load.
    let old = Data(#"{"minutes":0,"includeOthers":false,"lowAlerts":false,"burnAlerts":false,"lowPercent":15,"burnPoints":5}"#.utf8)
    defaults.set(old, forKey: "quotaOptions.v1")
    let requests = OSAllocatedUnfairLock(initialState: [QuotaRequest]())
    let reads = OSAllocatedUnfairLock(initialState: 0)
    let fetch: QuotaMonitor.Fetch = { input, _ in
        requests.withLock { $0.append(input) }
        return .success(example(1, Date(), marker: input.target.hashValue))
    }
    let read: QuotaMonitor.Read = { details in
        precondition(!details)
        reads.withLock { $0 += 1 }
        return .ready([CodexActivity(id: "active", start: instant, updated: instant, step: .working,
                                    title: nil, progress: nil)])
    }
    let monitor = QuotaMonitor(defaults: defaults, fetch: fetch, read: read, accountRunner: { _,_,_ in .success(()) },
                               listenForChanges: false)
    precondition(monitor.options.lowPercent == 15 && monitor.options.burnPoints == 5)
    monitor.setEnabled(.codex, true)
    monitor.setEnabled(.antigravity, true)
    let a = monitor.addProfile(label: "Idle")!
    await eventually { monitor.managing == nil }
    let b = monitor.addProfile(label: "Hourly")!
    await eventually { monitor.managing == nil }
    let c = monitor.addProfile(label: "On demand")!
    await eventually { monitor.managing == nil }
    let idle = QuotaTarget.profile(a), hourly = QuotaTarget.profile(b), manual = QuotaTarget.profile(c)
    monitor.setInterval(0, for: manual)
    monitor.setInterval(-1, for: idle)
    monitor.setInterval(60, for: hourly)
    monitor.setInterval(1441, for: hourly)
    monitor.setInterval(3, for: .antigravity)
    await eventually { !monitor.fetching }
    precondition(Set(requests.withLock { $0.map(\.target) }) == [idle, hourly])
    precondition(reads.withLock { $0 == 0 } && !monitor.localBusy)
    precondition(monitor.options.override(for: hourly) == 60 && monitor.options.override(for: .antigravity) == nil)
    let initial = monitor.states[idle]?.schedule
    monitor.changeOptions { $0.minutes = -1 }
    await eventually { monitor.localBusy && !monitor.fetching }
    func delay(_ target: QuotaTarget) -> TimeInterval {
        let now = Date()
        return monitor.nextRefresh(target, now: now)?.timeIntervalSince(monitor.states[target]!.attempted!) ?? -1
    }
    precondition(delay(.codex) == 5 && (300...302).contains(delay(idle)) && delay(hourly) == 3600)
    precondition(delay(manual) == -1 && delay(.antigravity) == -1)
    precondition(monitor.states[idle]?.schedule == initial)
    let idleTime = monitor.nextRefresh(idle, now: Date())
    monitor.pause("sleep", true)
    monitor.pause("sleep", false)
    await eventually { monitor.localBusy }
    precondition(monitor.states[idle]?.schedule == initial && monitor.nextRefresh(idle, now: Date()) == idleTime)
    monitor.setVisible(.window, true)
    await eventually { !monitor.fetching && monitor.activity != nil }
    precondition(delay(.codex) == 5 && (300...302).contains(delay(idle)) && delay(hourly) == 3600)
    precondition(delay(manual) == 180)
    monitor.setVisible(.window, false)
    monitor.rename(b, label: "New hourly")
    monitor.setProfile(b, enabled: false)
    precondition(delay(hourly) == -1)
    monitor.setProfile(b, enabled: true)
    await eventually { !monitor.fetching }
    precondition(delay(hourly) == 3600)
    monitor.setInterval(37, for: .codex)
    precondition(!monitor.localBusy && delay(.codex) == 37 * 60 && monitor.states[idle]?.schedule == initial)
    monitor.setInterval(7, for: .antigravity)
    precondition(delay(.antigravity) == 420 && delay(manual) == -1)
    monitor.setInterval(nil, for: .antigravity)
    monitor.setInterval(-1, for: .codex)
    await eventually { monitor.localBusy }
    monitor.changeOptions { $0.minutes = 0 }
    precondition(delay(.codex) == 5 && delay(.antigravity) == -1)
    monitor.pause("quit", true)
    requests.withLock { $0.removeAll() }
    let restored = QuotaMonitor(defaults: defaults, fetch: fetch, read: read, accountRunner: { _,_,_ in .success(()) },
                                listenForChanges: false)
    await eventually { restored.localBusy && !restored.fetching }
    precondition(Set(requests.withLock { $0.map(\.target) }) == [.codex, idle, hourly])
    precondition(restored.options == monitor.options && restored.alias(hourly) == "New hourly")
    restored.setInterval(nil, for: .codex)
    precondition(restored.nextRefresh(.codex, now: Date()) == nil && !restored.localBusy)
    restored.manage(.remove, id: b)
    await eventually { restored.managing == nil }
    precondition(restored.options.override(for: hourly) == nil && restored.options.override(for: idle) == -1)
    let encoded = String(decoding: defaults.data(forKey: "quotaOptions.v1")!, as: UTF8.self)
    precondition(!encoded.contains(b.uuidString) && !encoded.contains("Idle") && !encoded.contains("New hourly"))
    restored.pause("quit", true)
    print("PASS: local-only task cadence, independent adaptive/fixed/visible profiles, inherited intervals, migration, relaunch and cleanup")
}

@MainActor private func testRemovalFence() async {
    let name = "Skylight.MockRemoval." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let phase = OSAllocatedUnfairLock(initialState: 0)
    let monitor = QuotaMonitor(defaults: defaults, fetch: { _, cancelled in
        phase.withLock { $0 = 1 }
        for _ in 0..<500 where !cancelled() { usleep(2000) }
        precondition(cancelled())
        usleep(100000)
        phase.withLock { $0 = 2 }
        return .success(example(95, Date()))
    }, read: { _ in .ready([]) }, accountRunner: { action, _, _ in
        if action == .remove { phase.withLock { precondition($0 == 2); $0 = 3 } }
        return .success(())
    }, listenForChanges: false)
    monitor.setVisible(.menu, true)
    let id = monitor.addProfile(label: "Removing")!
    await eventually { phase.withLock { $0 == 1 } }
    monitor.manage(.remove, id: id)
    await eventually { monitor.managing == nil }
    precondition(phase.withLock { $0 == 3 } && monitor.states.isEmpty && monitor.targets.isEmpty)
    monitor.setVisible(.menu, false)
    print("PASS: profile logout waits for cancelled quota worker cleanup and late results cannot restore the account")
}
