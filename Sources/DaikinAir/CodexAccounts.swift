import AppKit
import Darwin

/// Additional accounts live in Codex-owned keyring slots, namespaced by the
/// canonical CODEX_HOME. No token is read, copied or imported by Skylight.
struct CodexHomes: Sendable {
    var support: URL = .applicationSupportDirectory

    static let arguments = ["-c", #"cli_auth_credentials_store="keyring""#, "-c", "analytics.enabled=false",
                            "app-server", "--listen", "stdio://"]

    private func checkDirectory(_ url: URL, privateMode: Bool, create: Bool) throws -> Bool {
        var info = stat()
        if lstat(url.path, &info) != 0 {
            guard errno == ENOENT else { throw QuotaFailure.profileStorage }
            guard create else { return false }
            guard mkdir(url.path, 0o700) == 0 || errno == EEXIST,
                  lstat(url.path, &info) == 0 else { throw QuotaFailure.profileStorage }
        }
        guard info.st_uid == getuid(), info.st_mode & S_IFMT == S_IFDIR,
              info.st_mode & (privateMode ? 0o077 : 0o022) == 0 else { throw QuotaFailure.profileStorage }
        return true
    }

    func location(_ id: UUID, create: Bool = false) throws -> URL? {
        let base = support.appendingPathComponent("Skylight", isDirectory: true)
        let root = base.appendingPathComponent("CodexProfiles", isDirectory: true)
        let directory = root.appendingPathComponent(id.uuidString, isDirectory: true)
        guard try checkDirectory(base, privateMode: false, create: create),
              try checkDirectory(root, privateMode: true, create: create),
              try checkDirectory(directory, privateMode: true, create: create) else { return nil }
        // Do not follow a user-replaced config or file-store symlink.
        for name in ["config.toml", "auth.json"] {
            var item = stat()
            if lstat(directory.appendingPathComponent(name).path, &item) == 0 {
                guard item.st_uid == getuid(), item.st_mode & S_IFMT == S_IFREG, item.st_nlink == 1,
                      item.st_mode & 0o022 == 0 else { throw QuotaFailure.profileStorage }
            } else if errno != ENOENT { throw QuotaFailure.profileStorage }
        }
        return directory
    }

    // This operation is only called after an explicitly confirmed profile logout.
    func remove(_ id: UUID, expected: URL) throws {
        guard let home = try location(id), expected == home else { throw QuotaFailure.profileStorage }
        do { try FileManager.default.removeItem(at: home) }
        catch { throw QuotaFailure.profileStorage }
    }
}

enum CodexAccountAction: Equatable, Sendable { case signIn, remove }

enum CodexAccounts {
    // The official login server may try to cancel an existing callback listener
    // on conflict. Do this preflight without sending any traffic or listening.
    static func loginPortFree(_ port: UInt16 = 1455) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        var yes: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }

    static func loginURL(_ raw: String) -> URL? {
        guard raw.utf8.count < 16384, let url = URLComponents(string: raw),
              url.scheme == "https", ["auth.openai.com", "chatgpt.com"].contains(url.host?.lowercased()),
              url.user == nil, url.password == nil, url.port == nil || url.port == 443,
              let items = url.queryItems else { return nil }
        let redirects = items.filter { $0.name == "redirect_uri" }
        guard redirects.count == 1, let path = redirects[0].value,
              let destination = URLComponents(string: path), destination.scheme == "http",
              ["localhost", "127.0.0.1"].contains(destination.host),
              destination.user == nil, destination.password == nil, destination.path == "/auth/callback",
              let port = destination.port, (1024...65535).contains(port) else { return nil }
        return url.url
    }

    /// Always on the account worker. The sign-in action is the sole code path
    /// allowed to launch the system browser. Logout cannot target the default CLI.
    static func run(_ action: CodexAccountAction, id: UUID, cancelled: @escaping @Sendable () -> Bool) -> Result<Void, QuotaFailure> {
        do {
            let homes = CodexHomes()
            guard !cancelled() else { throw QuotaFailure.cancelled }
            if action == .remove, try homes.location(id) == nil {
                // A draft whose login was cancelled before creation has no state.
                return .success(())
            }
            let binary = try QuotaClient.executable(for: .codex)
            guard !cancelled() else { throw QuotaFailure.cancelled }
            guard let directory = try homes.location(id, create: action == .signIn) else {
                throw QuotaFailure.profileStorage
            }
            let channel = try CodexChannel(binary, arguments: CodexHomes.arguments, home: directory)
            defer { channel.close() }
            try channel.initialize(cancelled: cancelled)
            switch action {
            case .signIn:
                guard loginPortFree() else { throw QuotaFailure.loginBusy }
                try channel.login(cancelled: cancelled) { url in
                    DispatchQueue.main.sync { !cancelled() && NSWorkspace.shared.open(url) }
                }
            case .remove:
                try channel.logout(cancelled: cancelled)
                channel.close()
                try homes.remove(id, expected: directory)
            }
            return .success(())
        } catch let failure as QuotaFailure { return .failure(failure) }
        catch { return .failure(.unavailable) }
    }
}
