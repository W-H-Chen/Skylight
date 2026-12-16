import CryptoKit
import Darwin
import Foundation
import IOKit
import SystemConfiguration

// Arguments are constants. No paths, commands or process IDs supplied by clients.
func runTool(_ path: String, _ args: [String], timeout: TimeInterval = 3) -> String? {
    let proc = Process(), pipe = Pipe(), done = DispatchSemaphore(value: 0)
    proc.executableURL = URL(fileURLWithPath: path)
    proc.arguments = args
    proc.environment = ["PATH": "/usr/bin:/bin"]
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    proc.terminationHandler = { _ in done.signal() }
    do { try proc.run() } catch { return nil }
    if done.wait(timeout: .now() + timeout) != .success {
        if proc.isRunning { proc.terminate() }
        if done.wait(timeout: .now() + 1) != .success && proc.isRunning {
            kill(proc.processIdentifier, SIGKILL)
            _ = done.wait(timeout: .now() + 1)
        }
        return nil
    }
    guard proc.terminationStatus == 0 else { return nil }
    return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
}

func pmset(_ args: [String]) -> String? {
    runTool("/usr/bin/pmset", args)
}

func verifyRestrictedHelper(_ path: String, expectedSHA256: String) -> Bool {
    guard expectedSHA256.count == 64 else { return false }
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
    let fd = open(path, O_RDONLY | O_NOFOLLOW)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    var hasher = SHA256()
    var buf = [UInt8](repeating: 0, count: 16384)
    while true {
        let n = read(fd, &buf, buf.count)
        if n < 0 { return false }
        if n == 0 { break }
        hasher.update(data: buf[0..<n])
    }
    let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
    return digest == expectedSHA256.lowercased()
}

/// Non-root crash/timeout/thermal rollback guard for Ad-hoc builds using the restricted helper.
/// Reads heartbeat lines ("beat") or clean release ("done") from stdin pipe.
/// On unexpected EOF (parent crash / SIGKILL), 120s heartbeat timeout, or overheating,
/// restores SleepDisabled=0 via verified sudo -n /Library/Application Support/Skylight/skylight-pmset off.
func runPipeGuard(helperPath: String, expectedSHA256: String) -> Never {
    signal(SIGTERM, SIG_IGN)
    signal(SIGINT, SIG_IGN)

    let guardQueue = DispatchQueue(label: "local.daikin.air.ha-menu.guard")
    var lastBeat = ProcessInfo.processInfo.systemUptime
    var active = true

    func rollbackAndExit() -> Never {
        if active {
            active = false
            for attempt in 0..<3 {
                if pmset(["-g"]).flatMap(LidService.disabled) == false { break }
                if verifyRestrictedHelper(helperPath, expectedSHA256: expectedSHA256),
                   runTool("/usr/bin/sudo", ["-n", helperPath, "off"], timeout: 5) != nil {
                    if pmset(["-g"]).flatMap(LidService.disabled) == false { break }
                }
                if attempt < 2 { Thread.sleep(forTimeInterval: 1.0) }
            }
        }
        exit(0)
    }

    // Watch stdin pipe on background thread: EOF means parent process died unexpectedly.
    DispatchQueue.global(qos: .utility).async {
        let stdinHandle = FileHandle.standardInput
        var buffer = Data()
        while true {
            let chunk = stdinHandle.availableData
            if chunk.isEmpty {
                guardQueue.async { rollbackAndExit() }
                return
            }
            buffer.append(chunk)
            while let nl = buffer.firstIndex(of: 0x0A) {
                let line = String(data: buffer[buffer.startIndex..<nl], encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                buffer.removeSubrange(buffer.startIndex...nl)
                if line == "done" {
                    guardQueue.async {
                        active = false
                        exit(0)
                    }
                    return
                } else if line == "beat" {
                    guardQueue.async {
                        lastBeat = ProcessInfo.processInfo.systemUptime
                    }
                }
            }
        }
    }

    let checkTimer = DispatchSource.makeTimerSource(queue: guardQueue)
    checkTimer.schedule(deadline: .now() + 10, repeating: 10)
    checkTimer.setEventHandler {
        guard active else { exit(0) }
        let uptime = ProcessInfo.processInfo.systemUptime
        if uptime - lastBeat >= 120 || hot() {
            rollbackAndExit()
        }
    }
    checkTimer.resume()

    let sigTerm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: guardQueue)
    sigTerm.setEventHandler { rollbackAndExit() }
    sigTerm.resume()

    dispatchMain()
}

