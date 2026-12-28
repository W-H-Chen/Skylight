import AppKit
import IOKit.pwr_mgt

/// Never publish assertion descriptions (which can contain media titles, URLs or paths).
struct SleepRequest: Equatable, Identifiable, Sendable {
    struct Effects: OptionSet, Sendable {
        let rawValue: UInt8
        static let sleep = Self(rawValue: 1)
        static let idle = Self(rawValue: 2)
        static let display = Self(rawValue: 4)
        static let video = Self(rawValue: 8)

        var priority: Int {
            (contains(.sleep) ? 4 : 0) + (contains(.display) ? 2 : 0) + (contains(.idle) ? 1 : 0)
        }

        var label: String {
            var items = [String]()
            if contains(.sleep) { items.append(L10n.t("防休眠", "System awake")) }
            else if contains(.idle) { items.append(L10n.t("防空闲休眠", "Idle awake")) }
            if contains(.display) { items.append(L10n.t("防熄屏", "Display on")) }
            if contains(.video) { items.append(L10n.t("疑似视频", "Possible video")) }
            return items.joined(separator: " · ")
        }
    }

    let id: pid_t
    let process: String
    let effects: Effects

    static func readAssertions() -> [NSNumber:[[String:Any]]]? {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess else { return nil }
        return result?.takeRetainedValue() as? [NSNumber:[[String:Any]]]
    }

    static func isVideo(_ entry: [String:Any], type: String) -> Bool {
        let name = [entry["AssertName"] as? String ?? "", entry["HumanReadableReason"] as? String ?? ""]
            .filter { !$0.isEmpty }.joined(separator: " ")
        return AwakeManager.PlaybackIdle.isVideo(type: type, name: name,
            process: entry["Process Name"] as? String ?? "",
            framework: entry["FrameworkBundleID"] as? String ?? "")
    }

    static func parse(_ rows: [NSNumber:[[String:Any]]], ownPID: pid_t) -> [Self] {
        var result = [Self]()
        for (pid, entries) in rows where pid.int32Value > 0 && pid.int32Value != ownPID {
            var effects: Effects = []
            var process = ""
            for entry in entries {
                guard (entry["AssertLevel"] as? NSNumber)?.intValue != 0,
                      let type = (entry["AssertionTrueType"] ?? entry["AssertType"]) as? String else { continue }
                let name = entry["Process Name"] as? String ?? ""
                // powerd's "while display is on" is a consequence, not a separate app.
                if name == "powerd" && (entry["AssertName"] as? String)?.contains("while display is on") == true { continue }
                switch type {
                case "PreventSystemSleep": effects.insert(.sleep)
                case "PreventUserIdleSystemSleep", "NoIdleSleepAssertion": effects.insert(.idle)
                case "PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion":
                    effects.insert(.display)
                    if isVideo(entry, type: type) { effects.insert(.video) }
                default: continue
                }
                if !name.isEmpty { process = name }
            }
            guard !effects.isEmpty else { continue }
            result.append(Self(id: pid.int32Value, process: process, effects: effects))
        }
        return result.sorted {
            let a = $0.effects.priority, b = $1.effects.priority
            return a == b ? $0.id < $1.id : a > b
        }
    }

    static func sample() -> SleepSample {
        let raw = readAssertions()
        let own = raw.flatMap { AwakeRequests.parse($0, pid: getpid()) }
        let rows = raw.map { parse($0, ownPID: getpid()) }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return SleepSample(requests: rows, disabled: nil, own: own) }
        defer { IOObjectRelease(service) }
        let disabled = IORegistryEntryCreateCFProperty(service, "SleepDisabled" as CFString,
                                                       kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
        return SleepSample(requests: rows, disabled: disabled, own: own)
    }
}

@MainActor
struct SleepApp: Identifiable {
    let request: SleepRequest
    nonisolated var id: pid_t { request.id }
    let name: String
    let icon: NSImage?

    init(_ request: SleepRequest) {
        self.request = request
        let running = NSRunningApplication(processIdentifier: request.id)
        // Some privileged helpers use the host bundle ID as the process name (e.g. AlDente).
        let host = request.process.contains(".") && !request.process.contains("/")
            ? NSRunningApplication.runningApplications(withBundleIdentifier: request.process).first : nil
        let label = host?.localizedName ?? running?.localizedName ?? request.process
        let clean = label.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        name = clean.isEmpty ? "PID \(request.id)" : String(String.UnicodeScalarView(clean).prefix(80))
        icon = host?.icon ?? running?.icon
    }
}

/// Verify only this process's named assertions with an active level. A success
/// receipt means the system reported a request, not that it cannot go to sleep.
struct AwakeRequests: OptionSet, Equatable, Sendable {
    let rawValue: UInt8
    static let system = Self(rawValue: 1)
    static let display = Self(rawValue: 2)
    static let systemName = "Skylight Awake (Prevent System Idle Sleep)"
    static let displayName = "Skylight Awake (Prevent Display Sleep & Screen Lock)"

