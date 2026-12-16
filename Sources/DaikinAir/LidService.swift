import Foundation
import Security
import CryptoKit

@objc(SkylightLidProtocol) protocol LidProtocol {
    func request(_ action: Int, reply: @escaping (Bool) -> Void)
}

enum LidAction: Int { case acquire, heartbeat, release, relinquish, display }

enum LidService {
    static let name = "local.daikin.air.ha-menu.lid"
    static let app = "local.daikin.air.ha-menu"
    struct Identity {
        let team: String
        let fingerprint: String

        func requirement(_ identifier: String) -> String {
            let common = "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(team)\" and !(entitlement[\"com.apple.security.get-task-allow\"] exists)"
            #if SKYLIGHT_LOCAL_DEVELOPMENT
            // The requirement language uses SHA-1 for an exact certificate reference.
            // This is additional to Apple's trust chain, type, team and identifier checks.
            return common + " and certificate leaf[field.1.2.840.113635.100.6.1.12] exists and certificate leaf = H\"\(fingerprint)\""
            #else
            return common + " and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"
            #endif
        }
    }
    static func identity(for identifier: String) -> Identity? {
        var code: SecCode?, info: CFDictionary?, rule: SecRequirement?
        var object: SecStaticCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &object) == errSecSuccess, let object,
              SecCodeCopySigningInformation(object, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dictionary = info as? [String:Any],
              let team = dictionary[kSecCodeInfoTeamIdentifier as String] as? String,
              team.range(of: "^[A-Z0-9]{10}$", options: .regularExpression) != nil,
              let leaf = (dictionary[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first else { return nil }
        let hash = Insecure.SHA1.hash(data: SecCertificateCopyData(leaf) as Data)
        let identity = Identity(team: team, fingerprint: hash.map { String(format: "%02x", $0) }.joined())
        guard SecRequirementCreateWithString(identity.requirement(identifier) as CFString, [], &rule) == errSecSuccess,
              let rule, SecCodeCheckValidity(code, [], rule) == errSecSuccess else { return nil }
        return identity
    }
    static func disabled(_ output: String) -> Bool? {
        for line in output.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            guard parts.count == 2, parts[0] == "SleepDisabled" else { continue }
            return parts[1] == "1" ? true : parts[1] == "0" ? false : nil
        }
        return nil
    }
}

// Serial access only. No client can restore another connection's setting.
struct LidLease {
    var owner: UUID?
    var lastBeat = 0.0
    var read: () -> Bool?
    var write: (Bool) -> Bool
    var display: () -> Bool

    mutating func perform(_ action: LidAction, id: UUID, now: Double) -> Bool {
        if action == .acquire {
            guard owner == nil, read() == false else { return false }
            owner = id
            lastBeat = now
            guard write(true), read() == true else {
                _ = restore(id)
                return false
            }
            return true
        }
        guard owner == id else { return false }
        switch action {
        case .release: return restore(id)
        case .relinquish:
            owner = nil
            return true
        case .heartbeat, .display:
            guard now - lastBeat < 120, let state = read() else {
                _ = restore(id)
                return false
            }
            guard state else { owner = nil; return false }
            if action == .display { return display() }
            lastBeat = now
            return true
        default: return false
        }
    }

    mutating func expire(_ now: Double) {
        if let owner, now - lastBeat >= 120 { _ = restore(owner) }
    }

    mutating func restore(_ id: UUID) -> Bool {
        guard owner == id else { return false }
        for _ in 0..<3 {
            if read() == false { owner = nil; return true }
            if write(false) { owner = nil; return true }
        }
        return false
    }
}
