import Foundation
import ServiceManagement

enum LidAuthorization: Equatable {
    case legacy, missing, pending, authorized
    static func resolve(legacy: Bool, signed: Bool, status: SMAppService.Status) -> Self {
        if legacy { return .legacy }
        guard signed else { return .missing }
        switch status {
        case .enabled: return .authorized
        case .requiresApproval: return .pending
        default: return .missing
        }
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
    static var legacyExists: Bool {
        ["/etc/sudoers.d/skylight-pmset", "/usr/local/libexec/skylight-pmset"].contains {
            var metadata = stat()
            if lstat($0, &metadata) == 0 { return true }
            return errno != ENOENT && errno != EACCES && errno != ENOTDIR
        }
    }
}

// All calls run on SleepOverride's serial queue, never the main thread.
final class LidClient: @unchecked Sendable {
    private var connection: NSXPCConnection?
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
    func set(_ enabled: Bool) -> Bool {
        if !enabled {
            defer { disconnect() }
            return send(.release)
        }
        guard connection == nil, let identity = LidAuthorization.identity,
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
    func disown() { _ = send(.relinquish); disconnect() }
    func heartbeat() -> Bool { send(.heartbeat) }
    func display() -> Bool { send(.display) }
}