    static func parse(_ rows: [NSNumber:[[String:Any]]], pid: pid_t) -> Self? {
        guard !rows.isEmpty else { return nil } // A blank system-wide read is inconclusive.
        var active = Self()
        for item in rows[NSNumber(value: pid)] ?? [] {
            guard let name = item["AssertName"] as? String,
                  name == systemName || name == displayName else { continue }
            guard let level = (item["AssertLevel"] as? NSNumber)?.intValue,
                  let type = (item["AssertionTrueType"] ?? item["AssertType"]) as? String else { return nil }
            if level == 0 { continue }
            if name == systemName && ["PreventUserIdleSystemSleep","NoIdleSleepAssertion"].contains(type) {
                active.insert(.system)
            } else if name == displayName && ["PreventUserIdleDisplaySleep","NoDisplaySleepAssertion"].contains(type) {
                active.insert(.display)
            } else { return nil }
        }
        return active
    }

    enum Recovery: Equatable { case acquire, replaceInactive, skip }

    /// A missing process-list entry is never enough to release an assertion.
    /// If a direct lookup still returns a record, require an inactive level,
    /// the correct process, ID and the exact purpose before replacing it.
    static func recovery(id: UInt32, name: String, owner: pid_t, properties: [String:Any]?) -> Recovery {
        guard id != 0, let properties else { return .acquire }
        guard properties["AssertName"] as? String == name,
              (properties["AssertPID"] as? NSNumber)?.int32Value == owner,
              (properties["AssertionId"] as? NSNumber)?.uint32Value == id,
              (properties["AssertLevel"] as? NSNumber)?.intValue == 0 else { return .skip }
        return .replaceInactive
    }
}

struct SleepSample: Sendable {
    let requests: [SleepRequest]?
    let disabled: Bool?
    let own: AwakeRequests?
}

struct AwakeCheck: Equatable {
    let own: AwakeRequests?
    let disabled: Bool?
    let date: Date
    let lowPower: Bool
}

/// Require two reliable, consecutive observations of the same missing bit.
/// A failed read, a changed goal, sleep or a safety veto clears the streak.
struct RepairPolicy: Equatable {
    private(set) var previous = AwakeRequests()
    private(set) var attempts = 0
    static let maximum = 2

    mutating func resetStreak() { previous = [] }
    mutating func record(required: AwakeRequests, observed: AwakeRequests?) -> AwakeRequests {
        guard attempts < Self.maximum, let observed else { resetStreak(); return [] }
        let missing = required.subtracting(observed)
        let repeated = missing.intersection(previous)
        previous = repeated.isEmpty ? missing : []
        return repeated
    }
    mutating func attempted() { attempts += 1; resetStreak() }
}

/// One shared sampler for both windows. With the optional guard, check only our
/// requests when hidden. History and icon resolution never run on that timer.
@MainActor
final class SleepDiagnostics: ObservableObject {
    @Published private(set) var apps: [SleepApp] = []
    @Published private(set) var unavailable = false
    @Published private(set) var sampled = false
    @Published private(set) var check: AwakeCheck?
    @Published private(set) var guarding = false
    @Published private(set) var repairCount = 0
    let history = SleepHistory()
    @Published private(set) var missing = AwakeRequests()
    private var repair = RepairPolicy()
    private var visible = Set<UUID>()
    private var worker: Task<Void, Never>?
    private var lastSample = -100.0
    private var previous: [SleepRequest]?
    private var required = AwakeRequests()
    private var sleeping = false
    private var awakeRevision = 0
    var read = { @Sendable in SleepRequest.sample() }
    var readOwn = { @Sendable in SleepRequest.readAssertions().flatMap { AwakeRequests.parse($0, pid: getpid()) } }
    var onGlobalState: ((Bool) -> Void)?
    var onRepair: ((AwakeRequests) -> Bool)?
    var revision = 0

    func setGuarding(_ value: Bool) {
        guard value != guarding, !value || (!required.isEmpty && repairCount < RepairPolicy.maximum) else { return }
        guarding = value
        repair.resetStreak()
        schedule()
    }

    func expect(_ value: AwakeRequests, force: Bool = false) {
        guard value != required || force else { return }
        required = value
        if !missing.isEmpty { missing = [] }
        awakeRevision += 1
        check = nil
        repair.resetStreak()
        if required.isEmpty {
            if guarding { guarding = false }
            repair = RepairPolicy()
            if repairCount != 0 { repairCount = 0 }
        }
        schedule()
    }

    func willSleep(hotspot: HotspotStatus = .off) {
        sleeping = true
        repair.resetStreak()
        worker?.cancel()
        worker = nil
        history.willSleep(awake: !required.isEmpty, hotspot: hotspot)
    }
    func didWake() {
        sleeping = false
        history.didWake()
        expect(required, force: true)
    }

