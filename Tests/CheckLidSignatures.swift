import Foundation
import Security
import CryptoKit

@main struct CheckLidSignatures {
    static func fail(_ message: String) -> Never {
        print("FAIL: \(message)")
        exit(1)
    }
    static func load(_ path: String) -> (SecStaticCode, LidService.Identity) {
        var code: SecStaticCode?, info: CFDictionary?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess,
              let code else { fail("could not open code object at \(path)") }
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let attributes = info as? [String: Any],
              let certs = attributes[kSecCodeInfoCertificates as String] as? [SecCertificate],
              let leaf = certs.first,
              let team = attributes[kSecCodeInfoTeamIdentifier as String] as? String else {
            fail("missing signing certificate or team identifier at \(path)")
        }
        let hash = Insecure.SHA1.hash(data: SecCertificateCopyData(leaf) as Data)
        return (code, LidService.Identity(team: team,
                                          fingerprint: hash.map { String(format: "%02x", $0) }.joined()))
    }
    static func matches(_ code: SecStaticCode, _ text: String) -> Bool {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess,
              let requirement else { fail("invalid requirement string") }
        return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures), requirement) == errSecSuccess
    }
    static func main() {
        guard CommandLine.arguments.count >= 2 else { fail("usage: CheckLidSignatures <app-bundle-path>") }
        let path = CommandLine.arguments[1]
        let (app, a) = load(path)
        let (helper, h) = load(path + "/Contents/MacOS/SkylightLid")
        guard matches(app, h.requirement(LidService.app)),
              matches(helper, a.requirement(LidService.name)),
              !matches(helper, a.requirement(LidService.app)),
              !matches(app, h.requirement(LidService.name)) else {
            fail("XPC signing requirements")
        }
        print("PASS: both XPC peer requirements, both architectures, swapped identifiers rejected")
    }
}
