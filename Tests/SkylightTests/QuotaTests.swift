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
        testNotchNavigation()
        try await testIsland()
        testWelcomeGuide()
        await testActivityLifecycle()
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
    let pinned = QuotaTarget.profile(UUID())
    precondition(MenuQuota.target("", in: [.codex, pinned]) == .codex)
    precondition(MenuQuota.target(pinned.preferenceKey, in: [.codex, pinned]) == pinned)
    precondition(MenuQuota.target(pinned.preferenceKey, in: [.codex]) == nil)
    precondition(MenuQuota.lines(nil, at: now) == ["AI —"])
    precondition(MenuQuota.lines(.init(error: .timeout), at: now) == ["AI !"])
    precondition(MenuQuota.lines(.init(snapshot: codex), at: now) == ["5h 83%", "7d 47%"])
    precondition(MenuQuota.lines(.init(snapshot: codex), at: now.addingTimeInterval(601)) == ["5h ~83%", "7d ~47%"])
    precondition(MenuQuota.lines(.init(snapshot: pro), at: now) == ["7d 47%"])
    precondition(MenuQuota.lines(.init(snapshot: restricted), at: now) == ["5h !83%"])
    precondition(MenuQuota.lines(.init(snapshot: due), at: now) == ["15m —"])
    precondition(MenuQuota.dates(codex) == [.distantPast, now.addingTimeInterval(601), now.addingTimeInterval(123456)])
    var offline = DeviceDisplay(name: "")
    offline.stale = true
    precondition(!MenuReading.quota.sensorOffline(offline) && MenuReading.co2.sensorOffline(offline))
    precondition(MenuReading.quota.lines(offline, quotaLines: ["7d 47%"]) == ["7d 47%"])
    print("PASS: menu quota account pinning, stale state, expired readings and independent sensor status")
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
    precondition(MenuQuota.lines(.init(snapshot: agy), at: now) == ["5h 75%", "7d 48%"])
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

    precondition(QuotaProvider.allCases == [.codex, .antigravity])
    let legacy = ["claude", "gemini", "copilot", "cursor", "unknown"]
    precondition(legacy.compactMap(QuotaProvider.init(rawValue:)).isEmpty)
    print("PASS: only Codex and Antigravity are supported, old third-party provider IDs are ignored")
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
    // Newer projections include effort, clock sleeps and read receipts. A
    // long sleep remains visible even if the thread has been silent for hours.
    write(index, """
        ALTER TABLE threads ADD COLUMN reasoning_effort TEXT;
        CREATE TABLE thread_read_receipts(thread_id TEXT PRIMARY KEY, first_unread_turn TEXT, last_published_turn TEXT);
        INSERT INTO threads VALUES
          ('I',1799999999000,'vscode',0,'Regular',NULL,'high'),
          ('J',1799999997000,'cli',0,'Persistent',NULL,'persistent'),
          ('K',1799992800000,'vscode',0,'Monitoring',NULL,'persistent'),
          ('L',1799600000000,'vscode',0,'Old completion',NULL,'medium'),
          ('M',1799999910000,'vscode',0,'Recent completion',NULL,'persistent'),
          ('N',1799999910000,'vscode',0,'Mismatched receipt',NULL,'medium'),
          ('O',1799999900000,'vscode',0,'Failed',NULL,'medium');
        INSERT INTO thread_read_receipts VALUES
          ('L','older','result'), ('M','done','done'), ('N','previous','previous'),
          ('I','old','old'), ('O','failed','failed'), ('G','stop','stop');
        """)
    write(history, """
        ALTER TABLE thread_items ADD COLUMN started_at_ms INTEGER;
        INSERT INTO thread_turns VALUES
          ('I','regular','inProgress',1799999980,NULL,1),
          ('J','loop','inProgress',1799999950,NULL,1),
          ('K','sleeping','inProgress',1799992700,NULL,1),
          ('L','result','completed',1799590000,1799600000,1),
          ('M','done','completed',1799999010,1799999910,1),
          ('N','different','completed',1799999000,1799999910,1),
          ('O','failed','failed',1799999000,1799999900,1);
        INSERT INTO thread_items VALUES
          ('I','regular','sleep','{"type":"sleep","durationMs":3600000}',1799999990000,1,1799999980000),
          ('J','loop','sleep','{"type":"sleep","durationMs":77777777}',NULL,1,1799999950000),
          ('K','sleeping','sleep','{"type":"sleep","durationMs":10800000}',NULL,1,1799992800000),
          ('M','done','agentMessage','{"type":"agentMessage","phase":"final_answer","text":"private final answer"}',1,1,1799999910000);
        """)
    let reports = read(true).tasks
    precondition(reports.map(\.id) == ["I", "J", "K", "M", "L"])
    precondition(reports[0].status(at: now) == .running && reports[1].status(at: now) == .persistent)
    let deadline = now.addingTimeInterval(3600)
    precondition(reports[2].status(at: now) == .sleeping(deadline) && !reports[2].working(at: now))
    precondition(reports[2].status(at: deadline) == .persistent && reports[2].working(at: deadline))
    precondition(reports[3].status(at: now) == .completed(now.addingTimeInterval(-90)) && !reports[3].working(at: now))
    precondition(reports[3].title == "Recent completion" && reports[3].progress == nil)
    precondition(!String(describing: reports).contains("private final answer"))
    precondition(read(false).tasks == reports.map { $0.withoutText() })
    let background = CodexActivityReader.read(details: false, includingUnread: false, now: now, directory: directory)
    precondition(background.tasks.map(\.id) == ["I", "J", "K"])
    precondition(CodexActivity.countdown(until: deadline, now: now) == "1:00:00")
    precondition(CodexActivity.countdown(until: deadline, now: now.addingTimeInterval(3599.8)) == "0:01")
    precondition(CodexActivity.countdown(until: deadline, now: deadline) == "0:00")
    precondition(CodexActivity.completionTime(now, now: now) == L10n.t("刚刚", "Just now"))
    precondition(CodexActivity.completionTime(now.addingTimeInterval(-90), now: now) == L10n.t("1 分钟前", "1m ago"))
    precondition(CodexActivity.completionTime(now, now: now.addingTimeInterval(3599)) == L10n.t("59 分钟前", "59m ago"))
    precondition(CodexActivity.completionTime(now, now: deadline) == L10n.t("1h前", "1h ago"))
    precondition(CodexActivity.completionTime(now, now: now.addingTimeInterval(86399)) == L10n.t("23h前", "23h ago"))
    precondition(CodexActivity.completionTime(now, now: now.addingTimeInterval(86400)) == L10n.t("1d前", "1d ago"))
    precondition(CodexActivity.completionTime(reports[4].completedAt!, now: now) == L10n.t("4d前", "4d ago"))
    precondition(CodexActivity.completionTime(now.addingTimeInterval(10), now: now) == L10n.t("刚刚", "Just now"))
    write(index, "UPDATE thread_read_receipts SET first_unread_turn=NULL WHERE thread_id='M'")
    write(history, "UPDATE thread_items SET completed_at_ms=1799999999000 WHERE thread_id='K'")
    precondition(read(false).tasks.map(\.id) == ["I", "J", "L"])
    precondition(read(true).tasks.map(\.id) == ["I", "J", "L"])
    write(index, "UPDATE thread_read_receipts SET first_unread_turn='' WHERE thread_id='L'")
    precondition(read(true).tasks.map(\.id) == ["I", "J"])
    write(index, "UPDATE thread_read_receipts SET first_unread_turn='result' WHERE thread_id='L'")
    precondition(read(true).tasks.map(\.id) == ["I", "J", "L"])
    write(index, "DELETE FROM thread_read_receipts WHERE thread_id='L'")
    precondition(read(false).tasks.map(\.id) == ["I", "J"])
    print("PASS: running, persistent, interrupted and long sleeps, unread completion aging, read removal and no background receipts")
    let redirected = directory.appendingPathComponent("redirected")
    try FileManager.default.moveItem(at: history, to: redirected)
    try FileManager.default.createSymbolicLink(at: history, withDestinationURL: redirected)
    precondition(read(false) == .unavailable)
    print("PASS: indexed activity fixture, privacy modes, correct turn, stale, completed, archived and child filtering, read-only files")
}

