import Foundation
import Darwin

@main struct Bench {
    static func sample() -> (Double, Double) {
        var usage = rusage()
        precondition(getrusage(RUSAGE_SELF, &usage) == 0)
        let seconds = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
        let fraction = Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        return (seconds + fraction, Double(usage.ru_maxrss) / 1048576)
    }
    static func main() {
        var state = false
        var reads = 0
        var lease = LidLease(read: { reads += 1; return state }, write: { state = $0; return true }, display: { false })
        let id = UUID()
        precondition(lease.perform(.acquire, id: id, now: 0))
        let start = sample()
        for i in 1...100000 {
            let now = Double(i * 30)
            lease.expire(now - 20)
            lease.expire(now - 10)
            lease.expire(now)
            precondition(lease.perform(.heartbeat, id: id, now: now))
        }
        precondition(lease.restore(id))
        let end = sample()
        print(String(format: "100000 mock beats, %d reads, CPU %.4fs, max RSS %.2f -> %.2f MiB", reads, end.0 - start.0, start.1, end.1))
    }
}
