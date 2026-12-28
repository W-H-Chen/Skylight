import Foundation
import Darwin

/// Arm a one-shot signal only while the local task list is idle. An active
/// stream never drives a per-write callback. The fallback is a slow bounded read.
@MainActor
final class QuotaWake {
    private var sources: [DispatchSourceFileSystemObject] = []
    private var serial = 0
    var armed: Bool { !sources.isEmpty }

    func arm(directory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex"),
             signal: @escaping @MainActor () -> Void) {
        guard !armed else { return }
        serial &+= 1
        let current = serial
        // Opening with O_EVTONLY does not acquire SQLite locks or read data.
        let names = ["state_5.sqlite", "thread_history_1.sqlite"]
        var missing = false
        func observe(_ file: URL, folder: Bool = false) -> Bool {
            let fd = Darwin.open(file.path, O_EVTONLY | O_CLOEXEC | O_NOFOLLOW)
            guard fd >= 0 else { return false }
            var info = stat()
            guard fstat(fd, &info) == 0, info.st_uid == getuid(),
                  (info.st_mode & S_IFMT) == (folder ? S_IFDIR : S_IFREG) else { close(fd); return false }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd, eventMask: [.write, .extend, .rename, .delete, .revoke], queue: .main)
            source.setCancelHandler { close(fd) }
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.serial == current else { return }
                    self.stop()
                    signal()
                }
            }
            sources.append(source)
            source.resume()
            return true
        }
        for name in names {
            for suffix in ["", "-wal"] {
                if !observe(directory.appendingPathComponent(name + suffix)) { missing = true }
            }
        }
        if missing { _ = observe(directory, folder: true) }
    }

    func stop() {
        serial &+= 1
        sources.forEach { $0.cancel() }
        sources.removeAll()
    }
    deinit { MainActor.assumeIsolated { stop() } }
}
