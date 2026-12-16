import Foundation

@main struct GuardTests {
    static func main() {
        let a = UUID(), b = UUID()
        var state: Bool? = true
        var writes = [Bool]()
        var failures = 0
        var lease = LidLease(read: { state }, write: { value in
            writes.append(value)
            if failures > 0 { failures -= 1; return false }
            state = value
            return true
        }, display: { true })
        precondition(!lease.perform(.acquire, id: a, now: 0))
        state = nil
        precondition(!lease.perform(.acquire, id: a, now: 0) && writes.isEmpty)
        state = false
        precondition(lease.perform(.acquire, id: a, now: 0))
        for op: LidAction in [.release,.acquire,.display,.heartbeat,.relinquish] {
            precondition(!lease.perform(op, id: b, now: 1))
        }
        for t in stride(from: 30, through: 259200, by: 30) {
            precondition(lease.perform(.heartbeat, id: a, now: Double(t)))
            lease.expire(Double(t))
        }
        precondition(writes == [true])
        failures = 2
        lease.expire(259320)
        precondition(writes == [true,false,false,false] && lease.owner == nil)
        for _ in 0..<100 {
            precondition(lease.perform(.acquire, id: a, now: 0))
            precondition(lease.restore(a))
            precondition(!lease.restore(a))
        }
        precondition(lease.perform(.acquire, id: a, now: 0))
        state = false
        precondition(!lease.perform(.heartbeat, id: a, now: 30))
        state = true
        precondition(!lease.restore(a) && state == true)
        print("PASS: 72 simulated hours, timeout, retry, disconnect, external changes and owner isolation")
    }
}
