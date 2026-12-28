import AppKit
import Foundation
import SQLite3
import os

func expectFailure(_ expected: QuotaFailure, _ action: () throws -> Void) {
    do {
        try action()
        preconditionFailure("Expected a safe error")
    } catch let error as QuotaFailure { precondition(error == expected, "\(error)") }
    catch { preconditionFailure("Unhandled error type") }
}

@MainActor func testQuota() async {
    do {
        try testQuotaReports()
        try testQuotaProcesses()
        try testActivityDatabase()
        testNotchGestures()
        await testQuotaScheduling()
        try await testQuotaAccounts()
    } catch { preconditionFailure("Quota suite failed: \(error)") }
}

private func testQuotaReports() throws {
    typealias Object = QuotaDecoder.Object
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let weekly: Object = ["windowDurationMins": 10080, "usedPercent": 53, "resetsAt": 1_800_123_456]
    let short: Object = ["windowDurationMins": 300, "usedPercent": 17]
    let bonus: Object = ["limitId": "extra", "limitName": "Other", "primary": short]
    let base: Object = ["limitId": "codex", "planType": "plus", "primary": short, "secondary": weekly]
    let inventory: [Object] = [
        ["status": "redeemed", "expiresAt": 1_800_000_001],
        ["status": "available", "expiresAt": 1_800_000_002],
        ["status": "available", "expiresAt": 1_700_000_003],
        ["status": "redeeming", "expiresAt": 1_800_000_004],
        ["status": "unknown", "expiresAt": 1_800_000_005],
        ["status": "available", "expiresAt": NSNull()]
    ]
    let payload: Object = ["rateLimits": base, "rateLimitsByLimitId": ["codex": base, "extra": bonus],
                           "rateLimitResetCredits": ["availableCount": 8, "credits": inventory],
                           "accountId": "private-id", "ordinaryUsageAllowed": true]
    func parse(_ object: Object) throws -> QuotaSnapshot {
        let data = try JSONSerialization.data(withJSONObject: object)
        return try QuotaDecoder.codex(JSONSerialization.jsonObject(with: data) as! Object, now: now)
    }
    let codex = try parse(payload)
    precondition(codex.plan == "Plus" && codex.groups.count == 2 && codex.groups[1].name == "Other")
    precondition(codex.groups[0].windows.map(\.minutes) == [300, 10080])
    precondition(codex.groups[0].windows.map(\.remaining) == [83, 47])
    precondition(codex.resets?.count == 8 && codex.resets?.expiries == [now.addingTimeInterval(2)])
    precondition(!codex.restricted && !String(describing: codex).contains("private-id"))
    precondition(!codex.isStale(at: now) && codex.isStale(at: now.addingTimeInterval(601)))
    let pro = try parse(["rateLimits": ["primary": weekly, "secondary": NSNull(), "credits": ["balance": "123"]]])
    precondition(pro.groups[0].windows.count == 1 && pro.groups[0].windows[0].minutes == 10080 && pro.resets == nil)
    precondition(pro.nextChange?.timeIntervalSince1970 == 1_800_123_456)
    let zero = try parse(["rateLimits": ["primary": weekly], "rateLimitResetCredits": ["availableCount": 0, "credits": NSNull()]])
    precondition(zero.resets == QuotaResets(count: 0, expiries: []))
    let restricted = try parse(["ordinaryUsageAllowed": false, "rateLimits": ["primary": short]])
    precondition(restricted.restricted)
    let due = try parse(["rateLimits": ["primary": ["windowDurationMins": 15, "usedPercent": 95, "resetsAt": 1_799_999_999]]])
    precondition(due.groups[0].windows[0].isDue(at: now))
    for invalid in [true, -1, 101, "42", NSNull()] as [Any] {
        expectFailure(.unavailable) {
            _ = try parse(["rateLimits": ["primary": ["usedPercent": invalid]]])
        }
    }
    expectFailure(.invalidData) { _ = try parse([:]) }
    precondition(QuotaDecoder.time(0) == nil && QuotaDecoder.time(-1) == nil && QuotaDecoder.time(true) == nil)
    precondition(QuotaDecoder.number(Double.infinity) == nil && QuotaDecoder.integer(0.5) == nil)
    precondition(QuotaWindow.percentText(0.25) == "<1%" && QuotaWindow.percentText(99.9) == ">99%")
    print("PASS: Codex real window lengths, additional limits, partial reset details, credits, invalid fields and dates")

    let google: Object = ["status": "SUCCESS", "command": ["name": "usage", "data": ["groups": [
        ["displayName": "Gemini family", "buckets": [
            ["window": "weekly", "remaining_fraction": 0.48, "reset_time": "2027-11-21T11:12:13.123Z"],
            ["id": "gen-5h", "remainingFraction": 0.75, "resetTime": "2027-11-19T10:20:30Z"],
            ["window": "weekly", "disabled": true, "remaining_fraction": 1],
            ["remainingFraction": -1], ["remainingFraction": 1.1]
        ]],
        ["name": "Other models", "buckets": [
            ["window": "weekly", "remaining": ["case": "remainingFraction", "value": 0.0]],
            ["name": "Daily", "remaining_count": 10, "resetTime": "0001-01-01T00:00:00Z"]
        ]]
    ]]]]
    let agy = try QuotaDecoder.antigravity(google, now: now)
    precondition(agy.groups.count == 2 && agy.groups[0].name == "Gemini family")
    precondition(agy.groups[0].windows.map(\.minutes) == [300, 10080])
    precondition(agy.groups[0].windows.map(\.remaining) == [75, 48])
    precondition(agy.groups[0].windows.allSatisfy { $0.resetsAt != nil })
    precondition(agy.groups[1].windows.first?.count == 10 && agy.groups[1].windows.first?.resetsAt == nil)
    precondition(agy.groups[1].windows.last?.remaining == 0)
    expectFailure(.invalidData) { _ = try QuotaDecoder.antigravity(["command": ["name": "chat"]], now: now) }
    expectFailure(.unavailable) { _ = try QuotaDecoder.antigravity(["groups": []], now: now) }
    expectFailure(.unavailable) { _ = try QuotaDecoder.antigravity(["status": "ERROR"], now: now) }
    precondition(QuotaClient.supportsUsage("agy version 1.5.22"))
    precondition(QuotaClient.supportsUsage("v1.6.0") && !QuotaClient.supportsUsage("v1.5.21"))
    precondition(!QuotaClient.supportsUsage("unknown") && !QuotaClient.supportsUsage("1.0"))
    let wrapper = URL(fileURLWithPath: "/opt/homebrew/Caskroom/antigravity-cli/1.6.4/.homebrew-command-wrappers/agy")
    precondition(QuotaClient.agyBinary(wrapper).path == "/opt/homebrew/Caskroom/antigravity-cli/1.6.4/antigravity")
    let standalone = URL(fileURLWithPath: "/opt/example/bin/agy")
    precondition(QuotaClient.agyBinary(standalone) == standalone)
    print("PASS: Antigravity model groups, count and fraction units, reset formats, missing and disabled buckets, CLI versions")

    for provider in QuotaProvider.allCases.filter(\.usesCodexBar) {
        let usage: Object = ["identity": ["loginMethod": "max", "accountEmail": "private@example.invalid"],
                             "primary": ["usedPercent": 52.5, "windowMinutes": 300],
                             "secondary": ["usedPercent": 12, "windowMinutes": 10080, "resetsAt": "2027-12-16T18:20:11Z"],
                             "updatedAt": "2027-12-16T17:20:11Z"]
        let rows: [Object] = [["provider": "other", "error": "ignore"], ["provider": provider.rawValue, "usage": usage]]
        let result = try QuotaDecoder.codexBar(rows, provider: provider, now: now)
        precondition(result.provider == provider && result.plan == "Max")
        precondition(result.groups[0].windows.map(\.remaining) == [47.5, 88])
        precondition(result.updatedAt != now && !String(describing: result).contains("private@example"))
        expectFailure(.unavailable) { _ = try QuotaDecoder.codexBar(rows, provider: .codex, now: now) }
        expectFailure(.unavailable) { _ = try QuotaDecoder.codexBar(["error": "do not show"], provider: provider, now: now) }
    }
    let extra: Object = ["title": "Flash", "window": short]
    let separate: Object = ["provider": "gemini", "ageSeconds": 1800,
                            "rateWindowLabels": ["primary": "Requests", "secondary": "Weekly", "tertiary": "Pro"],
                            "usage": ["primary": ["usedPercent": 0], "secondary": weekly, "tertiary": weekly,
                                      "extraRateWindows": [extra, extra, ["title": "Other", "usageKnown": false, "window": short],
                                                           ["title": "private@example.invalid", "window": short]]]]
    let models = try QuotaDecoder.codexBar(separate, provider: .gemini, now: now)
    precondition(models.groups.map(\.name) == [nil, "Pro", "Flash"])
    precondition(models.groups.first?.windows.last?.title == "Requests" && models.isStale(at: now))
    let onlyExtra: Object = ["provider": "cursor", "usage": ["extraRateWindows": [extra]]]
    let scoped = try QuotaDecoder.codexBar(onlyExtra, provider: .cursor, now: now)
    precondition(scoped.groups.count == 1 && scoped.groups[0].windows[0].remaining == 83)
    print("PASS: four opt-in CodexBar adapters, provider isolation, scoped limits, stale caches and identity redaction")
}

