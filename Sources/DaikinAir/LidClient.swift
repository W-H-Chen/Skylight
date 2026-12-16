import CryptoKit
import Darwin
import Foundation
import ServiceManagement

enum LidAuthorization: Equatable {
    case legacy, missing, pending, authorized

    static let restrictedHelperDir = "/Library/PrivilegedHelperTools"
    static let restrictedHelperPath = "/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset"
    static let sudoersPath = "/private/etc/sudoers.d/skylight-pmset"
    static let legacyHelperPath = "/usr/local/libexec/skylight-pmset"

    static func resolve(legacy: Bool, signed: Bool, status: SMAppService.Status, helperReady: Bool = false) -> Self {
        if legacy { return .legacy }
        if signed {
            switch status {
            case .enabled: return .authorized
            case .requiresApproval: return .pending
            default: return .missing
            }
        }
        return helperReady ? .authorized : .missing
    }

    enum Change { case register, settings, unregister, none }

    static func change(remove: Bool, status: SMAppService.Status) -> Change {
        switch status {
        case .enabled: return remove ? .unregister : .none
        case .requiresApproval: return remove ? .unregister : .settings
        default: return remove ? .none : .register
        }
    }

    // Caller serializes changes and restores its own lease before removing either mechanism.
    static func prepare(restore: () -> Bool, legacy: () -> Bool, read: () -> Bool?,
                        clean: () -> String?, failure: String) -> String? {
        guard restore() else { return failure }
        guard legacy() else { return nil }
        guard read() == false else { return failure }
        if let error = clean() { return error }
        return legacy() ? failure : nil
    }

    static var service: SMAppService { .daemon(plistName: LidService.name + ".plist") }
    static let identity = LidService.identity(for: LidService.app)

    static var bundledPmsetURL: URL? {
        Bundle.main.url(forResource: "skylight-pmset", withExtension: nil)
    }

    static var bundledGuardURL: URL? {
        Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("SkylightLid")
    }

    static func sha256(ofFile path: String) -> String? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var hasher = SHA256()
        var buf = [UInt8](repeating: 0, count: 16384)
        while true {
            let n = read(fd, &buf, buf.count)
            if n < 0 { return nil }
            if n == 0 { break }
            hasher.update(data: buf[0..<n])
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static var expectedPmsetSHA256: String? {
        if let sealed = Bundle.main.object(forInfoDictionaryKey: "SkylightPmsetSHA256") as? String,
           sealed.range(of: "^[0-9a-fA-F]{64}$", options: .regularExpression) != nil {
            return sealed.lowercased()
        }
        guard let url = bundledPmsetURL else { return nil }
        return sha256(ofFile: url.path)
    }

    static func fileExistsNoFollow(_ path: String) -> Bool {
        var metadata = stat()
        if lstat(path, &metadata) == 0 { return true }
        return errno != ENOENT && errno != EACCES && errno != ENOTDIR
    }

    static func verifyInstalledHelper(path: String = restrictedHelperPath,
                                      expectedSHA256: String? = expectedPmsetSHA256) -> Bool {
        guard let expected = expectedSHA256?.lowercased(), expected.count == 64 else { return false }
        let parent = (path as NSString).deletingLastPathComponent
        for check in [parent, path] {
            var st = stat()
            guard lstat(check, &st) == 0 else { return false }
            if (st.st_mode & S_IFMT) == S_IFLNK { return false }
            if st.st_uid != 0 { return false }
            if (st.st_mode & 0o022) != 0 { return false }
        }
        var fileStat = stat()
        guard lstat(path, &fileStat) == 0, (fileStat.st_mode & S_IFMT) == S_IFREG else { return false }
        return sha256(ofFile: path) == expected
    }

    static func runRestrictedHelper(_ action: String, timeout: TimeInterval = 5) -> Bool {
        guard verifyInstalledHelper() else { return false }
        let proc = Process(), done = DispatchSemaphore(value: 0)
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        proc.arguments = ["-n", restrictedHelperPath, action]
        proc.environment = ["PATH": "/usr/bin:/bin"]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        proc.terminationHandler = { _ in done.signal() }
        do { try proc.run() } catch { return false }
        if done.wait(timeout: .now() + timeout) != .success {
            if proc.isRunning { proc.terminate() }
            if done.wait(timeout: .now() + 1) != .success && proc.isRunning {
                kill(proc.processIdentifier, SIGKILL)
                _ = done.wait(timeout: .now() + 1)
            }
            return false
        }
        return proc.terminationStatus == 0
    }

    static var restrictedHelperReady: Bool {
        verifyInstalledHelper() && runRestrictedHelper("status", timeout: 4)
    }

    static var restrictedHelperInstalledAny: Bool {
        fileExistsNoFollow(restrictedHelperPath) || fileExistsNoFollow(sudoersPath) || fileExistsNoFollow(legacyHelperPath)
    }

    static var legacyExists: Bool {
        if identity != nil {
            // Signed builds migrate away from any sudoers/restricted-helper files before registering SMAppService.
            return [sudoersPath, legacyHelperPath, restrictedHelperPath].contains(where: fileExistsNoFollow)
        }
        // Unsigned/Ad-hoc builds treat old /usr/local/libexec helper or outdated/mismatched installed helper as legacy.
        if fileExistsNoFollow(legacyHelperPath) { return true }
        if fileExistsNoFollow(restrictedHelperPath) && !verifyInstalledHelper() { return true }
        return false
    }
}

// All calls run on SleepOverride's serial queue, never the main thread.
final class LidClient: @unchecked Sendable {
    private var connection: NSXPCConnection?
    private var guardProcess: Process?
    private var guardPipe: Pipe?

