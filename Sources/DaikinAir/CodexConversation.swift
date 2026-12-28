import AppKit
import Security

enum CodexConversation {
    static func link(for thread: String) -> URL? {
        // A thread ID can never introduce another route, query, or prompt.
        guard thread.utf8.count == 36, let id = UUID(uuidString: thread),
              id.uuidString.lowercased() == thread.lowercased() else { return nil }
        return URL(string: "codex://threads/" + id.uuidString.lowercased())
    }

    static func isOfficialApp(_ app: URL) -> Bool {
        let policy = #"anchor apple generic and identifier "com.openai.codex" and certificate leaf[subject.OU] = "2DC432GLL2" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"#
        var rule: SecRequirement?
        var code: SecStaticCode?
        guard app.isFileURL, app.pathExtension == "app",
              SecRequirementCreateWithString(policy as CFString, [], &rule) == errSecSuccess, let rule,
              SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        return SecStaticCodeCheckValidity(code, [], rule) == errSecSuccess
    }

    @MainActor static func officialApplication() async -> URL? {
        let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex")
        let roots = [URL(fileURLWithPath: "/Applications", isDirectory: true),
                     FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)]
        return await Task.detached(priority: .userInitiated) {
            let candidates = [registered].compactMap { $0 } + roots.flatMap { directory in
                ["ChatGPT.app", "Codex.app"].map { directory.appendingPathComponent($0) }
            }
            var seen = Set<URL>()
            return candidates.lazy.map { $0.resolvingSymlinksInPath() }
                .first { seen.insert($0).inserted && isOfficialApp($0) }
        }.value
    }

    @MainActor static func open(_ thread: String) async -> Bool {
        // Do not hand local conversation IDs to an arbitrary protocol handler.
        guard let url = link(for: thread), let app = await officialApplication(), !Task.isCancelled else { return false }
        let options = NSWorkspace.OpenConfiguration()
        options.addsToRecentItems = false
        options.activates = true
        do {
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: options)
            return true
        } catch { return false }
    }
}
