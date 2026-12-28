import Combine
import Foundation
import SystemConfiguration

/// A routing hint, not proof that an iPhone is the router. Never scan SSIDs or contact the Internet.
struct HotspotRoute: Equatable, Sendable {
    let interface: String
    let source: String
    let gateway: String

    init?(interface: String, addresses: [String], gateway: String) {
        guard ["172.20.10.1", "192.168.43.1", "192.168.137.1"].contains(gateway),
              Self.validInterface(interface) else { return nil }
        let prefix = gateway.dropLast()
        guard let local = addresses.first(where: { address in
            guard address.hasPrefix(prefix),
                  let host = UInt8(address.dropFirst(prefix.count)), (2...254).contains(host) else { return false }
            return "\(prefix)\(host)" == address
        }) else { return nil }
        self.interface = interface
        self.source = local
        self.gateway = gateway
    }

    private static func validInterface(_ name: String) -> Bool {
        name.hasPrefix("en") && (3...7).contains(name.utf8.count)
            && name.utf8.dropFirst(2).allSatisfy { (48...57).contains($0) }
    }

    static let globalKey = "State:/Network/Global/IPv4"
    static func current() -> HotspotRoute? {
        guard let store = SCDynamicStoreCreate(nil, "Skylight.Hotspot" as CFString, nil, nil),
              let data = SCDynamicStoreCopyValue(store, globalKey as CFString) as? [String: Any],
              let gateway = data["Router"] as? String,
              let device = data["PrimaryInterface"] as? String, validInterface(device),
              let card = SCDynamicStoreCopyValue(store, "State:/Network/Interface/\(device)/IPv4" as CFString) as? [String: Any],
              let addresses = card["Addresses"] as? [String] else { return nil }
        return Self(interface: device, addresses: addresses, gateway: gateway)
    }

    enum Reply: Equatable, Sendable {
        case received, silent, failed
        init(status: Int32) {
            switch status {
            case 0: self = .received
            case 2: self = .silent
            default: self = .failed
            }
        }
    }

    var pingArguments: [String] {
        ["-n", "-c", "1", "-W", "1000", "-t", "2", "-b", interface, "-m", "1", "-S", source, gateway]
    }

    func ping() -> Reply {
        #if SKYLIGHT_TEST
        return .failed
        #else
        let result = AwakeCommandRunner.run("/sbin/ping", pingArguments, timeout: 4, limit: 8192)
        return Reply(status: result.status)
        #endif
    }
}

enum HotspotStatus: Equatable, Sendable {
    case off, checking, notDetected, lost(Date), reply(HotspotRoute.Reply, Date)

    var warning: Bool {
        switch self {
        case .lost, .reply(.silent, _), .reply(.failed, _): return true
        default: return false
        }
    }
    var label: String {
        switch self {
        case .off: return L10n.t("热点保活未运行", "Hotspot check off")
        case .checking: return L10n.t("正在检查热点…", "Checking hotspot…")
        case .notDetected: return L10n.t("未识别到常见热点", "No known hotspot detected")
        case .lost(let date): return L10n.t("已检测不到原热点", "Hotspot route lost") + " · " + date.shortClock
        case let .reply(reply, date):
            let message: String
            switch reply {
            case .received: message = L10n.t("热点网关已响应", "Hotspot gateway replied")
            case .silent: message = L10n.t("热点网关无响应", "No gateway reply")
            case .failed: message = L10n.t("热点探测未完成", "Hotspot check failed")
            }
            return message + " · " + date.shortClock
        }
    }
}

extension Date {
    var shortClock: String { formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute().second()) }
}

@MainActor
final class HotspotMonitor: ObservableObject {
    @Published private(set) var status: HotspotStatus = .off
    private(set) var enabled = false
    private var revision = 0
    private var route: HotspotRoute?
    private var store: SCDynamicStore?
    private var observer: AnyCancellable?
    private var scheduled: Task<Void, Never>?
    private var inFlight = false
    private var pending = false
    private var retryUsed = false
    private var lastAttempt = -100.0
    private var nextAttempt = 0.0
    private var latest: HotspotStatus = .off
    private(set) var lastResponse: Date?
    private(set) var lastFailure: Date?
    private var lastChange = -100.0
    private nonisolated static let changed = Notification.Name("Skylight.hotspotRouteChanged")
    var current = { @Sendable in HotspotRoute.current() }
    var probe = { @Sendable (route: HotspotRoute) in route.ping() }
    var now = { ProcessInfo.processInfo.systemUptime }

