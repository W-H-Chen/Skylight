import Foundation
import Darwin

/// Synchronous worker-only transport. Only the signed CLI is passed credentials
/// through its own login environment. No shell, profile path input, or logging of output.
private final class QuotaChild {
    private let directory: URL
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let stopped = DispatchSemaphore(value: 0)
    private var started = false
    private var closed = false
    private var buffer = [UInt8](repeating: 0, count: 16384)
    var running: Bool { started && !closed && process.isRunning }

    init(_ executable: URL, arguments: [String], rpc: Bool, home: URL?) throws {
        let fm = FileManager.default
        directory = fm.temporaryDirectory.appendingPathComponent("Skylight-Quota-" + UUID().uuidString)
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch { closed = true; throw QuotaFailure.unavailable }
        var allowed = ProcessInfo.processInfo.environment.filter {
            ["USER", "LOGNAME", "LANG", "TMPDIR", "LC_ALL", "__CF_USER_TEXT_ENCODING"].contains($0.key)
        }
        allowed["HOME"] = fm.homeDirectoryForCurrentUser.path
        if let home { allowed["CODEX_HOME"] = home.path }
        allowed["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
        allowed["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
        allowed["BROWSER"] = "/usr/bin/false"
        allowed["CI"] = "1"
        process.environment = allowed
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.standardInput = rpc ? input : FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [stopped] _ in stopped.signal() }
        guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else {
            throw QuotaFailure.unavailable
        }
        do { try process.run(); started = true }
        catch { throw QuotaFailure.unavailable }
    }

    func close() {
        guard !closed else { return }
        closed = true
        defer { try? FileManager.default.removeItem(at: directory) }
        try? input.fileHandleForWriting.close()
        try? output.fileHandleForReading.close()
        guard started else { return }
        let pid = process.processIdentifier
        if process.isRunning && stopped.wait(timeout: .now() + 0.25) == .timedOut && process.isRunning && pid > 1 {
            let target = getpgid(pid) == pid ? -pid : pid
            kill(target, SIGTERM)
            if stopped.wait(timeout: .now() + 0.25) == .timedOut && process.isRunning {
                kill(target, SIGKILL)
                _ = stopped.wait(timeout: .now() + 0.25)
            }
        }
    }

    deinit { close() }

    func send(_ line: String) throws {
        guard running, line.utf8.count < 4096 else { throw QuotaFailure.unavailable }
        do { try input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8)) }
        catch { throw QuotaFailure.unavailable }
    }

    func next(until deadline: TimeInterval, cancelled: () -> Bool) throws -> Data? {
        let fd = output.fileHandleForReading.fileDescriptor
        var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        while ProcessInfo.processInfo.systemUptime < deadline {
            if cancelled() { throw QuotaFailure.cancelled }
            let events = poll(&descriptor, 1, 100)
            if events < 0 && errno == EINTR { continue }
            guard events >= 0 else { throw QuotaFailure.unavailable }
            if events == 0 { continue }
            let size = Darwin.read(fd, &buffer, buffer.count)
            if size < 0 && errno == EINTR { continue }
            guard size >= 0 else { throw QuotaFailure.unavailable }
            return size == 0 ? nil : Data(buffer.prefix(size))
        }
        throw QuotaFailure.timeout
    }

    func report(timeout: TimeInterval, cancelled: () -> Bool) throws -> Data {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var result = Data()
        while let piece = try next(until: deadline, cancelled: cancelled) {
            guard result.count + piece.count <= 1_048_576 else { throw QuotaFailure.invalidData }
            result.append(piece)
        }
        while running && ProcessInfo.processInfo.systemUptime < deadline && !cancelled() {
            _ = stopped.wait(timeout: .now() + 0.05)
        }
        if cancelled() { throw QuotaFailure.cancelled }
        guard !running else { throw QuotaFailure.timeout }
        guard process.terminationStatus == 0 else {
            let error = String(decoding: result.prefix(4096), as: UTF8.self).lowercased()
            if ["sign in", "login", "authentication required", "not logged"].contains(where: error.contains) {
                throw QuotaFailure.signIn
            }
            throw QuotaFailure.unavailable
        }
        return result
    }
}

enum QuotaProcess {
    static func run(_ executable: URL, arguments: [String], timeout: TimeInterval,
                    cancelled: () -> Bool = { Task.isCancelled }) throws -> Data {
        guard !cancelled() else { throw QuotaFailure.cancelled }
        let child = try QuotaChild(executable, arguments: arguments, rpc: false, home: nil)
        defer { child.close() }
        return try child.report(timeout: timeout, cancelled: cancelled)
    }
}

/// Each channel is exclusively owned by one worker or by a parked pool entry.
/// The account worker never shares channels with read-only quota workers.
final class CodexChannel: @unchecked Sendable {
    typealias Object = QuotaDecoder.Object
    private let child: QuotaChild
    private let managed: Bool
    private var pending = Data()
    private var requestID = 1
    private let started = ProcessInfo.processInfo.systemUptime

    init(_ binary: URL, arguments: [String], home: URL?) throws {
        managed = home != nil
        child = try QuotaChild(binary, arguments: arguments, rpc: true, home: home)
    }

