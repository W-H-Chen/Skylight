import Foundation

// Anonymous in-process XPC. No bootstrap registration, elevated operation or real pmset.
private final class FakeService: NSObject, NSXPCListenerDelegate, LidProtocol {
    let queue = DispatchQueue(label: "test.lid")
    let restored = DispatchSemaphore(value: 0)
    let owner = UUID()
    var disabled = false
    lazy var lease = LidLease(read: { [unowned self] in disabled },
                              write: { [unowned self] in disabled = $0; return true },
                              display: { false })
    func request(_ raw: Int, reply: @escaping (Bool) -> Void) {
        queue.async { [self] in
            guard let action = LidAction(rawValue: raw) else { reply(false); return }
            reply(lease.perform(action, id: owner, now: ProcessInfo.processInfo.systemUptime))
        }
    }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: LidProtocol.self)
        connection.exportedObject = self
        connection.invalidationHandler = { [self] in
            queue.async { [self] in
                if lease.restore(owner) && !disabled { restored.signal() }
            }
        }
        connection.resume()
        return true
    }
}

@main struct LidTransportTests {
    static func main() {
        let server = FakeService()
        let listener = NSXPCListener.anonymous()
        listener.delegate = server
        listener.resume()
        let c = NSXPCConnection(listenerEndpoint: listener.endpoint)
        c.remoteObjectInterface = NSXPCInterface(with: LidProtocol.self)
        c.resume()
        let proxy = c.remoteObjectProxyWithErrorHandler { _ in exit(2) } as! LidProtocol
        for action in [-1, LidAction.acquire.rawValue, LidAction.heartbeat.rawValue] {
            let done = DispatchSemaphore(value: 0)
            proxy.request(action) { ok in
                precondition(ok == (action >= 0))
                done.signal()
            }
            guard done.wait(timeout: .now() + 3) == .success else { exit(3) }
        }
        c.invalidate()
        guard server.restored.wait(timeout: .now() + 3) == .success else { exit(4) }
        listener.invalidate()
        print("PASS: anonymous XPC rejects unknown action, acquires, heartbeats, restores on disconnect")
    }
}