    private final class Result: @unchecked Sendable {
        let ready = DispatchSemaphore(value: 0)
        var success = false
    }

    private func send(_ action: LidAction) -> Bool {
        guard let connection else { return false }
        let result = Result()
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in result.ready.signal() }
        guard let remote = proxy as? LidProtocol else { return false }
        remote.request(action.rawValue) { ok in
            result.success = ok
            result.ready.signal()
        }
        return result.ready.wait(timeout: .now() + 12) == .success && result.success
    }

    private func disconnect() {
        connection?.invalidate()
        connection = nil
    }

    // MARK: - Unsigned Restricted-Helper Guard Pipe

    private func startGuard() -> Bool {
        stopGuard(clean: true)
        guard let guardURL = LidAuthorization.bundledGuardURL,
              FileManager.default.isExecutableFile(atPath: guardURL.path),
              let sha = LidAuthorization.expectedPmsetSHA256 else { return false }
        let proc = Process()
        let pipe = Pipe()
        proc.executableURL = guardURL
        proc.arguments = ["--guard", sha]
        proc.environment = ["PATH": "/usr/bin:/bin"]
        proc.standardInput = pipe
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            try? pipe.fileHandleForWriting.close()
            try? pipe.fileHandleForReading.close()
            return false
        }
        try? pipe.fileHandleForReading.close()
        guardProcess = proc
        guardPipe = pipe
        return true
    }

    private func writeGuard(_ message: String) -> Bool {
        guard let proc = guardProcess, proc.isRunning, let pipe = guardPipe else { return false }
        let data = Data((message + "\n").utf8)
        do {
            try pipe.fileHandleForWriting.write(contentsOf: data)
            return true
        } catch {
            return false
        }
    }

    private func stopGuard(clean: Bool) {
        if clean {
            _ = writeGuard("done")
        }
        if let pipe = guardPipe {
            try? pipe.fileHandleForWriting.close()
            guardPipe = nil
        }
        guardProcess = nil
    }

    // MARK: - Public Lease Interface

    func set(_ enabled: Bool) -> Bool {
        if let identity = LidAuthorization.identity {
            if !enabled {
                defer { disconnect() }
                return send(.release)
            }
            guard connection == nil,
                  !LidAuthorization.legacyExists, LidAuthorization.service.status == .enabled else { return false }
            let c = NSXPCConnection(machServiceName: LidService.name, options: .privileged)
            c.setCodeSigningRequirement(identity.requirement(LidService.name))
            c.remoteObjectInterface = NSXPCInterface(with: LidProtocol.self)
            c.interruptionHandler = { [weak c] in c?.invalidate() }
            c.resume()
            connection = c
            if send(.acquire) { return true }
            disconnect()
            return false
        }

        // Ad-hoc / unsigned build backend: verified root-owned restricted helper + pipe crash guard.
        if !enabled {
            let ok = LidAuthorization.runRestrictedHelper("off")
            stopGuard(clean: ok)
            return ok
        }
        guard !LidAuthorization.legacyExists, LidAuthorization.verifyInstalledHelper() else { return false }
        guard startGuard() else { return false }
        guard LidAuthorization.runRestrictedHelper("on") else {
            stopGuard(clean: true)
            return false
        }
        return true
    }

    func disown() {
        if LidAuthorization.identity != nil {
            _ = send(.relinquish)
            disconnect()
        } else {
            stopGuard(clean: true)
        }
    }

    func heartbeat() -> Bool {
        if LidAuthorization.identity != nil {
            return send(.heartbeat)
        }
        guard LidAuthorization.verifyInstalledHelper() else { return false }
        return writeGuard("beat")
    }

    func display() -> Bool {
        if LidAuthorization.identity != nil {
            return send(.display)
        }
        return LidAuthorization.runRestrictedHelper("display-sleep")
    }
}