@MainActor private func testNotchGestures() {
    let screen = CGRect(x: -1800, y: -200, width: 1512, height: 982)
    precondition(ConnectionChannel.mqtt.statusTitle == "Cloud")
    precondition(ConnectionChannel.lan.statusTitle == L10n.t("局域网", "LAN"))
    precondition(ConnectionChannel.offline.statusTitle == L10n.t("离线", "Offline"))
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
        precondition(one.surface.height < two.surface.height && make(3).surface == make(50).surface)
        precondition(make(3).surface.height == two.surface.height + NotchGeometry.rowStride)
        precondition(NotchGeometry.scrollHeight - NotchGeometry.taskTopPadding == 3 * NotchGeometry.rowStride)
        precondition(NotchGeometry.taskHeight + NotchGeometry.taskGap == 42 && NotchGeometry.taskGap > 0)
        precondition(two.taskCornerRadius == (style == .liquid ? 15 : 10))
        precondition(two.surface.height == (style == .liquid ? 200 : 196))
        precondition(air.contentInset == make(3).contentInset)
        precondition(air.contentInset - NotchGeometry.shoulder == (style == .liquid ? 19 : 15))
        for count in [0, 1, 2, 3, 20] {
            let compact = NotchGeometry(screen: screen, cutout: -1132 ... -956, height: 32, style: style,
                                        page: .ai, taskCount: count, hasQuota: false)
            precondition(compact.surface.height == make(count).surface.height - 41)
            precondition(compact.surface.width == make(count).surface.width)
        }
        let wide = NotchGeometry(screen: screen, cutout: -1152 ... -936, height: 32, style: style)
        precondition(wide.surface.width - wide.cutout.width >= 132)
        let presentation = NotchPresentation()
        let canvas = two.window.union(air.window)
        precondition(canvas == two.window && canvas.midX == air.window.midX && canvas.maxY == air.window.maxY)
        for target in [two, air, one, two, idle, air] {
            presentation.show(target, animated: true)
            precondition(presentation.layout?.surface == target.surface && presentation.layout?.page == target.page)
            precondition(canvas.contains(target.surface) && !target.surface.contains(canvas.origin))
        }
        presentation.show(two, animated: false)
        precondition(presentation.layout?.page == .ai)
        presentation.show(nil, animated: false)
        precondition(presentation.layout == nil)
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
    precondition(swipe.change(dx: 80, dy: 0, at: 0.49, phase: .changed, momentum: false, page: .ai) == nil)
    precondition(swipe.change(dx: 61, dy: 0, at: 0.5, phase: .changed, momentum: true, page: .ai) == nil)
    precondition(swipe.change(dx: 65, dy: 4, at: 1, phase: .began, momentum: false, page: .ai) == .air)
    precondition(swipe.change(dx: -38, dy: 68, at: 2, phase: .began, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: -88, dy: 0, at: 2.1, phase: .changed, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: 42, dy: 0, at: 3, phase: .began, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: 48, dy: 0, at: 4, phase: .began, momentum: false, page: .air, inverted: false) == .ai)
    precondition(swipe.change(dx: -48, dy: 0, at: 5, phase: .began, momentum: false, page: .ai, inverted: false) == .air)
    precondition(swipe.change(dx: 2, dy: 0, at: 5.2, phase: .ended, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: -21, dy: 0, at: 6, phase: .began, momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: -13, dy: 0, at: 7.3, phase: .changed, momentum: false, page: .air) == .ai)
    precondition(swipe.change(dx: 89, dy: 0, at: 8.8, phase: .changed, momentum: false, page: .ai) == nil)
    precondition(swipe.change(dx: 0, dy: 0, at: 9, phase: .cancelled, momentum: false, page: .ai) == nil)
    precondition(swipe.change(dx: 42, dy: 0, at: 10, phase: [], momentum: false, page: .ai) == .air)
    precondition(swipe.change(dx: -42, dy: 0, at: 10.1, phase: [], momentum: false, page: .air) == nil)
    precondition(swipe.change(dx: -42, dy: 0, at: 10.7, phase: [], momentum: false, page: .air) == .ai)
    precondition(swipe.capturesScroll)
    precondition(swipe.change(dx: 0, dy: 0, at: 11, phase: .ended, momentum: false, page: .ai) == nil)
    precondition(swipe.capturesScroll)
    precondition(swipe.change(dx: -4, dy: 10, at: 12, phase: .began, momentum: false, page: .ai) == nil)
    precondition(!swipe.capturesScroll)
    for t in [12.1, 12.7, 13.3] {
        precondition(swipe.change(dx: 60, dy: 9, at: t, phase: .changed, momentum: false, page: .ai) == nil)
        precondition(!swipe.capturesScroll)
    }
    precondition(swipe.change(dx: 0, dy: 0, at: 13.4, phase: .ended, momentum: false, page: .ai) == nil)
    precondition(swipe.change(dx: 82, dy: 0, at: 13.6, phase: [], momentum: true, page: .ai) == nil)
    precondition(!swipe.capturesScroll)
    print("PASS: compact quota hint, bounded list, unchanged air surface, horizontal paging and vertical scroll including momentum")
}


