// Optional read-only metadata benchmark. Never request task names or messages.
import Foundation

@main
struct ActivityTiming {
    static func main() {
        var times = [Double]()
        var tasks = 0
        for _ in 0..<25 {
            let started = ProcessInfo.processInfo.systemUptime
            let sample = CodexActivityReader.read(details: false)
            guard case .ready(let items) = sample else {
                print("Local Codex metadata unavailable")
                return
            }
            times.append((ProcessInfo.processInfo.systemUptime - started) * 1000)
            precondition(items.allSatisfy { $0.title == nil && $0.progress == nil })
            tasks = items.count
        }
        print("local metadata samples", times.count, "current tasks", tasks, "median ms", times.sorted()[12],
              "p95 ms", times.sorted()[23], "max ms", times.max() ?? 0)
    }
}