    var reusable: Bool { child.running && ProcessInfo.processInfo.systemUptime - started < 150 }
    func close() { child.close() }

    private func receive(timeout: TimeInterval, cancelled: () -> Bool, match: (Object) throws -> Bool) throws -> Object {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var total = pending.count
        var lines = 0
        while true {
            if cancelled() { throw QuotaFailure.cancelled }
            if let index = pending.firstIndex(of: 10) {
                lines += 1
                guard lines <= 512 else { throw QuotaFailure.invalidData }
                let line = pending.prefix(upTo: index)
                pending = pending.dropFirst(line.count + 1)
                if !line.isEmpty, let json = try? JSONSerialization.jsonObject(with: line) as? Object,
                   try match(json) { return json }
                continue
            }
            guard let next = try child.next(until: deadline, cancelled: cancelled) else { throw QuotaFailure.unavailable }
            total += next.count
            guard total <= 1_048_576 else { throw QuotaFailure.invalidData }
            pending.append(next)
        }
    }

    private func request(_ fields: String, timeout: TimeInterval, cancelled: () -> Bool) throws -> Object {
        guard !cancelled() else { throw QuotaFailure.cancelled }
        let id = requestID
        requestID += 1
        try child.send("{\(fields),\"id\":\(id)}")
        let reply = try receive(timeout: timeout, cancelled: cancelled) {
            $0["method"] == nil && QuotaDecoder.integer($0["id"]) == id
        }
        if let error = reply["error"] as? Object {
            let message = (error["message"] as? String ?? "").lowercased()
            if ["login", "log in", "sign in", "authenticat", "401", "not logged", "api key"].contains(where: message.contains) {
                throw QuotaFailure.signIn
            }
            throw QuotaFailure.unavailable
        }
        guard let result = reply["result"] as? Object else { throw QuotaFailure.invalidData }
        return result
    }

    func initialize(timeout: TimeInterval = 8, cancelled: () -> Bool) throws {
        _ = try request(#""method":"initialize","params":{"clientInfo":{"name":"skylight","title":"Skylight","version":"4.1.1"}}"#,
                        timeout: timeout, cancelled: cancelled)
        try child.send(#"{"method":"initialized"}"#)
    }

    func limits(brief: Bool, timeout: TimeInterval = 18, cancelled: () -> Bool) throws -> Object {
        let fields = brief ? #""method":"account/rateLimits/read","params":{"excludeResetCreditDetails":true}"#
                           : #""method":"account/rateLimits/read""#
        return try request(fields, timeout: timeout, cancelled: cancelled)
    }

    func maskedHint(cancelled: () -> Bool) throws -> String? {
        guard managed else { throw QuotaFailure.profileStorage }
        let result = try request(#""method":"account/read","params":{"refreshToken":false}"#,
                                 timeout: 2, cancelled: cancelled)
        guard let account = result["account"] as? Object, account["type"] as? String == "chatgpt",
              let address = account["email"] as? String else { return nil }
        return CodexProfile.maskedHint(address)
    }

    func login(method: CodexLoginMethod = .browser, timeout: TimeInterval = 300, cancelled: () -> Bool,
               present: (CodexDevicePrompt) -> Void = { _ in }, open: (URL) -> Bool) throws {
        guard managed else { throw QuotaFailure.profileStorage }
        let fields = method == .browser ? #""method":"account/login/start","params":{"type":"chatgpt"}"#
                                       : #""method":"account/login/start","params":{"type":"chatgptDeviceCode"}"#
        let result = try request(fields, timeout: 15, cancelled: cancelled)
        guard let id = result["loginId"] as? String, !id.isEmpty, id.utf8.count <= 256 else {
            throw QuotaFailure.invalidData
        }
        var finished = false
        defer {
            if !finished, let payload = try? JSONSerialization.data(withJSONObject: [
                "method": "account/login/cancel", "params": ["loginId": id], "id": requestID
            ] as Object) { try? child.send(String(decoding: payload, as: UTF8.self)) }
        }
        guard !cancelled() else { throw QuotaFailure.cancelled }
        switch method {
        case .browser:
            guard result["type"] as? String == "chatgpt", let raw = result["authUrl"] as? String,
                  let url = CodexAccounts.loginURL(raw), open(url) else { throw QuotaFailure.signInFailed }
        case .deviceCode:
            guard result["type"] as? String == "chatgptDeviceCode",
                  let raw = result["verificationUrl"] as? String, let code = result["userCode"] as? String,
                  let prompt = CodexDevicePrompt(url: raw, code: code) else { throw QuotaFailure.signInFailed }
            present(prompt)
        }
        let event = try receive(timeout: timeout, cancelled: cancelled) { packet in
            guard packet["method"] as? String == "account/login/completed",
                  let params = packet["params"] as? Object else { return false }
            return params["loginId"] as? String == id
        }
        finished = true
        guard let params = event["params"] as? Object, params["success"] as? Bool == true else {
            throw QuotaFailure.signInFailed
        }
    }

    func logout(cancelled: () -> Bool) throws {
        guard managed else { throw QuotaFailure.profileStorage }
        _ = try request(#""method":"account/logout""#, timeout: 18, cancelled: cancelled)
    }
}