func closed() -> Bool? {
    let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    guard root != 0 else { return nil }
    defer { IOObjectRelease(root) }
    return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, nil, 0)?.takeRetainedValue() as? Bool
}

let queue = DispatchQueue(label: LidService.name)
var lease = LidLease(read: { pmset(["-g"]).flatMap(LidService.disabled) },
                     write: { pmset(["-a", "disablesleep", $0 ? "1" : "0"]) != nil },
                     display: { closed() == true && pmset(["displaysleepnow"]) != nil })
var connections = Set<UUID>()
func now() -> Double { ProcessInfo.processInfo.systemUptime }
func hot() -> Bool {
    let heat = ProcessInfo.processInfo.thermalState
    return heat == .critical || (heat == .serious && closed() != false)
}
func console(_ uid: uid_t) -> Bool {
    var current: uid_t = 0
    return uid != 0 && SCDynamicStoreCopyConsoleUser(nil, &current, nil) != nil && current == uid
}

final class Session: NSObject, LidProtocol {
    let id = UUID()
    let uid: uid_t
    init(_ uid: uid_t) { self.uid = uid }
    func request(_ raw: Int, reply: @escaping (Bool) -> Void) {
        queue.async { [self] in
            guard connections.contains(id), let action = LidAction(rawValue: raw) else { reply(false); return }
            if action != .release && action != .relinquish && (!console(uid) || hot()) {
                _ = lease.restore(id)
                reply(false)
                return
            }
            reply(lease.perform(action, id: id, now: now()))
        }
    }
}
final class Listener: NSObject, NSXPCListenerDelegate {
    let identity: LidService.Identity
    init(_ identity: LidService.Identity) { self.identity = identity }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection c: NSXPCConnection) -> Bool {
        guard console(c.effectiveUserIdentifier) else { return false }
        c.setCodeSigningRequirement(identity.requirement(LidService.app))
        let session = Session(c.effectiveUserIdentifier), id = session.id
        queue.sync { _ = connections.insert(id) }
        c.exportedInterface = NSXPCInterface(with: LidProtocol.self)
        c.exportedObject = session
        c.invalidationHandler = {
            queue.async {
                connections.remove(id)
                _ = lease.restore(id)
            }
        }
        c.interruptionHandler = { [weak c] in c?.invalidate() }
        c.resume()
        return true
    }
}

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--guard" {
    let sha = CommandLine.arguments[2]
    guard sha.range(of: "^[0-9a-fA-F]{64}$", options: .regularExpression) != nil else { exit(2) }
    runPipeGuard(helperPath: "/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset", expectedSHA256: sha)
}

guard geteuid() == 0, let identity = LidService.identity(for: LidService.name) else { exit(1) }
let delegate = Listener(identity)
let listener = NSXPCListener(machServiceName: LidService.name)
listener.delegate = delegate
listener.resume()
let timer = DispatchSource.makeTimerSource(queue: queue)
timer.schedule(deadline: .now() + 10, repeating: 10)
timer.setEventHandler {
    lease.expire(now())
    if let owner = lease.owner, (!connections.contains(owner) || hot()) { _ = lease.restore(owner) }
    if connections.isEmpty && lease.owner == nil { exit(0) }
}
timer.resume()
signal(SIGTERM, SIG_IGN)
let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: queue)
termination.setEventHandler {
    if let owner = lease.owner { _ = lease.restore(owner) }
    exit(0)
}
termination.resume()
dispatchMain()