    func setEnabled(_ value: Bool) {
        guard enabled != value else { return }
        enabled = value
        revision += 1
        scheduled?.cancel()
        scheduled = nil
        pending = false
        route = nil
        retryUsed = false
        lastResponse = nil
        lastFailure = nil
        latest = .off
        nextAttempt = 0
        if value {
            observe()
            status = .checking
            check()
        } else {
            if let store { SCDynamicStoreSetDispatchQueue(store, nil) }
            store = nil
            observer = nil
            status = .off
        }
    }

    private func observe() {
        #if !SKYLIGHT_TEST
        guard let listener = SCDynamicStoreCreate(nil, "Skylight.Hotspot" as CFString, { _, _, _ in
            NotificationCenter.default.post(name: HotspotMonitor.changed, object: nil)
        }, nil),
        SCDynamicStoreSetNotificationKeys(listener, [HotspotRoute.globalKey] as CFArray,
                                          ["State:/Network/Interface/en[0-9]+/IPv4"] as CFArray),
        SCDynamicStoreSetDispatchQueue(listener, .main) else { return }
        store = listener
        observer = NotificationCenter.default.publisher(for: Self.changed)
            .sink { [weak self] _ in self?.pathChanged() }
        #endif
    }

    // Coalesce route notifications. The throttle also applies when toggling rapidly.
    func pathChanged() {
        guard enabled else { return }
        revision += 1
        if status != .checking { status = .checking }
        schedule(after: max(1, 3 - (now() - lastChange)))
    }

    private func schedule(after seconds: Double) {
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds), tolerance: .seconds(min(seconds / 10, 5))) }
            catch { return }
            self?.check()
        }
    }

    func check() {
        guard enabled else { return }
        guard !inFlight else { pending = true; return }
        inFlight = true
        lastChange = now()
        let token = revision
        let read = current
        Task { [weak self] in
            let path = await Task.detached(priority: .utility, operation: read).value
            guard let self, self.enabled, self.revision == token else { self?.finish(); return }
            guard let path else {
                if self.route != nil {
                    let now = Date()
                    self.lastFailure = now
                    self.latest = .lost(now)
                } else if self.lastFailure == nil {
                    self.latest = .notDetected
                }
                if self.status != self.latest { self.status = self.latest }
                self.route = nil
                self.retryUsed = false
                self.finish()
                if self.store == nil { self.schedule(after: 60) }
                return
            }
            let changed = path != self.route
            if changed && self.route != nil {
                self.lastResponse = nil
                self.lastFailure = nil
            }
            self.route = path
            if changed {
                self.retryUsed = false
                self.latest = .checking
                self.nextAttempt = 0
            }
            // Unrelated interface notifications must not turn one probe per
            // minute into one probe per notification on an unchanged route.
            let wait = max(self.lastAttempt + 5, self.nextAttempt) - self.now()
            if wait > 0 {
                if self.status != self.latest { self.status = self.latest }
                self.finish()
                self.schedule(after: wait)
                return
            }
            self.lastAttempt = self.now()
            let probe = self.probe
            let (answer, after) = await Task.detached(priority: .utility) { (probe(path), read()) }.value
            defer { self.finish() }
            guard self.enabled, self.revision == token else { return }
            guard path == after else { self.pathChanged(); return }
            let date = Date()
            if answer == .received { self.lastResponse = date }
            else { self.lastFailure = date }
            self.latest = .reply(answer, date)
            self.status = self.latest
            self.retryUsed = answer == .silent && !self.retryUsed
            let delay: TimeInterval = self.retryUsed ? 6 : 60
            self.nextAttempt = self.now() + delay
            self.schedule(after: delay)
        }
    }

    private func finish() {
        inFlight = false
        if pending {
            pending = false
            if enabled { schedule(after: 1) }
        }
    }
    #if SKYLIGHT_TEST
    func preview(_ value: HotspotStatus) {
        status = value
        if case .reply(.received, let date) = value { lastResponse = date }
    }
    #endif
}