@MainActor private func testQuotaScheduling() async {
    let now = Date()
    let state = ProviderState(attempted: now)
    precondition(!state.due(at: now.addingTimeInterval(9), forced: true))
    precondition(!state.due(at: now.addingTimeInterval(170), forced: false))
    precondition(state.due(at: now.addingTimeInterval(181), forced: false))
    for layout in QuotaPanelLayout.allCases {
        precondition(layout.swapped.swapped == layout)
        for section in [QuotaPanelLayout.Section.activity, .quota] {
            let changed = layout.toggling(section)
            precondition(!changed.order.isEmpty)
            if layout.order.count == 1 && layout.order.contains(section) { precondition(changed == layout) }
            else { precondition(changed.order.contains(section) != layout.order.contains(section)) }
        }
    }
    let methods = CLIInstallMethod.choices(for: .antigravity, upgrade: false)
    precondition(methods == [.google, .brewAgy])
    precondition(CLIInstallMethod.choices(for: .antigravity, upgrade: true) == [.google, .upgradeAgy])
    precondition(CLIInstallMethod.choices(for: .codex, upgrade: false) == [.brewCodex, .npm])
    for method in CLIInstallMethod.allCases {
        let command = method.command ?? ""
        precondition(!command.isEmpty && !command.contains("sudo"))
    }
    precondition(CLIInstallMethod.google.command?.contains("https://antigravity.google/cli/install.sh") == true)
    let suite = "Skylight.QuotaTest." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    do {
        let name = suite + ".panels"
        let preferences = UserDefaults(suiteName: name)!
        defer { preferences.removePersistentDomain(forName: name) }
        let isolated = QuotaMonitor(defaults: preferences, fetch: { _, _ in preconditionFailure("No accounts") },
            read: { details in
                .ready([CodexActivity(id: "fixture", start: now, updated: now, step: .working,
                                      title: details ? "example" : nil, progress: nil)])
            }, listenForChanges: false)
        precondition(isolated.panels == .activityFirst)
        isolated.arrange(.activityOnly)
        isolated.setVisible(.menu, true)
        precondition(isolated.needsActivity && !isolated.needsQuota)
        isolated.setDetails(true)
        for _ in 0..<200 where isolated.activity?.tasks.first?.title == nil {
            try? await Task.sleep(for: .milliseconds(5))
        }
        precondition(isolated.activity?.tasks.first?.title == "example")
        isolated.arrange(.quotaOnly)
        precondition(isolated.needsQuota && !isolated.needsActivity && isolated.activity == nil)
        isolated.setNotch(.ai)
        precondition(isolated.needsActivity && isolated.needsQuota)
        isolated.setNotch(nil)
        isolated.setVisible(.menu, false)
        precondition(QuotaMonitor(defaults: preferences, listenForChanges: false).panels == .quotaOnly)
        precondition(Set(preferences.persistentDomain(forName: name)?.keys.map { $0 } ?? []) == ["quotaPanelLayout.v1", "codexActivityText"])
        let drag = ReorderDrag<QuotaPanelLayout.Section>()
        let order = QuotaPanelLayout.activityFirst.order
        drag.item = .activity
        drag.delta = 32
        precondition(drag.offset(.quota, in: order, pitch: 62) == -62)
        drag.item = .quota
        drag.delta = -32
        precondition(drag.offset(.activity, in: order, pitch: 62) == 62)
        drag.reset()
        precondition(drag.offset(.activity, in: order, pitch: 62) == 0)
        isolated.preview([.codex: .init(), .antigravity: .init()], tasks: [])
        precondition(isolated.notchRows == 1 && isolated.displayPreferences.showAll)
        isolated.notchProvider = .antigravity
        precondition(isolated.selectedProvider(notch: true) == .antigravity && isolated.selectedProvider(notch: false) == .codex)
        isolated.displayPreferences.dynamicAll = true
        precondition(isolated.notchRows == 2)
        isolated.displayPreferences.compact = true
        precondition(isolated.notchRows == 1 && isolated.targets.count == 2)
        precondition(isolated.displayPreferences.dynamicColumns(for: 2) == 2)
        precondition(isolated.displayPreferences.dynamicColumns(for: 1) == 1)
        isolated.displayPreferences.dynamicAll = false
        precondition(isolated.displayPreferences.dynamicColumns(for: 2) == 1)
        isolated.displayPreferences.dynamicAll = true
        isolated.displayPreferences.showAll = false
        precondition(isolated.displayPreferences.dynamicColumns(for: 2) == 2 && isolated.notchRows == 1)
        let old = Data(#"{"showAll":false,"applyToNotch":true,"compact":true}"#.utf8)
        precondition((try? JSONDecoder().decode(QuotaDisplayPreferences.self, from: old)) == .init(showAll: false, dynamicAll: false, compact: true))
        isolated.displayPreferences.showAll = true
        precondition(QuotaMonitor(defaults: preferences, listenForChanges: false).displayPreferences == isolated.displayPreferences)
        precondition(NotchGeometry.quotaAreaHeight(rows: 7) == NotchGeometry.quotaAreaHeight(rows: 3))
        isolated.preview([.codex: .init()], tasks: [])
        precondition(isolated.selectedProvider(notch: true) == .codex)
        preferences.set(Data([0]), forKey: "quotaDisplay.v1")
        precondition(QuotaMonitor(defaults: preferences, listenForChanges: false).displayPreferences == .init())
        print("PASS: quota display, provider fallback, drag offsets and notch bounds")
        print("PASS: section order, visibility, independent task text, notch demand and preference isolation")
    }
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
    // Stripping text preserves the count synchronously. Wait for the
    // actual anonymous read, not the presence of the retained row.
    precondition(monitor.activity?.tasks.count == 1)
    await wait { reads.withLock { $0.last == false } }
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
