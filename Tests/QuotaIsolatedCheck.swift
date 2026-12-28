// Optional signed-out protocol check. Uses an empty temporary file-based
// Codex home with no inherited API keys. Never invoke a login/logout or a turn.
import Foundation

@main
struct QuotaIsolatedCheck {
    static func main() {
        do { try check() }
        catch {
            print("Signed-out probe unavailable:", error as? QuotaFailure ?? QuotaFailure.unavailable)
            exit(1)
        }
    }
    static func check() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Skylight-Empty-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }
        let home = try CodexHomes(support: root).location(UUID(), create: true)!
        let settings = "cli_auth_credentials_store = \"file\"\n[analytics]\nenabled = false\n"
        try Data(settings.utf8).write(to: home.appendingPathComponent("config.toml"))
        let arguments = CodexHomes.arguments.map { $0 == #"cli_auth_credentials_store="keyring""# ? #"cli_auth_credentials_store="file""# : $0 }
        precondition(arguments.contains(#"cli_auth_credentials_store="file""#))
        let binary = try QuotaClient.executable(for: .codex)
        let channel = try CodexChannel(binary, arguments: arguments, home: home)
        defer { channel.close() }
        try channel.initialize(cancelled: { false })
        for brief in [false, true] {
            do {
                _ = try channel.limits(brief: brief, cancelled: { false })
                preconditionFailure("Unexpected successful limits in isolated test")
            } catch QuotaFailure.signIn {
                print("PASS: empty home, sign-in required, short request:", brief)
            }
        }
    }
}
