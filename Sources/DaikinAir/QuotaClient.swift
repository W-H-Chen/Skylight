import Foundation
import Security
import Darwin

/// CLI paths and arguments are fixed. Never invoke a shell, a project wrapper, or a
/// preferred executable from a user-edited string. Only signed vendor tools may run.
enum QuotaClient {
    static func agyBinary(_ candidate: URL) -> URL {
        // The Homebrew cask links bin/agy to a generated shell script. Never evaluate
        // wrapper text. Use the signed binary in the same versioned cask directory.
        let resolved = candidate.resolvingSymlinksInPath()
        let wrapper = resolved.deletingLastPathComponent()
        if resolved.lastPathComponent == "agy", wrapper.lastPathComponent == ".homebrew-command-wrappers",
           wrapper.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent == "antigravity-cli" {
            return wrapper.deletingLastPathComponent().appendingPathComponent("antigravity").resolvingSymlinksInPath()
        }
        return resolved
    }

    static func executable(for provider: QuotaProvider) throws -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var paths: [String]
        let team: String
        let identifier: String
        switch provider {
        case .codex:
            team = "2DC432GLL2"
            identifier = "codex"
            paths = ["/Applications", "\(home)/Applications"].flatMap { directory in
                ["ChatGPT", "Codex"].flatMap { name in
                    let base = "\(directory)/\(name).app/Contents/Resources/"
                    return [base + "codex-cli/CodexCLI.app/Contents/MacOS/codex", base + "codex"]
                }
            }
            for root in ["/opt/homebrew", "/usr/local"] {
                paths.append(root + "/bin/codex")
                for arch in ["arm64", "x64"] {
                    let triple = arch == "arm64" ? "aarch64" : "x86_64"
                    let prefix = root + "/lib/node_modules/@openai/codex/node_modules/@openai/codex-darwin-\(arch)/vendor/\(triple)-apple-darwin"
                    paths += [prefix + "/bin/codex", prefix + "/codex/codex"]
                }
            }
        case .antigravity:
            team = "EQHXZ8M8AV"
            identifier = "cli"
            paths = ["\(home)/.local/bin/agy", "\(home)/.agy/bin/agy", "/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
        default:
            team = "Y5PE65HELJ"
            identifier = "CodexBarCLI"
            paths = ["/Applications", "\(home)/Applications"].map { $0 + "/CodexBar.app/Contents/Helpers/CodexBarCLI" }
        }

        let requirement = "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\"" +
            " and identifier \"\(identifier)\" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"
        var rule: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &rule) == errSecSuccess, let rule else {
            throw QuotaFailure.untrustedTool
        }
        var found = false
        for path in paths where FileManager.default.isExecutableFile(atPath: path) {
            found = true
            let candidate = URL(fileURLWithPath: path)
            let url = provider == .antigravity ? agyBinary(candidate) : candidate.resolvingSymlinksInPath()
            var info = stat()
            guard stat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
                  info.st_uid == getuid() || info.st_uid == 0, info.st_mode & 0o022 == 0 else { continue }
            if provider == .antigravity && !["agy", "antigravity"].contains(url.lastPathComponent) { continue }
            var code: SecStaticCode?
            guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
                  SecStaticCodeCheckValidity(code, [], rule) == errSecSuccess else { continue }
            return url
        }
        throw found ? QuotaFailure.untrustedTool : QuotaFailure.missingTool
    }

    static func fetch(_ request: QuotaRequest, pool: CodexPool, cancelled: @Sendable () -> Bool) -> Result<QuotaSnapshot, QuotaFailure> {
        do {
            let provider = request.target.provider
            if provider == .codex {
                return .success(try pool.read(request, cancelled: cancelled))
            }
            let binary = try executable(for: provider)
            let data: Data
            switch provider {
            case .antigravity:
                let version = try QuotaProcess.run(binary, arguments: ["--version"], timeout: 5, cancelled: cancelled)
                guard supportsUsage(String(decoding: version, as: UTF8.self)) else { throw QuotaFailure.incompatible }
                data = try QuotaProcess.run(binary, arguments: ["usage", "--json"], timeout: 30, cancelled: cancelled)
            default:
                data = try QuotaProcess.run(binary, arguments: ["usage", "--provider", provider.rawValue,
                                                               "--json", "--json-only", "--no-color"], timeout: 30, cancelled: cancelled)
            }
            let now = Date()
            let object = try JSONSerialization.jsonObject(with: data)
            switch provider {
            case .antigravity:
                guard let root = object as? QuotaDecoder.Object else { throw QuotaFailure.invalidData }
                return .success(try QuotaDecoder.antigravity(root, now: now))
            default:
                return .success(try QuotaDecoder.codexBar(object, provider: provider, now: now))
            }
        } catch let problem as QuotaFailure { return .failure(problem) }
        catch { return .failure(.invalidData) }
    }

    static func supportsUsage(_ version: String) -> Bool {
        guard let range = version.range(of: #"\b[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,5}\b"#, options: .regularExpression)
                        ?? version.range(of: #"v[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,5}\b"#, options: .regularExpression)
        else { return false }
        let parts = version[range].drop(while: { $0 == "v" }).split(separator: ".").compactMap { Int($0) }
        return parts.count == 3 && !parts.lexicographicallyPrecedes([1, 5, 22])
    }
}
