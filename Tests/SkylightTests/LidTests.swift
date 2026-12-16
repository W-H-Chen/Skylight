import Foundation
import ServiceManagement

@MainActor func testLid() {
    let suite = "Skylight.Test." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    let manager = AwakeManager(defaults: prefs)
    manager.selectTimer(.hour1)
    manager.editingBattery = true
    manager.selectTimer(.min15)
    manager.editing.closedLidEnabled = false
    manager.editingBattery = false
    manager.toggleLidTimer()
    manager.receiveLidSample(true)
    precondition(!manager.isActive && manager.stopOnClose && manager.editing.closedLidEnabled)
    precondition(!AwakeManager(defaults: prefs).stopOnClose)
    manager.setActive(true)
    manager.receivePower("Battery Power")
    precondition(manager.stopOnClose && manager.remainingSeconds == nil && !manager.editing.closedLidEnabled)
    manager.receiveLidSample(nil)
    manager.receiveLidSample(false)
    precondition(manager.isActive)
    manager.toggleLidTimer()
    precondition(!manager.stopOnClose && manager.remainingSeconds == 900)
    manager.receivePower("AC Power")
    precondition(manager.editing.closedLidEnabled && manager.remainingSeconds == 3600)
    manager.toggleLidTimer()
    manager.receiveLidSample(true)
    manager.receiveLidSample(false)
    precondition(!manager.isActive && !manager.stopOnClose && manager.remainingSeconds == 3600)
    for preset in AwakeTimerPreset.allCases {
        manager.toggleLidTimer()
        manager.selectTimer(preset)
        precondition(!manager.stopOnClose && manager.editing.timerPreset == preset)
        manager.setActive(true)
        manager.toggleLidTimer()
        manager.setActive(false)
        precondition(!manager.stopOnClose && manager.editing.closedLidEnabled)
    }
    manager.editingBattery = true
    precondition(manager.editing.timerPreset == .min15 && !manager.editing.closedLidEnabled)
    // Editing inactive profile timer must NOT cancel active stopOnClose
    manager.editingBattery = false
    manager.setActive(true)
    manager.toggleLidTimer()
    precondition(manager.stopOnClose)
    manager.editingBattery = true
    manager.selectTimer(.hour2)
    precondition(manager.stopOnClose && manager.editing.timerPreset == .hour2)
    manager.editingBattery = false
    manager.setActive(false)
    // Preselected stopOnClose keeps remainingSeconds == nil across inactive power switch
    manager.toggleLidTimer()
    manager.receivePower("Battery Power")
    precondition(manager.stopOnClose && manager.remainingSeconds == nil)
    manager.receivePower("AC Power")
    manager.toggleLidTimer()
    for bit in 0...3 {
        precondition(AwakeManager.isCloseEvent(0xe0034100, bits: bit) == (bit & 1 != 0))
        precondition(!AwakeManager.isCloseEvent(0xe0034110, bits: bit))
        precondition(AwakeManager.clamshellEventState(0xe0034100, bits: bit) == (bit & 1 != 0))
        precondition(AwakeManager.clamshellEventState(0xe0034110, bits: bit) == nil)
    }
    print("PASS: preselection, real switch bit, rapid reopen, cancellation, power profiles, manual stops, all timers")

    for status: SMAppService.Status in [.notRegistered, .requiresApproval, .enabled, .notFound] {
        precondition(LidAuthorization.resolve(legacy: true, signed: true, status: status) == .legacy)
        precondition(LidAuthorization.resolve(legacy: true, signed: false, status: status, helperReady: true) == .legacy)
        precondition(LidAuthorization.resolve(legacy: false, signed: false, status: status, helperReady: false) == .missing)
        precondition(LidAuthorization.resolve(legacy: false, signed: false, status: status, helperReady: true) == .authorized)
        let expected: LidAuthorization = status == .enabled ? .authorized : status == .requiresApproval ? .pending : .missing
        precondition(LidAuthorization.resolve(legacy: false, signed: true, status: status) == expected)
    }
    // Validate unsigned restricted-helper install script generation & username injection rejection
    precondition(AwakeManager.restrictedInstallScript(sourcePath: "/Applications/Skylight.app/Contents/Resources/skylight-pmset", username: "bad user") == nil)
    precondition(AwakeManager.restrictedInstallScript(sourcePath: "/Applications/Skylight.app/Contents/Resources/skylight-pmset", username: "a;rm -rf /") == nil)
    let installScript = AwakeManager.restrictedInstallScript(sourcePath: "/Applications/Skylight.app/Contents/Resources/skylight-pmset", username: "whchen")!
    precondition(installScript.contains("/usr/sbin/visudo -cf") && installScript.contains("0440") && installScript.contains(LidAuthorization.restrictedHelperPath))
    typealias Auth = LidAuthorization
    precondition(Auth.change(remove: false, status: .notRegistered) == .register)
    precondition(Auth.change(remove: false, status: .requiresApproval) == .settings)
    precondition(Auth.change(remove: false, status: .enabled) == .none)
    precondition(Auth.change(remove: true, status: .enabled) == .unregister)
    precondition(Auth.change(remove: true, status: .requiresApproval) == .unregister)
    precondition(Auth.change(remove: true, status: .notRegistered) == .none)
    var old = true
    var cleans = 0
    func prepare(_ restored: Bool, _ disabled: Bool?, _ cancel: Bool = false, _ residue: Bool = false) -> String? {
        Auth.prepare(restore: { restored }, legacy: { old }, read: { disabled }, clean: {
            cleans += 1
            if cancel { return "cancel" }
            old = residue
            return nil
        }, failure: "blocked")
    }
    precondition(prepare(false, false) == "blocked")
    precondition(prepare(true, nil) == "blocked")
    precondition(prepare(true, true) == "blocked" && cleans == 0)
    precondition(prepare(true, false, true) == "cancel" && old)
    precondition(prepare(true, false, false, true) == "blocked")
    precondition(prepare(true, false) == nil && !old)
    precondition(prepare(true, false) == nil && cleans == 3)
    print("PASS: simulated migration refusal, cancellation, residue, cleanup, relaunch and revocation decisions")
    precondition(LidAuthorization.identity == nil)
    var rule: SecRequirement?
    for id in [LidService.name, LidService.app] {
        precondition(SecRequirementCreateWithString(LidService.Identity(team: "ABCDEFGHIJ", fingerprint: String(repeating: "a", count: 40)).requirement(id) as CFString, [], &rule) == errSecSuccess)
    }
    print("PASS: simulated authorization states, legacy precedence, signing requirements and ad-hoc rejection")
}
