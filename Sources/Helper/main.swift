import Foundation
import IOKit
import SystemConfiguration

// Arguments are constants. No paths, commands or process IDs supplied by clients.
func pmset(_ args: [String]) -> String? {
    let proc = Process(), pipe = Pipe(), done = DispatchSemaphore(value: 0)
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    proc.arguments = args
    proc.environment = ["PATH": "/usr/bin:/bin"]
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    proc.terminationHandler = { _ in done.signal() }
    do { try proc.run() } catch { return nil }
    if done.wait(timeout: .now() + 3) != .success {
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