    func show(_ owner: UUID, visible shown: Bool) {
        let wasHidden = visible.isEmpty
        if shown { visible.insert(owner) } else { visible.remove(owner) }
        guard visible.isEmpty != wasHidden else { return }
        history.show(!visible.isEmpty)
        schedule()
    }

    func refresh() {
        guard !visible.isEmpty else { return }
        history.refresh()
        guard ProcessInfo.processInfo.systemUptime - lastSample >= 2 else { return }
        schedule()
    }

    func shutdown() {
        worker?.cancel()
        worker = nil
        visible.removeAll()
        history.show(false)
        guarding = false
        sleeping = true
    }

    private var shouldRun: Bool {
        !sleeping && (!visible.isEmpty || (guarding && repairCount < RepairPolicy.maximum))
    }
    private func schedule() {
        worker?.cancel()
        worker = nil
        guard shouldRun else { return }
        worker = Task { [weak self] in
            while !Task.isCancelled, self?.shouldRun == true {
                guard let delay = self?.nextDelay else { return }
                if delay > 0 {
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                }
                guard !Task.isCancelled, let source = self?.read, let own = self?.readOwn else { return }
                let hidden = self?.visible.isEmpty == true
                self?.lastSample = ProcessInfo.processInfo.systemUptime
                let token = self?.revision
                let intent = self?.awakeRevision
                let snapshot = await Task.detached(priority: .utility) {
                    hidden ? SleepSample(requests: nil, disabled: nil, own: own()) : source()
                }.value
                guard !Task.isCancelled, self?.awakeRevision == intent else { return }
                if !hidden {
                    self?.apply(snapshot.requests)
                    let disabled = token == self?.revision ? snapshot.disabled : nil
                    if let disabled { self?.onGlobalState?(disabled) }
                    self?.check = AwakeCheck(own: snapshot.own, disabled: disabled, date: Date(),
                                             lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
                }
                self?.updateMissing(snapshot.own)
                self?.considerRepair(snapshot.own)
                do { try await Task.sleep(for: .seconds(hidden ? 30 : 10), tolerance: .seconds(hidden ? 3 : 1)) }
                catch { return }
            }
        }
    }

    private var nextDelay: Double { max(0, lastSample + 2 - ProcessInfo.processInfo.systemUptime) }

    private func updateMissing(_ observed: AwakeRequests?) {
        let absent = observed.map { required.subtracting($0) } ?? []
        if missing != absent { missing = absent }
    }

    func considerRepair(_ observed: AwakeRequests?) {
        guard guarding, !sleeping, !required.isEmpty else { return }
        let missing = repair.record(required: required, observed: observed)
        guard !missing.isEmpty, onRepair?(missing) == true else { return }
        repair.attempted()
        repairCount = repair.attempts
        if repairCount >= RepairPolicy.maximum { guarding = false }
        expect(required, force: true)
    }

    func apply(_ rows: [SleepRequest]?) {
        guard !sampled || previous != rows else { return }
        let existing = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
        apps = (rows ?? []).map { request in
            if let app = existing[request.id], app.request == request { return app }
            return SleepApp(request)
        }
        previous = rows
        if unavailable != (rows == nil) { unavailable = rows == nil }
        if !sampled { sampled = true }
    }

    #if SKYLIGHT_TEST
    func preview(_ value: AwakeCheck?) { check = value; updateMissing(value?.own) }
    #endif
}

enum SleepImpact: Equatable {
    case sleep, idle, display, lock, dim, lockAndDim

    static func evaluate(_ effects: SleepRequest.Effects, holdingDisplay: Bool,
                         videoLock: Bool, videoDim: Bool) -> [Self] {
        var notes = [Self]()
        if effects.contains(.sleep) { notes.append(.sleep) }
        else if effects.contains(.idle) { notes.append(.idle) }
        if effects.contains(.display) && !holdingDisplay { notes.append(.display) }
        if effects.contains(.video) {
            if videoLock && videoDim { notes.append(.lockAndDim) }
            else if videoLock { notes.append(.lock) }
            else if videoDim { notes.append(.dim) }
        }
        return notes
    }

    var text: String {
        switch self {
        case .sleep: return L10n.t("关闭常醒后，Mac 仍可能不休眠。", "Your Mac may stay awake after Awake stops.")
        case .idle: return L10n.t("关闭常醒后，空闲休眠仍可能延后。", "Idle sleep may still be delayed after Awake stops.")
        case .display: return L10n.t("系统自动熄屏及随后的锁屏可能延后。", "Automatic display sleep and the lock that follows may be delayed.")
        case .lock: return L10n.t("视频保护可能暂停定时锁屏。", "Video protection may pause the lock timer.")
        case .dim: return L10n.t("视频保护可能暂停内建屏调暗。", "Video protection may pause dimming.")
        case .lockAndDim: return L10n.t("视频保护可能暂停定时锁屏和调暗。", "Video protection may pause timed locking and dimming.")
        }
    }
}