private func testQuotaProcesses() throws {
    let shell = URL(fileURLWithPath: "/bin/sh")
    func simulate(_ script: String, server: Bool = true, timeout: Double = 2) throws -> Data {
        if !server { return try QuotaProcess.run(shell, arguments: ["-c", script], timeout: timeout) }
        let channel = try CodexChannel(shell, arguments: ["-c", script], home: nil)
        defer { channel.close() }
        try channel.initialize(timeout: timeout, cancelled: { false })
        return try JSONSerialization.data(withJSONObject: channel.limits(brief: false, timeout: timeout, cancelled: { false }))
    }
    let script = #"""
        IFS= read -r first || exit 1
        case "$first" in *'"method":"initialize"'*) ;; *) exit 2;; esac
        printf '{"id":1,"result":{}}\n'
        IFS= read -r second && IFS= read -r third || exit 3
        test "$second" = '{"method":"initialized"}' || exit 4
        test "$third" = '{"method":"account/rateLimits/read","id":2}' || exit 5
        printf '{"method":"noise","id":2}\n{"id":5,"result":{}}\n{"id":2,"res'
        printf 'ult":{"rateLimits":{"primary":{"usedPercent":3}}}}\n'
        if read -r unexpected; then exit 6; fi
        """#
    let data = try simulate(script)
    let object = try JSONSerialization.jsonObject(with: data) as! QuotaDecoder.Object
    precondition(object["rateLimits"] != nil)
    let raw = try simulate("test -z \"$OPENAI_API_KEY\" && test ! -t 0 && printf '{}'", server: false)
    precondition(raw == Data("{}".utf8))
    expectFailure(.signIn) {
        _ = try simulate(#"read first; printf '{"id":1,"error":{"message":"authentication required"}}\n'"#)
    }
    expectFailure(.invalidData) { _ = try simulate("/usr/bin/head -c 1200000 /dev/zero", server: false) }
    expectFailure(.unavailable) { _ = try simulate("exit 1") }
    expectFailure(.cancelled) { _ = try QuotaProcess.run(shell, arguments: ["-c","exit 2"], timeout: 3, cancelled: { true }) }
    let start = ProcessInfo.processInfo.systemUptime
    expectFailure(.timeout) { _ = try simulate("exec /bin/sleep 10", server: false, timeout: 0.12) }
    precondition(ProcessInfo.processInfo.systemUptime - start < 2)
    print("PASS: simulated stdio handshake and read-only request, unrelated events, redaction, failure, output cap, cancellation and timeout")
}

private func testActivityDatabase() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    func read(_ details: Bool) -> ActivityRead {
        CodexActivityReader.read(details: details, now: now, directory: directory)
    }
    precondition(read(false) == .unavailable)
    let index = directory.appendingPathComponent("state_5.sqlite")
    let history = directory.appendingPathComponent("thread_history_1.sqlite")
    func write(_ url: URL, _ sql: String) {
        var database: OpaquePointer?
        precondition(sqlite3_open(url.path, &database) == SQLITE_OK)
        defer { sqlite3_close(database) }
        precondition(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
    }
    write(index, """
        CREATE TABLE threads (id TEXT, updated_at_ms INTEGER, source TEXT, archived INTEGER, name TEXT, attached_thread_parent_id TEXT);
        INSERT INTO threads VALUES
          ('A',1799999994000,'vscode',0,'First task',NULL),
          ('B',1799999998000,'cli',0,'Second task',NULL),
          ('C',1799999999000,'vscode',0,'Ended',NULL),
          ('D',1799990000000,'vscode',0,'Stale',NULL),
          ('E',1799999999000,'vscode',1,'Archived',NULL),
          ('F',1799999999000,'vscode',0,'Nested','A'),
          ('G',1799999999000,'vscode',0,'Interrupted',NULL),
          ('H',1799999999000,'background',0,'Agent',NULL);
        """)
    write(history, """
        CREATE TABLE thread_turns (thread_id TEXT, turn_id TEXT, status TEXT, started_at INTEGER, completed_at INTEGER, rollout_ordinal INTEGER);
        CREATE TABLE thread_items (thread_id TEXT, turn_id TEXT, item_type TEXT, item_json TEXT, completed_at_ms INTEGER, rollout_ordinal INTEGER);
        INSERT INTO thread_turns VALUES
          ('A','first','inProgress',1799999940,NULL,1),
          ('B','second','inProgress',1799996300,NULL,1),
          ('C','old','inProgress',1799999900,NULL,1),
          ('C','next','completed',1799999990,1799999999,2),
          ('D','old','inProgress',1799989900,NULL,1),
          ('E','archived','inProgress',1799999940,NULL,1),
          ('F','child','inProgress',1799999940,NULL,1),
          ('G','stop','interrupted',1799999940,NULL,1),
          ('H','bot','inProgress',1799999940,NULL,1);
        INSERT INTO thread_items VALUES
          ('A','old','agentMessage','{"type":"agentMessage","phase":"commentary","text":"Wrong turn"}',1,1),
          ('A','first','userMessage','{"text":"private input"}',1,2),
          ('A','first','agentMessage','{"type":"agentMessage","phase":"commentary","text":"Checking   layout"}',1,3),
          ('A','first','commandExecution','{"command":"private command"}',NULL,4),
          ('B','second','agentMessage','{"type":"agentMessage","phase":"final_answer","text":"private answer"}',1,1),
          ('B','second','reasoning','{"text":"private reasoning"}',1,2);
        """)
    let original = try Data(contentsOf: history)
    let anonymous = read(false).tasks
    precondition(anonymous.map(\.id) == ["A","B"])
    precondition(anonymous.allSatisfy { $0.progress == nil && $0.title == nil })
    let named = read(true).tasks
    precondition(named[0].title == "First task" && named[0].progress == "Checking layout" && named[0].step == .running)
    precondition(named[1].progress == nil && named[1].elapsed(at: now) == "1:01:40")
    precondition(named[0].elapsed(at: now) == "1:00" && !String(describing: named).contains("private"))
    let after = try Data(contentsOf: history)
    precondition(after == original)
    write(history, """
        INSERT INTO thread_items VALUES
          ('A','first','agentMessage','{"type":"agentMessage","phase":"commentary","text":"sk-private example"}',1,5);
        UPDATE thread_turns SET status = 'completed' WHERE thread_id='B';
        """)
    write(index, "UPDATE threads SET name='user@example.invalid' WHERE id='A'")
    guard let safe = read(true).tasks.first else { preconditionFailure("Expected active task") }
    precondition(safe.progress == nil && safe.title == nil && safe.step == .working)
    write(history, "UPDATE thread_turns SET status = 'completed' WHERE thread_id='A'")
    precondition(read(true) == .ready([]))
    let redirected = directory.appendingPathComponent("redirected")
    try FileManager.default.moveItem(at: history, to: redirected)
    try FileManager.default.createSymbolicLink(at: history, withDestinationURL: redirected)
    precondition(read(false) == .unavailable)
    print("PASS: indexed activity fixture, privacy modes, correct turn, stale, completed, archived and child filtering, read-only files")
}

private func testNotchGestures() {
    let screen = CGRect(x: -1800, y: -200, width: 1512, height: 982)
    for style in NotchStyle.allCases {
        func make(_ count: Int? = nil) -> NotchGeometry {
            NotchGeometry(screen: screen, cutout: -1132 ... -956, height: 32, style: style,
                          page: count == nil ? .air : .ai, taskCount: count ?? 0)
        }
        let air = make()
        let idle = make(0)
        let one = make(1)
        let two = make(2)
        precondition(air.surface.width == (style == .liquid ? 328 : 312))
        precondition(air.surface.height == (style == .liquid ? 148 : 140))
        precondition(air.surface.width < idle.surface.width && idle.surface.height < one.surface.height)
        precondition(one.surface.height < two.surface.height && make(50).surface == two.surface)
        for geometry in [air,idle,one,two] {
            precondition(geometry.surface.maxY == screen.maxY && geometry.surface.midX == air.cutout.midX)
            precondition(geometry.window.contains(geometry.surface) && geometry.entry == air.entry)
        }
        var hover = NotchHover()
        let inside = CGPoint(x: air.cutout.midX, y: air.cutout.midY)
        precondition(hover.update(at: 0, point: inside, geometry: air) == nil)
        precondition(hover.update(at: 0.15, point: inside, geometry: air) == true)
        let edge = CGPoint(x: two.surface.minX + 20, y: two.surface.minY + 15)
        precondition(hover.update(at: 1, point: edge, geometry: two) == nil)
        precondition(hover.update(at: 2, point: edge, geometry: two) == nil && hover.expanded)
        precondition(hover.update(at: 3, point: edge, geometry: air) == nil)
        precondition(hover.update(at: 3.5, point: edge, geometry: air) == false)
    }
    var swipe = NotchSwipe()
    precondition(swipe.change(dx: -13, dy: 2, at: 0, phase: .began, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: -23, dy: 1, at: 0.1, phase: .changed, momentum: false, page: .air) == .ai)
    precondition(swipe.change(dx: 81, dy: 0, at: 0.2, phase: .changed, momentum: false, page: .ai) == nil)
    precondition(swipe.change(dx: 61, dy: 0, at: 0.5, phase: .changed, momentum: true, page: .ai) == nil)
    precondition(swipe.change(dx: 65, dy: 4, at: 1, phase: .began, momentum: false, page: .ai) == .air)
    precondition(swipe.change(dx: -38, dy: 68, at: 2, phase: .began, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: -88, dy: 0, at: 2.1, phase: .changed, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: 42, dy: 0, at: 3, phase: .began, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: 48, dy: 0, at: 4, phase: .began, momentum: false, page: .air, inverted: false) == .ai)
    precondition(swipe.change(dx: -48, dy: 0, at: 5, phase: .began, momentum: false, page: .ai, inverted: false) == .air)
    print("PASS: notch sizing, unchanged air surface, hover hit regions, two-way swipes, vertical and momentum rejection")
}


@MainActor private func testQuotaScheduling() async {
    let now = Date()
    let state = ProviderState(attempted: now)
    precondition(!state.due(at: now.addingTimeInterval(9), forced: true))
    precondition(!state.due(at: now.addingTimeInterval(170), forced: false))
    precondition(state.due(at: now.addingTimeInterval(181), forced: false))
    let suite = "Skylight.QuotaTest." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let calls = OSAllocatedUnfairLock(initialState: [QuotaProvider]())
    let reads = OSAllocatedUnfairLock(initialState: [Bool]())
    let cancelledWork = OSAllocatedUnfairLock(initialState: false)
    let monitor = QuotaMonitor(defaults: defaults, fetch: { request, stop in
        let provider = request.target.provider
        calls.withLock { $0.append(provider) }
        if provider == .antigravity {
            for _ in 0..<300 {
                if stop() {
                    cancelledWork.withLock { $0 = true }
                    break
                }
                usleep(5000)
            }
        }
        return .success(QuotaSnapshot(provider: provider, plan: "Plus", groups: [], updatedAt: Date()))
    }, read: { details in
        reads.withLock { $0.append(details) }
        return .ready([CodexActivity(id: "fixture", start: now, updated: now, step: .working,
                                     title: details ? "fixture title" : nil, progress: nil)])
    })
    func wait(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        precondition(condition())
    }
    precondition(!monitor.needsQuota && !monitor.needsActivity && monitor.providers.isEmpty && !monitor.showDetails)
    monitor.setEnabled(.codex, true)
    monitor.setNotch(.air)
    await wait { monitor.activity != nil }
    precondition(!monitor.needsQuota && monitor.needsActivity && calls.withLock { $0.isEmpty })
    precondition(reads.withLock { $0 == [false] })
    monitor.setNotch(.ai)
    monitor.setNotch(.air)
    try? await Task.sleep(for: .milliseconds(400))
    precondition(calls.withLock { $0.isEmpty })
    monitor.setNotch(.ai)
    monitor.setVisible(.menu, true)
    monitor.setVisible(.window, true)
    await wait { monitor.states[.codex]?.snapshot != nil }
    monitor.refresh()
    precondition(calls.withLock { $0 == [.codex] })
    monitor.setDetails(true)
    await wait { monitor.activity?.tasks.first?.title == "fixture title" }
    monitor.setNotch(.air)
    monitor.setVisible(.window, false)
    monitor.setVisible(.menu, false)
    precondition(!monitor.needsQuota && monitor.activity?.tasks.first?.title == nil)
    await wait { monitor.activity?.tasks.count == 1 }
    precondition(monitor.activity?.tasks.first?.title == nil && reads.withLock { $0.last == false })
    monitor.setNotch(.ai)
    monitor.setVisible(.window, true)
    monitor.setVisible(.menu, true)
    await wait { monitor.activity?.tasks.first?.title == "fixture title" }
    monitor.setDetails(false)
    precondition(monitor.activity?.tasks.first?.title == nil)
    monitor.setEnabled(.antigravity, true)
    await wait { calls.withLock { $0.contains(.antigravity) } }
    monitor.setNotch(nil)
    monitor.setVisible(.window, false)
    precondition(monitor.needsQuota && monitor.fetching)
    monitor.setVisible(.menu, false)
    precondition(!monitor.needsQuota && !monitor.needsActivity && !monitor.fetching && monitor.activity == nil)
    await wait { cancelledWork.withLock { $0 } }
    monitor.setEnabled(.antigravity, false)
    precondition(monitor.states[.antigravity] == nil)
    monitor.pause("display", true)
    monitor.pause("session", true)
    monitor.setVisible(.window, true)
    monitor.pause("display", false)
    precondition(!monitor.needsQuota && monitor.states.isEmpty)
    monitor.pause("session", false)
    await wait { monitor.states[.codex]?.snapshot != nil }
    monitor.setActivityEnabled(false)
    monitor.setDetails(true)
    precondition(!monitor.needsActivity && !monitor.showDetails && monitor.activity == nil)
    monitor.setVisible(.window, false)
    let copy = QuotaMonitor(defaults: defaults)
    precondition(copy.providers == [.codex] && !copy.activityEnabled && !copy.showDetails)
    let keys = Set(defaults.persistentDomain(forName: suite)?.keys.map { $0 } ?? [])
    precondition(keys.isSubset(of: ["quotaProviders", "codexActivity", "codexActivityText"]))
    print("PASS: shared dashboard and notch demand, opt-in, throttling, cancellation, stale result rejection, pause and resume")
}
