import SwiftUI
import AppKit
import QuartzCore
import Charts
import Foundation
import CoreFoundation
import ServiceManagement

import Combine

var titles: [String] {
    ["CO₂", "PM2.5", "PM10", L10n.t("温度", "Temp"), L10n.t("湿度", "Humidity"), "TVOC"]
}
let ids = ["co2", "pm25", "pm10", "temperature", "humidity", "tvoc"]
let units = ["ppm", "µg/m³", "µg/m³", "°C", "%", "ppb"]
let refreshPresets = [5, 30, 60, 120, 300, 600, 1800, 3600, 7200]
let customRefreshTag = -1

func refreshPresetLabel(_ seconds: Int) -> String {
    switch seconds {
    case 5: return "5s"
    case 30: return "30s"
    case 60: return L10n.t("1分钟", "1m")
    case 120: return L10n.t("2分钟", "2m")
    case 300: return L10n.t("5分钟", "5m")
    case 600: return L10n.t("10分钟", "10m")
    case 1800: return L10n.t("30分钟", "30m")
    case 3600: return L10n.t("1小时", "1h")
    case 7200: return L10n.t("2小时", "2h")
    default: return "\(seconds)s"
    }
}

enum RefreshUnit: String, CaseIterable, Identifiable {
    case seconds, minutes, hours, days

    var id: Self { self }
    var title: String {
        switch self {
        case .seconds: return L10n.t("秒", "s")
        case .minutes: return L10n.t("分", "m")
        case .hours: return L10n.t("时", "h")
        case .days: return L10n.t("天", "d")
        }
    }
    func interval(_ value: Int) -> Int {
        let cap = 30 * 86400
        return min(cap / multiplier, max(1, value)) * multiplier
    }

    var multiplier: Int {
        switch self {
        case .seconds: return 1
        case .minutes: return 60
        case .hours: return 3600
        case .days: return 86400
        }
    }
}

enum ConnectionChannel: Equatable {
    case lan, mqtt, offline

    var statusTitle: String {
        switch self {
        case .lan: return L10n.t("局域网", "LAN")
        case .mqtt: return "Cloud"
        case .offline: return L10n.t("离线", "Offline")
        }
    }

    var autoSourceTitle: String {
        switch self {
        case .lan: return L10n.t("局域网", "LAN")
        case .mqtt: return "IoTCloud"
        case .offline: return L10n.t("离线", "Offline")
        }
    }
}

struct LANEndpoint: Identifiable, Codable, Equatable, Hashable {
    let id: String
    var urlString: String
    var deviceID: String?

    init(urlString: String, deviceID: String? = nil) {
        self.id = urlString
        self.urlString = urlString
        self.deviceID = deviceID
    }

    var url: URL? {
        server(urlString)
    }

    var displayAddress: String {
        if urlString.hasPrefix("http://") {
            return String(urlString.dropFirst("http://".count))
        }
        if urlString.hasPrefix("https://") {
            return String(urlString.dropFirst("https://".count))
        }
        return urlString
    }
}

enum DataSourceChoice: Equatable, Hashable, Codable {
    case auto
    case lan(String)
    case cloud(String)
}

enum PopoverBackgroundStyle: String, CaseIterable, Identifiable {
    case normal, blur, liquid

    var id: Self { self }
    var title: String {
        switch self {
        case .normal: return L10n.t("正常", "Standard")
        case .blur: return L10n.t("高斯模糊", "Blur")
        case .liquid: return L10n.t("液态玻璃", "Liquid Glass")
        }
    }
}

enum AppTab: Int, CaseIterable, Identifiable {
    case air = 0
    case awake = 1
    case traffic = 2
    case settings = 3
    case quota = 4

    var id: Self { self }
    var title: String {
        switch self {
        case .air: return L10n.t("空气", "Air")
        case .awake: return L10n.t("常醒", "Awake")
        case .traffic: return L10n.t("流量", "Traffic")
        case .quota: return L10n.t("额度", "Quota")
        case .settings: return L10n.t("设置", "Settings")
        }
    }

    var symbol: String {
        switch self {
        case .air: return "wind"
        case .awake: return "bolt.fill"
        case .traffic: return "chart.xyaxis.line"
        case .quota: return "gauge.with.dots.needle.67percent"
        case .settings: return "gearshape"
        }
    }
}

enum AppearanceSection: CaseIterable {
    case menuBar, notch, general
    var title: String {
        switch self {
        case .menuBar: return L10n.t("状态栏", "Menu Bar")
        case .notch: return L10n.t("灵动显示", "Dynamic Display")
        case .general: return L10n.t("通用", "General")
        }
    }
}

enum ActivitySection: CaseIterable {
    case display, connection
    var title: String {
        switch self {
        case .display: return L10n.t("灵动显示", "Dynamic Display")
        case .connection: return L10n.t("连接", "Connection")
        }
    }
}

enum SettingsCategory: String, CaseIterable, Identifiable {
    case activity, appearance, other, about

    var id: Self { self }
    var title: String {
        switch self {
        case .activity: return L10n.t("活动", "Activity")
        case .appearance: return L10n.t("外观", "Appearance")
        case .other: return L10n.t("其他", "Other")
        case .about: return L10n.t("关于", "About")
        }
    }
}

enum AppIconChoice: String, CaseIterable, Identifiable {
    case night, pearl, breeze, sunrise
    var id: Self { self }
    var title: String {
        switch self {
        case .night: return L10n.t("夜环（默认）", "Night (Default)")
        case .pearl: return L10n.t("珠光", "Pearl")
        case .breeze: return L10n.t("流风", "Breeze")
        case .sunrise: return L10n.t("晨曦", "Sunrise")
        }
    }

    private var resourceName: String { "AppIcon-\(rawValue)" }

    @MainActor private static var imageCache: [AppIconChoice: NSImage] = [:]

    @MainActor
    var image: NSImage? {
        if let cached = Self.imageCache[self] { return cached }
        if let url = Bundle.main.url(forResource: resourceName, withExtension: "png"),
           let loaded = NSImage(contentsOf: url) {
            Self.imageCache[self] = loaded
            return loaded
        }
        return nil
    }

    @MainActor
    func applyToApplication(persistBundleIcon _: Bool) {
        // Apply only to the running application instance; never write Icon\r into the signed .app bundle.
        guard let iconImage = image else { return }
        NSApp.applicationIconImage = iconImage
    }
}
struct Reading {
    var text = "—"
    var number: Double?
    var missing = false
}

func readingsFromObject(_ object: [String: Any]) -> [Reading]? {
    let state = object["data"] as? [String: Any] ?? object
    let sensors = state["sensors"] as? [String: Any] ?? [:]
    guard !sensors.isEmpty || ids.contains(where: { state[$0] != nil }) else { return nil }
    return ids.enumerated().map { index, id in
        let sensor = sensors[id] as? [String: Any]
        let raw = sensor == nil ? state[id] : sensor?["value"]
        let valid = sensor == nil ? state["sensor_valid"] as? Bool == true : sensor?["valid"] as? Bool == true
        guard valid, let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite else {
            return Reading(missing: sensors[id] == nil && state[id] == nil)
        }
        let format = ["temperature", "humidity"].contains(id) ? "%.1f" : "%.0f"
        let value = number.doubleValue
        let unit = sensor?["unit"] as? String ?? units[index]
        return Reading(text: String(format: format, value) + " " + unit, number: value)
    }
}

struct LocalSnapshot {
    let deviceID: String?
    let readings: [Reading]
}

private final class SensorSession: NSObject, URLSessionTaskDelegate {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 8
        return URLSession(configuration: config, delegate: SensorSession(), delegateQueue: nil)
    }()
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

func fetch(_ base: URL) async -> LocalSnapshot? {
    var request = URLRequest(url: base.appendingPathComponent("api/v1/command"), timeoutInterval: 4)
    request.httpMethod = "POST"
    for binary in [false, true] {
        guard !Task.isCancelled else { return nil }
        request.setValue(binary ? "application/msgpack" : "application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = statusQuery(String(UUID().uuidString.prefix(12)), binary: binary)
        do {
            let (bytes, response) = try await SensorSession.session.bytes(for: request)
            defer { bytes.task.cancel() }
            let limit = 512 * 1024
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  http.expectedContentLength <= limit else { continue }
            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { return nil }
                data.append(byte)
            }
            guard let decoded = decodeDeviceObject(data), let readings = readingsFromObject(decoded.object) else {
                continue
            }
            let state = decoded.object["data"] as? [String: Any] ?? decoded.object
            let identity = state["identity"] as? [String: Any] ?? state
            let id = deviceID(identity["device_id"] as? String ?? identity["mac"] as? String)
            return LocalSnapshot(deviceID: id, readings: readings)
        } catch {
            if Task.isCancelled { return nil }
            continue
        }
    }
    return nil
}

private func isAllowedLANHost(_ rawHost: String) -> Bool {
    let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).lowercased()
    guard !host.isEmpty, host != "localhost" else { return false }
    var v4 = in_addr()
    if inet_pton(AF_INET, host, &v4) == 1 {
        let addr = UInt32(bigEndian: v4.s_addr)
        let b0 = (addr >> 24) & 0xFF
        let b1 = (addr >> 16) & 0xFF
        if b0 == 10 { return true } // 10.0.0.0/8
        if b0 == 172 && (16...31).contains(b1) { return true } // 172.16.0.0/12
        if b0 == 192 && b1 == 168 { return true } // 192.168.0.0/16
        if b0 == 100 && (64...127).contains(b1) { return true } // 100.64.0.0/10 (CGNAT / VPN)
        return false
    }
    var v6 = in6_addr()
    let strippedV6 = host.split(separator: "%", maxSplits: 1).first.map(String.init) ?? host
    if inet_pton(AF_INET6, strippedV6, &v6) == 1 {
        let bytes = withUnsafeBytes(of: v6) { Array($0) }
        guard bytes.count == 16 else { return false }
        let isULA = (bytes[0] & 0xFE) == 0xFC // fc00::/7
        let isLinkLocal = bytes[0] == 0xFE && (bytes[1] & 0xC0) == 0x80 // fe80::/10
        return isULA || isLinkLocal
    }
    let clean = host.hasSuffix(".") ? String(host.dropLast()) : host
    guard !clean.isEmpty, clean != "localhost" else { return false }
    let localSuffixes = [".local", ".lan", ".home", ".home.arpa", ".internal"]
    if localSuffixes.contains(where: { clean.hasSuffix($0) }) { return true }
    // Allow single-label LAN hostnames (e.g. "daikin-sensor")
    return !clean.contains(".")
}

func server(_ input: String) -> URL? {
    let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    let address = trimmed.contains("://") ? trimmed : "http://" + trimmed
    guard var parts = URLComponents(string: address),
          let rawScheme = parts.scheme?.lowercased(),
          ["http", "https"].contains(rawScheme),
          let rawHost = parts.host, !rawHost.isEmpty,
          isAllowedLANHost(rawHost),
          parts.user == nil, parts.password == nil,
          parts.path.isEmpty || parts.path == "/", parts.query == nil, parts.fragment == nil
    else { return nil }
    parts.scheme = rawScheme
    parts.host = rawHost.lowercased()
    parts.path = ""
    if (rawScheme == "http" && parts.port == 80) || (rawScheme == "https" && parts.port == 443) {
        parts.port = nil
    }
    return parts.url
}

struct Sample: Identifiable {
    let id: Date
    let value: Double
    let segment: Int
}

struct MetricHistory {
    var samples: [Sample] = []
    private var segment = 0
    private var interrupted = false

    mutating func record(_ value: Double?, at now: Date, interval: Int) {
        samples.removeAll { now.timeIntervalSince($0.id) > 7200 }
        guard let value else { interrupted = true; return }
        if interrupted || samples.last.map({ now.timeIntervalSince($0.id) > Double(interval) * 1.75 }) == true {
            segment += 1
        }
        interrupted = false
        samples.append(Sample(id: now, value: value, segment: segment))
    }
}

struct DeviceDisplay {
    private static let notchFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy/MM/dd HH:mm"
        return formatter
    }()

    var name: String
    var readings = ids.map { _ in Reading() }
    var history = ids.map { _ in MetricHistory() }
    var detail = L10n.t("等待设备读数", "Waiting for readings")
    var stale = true
    var channel: ConnectionChannel = .offline
    var updatedAt: Date?

    var notchTimestampText: String {
        guard let updatedAt else { return "" }
        return Self.notchFormatter.string(from: updatedAt)
    }

    mutating func update(_ values: [Reading]?, source: String, fresh: Bool, unavailable: String,
                         interval: Int, now: Date = Date(), isLAN: Bool = false) {
        // Reject incomplete frames before indexing or replacing the last complete readings.
        let values = values?.count == history.count ? values : nil
        for index in history.indices {
            history[index].record(fresh ? values?[index].number : nil, at: now, interval: interval)
        }
        guard let values else {
            stale = true
            channel = .offline
            detail = unavailable + (readings.contains { $0.number != nil } ? L10n.t(" · 离线", " · Offline") : "")
            return
        }
        readings = values
        stale = !fresh
        guard fresh else {
            channel = .offline
            detail = unavailable + L10n.t(" · 缓存读数", " · Cached")
            return
        }
        guard values.contains(where: { $0.number != nil }) else {
            channel = .offline
            detail = source + L10n.t(" · 暂无有效读数", " · No valid readings")
            return
        }
        channel = isLAN ? .lan : .mqtt
        updatedAt = now
        detail = source + " · " + now.formatted(date: .omitted, time: .standard)
    }
}

@MainActor final class Meter: ObservableObject {
    private static let lanEndpointsKey = "lanEndpoints"
    private static let dataSourceKey = "dataSourceChoice"
    private static let lastCloudUsernameKey = "lastCloudUsername"

    @Published private(set) var lanEntries: [LANEndpoint] = []
    @Published private(set) var lanOnline: [String: Bool] = [:]
    @Published private(set) var cloudAccounts: [CloudAccount] = []
    @Published private(set) var cloudOnline: [String: Bool] = [:]
    @Published private(set) var dataSource: DataSourceChoice = .auto

    @Published var isAddingLAN = false
    @Published var lanDraftAddress = ""
    @Published var lanAddingBusy = false
    @Published var lanError = ""

    @Published var isAddingCloud = false
    @Published var cloudDraftNode: CloudNode = .china
    @Published var cloudDraftUsername = ""
    @Published var cloudUsingDefaultUsername = false
    @Published var cloudDraftPassword = ""
    @Published var cloudAddingBusy = false
    @Published var cloudError = ""
    @Published private(set) var defaultCloudUsername: String = ""

    private var polling: Task<Void, Never>?
    @Published var airEnabled: Bool = UserDefaults.standard.object(forKey: "airMonitoringEnabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(airEnabled, forKey: "airMonitoringEnabled")
            if airEnabled {
                scheduleRefresh()
                Task { await refresh() }
            } else {
                ticker?.invalidate()
                ticker = nil
                polling?.cancel()
                polling = nil
                busy = false
                cloudStatus = ""
            }
        }
    }
    let awake = AwakeManager()
    let traffic: TrafficManager
    let quota: QuotaMonitor
    private let guideWindow = GuideWindow()

    func showGuide() {
        guideWindow.present(meter: self)
    }

    @Published private(set) var devices: [String: DeviceDisplay] = [:]
    @Published private(set) var preferred = UserDefaults.standard.string(forKey: "selectedSensor")
    @Published var tabLayout = TabLayout(UserDefaults.standard.array(forKey: "topTabLayout") as? [Int] ?? []) {
        didSet {
            UserDefaults.standard.set(tabLayout.encoded, forKey: "topTabLayout")
            if !editing && !tabLayout.visible.contains(activeTab) { setActiveTab(returnTab) }
        }
    }
    @Published var showingTabHint = false
    private var firstMenuVisit = false

    func menuVisibilityChanged(_ visible: Bool) {
        if visible {
            guard WelcomeGuide.consumeTabHint(in: .standard) else { return }
            firstMenuVisit = true
            settingsCategory = .other
            showingTabHint = true
            setActiveTab(.settings, animated: false)
        } else if firstMenuVisit {
            firstMenuVisit = false
            showingTabHint = false
            if editing && settingsCategory == .other { setActiveTab(returnTab, animated: false) }
        }
    }

    private var previousTab: AppTab = .air
    var returnTab: AppTab { tabLayout.visible.contains(previousTab) ? previousTab : (tabLayout.visible.first ?? .air) }
    func toggleSettings() { setActiveTab(editing ? returnTab : .settings) }
    @Published private(set) var activeTab: AppTab = .air
    var editing: Bool {
        get { activeTab == .settings }
        set { setEditing(newValue) }
    }
    @Published var busy = false
    @Published private(set) var cloudStatus = ""
    @Published private(set) var refreshInterval = 30
    @Published var customRefreshMode = UserDefaults.standard.bool(forKey: "customRefreshMode") {
        didSet {
            UserDefaults.standard.set(customRefreshMode, forKey: "customRefreshMode")
            if customRefreshMode { applyCustomRefresh() }
        }
    }
    @Published var customRefreshText = UserDefaults.standard.string(forKey: "customRefreshText") ?? "15" {
        didSet {
            let filtered = customRefreshText.filter { $0.isASCII && $0.isNumber }
            if filtered != customRefreshText {
                customRefreshText = filtered
                return
            }
            if let raw = Int(filtered), raw > 0 {
                UserDefaults.standard.set(filtered, forKey: "customRefreshText")
                if customRefreshMode { applyCustomRefresh() }
            }
        }
    }
    @Published var customRefreshUnit = RefreshUnit(rawValue: UserDefaults.standard.string(forKey: "customRefreshUnit") ?? "") ?? .seconds {
        didSet {
            UserDefaults.standard.set(customRefreshUnit.rawValue, forKey: "customRefreshUnit")
            if customRefreshMode { applyCustomRefresh() }
        }
    }
    @Published private(set) var historyRevision = 0
    @Published var overviewRange: HistoryRange = .day
    @Published var menuReading = MenuReading.preference(UserDefaults.standard.string(forKey: "menuReading")) {
        didSet { UserDefaults.standard.set(menuReading.rawValue, forKey: "menuReading") }
    }
    @Published var orbEnabled = UserDefaults.standard.bool(forKey: "orbEnabled") {
        didSet {
            UserDefaults.standard.set(orbEnabled, forKey: "orbEnabled")
            if !orbEnabled, orbHiddenOn != nil { orbHiddenOn = nil }
        }
    }
    @Published var orbHiddenOn = UserDefaults.standard.object(forKey: "orbHiddenOn") as? Date {
        didSet { UserDefaults.standard.set(orbHiddenOn, forKey: "orbHiddenOn") }
    }
    @Published var islandEnabled = UserDefaults.standard.bool(forKey: "islandEnabled") {
        didSet { UserDefaults.standard.set(islandEnabled, forKey: "islandEnabled") }
    }
    @Published var islandStatus: IslandStatus?
    var retryIsland: (() -> Void)?
    var resetOrb: (() -> Void)?
    private var liveSession: AnyObject?
    func startLiveSession(_ delegate: IslandDelegate) { liveSession = LiveIsland.connect(self, delegate: delegate) }

    @Published var notchEnabled = UserDefaults.standard.object(forKey: "notchEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notchEnabled, forKey: "notchEnabled") }
    }
    @Published var edgeHandleEnabled = UserDefaults.standard.bool(forKey: "edgeHandleEnabled") {
        didSet { UserDefaults.standard.set(edgeHandleEnabled, forKey: "edgeHandleEnabled") }
    }
    @Published var notchPreview = false
    @Published var notchStyle = NotchStyle(rawValue: UserDefaults.standard.string(forKey: "notchStyle") ?? "") ?? .gradient {
        didSet { UserDefaults.standard.set(notchStyle.rawValue, forKey: "notchStyle") }
    }
    @Published var notchShadow = UserDefaults.standard.object(forKey: "notchShadow") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notchShadow, forKey: "notchShadow") }
    }
    @Published var notchHaptics = UserDefaults.standard.object(forKey: "notchHaptics") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notchHaptics, forKey: "notchHaptics") }
    }
    @Published var notchShowTraffic = UserDefaults.standard.object(forKey: "notchShowTraffic") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notchShowTraffic, forKey: "notchShowTraffic") }
    }
    @Published var notchShowQuota = UserDefaults.standard.object(forKey: "notchShowQuota") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notchShowQuota, forKey: "notchShowQuota") }
    }
    @Published var panelHome = PanelHome.load(.standard) {
        didSet { UserDefaults.standard.set(panelHome.rawValue, forKey: "panelHome") }
    }
    @Published var animateOrb = UserDefaults.standard.bool(forKey: "animateOrb") {
        didSet { UserDefaults.standard.set(animateOrb, forKey: "animateOrb") }
    }
    @Published var ribbonIcon = UserDefaults.standard.object(forKey: "ribbonIcon") as? Bool ?? true {
        didSet { UserDefaults.standard.set(ribbonIcon, forKey: "ribbonIcon") }
    }
    @Published var showReadingIcon = UserDefaults.standard.object(forKey: "showReadingIcon") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showReadingIcon, forKey: "showReadingIcon") }
    }
    @Published var appIcon = AppIconChoice(rawValue: UserDefaults.standard.string(forKey: "appIcon") ?? "") ?? .night {
        didSet {
            UserDefaults.standard.set(appIcon.rawValue, forKey: "appIcon")
            appIcon.applyToApplication(persistBundleIcon: true)
        }
    }
    @Published var popoverBackground = PopoverBackgroundStyle(
        rawValue: UserDefaults.standard.string(forKey: "popoverBackground") ?? ""
    ) ?? .liquid {
        didSet { UserDefaults.standard.set(popoverBackground.rawValue, forKey: "popoverBackground") }
    }
    @Published var awakeCardStyle = PopoverBackgroundStyle(
        rawValue: UserDefaults.standard.string(forKey: "awakeCardStyle") ?? ""
    ) ?? .liquid {
        didSet { UserDefaults.standard.set(awakeCardStyle.rawValue, forKey: "awakeCardStyle") }
    }
    @Published var appearanceSection: AppearanceSection = .menuBar {
        didSet { if appearanceSection != .notch { notchPreview = false } }
    }
    @Published var activitySection: ActivitySection = .display {
        didSet {
            if activitySection != .connection && !cloudAddingBusy { cloudDraftPassword = "" }
        }
    }
    @Published var settingsCategory: SettingsCategory = .activity {
        didSet {
            if settingsCategory != .other && firstMenuVisit {
                firstMenuVisit = false
                showingTabHint = false
            }
            if settingsCategory != .appearance { notchPreview = false }
            if settingsCategory != .activity && !cloudAddingBusy {
                cloudDraftPassword = ""
            }
        }
    }
    static let defaultLiquidDarkening = 0.70
    static let defaultLiquidBlur = 0.10
    static let defaultLiquidHalo = 0.70

    private var sliderPersistWorkItem: DispatchWorkItem?
    private func scheduleSliderPersist() {
        sliderPersistWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let defaults = UserDefaults.standard
                defaults.set(self.liquidDarkening, forKey: "liquidDarkening")
                defaults.set(self.liquidBlur, forKey: "liquidBlur")
                defaults.set(self.liquidHalo, forKey: "liquidHalo")
                defaults.set(self.edgeStrength, forKey: "edgeMaskStrength")
            }
        }
        sliderPersistWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    @Published var liquidDarkening: Double = {
        if let v = UserDefaults.standard.object(forKey: "liquidDarkening") as? Double { return min(1, max(0, v)) }
        return Meter.defaultLiquidDarkening
    }() {
        didSet { scheduleSliderPersist() }
    }
    @Published var liquidBlur: Double = {
        if let v = UserDefaults.standard.object(forKey: "liquidBlur") as? Double { return min(1, max(0, v)) }
        return Meter.defaultLiquidBlur
    }() {
        didSet { scheduleSliderPersist() }
    }
    @Published var liquidHalo: Double = {
        if let v = UserDefaults.standard.object(forKey: "liquidHalo") as? Double { return min(1, max(0, v)) }
        return Meter.defaultLiquidHalo
    }() {
        didSet { scheduleSliderPersist() }
    }
    @Published var refractionRetryToken = 0
    @Published private(set) var refractionPermission = CGPreflightScreenCaptureAccess()
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var launchAtLoginRequiresApproval = SMAppService.mainApp.status == .requiresApproval
    @Published private(set) var launchAtLoginError = ""
    @Published var hideStarBanner = UserDefaults.standard.bool(forKey: "hideStarBanner") {
        didSet { UserDefaults.standard.set(hideStarBanner, forKey: "hideStarBanner") }
    }
    @Published var language: AppLanguage = L10n.shared.language {
        didSet {
            L10n.shared.language = language
        }
    }
    @Published var showDockIcon = UserDefaults.standard.bool(forKey: "showDockIcon") {
        didSet {
            UserDefaults.standard.set(showDockIcon, forKey: "showDockIcon")
            applyDockIconPolicy(keepWindowFocus: true)
        }
    }
    @Published var syncThemes = UserDefaults.standard.object(forKey: "syncWindowThemes") as? Bool ?? true {
        didSet { UserDefaults.standard.set(syncThemes, forKey: "syncWindowThemes") }
    }
    @Published var edgeStrength = min(1, max(0, UserDefaults.standard.object(forKey: "edgeMaskStrength") as? Double ?? 0.56)) {
        didSet { scheduleSliderPersist() }
    }
    var menuTheme: AppTheme { syncThemes ? windowTheme : .system }
    @Published var windowTheme = AppTheme(
        rawValue: UserDefaults.standard.string(forKey: "windowTheme") ?? ""
    ) ?? .system {
        didSet {
            UserDefaults.standard.set(windowTheme.rawValue, forKey: "windowTheme")
            AboutModalController.shared.updateAppearance(windowTheme)
            AuxiliaryWindows.shared.updateAppearance(windowTheme)
        }
    }

    func applyDockIconPolicy(keepWindowFocus: Bool) {
        let policy: NSApplication.ActivationPolicy = showDockIcon ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
        if showDockIcon {
            appIcon.applyToApplication(persistBundleIcon: false)
        }
        if keepWindowFocus {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func refreshLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = (status == .enabled)
        launchAtLoginRequiresApproval = (status == .requiresApproval)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = ""
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLoginError = enabled
                ? L10n.t("开启开机自启失败，请确认应用位于「应用程序」文件夹中", "Failed to enable Launch at Login. Make sure Skylight.app is in Applications.")
                : L10n.t("关闭开机自启失败", "Failed to disable Launch at Login.")
        }
        refreshLaunchAtLoginStatus()
    }

    func enableNotchRefraction() {
        if #available(macOS 14, *) {
            refractionPermission = CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
            refractionRetryToken += 1
        }
    }

    func checkNotchRefractionPermission() {
        refractionPermission = CGPreflightScreenCaptureAccess()
        if refractionPermission { refractionRetryToken += 1 }
    }

    func resetLiquidGlassDefaults() {
        liquidDarkening = Self.defaultLiquidDarkening
        liquidBlur = Self.defaultLiquidBlur
        liquidHalo = Self.defaultLiquidHalo
    }

    private struct PointsCacheKey: Hashable {
        let historyKey: String
        let metric: Int
        let range: HistoryRange
    }

    private struct PointsCacheEntry {
        let revision: Int
        let sampleToken: Date?
        let bucketEpoch: Int64
        let points: [HistoryPoint]
    }

    private let historyStore: HistoryStore?
    private var pointsCache: [PointsCacheKey: PointsCacheEntry] = [:]
    private var configurationVersion = 0
    private var ticker: Timer?

    var hasAnyDataSource: Bool {
        !lanEntries.isEmpty || !cloudAccounts.isEmpty
    }

    var activeLANURL: URL? {
        switch dataSource {
        case .lan(let id):
            return lanEntries.first(where: { $0.id == id })?.url
        case .cloud:
            return nil
        case .auto:
            let sel = selection
            if let matched = lanEntries.first(where: {
                $0.deviceID == sel || ("lan:" + $0.urlString) == sel
            }) {
                return matched.url
            }
            return lanEntries.first?.url
        }
    }

    var activeCloudWebURL: URL {
        switch dataSource {
        case .cloud(let id):
            if let acc = cloudAccounts.first(where: { $0.id == id }) {
                return acc.node.webURL
            }
        case .auto, .lan:
            if let first = cloudAccounts.first {
                return first.node.webURL
            }
        }
        return cloudDraftNode.webURL
    }

    var autoResolvedSourceLabel: String {
        displayed.channel.autoSourceTitle
    }

    var dataSourceButtonTitle: String {
        switch dataSource {
        case .auto:
            return L10n.t("自动（\(autoResolvedSourceLabel)）", "Auto (\(autoResolvedSourceLabel))")
        case .lan(let id):
            if let entry = lanEntries.first(where: { $0.id == id }) {
                return L10n.t("局域网 · \(entry.displayAddress)", "LAN · \(entry.displayAddress)")
            }
            return L10n.t("自动（\(autoResolvedSourceLabel)）", "Auto (\(autoResolvedSourceLabel))")
        case .cloud(let id):
            if let account = cloudAccounts.first(where: { $0.id == id }) {
                return "IoTCloud · \(cloudOptionLabel(for: account))"
            }
            return L10n.t("自动（\(autoResolvedSourceLabel)）", "Auto (\(autoResolvedSourceLabel))")
        }
    }

    func cloudOptionLabel(for account: CloudAccount) -> String {
        let sameNameCount = cloudAccounts.filter { $0.username == account.username }.count
        if sameNameCount > 1 {
            return L10n.t("\(account.username)（\(account.node.badgeTitle)）", "\(account.username) (\(account.node.badgeTitle))")
        }
        return account.username
    }

    var deviceIDs: [String] {
        devices.keys.sorted { lhs, rhs in
            let lhsLan = devices[lhs]?.channel == .lan
            let rhsLan = devices[rhs]?.channel == .lan
            if lhsLan != rhsLan { return lhsLan }
            return lhs < rhs
        }
    }

    var selection: String {
        if let preferred, devices[preferred] != nil { return preferred }
        if let freshLan = deviceIDs.first(where: { devices[$0]?.channel == .lan && devices[$0]?.stale == false }) {
            return freshLan
        }
        return deviceIDs.first { devices[$0]?.stale == false }
            ?? deviceIDs.first ?? ""
    }

    var displayed: DeviceDisplay {
        devices[selection] ?? DeviceDisplay(name: "", detail: cloudStatus.isEmpty ? L10n.t("等待设备读数", "Waiting for readings") : cloudStatus)
    }

    #if SKYLIGHT_TEST
    init(previewTab: AppTab, monitor: QuotaMonitor, display: DeviceDisplay? = nil, guideSample: Bool = false) {
        historyStore = nil
        traffic = TrafficManager(store: nil, initiallyEnabled: guideSample)
        if guideSample {
            preferred = "sample"
            lanEntries = [LANEndpoint(urlString: "http://192.168.0.2", deviceID: "sample")]
        }
        quota = monitor
        activeTab = previewTab
        if let display { devices = ["sample": display] }
    }
    #endif

    init() {
        traffic = TrafficManager()
        quota = QuotaMonitor()
        historyStore = HistoryStore()
        activeTab = tabLayout.visible.first ?? .air
        let defaults = UserDefaults.standard
        let savedUsername = (defaults.string(forKey: Self.lastCloudUsernameKey)
            ?? defaults.string(forKey: "cloudUsername") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        defaultCloudUsername = savedUsername
        cloudUsingDefaultUsername = !savedUsername.isEmpty

        if let data = defaults.data(forKey: Self.lanEndpointsKey),
           let decoded = try? JSONDecoder().decode([LANEndpoint].self, from: data) {
            lanEntries = decoded
        } else if let legacy = defaults.string(forKey: "sensorURL"),
                  let url = server(legacy) {
            let legacyID = deviceID(defaults.string(forKey: "localSensorID")
                                    ?? defaults.string(forKey: "cloudDeviceID"))
            lanEntries = [LANEndpoint(urlString: url.absoluteString, deviceID: legacyID)]
            persistLANEntries()
        }

        cloudAccounts = CloudSessionStore.initialAccounts

        if let dsData = defaults.data(forKey: Self.dataSourceKey),
           let decodedDS = try? JSONDecoder().decode(DataSourceChoice.self, from: dsData) {
            dataSource = decodedDS
        }
        validateDataSource()

        let saved = defaults.integer(forKey: "refreshInterval")
        if customRefreshMode {
            let val = max(1, Int(customRefreshText) ?? 15)
            refreshInterval = customRefreshUnit.interval(val)
        } else if refreshPresets.contains(saved) {
            refreshInterval = saved
        } else if saved > 0 {
            customRefreshMode = true
            customRefreshUnit = .seconds
            customRefreshText = String(saved)
            refreshInterval = saved
        }
        scheduleStorageCheck()
        if airEnabled {
            scheduleRefresh()
            Task { await refresh() }
        }
    }

    private static let storageLimitKey = "storageLimitOption35"

    private static func loadInitialStorageLimit() -> StorageLimitOption {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: storageLimitKey) != nil,
           let option = StorageLimitOption(rawValue: defaults.integer(forKey: storageLimitKey)) {
            return option
        }
        return defaults.bool(forKey: "limitHistory34") ? .mb512 : .unlimited
    }

    @Published var storageBytes: Int64 = 0
    @Published var storageBreakdown = StorageBreakdown()
    @Published var storageBusy = false
    @Published var storageStatusMessage = ""
    @Published var storageLimit: StorageLimitOption = Meter.loadInitialStorageLimit() {
        didSet {
            UserDefaults.standard.set(storageLimit.rawValue, forKey: Self.storageLimitKey)
            UserDefaults.standard.set(storageLimit != .unlimited, forKey: "limitHistory34")
            scheduleStorageCheck()
        }
    }
    private var storageTask: Task<Void, Never>?

    func refreshStorageBreakdown() {
        Task { [weak self] in
            await self?.refreshStorageBreakdownAsync()
        }
    }

    func refreshStorageBreakdownAsync() async {
        let history = historyStore
        let airRows: Int64
        if let history {
            airRows = await Task.detached(priority: .utility) { history.rowCount() }.value
        } else {
            airRows = 0
        }
        let trafficCounts = await traffic.tableCounts()
        let breakdown = await Task.detached(priority: .utility) {
            HistoryMaintenance.breakdown(airRows: airRows, trafficCounts: trafficCounts)
        }.value
        storageBreakdown = breakdown
        storageBytes = breakdown.totalBytes
    }

    func scheduleStorageCheck() {
        storageTask?.cancel()
        guard storageLimit.maxBytes != nil else { return }
        storageTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.enforceStorageLimit()
                do { try await Task.sleep(for: .seconds(21_600)) } catch { return }
            }
        }
    }

    func enforceStorageLimit() async {
        guard let initialLimit = storageLimit.maxBytes, !storageBusy else { return }
        storageBusy = true
        defer { storageBusy = false }

        let initialBytes = await Task.detached(priority: .utility) { HistoryMaintenance.bytes() }.value
        guard !Task.isCancelled else { return }
        guard initialBytes > initialLimit else {
            storageBytes = initialBytes
            return
        }

        var currentBytes = initialBytes
        var anyDeleted = false
        let history = historyStore

        for _ in 0..<12 {
            guard !Task.isCancelled, let activeLimit = storageLimit.maxBytes else { break }
            let target = Int64(Double(activeLimit) * 0.85)
            guard currentBytes > target else { break }

            let (airSize, trafficSize) = await Task.detached(priority: .utility) {
                (HistoryMaintenance.fileBytes("history.sqlite"),
                 HistoryMaintenance.fileBytes("traffic.sqlite"))
            }.value
            guard !Task.isCancelled else { break }
            let airRows: Int64 = if let history {
                await Task.detached(priority: .utility) { history.rowCount() }.value
            } else {
                0
            }
            let tCounts = await traffic.tableCounts()
            let trafficRows = tCounts.apps + tCounts.hosts + tCounts.alerts
            guard !Task.isCancelled else { break }

            let preferAir = (airSize >= trafficSize && airRows > 0) || trafficRows == 0
            var result: (removed: Int, compacted: Bool) = (0, true)

            if preferAir, let history, airRows > 0 {
                let ratio = min(0.50, max(0.15, Double(currentBytes - target) / Double(max(1, airSize)) * 1.1))
                let batch = max(2000, Int(Double(airRows) * ratio))
                result = await Task.detached(priority: .utility) {
                    history.pruneOldest(limit: batch, compact: true)
                }.value
            }
            if result.removed == 0, trafficRows > 0 {
                let ratio = min(0.50, max(0.15, Double(currentBytes - target) / Double(max(1, trafficSize)) * 1.1))
                let batch = max(2000, Int(Double(trafficRows) * ratio))
                result = await traffic.pruneOldestHistory(limit: batch, compact: true)
            }
            if result.removed == 0, !preferAir, let history, airRows > 0 {
                let batch = max(2000, Int(Double(airRows) * 0.25))
                result = await Task.detached(priority: .utility) {
                    history.pruneOldest(limit: batch, compact: true)
                }.value
            }
            if result.removed == 0 { break }
            anyDeleted = true
            let newBytes = await Task.detached(priority: .utility) { HistoryMaintenance.bytes() }.value
            // Stop immediately if VACUUM failed or file size did not shrink so we never wipe data in a loop.
            if !result.compacted || newBytes >= currentBytes {
                currentBytes = newBytes
                break
            }
            currentBytes = newBytes
        }

        if anyDeleted {
            pointsCache.removeAll()
            historyRevision += 1
            traffic.refreshAllSnapshots()
        }
        await refreshStorageBreakdownAsync()
    }

    func cleanStorage(categories: Set<StorageCategory>, range: StorageCleanRange) async {
        guard !storageBusy, !categories.isEmpty else { return }
        storageBusy = true
        storageStatusMessage = ""
        defer { storageBusy = false }

        await refreshStorageBreakdownAsync()
        let beforeBytes = storageBreakdown.totalBytes
        let beforeRows = storageBreakdown.totalRows
        let cutoff = range.cutoff()
        let history = historyStore
        let airOK: Bool
        if categories.contains(.air), let history {
            airOK = await Task.detached(priority: .utility) {
                history.clean(before: cutoff, compact: true)
            }.value
        } else {
            airOK = true
        }
        let trafficCategories = categories.intersection([.trafficApps, .trafficHosts, .trafficAlerts])
        let trafficOK: Bool
        if !trafficCategories.isEmpty {
            trafficOK = await traffic.cleanHistory(categories: trafficCategories, before: cutoff, compact: true)
        } else {
            trafficOK = true
        }

        pointsCache.removeAll()
        historyRevision += 1
        traffic.refreshAllSnapshots()
        await refreshStorageBreakdownAsync()

        let freed = max(0, beforeBytes - storageBytes)
        let removedRows = max(0, beforeRows - storageBreakdown.totalRows)
        if airOK && trafficOK {
            if freed > 0 || removedRows > 0 {
                let freedText = HistoryMaintenance.formatBytes(freed)
                storageStatusMessage = L10n.t(
                    "清理完成：移除 \(removedRows) 条记录，释放 \(freedText)",
                    "Cleanup complete: removed \(removedRows) records, freed \(freedText)"
                )
            } else {
                storageStatusMessage = L10n.t("清理完成（所选时间范围前暂无更多可清理数据）", "Cleanup complete (no records matched the selected range)")
            }
        } else {
            storageStatusMessage = L10n.t("部分清理未完成，请稍后重试。", "Some cleanup failed. Please try again later.")
        }
    }

    func compressStorage(categories: Set<StorageCategory>, range: StorageCompressRange) async {
        guard !storageBusy, !categories.isEmpty else { return }
        storageBusy = true
        storageStatusMessage = ""
        defer { storageBusy = false }

        await refreshStorageBreakdownAsync()
        let beforeBytes = storageBreakdown.totalBytes
        let beforeRows = storageBreakdown.totalRows
        let cutoff = range.cutoff()
        let history = historyStore

        let airOK: Bool
        if categories.contains(.air), let history {
            airOK = await Task.detached(priority: .utility) {
                history.compress(before: cutoff)
            }.value
        } else {
            airOK = true
        }
        let trafficCategories = categories.intersection([.trafficApps, .trafficHosts])
        let trafficOK: Bool
        if !trafficCategories.isEmpty {
            trafficOK = await traffic.compressHistory(categories: trafficCategories, before: cutoff)
        } else {
            trafficOK = true
        }

        pointsCache.removeAll()
        historyRevision += 1
        traffic.refreshAllSnapshots()
        await refreshStorageBreakdownAsync()

        let freed = max(0, beforeBytes - storageBytes)
        let mergedRows = max(0, beforeRows - storageBreakdown.totalRows)
        if airOK && trafficOK {
            if freed > 0 || mergedRows > 0 {
                let freedText = HistoryMaintenance.formatBytes(freed)
                storageStatusMessage = L10n.t(
                    "压缩完成：合并 \(mergedRows) 条记录，节省 \(freedText)",
                    "Compressed \(mergedRows) records, saved \(freedText)"
                )
            } else {
                storageStatusMessage = L10n.t("压缩完成（所选时间范围前暂无可合并的明细记录）", "Compression complete (no older granular records to merge)")
            }
        } else {
            storageStatusMessage = L10n.t("部分压缩未完成，请稍后重试。", "Some compression failed. Please try again later.")
        }
    }

    var backupStores: BackupStores { .init(air: historyStore, traffic: traffic.backupStore) }

    func refreshRestoredHistory() {
        pointsCache.removeAll()
        historyRevision += 1
        traffic.refreshAllSnapshots()
        refreshStorageBreakdown()
    }

    func showStorageManager() {
        storageStatusMessage = ""
        refreshStorageBreakdown()
        AuxiliaryWindows.shared.present(.storage, title: L10n.t("历史存储", "History Storage")) {
            HistoryStorageView(meter: self) {
                AuxiliaryWindows.shared.close(.storage)
            }
        }
        AuxiliaryWindows.shared.updateAppearance(windowTheme)
    }

    private func persistLANEntries() {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(lanEntries) {
            defaults.set(data, forKey: Self.lanEndpointsKey)
        }
        if let first = lanEntries.first {
            defaults.set(first.urlString, forKey: "sensorURL")
        } else {
            defaults.removeObject(forKey: "sensorURL")
        }
    }

    private func persistDataSource() {
        if let data = try? JSONEncoder().encode(dataSource) {
            UserDefaults.standard.set(data, forKey: Self.dataSourceKey)
        }
    }

    private func validateDataSource() {
        switch dataSource {
        case .auto:
            break
        case .lan(let id):
            if !lanEntries.contains(where: { $0.id == id }) {
                dataSource = .auto
                persistDataSource()
            }
        case .cloud(let id):
            if !cloudAccounts.contains(where: { $0.id == id }) {
                dataSource = .auto
                persistDataSource()
            }
        }
    }

    func selectDataSource(_ choice: DataSourceChoice) {
        guard hasAnyDataSource else { return }
        guard choice != dataSource else { return }
        dataSource = choice
        persistDataSource()
        configurationVersion += 1
        devices = [:]
        cloudStatus = ""
        Task { await refresh(force: true) }
    }

    private func scheduleRefresh() {
        ticker?.invalidate()
        guard airEnabled else {
            ticker = nil
            return
        }
        let timer = Timer(timeInterval: Double(refreshInterval), repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        timer.tolerance = min(5, max(0.5, Double(refreshInterval) * 0.05))
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    var refreshPickerSelection: Int {
        customRefreshMode ? customRefreshTag : (refreshPresets.contains(refreshInterval) ? refreshInterval : customRefreshTag)
    }

    func selectRefreshOption(_ tag: Int) {
        if tag == customRefreshTag {
            if !customRefreshMode {
                customRefreshMode = true
            } else {
                applyCustomRefresh()
            }
        } else if refreshPresets.contains(tag) {
            if customRefreshMode { customRefreshMode = false }
            guard tag != refreshInterval else { return }
            refreshInterval = tag
            UserDefaults.standard.set(tag, forKey: "refreshInterval")
            scheduleRefresh()
        }
    }

    private func applyCustomRefresh() {
        guard let raw = Int(customRefreshText), raw > 0 else { return }
        let seconds = customRefreshUnit.interval(raw)
        guard seconds != refreshInterval else { return }
        refreshInterval = seconds
        UserDefaults.standard.set(seconds, forKey: "refreshInterval")
        scheduleRefresh()
    }

    func setActiveTab(_ tab: AppTab, animated: Bool = true) {
        guard tab != activeTab, tab == .settings || tabLayout.visible.contains(tab) else { return }
        if tab != .settings && firstMenuVisit {
            firstMenuVisit = false
            showingTabHint = false
        }
        if tab == .settings { previousTab = activeTab } else { notchPreview = false }
        if tab != .air {
            HoverChartController.shared.hideImmediately()
        }
        if tab == .settings {
            lanError = ""
            cloudError = ""
            launchAtLoginError = ""
            checkNotchRefractionPermission()
            refreshLaunchAtLoginStatus()
        } else {
            cloudDraftPassword = ""
        }
        if tab == .awake {
            awake.refreshAccessibilityStatus()
            Task { await awake.refreshHelperStatus() }
        }
        if tab == .traffic {
            traffic.refreshAllSnapshots()
        }
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            withAnimation(.easeInOut(duration: 0.20)) {
                activeTab = tab
            }
        } else {
            activeTab = tab
        }
    }

    func setEditing(_ value: Bool, animated: Bool = true) {
        setActiveTab(value ? .settings : returnTab, animated: animated)
    }

    func select(_ id: String) {
        guard id.isEmpty || devices[id] != nil else { return }
        preferred = id.isEmpty ? nil : id
        UserDefaults.standard.set(preferred, forKey: "selectedSensor")
    }

    func toggleAddingLAN() {
        if isAddingLAN {
            withAnimation(.easeInOut(duration: 0.18)) {
                isAddingLAN = false
            }
            lanError = ""
        } else {
            lanDraftAddress = ""
            lanError = ""
            withAnimation(.easeInOut(duration: 0.18)) {
                isAddingLAN = true
            }
        }
    }

    func submitLANAddress() {
        guard !lanAddingBusy else { return }
        let input = lanDraftAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, let url = server(input) else {
            lanError = L10n.t("请检查设备地址", "Please check the device address")
            return
        }
        let normalized = url.absoluteString
        guard !lanEntries.contains(where: { $0.id == normalized }) else {
            lanError = L10n.t("该局域网地址已添加", "This LAN address is already added")
            return
        }
        lanAddingBusy = true
        lanError = ""
        Task {
            let snapshot = await fetch(url)
            lanAddingBusy = false
            guard let snapshot else {
                lanError = L10n.t("无法连接该局域网地址，请检查网络或地址", "Unable to reach this LAN sensor. Check network or address.")
                return
            }
            let endpoint = LANEndpoint(urlString: normalized, deviceID: snapshot.deviceID)
            lanEntries.append(endpoint)
            lanOnline[endpoint.id] = true
            persistLANEntries()
            lanDraftAddress = ""
            lanError = ""
            withAnimation(.easeInOut(duration: 0.18)) {
                isAddingLAN = false
            }
            configurationVersion += 1
            await refresh(prefetchedLAN: [endpoint.id: snapshot], force: true)
        }
    }

    func removeLANEndpoint(_ id: String) {
        lanEntries.removeAll { $0.id == id }
        lanOnline.removeValue(forKey: id)
        persistLANEntries()
        if dataSource == .lan(id) {
            dataSource = .auto
            persistDataSource()
        }
        configurationVersion += 1
        if !hasAnyDataSource {
            devices = [:]
            preferred = nil
            UserDefaults.standard.removeObject(forKey: "selectedSensor")
            cloudStatus = ""
        } else {
            devices = [:]
            Task { await refresh(force: true) }
        }
    }

    func toggleAddingCloud() {
        if isAddingCloud {
            withAnimation(.easeInOut(duration: 0.18)) {
                isAddingCloud = false
            }
            cloudDraftPassword = ""
            cloudError = ""
        } else {
            cloudDraftUsername = ""
            cloudUsingDefaultUsername = !defaultCloudUsername.isEmpty
            cloudDraftPassword = ""
            cloudError = ""
            withAnimation(.easeInOut(duration: 0.18)) {
                isAddingCloud = true
            }
        }
    }

    func submitCloudAccount() {
        guard !cloudAddingBusy else { return }
        let rawUsername = (cloudUsingDefaultUsername && cloudDraftUsername.isEmpty)
            ? defaultCloudUsername
            : cloudDraftUsername
        let username = rawUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty else {
            cloudError = L10n.t("请输入 MQTT 用户名", "Please enter MQTT username")
            return
        }
        guard !cloudDraftPassword.isEmpty else {
            cloudError = L10n.t("请输入 MQTT 密码", "Please enter MQTT password")
            return
        }
        guard username.utf8.count <= 256, cloudDraftPassword.utf8.count <= 1024 else {
            cloudError = L10n.t("MQTT 用户名或密码过长", "MQTT username or password is too long")
            return
        }
        let account = CloudAccount(username: username, node: cloudDraftNode)
        guard !cloudAccounts.contains(where: { $0.id == account.id }) else {
            cloudError = L10n.t("该节点下已添加此账号", "This account is already added on this node")
            return
        }
        let password = cloudDraftPassword
        cloudAddingBusy = true
        cloudError = ""
        Task {
            do {
                let discovered = try await cloudDevices(account, password: password)
                cloudAddingBusy = false
                CloudSessionStore.setPassword(password, for: account.id)
                cloudAccounts.append(account)
                cloudOnline[account.id] = true
                defaultCloudUsername = account.username
                UserDefaults.standard.set(account.username, forKey: Self.lastCloudUsernameKey)
                UserDefaults.standard.set(account.username, forKey: "cloudUsername")
                cloudDraftUsername = ""
                cloudDraftPassword = ""
                cloudUsingDefaultUsername = true
                cloudError = ""
                withAnimation(.easeInOut(duration: 0.18)) {
                    isAddingCloud = false
                }
                configurationVersion += 1
                await refresh(prefetchedCloud: [account.id: discovered], force: true)
            } catch let failure as CloudFailure {
                cloudAddingBusy = false
                cloudError = failure.label
            } catch {
                cloudAddingBusy = false
                cloudError = L10n.t("IoTCloud · 连接失败", "IoTCloud · Connection failed")
            }
        }
    }

    func removeCloudAccount(_ id: String) {
        cloudAccounts.removeAll { $0.id == id }
        CloudSessionStore.removePassword(for: id)
        cloudOnline.removeValue(forKey: id)
        if dataSource == .cloud(id) {
            dataSource = .auto
            persistDataSource()
        }
        configurationVersion += 1
        if !hasAnyDataSource {
            devices = [:]
            preferred = nil
            UserDefaults.standard.removeObject(forKey: "selectedSensor")
            cloudStatus = ""
        } else {
            devices = [:]
            Task { await refresh(force: true) }
        }
    }

    var currentHistoryKey: String {
        historyKey(selection)
    }

    private func historyKey(_ id: String) -> String {
        id
    }

    func points(for target: MetricDetailTarget, range: HistoryRange) -> [HistoryPoint] {
        let now = Date()
        let bucketEpoch = Int64(now.timeIntervalSince1970) / 60
        let recentSamples = historyKey(target.device) == target.historyKey
            ? devices[target.device]?.history[target.metric].samples
            : nil
        let sampleToken = recentSamples?.last?.id
        let cacheKey = PointsCacheKey(historyKey: target.historyKey, metric: target.metric, range: range)

        if let hit = pointsCache[cacheKey],
           hit.revision == historyRevision,
           hit.sampleToken == sampleToken,
           hit.bucketEpoch == bucketEpoch {
            return hit.points
        }

        let stored = historyStore?.points(device: target.historyKey, metric: target.metric, range: range, now: now) ?? []
        let resolved: [HistoryPoint]
        if let recent = recentSamples, let first = recent.first {
            if range == .day {
                let duration = range.duration ?? 86_400
                let live = recent.filter { now.timeIntervalSince($0.id) <= duration }.map {
                    HistoryPoint(id: $0.id, average: $0.value, minimum: $0.value, maximum: $0.value, count: 1)
                }
                let bucketStart = Date(timeIntervalSince1970: floor(first.id.timeIntervalSince1970 / 300) * 300)
                resolved = stored.filter { $0.id < bucketStart } + live
            } else if range == .all && stored.isEmpty {
                resolved = recent.map {
                    HistoryPoint(id: $0.id, average: $0.value, minimum: $0.value, maximum: $0.value, count: 1)
                }
            } else {
                resolved = stored
            }
        } else {
            resolved = stored
        }

        if pointsCache.count > 96 {
            pointsCache.removeAll(keepingCapacity: true)
        }
        pointsCache[cacheKey] = PointsCacheEntry(
            revision: historyRevision,
            sampleToken: sampleToken,
            bucketEpoch: bucketEpoch,
            points: resolved
        )
        return resolved
    }

    func showDetail(_ metric: Int) {
        let id = selection
        guard !id.isEmpty else { return }
        let target = MetricDetailTarget(device: id, historyKey: historyKey(id), metric: metric)
        AuxiliaryWindows.shared.present(.metric, title: titles[metric]) {
            MetricDetail(meter: self, target: target) { AuxiliaryWindows.shared.close(.metric) }
        }
    }

    func refresh(
        prefetchedLAN: [String: LocalSnapshot] = [:],
        prefetchedCloud: [String: [String: CloudDevice]] = [:],
        force: Bool = false
    ) async {
        guard airEnabled, !Task.isCancelled else { return }
        if busy {
            guard force || !prefetchedLAN.isEmpty || !prefetchedCloud.isEmpty else { return }
            polling?.cancel()
            polling = nil
        }
        busy = true
        let task = Task {
            guard !Task.isCancelled else { return }
            await pollSources(prefetchedLAN: prefetchedLAN, prefetchedCloud: prefetchedCloud)
        }
        polling = task
        await task.value
        guard polling == task else { return } // A newer poll now owns busy.
        polling = nil
        busy = false
    }

    private func pollSources(prefetchedLAN: [String: LocalSnapshot],
                             prefetchedCloud: [String: [String: CloudDevice]]) async {
        validateDataSource()
        guard hasAnyDataSource else {
            devices = [:]
            cloudStatus = ""
            return
        }
        let version = configurationVersion
        let activeMode = dataSource

        let targetLANs: [LANEndpoint]
        let targetClouds: [CloudAccount]
        switch activeMode {
        case .auto:
            targetLANs = lanEntries
            targetClouds = cloudAccounts
        case .lan(let id):
            targetLANs = lanEntries.filter { $0.id == id }
            targetClouds = []
        case .cloud(let id):
            targetLANs = []
            targetClouds = cloudAccounts.filter { $0.id == id }
        }

        let cloudCreds: [(CloudAccount, String?)] = targetClouds.map {
            ($0, CloudSessionStore.password(for: $0.id))
        }

        async let lanResultsTask: [String: LocalSnapshot?] = {
            await withTaskGroup(of: (String, LocalSnapshot?).self) { group in
                for endpoint in targetLANs {
                    if let cached = prefetchedLAN[endpoint.id] {
                        group.addTask { (endpoint.id, cached) }
                    } else if let url = endpoint.url {
                        group.addTask { (endpoint.id, await fetch(url)) }
                    } else {
                        group.addTask { (endpoint.id, nil) }
                    }
                }
                var results: [String: LocalSnapshot?] = [:]
                for await (id, snap) in group {
                    results[id] = snap
                }
                return results
            }
        }()

        async let cloudResultsTask: [String: Result<[String: CloudDevice], Error>] = {
            await withTaskGroup(of: (String, Result<[String: CloudDevice], Error>).self) { group in
                for (account, password) in cloudCreds {
                    if let cached = prefetchedCloud[account.id] {
                        group.addTask { (account.id, .success(cached)) }
                    } else if let password, !password.isEmpty {
                        group.addTask {
                            do {
                                return (account.id, .success(try await cloudDevices(account, password: password)))
                            } catch {
                                return (account.id, .failure(error))
                            }
                        }
                    } else {
                        group.addTask { (account.id, .failure(CloudFailure.credentials)) }
                    }
                }
                var results: [String: Result<[String: CloudDevice], Error>] = [:]
                for await (id, res) in group {
                    results[id] = res
                }
                return results
            }
        }()

        let lanResults = await lanResultsTask
        let cloudResults = await cloudResultsTask
        guard airEnabled, !Task.isCancelled else { return }
        guard version == configurationVersion else {
            await pollSources(prefetchedLAN: [:], prefetchedCloud: [:])
            return
        }

        var lanChanged = false
        for idx in lanEntries.indices {
            let epID = lanEntries[idx].id
            if let snapOptional = lanResults[epID] {
                if let snap = snapOptional {
                    lanOnline[epID] = true
                    if let identity = snap.deviceID, lanEntries[idx].deviceID != identity {
                        lanEntries[idx].deviceID = identity
                        lanChanged = true
                    }
                } else {
                    lanOnline[epID] = false
                }
            }
        }
        if lanChanged {
            persistLANEntries()
        }

        var combinedCloud: [String: CloudDevice] = [:]
        var cloudErrors: [String] = []
        var anyCloudSucceeded = false
        for account in targetClouds {
            guard let result = cloudResults[account.id] else { continue }
            switch result {
            case .success(let list):
                anyCloudSucceeded = true
                cloudOnline[account.id] = true
                for (devID, dev) in list {
                    if let existing = combinedCloud[devID] {
                        if !existing.fresh && dev.fresh {
                            combinedCloud[devID] = dev
                        }
                    } else {
                        combinedCloud[devID] = dev
                    }
                }
            case .failure(let err):
                cloudOnline[account.id] = false
                let label = (err as? CloudFailure)?.label ?? L10n.t("IoTCloud · 连接失败", "IoTCloud · Connection failed")
                cloudErrors.append(label)
            }
        }

        let cloudError = cloudErrors.first

        // Identify which device keys have fresh LAN readings
        var lanByKey: [String: (endpoint: LANEndpoint, snapshot: LocalSnapshot?)] = [:]
        var freshLANKeys = Set<String>()
        var obsoleteLANKeys = Set<String>()
        for endpoint in targetLANs {
            let currentEndpoint = lanEntries.first(where: { $0.id == endpoint.id }) ?? endpoint
            let snap = lanResults[endpoint.id] ?? nil
            let legacyLANKey = "lan:" + currentEndpoint.urlString
            let key = currentEndpoint.deviceID ?? legacyLANKey
            if currentEndpoint.deviceID != nil {
                obsoleteLANKeys.insert(legacyLANKey)
            }
            let hasReadings = snap?.readings.contains { $0.number != nil } == true
            if hasReadings { freshLANKeys.insert(key) }
            if lanByKey[key] == nil || hasReadings {
                lanByKey[key] = (currentEndpoint, snap)
            }
        }

        var recorded: [String: [Reading]] = [:]
        let sampleTime = Date()
        // Preserve previously known devices when any cloud account failed so partial outages don't wipe other accounts.
        var updated: [String: DeviceDisplay] = (cloudError == nil) ? [:] : devices.filter { !obsoleteLANKeys.contains($0.key) }

        let nameCounts = Dictionary(grouping: combinedCloud.values, by: \.name).mapValues(\.count)
        for (id, cloud) in combinedCloud {
            let suffix = " · " + id.suffix(6).uppercased()
            let name = cloud.name.isEmpty ? "DAIKIN" + suffix
                : cloud.name + (nameCounts[cloud.name, default: 0] > 1 ? suffix : "")
            var display = devices[id] ?? DeviceDisplay(name: name)
            display.name = name
            if !freshLANKeys.contains(id) {
                if cloud.fresh, let readings = cloud.readings { recorded[historyKey(id)] = readings }
                display.update(
                    cloud.readings,
                    source: "IoTCloud",
                    fresh: cloud.fresh,
                    unavailable: cloud.subscriptionDenied ? L10n.t("IoTCloud · 无权订阅读数", "IoTCloud · Subscription denied")
                        : cloud.online == false ? L10n.t("IoTCloud · 设备离线", "IoTCloud · Device offline") : L10n.t("IoTCloud · 暂无新读数", "IoTCloud · No recent readings"),
                    interval: refreshInterval,
                    now: sampleTime,
                    isLAN: false
                )
            }
            updated[id] = display
        }

        if let cloudError {
            for id in updated.keys where combinedCloud[id] == nil && !freshLANKeys.contains(id) && lanByKey[id] == nil {
                updated[id]?.update(nil, source: "IoTCloud", fresh: false, unavailable: cloudError,
                                    interval: refreshInterval, now: sampleTime, isLAN: false)
            }
        }

        for (key, pair) in lanByKey {
            let endpoint = pair.endpoint
            let snap = pair.snapshot
            let hasReadings = snap?.readings.contains { $0.number != nil } == true
            let alreadyFreshFromCloud = updated[key]?.stale == false
            if hasReadings || !alreadyFreshFromCloud {
                let fallbackName = key.hasPrefix("lan:")
                    ? L10n.t("局域网 · ", "LAN · ") + endpoint.displayAddress
                    : "DAIKIN · " + key.suffix(6).uppercased()
                var display = updated[key] ?? devices[key] ?? devices["lan:" + endpoint.urlString] ?? DeviceDisplay(name: fallbackName)
                display.update(
                    snap?.readings,
                    source: L10n.t("局域网", "LAN"),
                    fresh: snap != nil,
                    unavailable: L10n.t("局域网 · 无法连接", "LAN · Unreachable"),
                    interval: refreshInterval,
                    now: sampleTime,
                    isLAN: true
                )
                updated[key] = display
            }
            if let snap, hasReadings {
                recorded[historyKey(key)] = snap.readings
            }
        }

        if !recorded.isEmpty {
            let store = historyStore
            let batch = recorded
            Task.detached(priority: .utility) {
                store?.record(batch, at: sampleTime)
            }
            historyRevision += 1
        }

        devices = updated
        for lan in targetLANs {
            if let resolvedID = lanEntries.first(where: { $0.id == lan.id })?.deviceID,
               preferred == "lan:" + lan.urlString {
                select(resolvedID)
                break
            }
        }
        cloudStatus = cloudError ?? (!targetClouds.isEmpty && combinedCloud.isEmpty && !anyCloudSucceeded ? L10n.t("IoTCloud · 连接失败", "IoTCloud · Connection failed") : (!targetClouds.isEmpty && combinedCloud.isEmpty ? L10n.t("IoTCloud · 未发现大金设备", "IoTCloud · No Daikin devices found") : ""))
    }
}

struct VisibilityProbe: NSViewRepresentable {
    @Binding var visible: Bool
    final class Probe: NSView {
        var report: ((Bool) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            if let window {
                NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                    name: NSWindow.didChangeOcclusionStateNotification, object: window)
            }
            refresh()
        }
        @objc func refresh() {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                report?(window?.occlusionState.contains(.visible) == true)
            }
        }
    }
    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.report = { visible = $0 }
        return probe
    }
    func updateNSView(_ nsView: Probe, context: Context) {
        nsView.report = { visible = $0 }
    }
}

struct AdvisoryPulse: View {
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduce
    @MainActor private final class Pulse: ObservableObject { @Published var expanded = false; @Published var visible = false }
    @StateObject private var pulse = Pulse()
    var body: some View {
        Capsule()
            .inset(by: reduce ? 0 : (pulse.expanded ? -4 : 0))
            .strokeBorder(tint.opacity(reduce ? 0.22 : (pulse.expanded ? 0 : 0.48)), lineWidth: 1)
            .allowsHitTesting(false)
            .background(VisibilityProbe(visible: $pulse.visible).allowsHitTesting(false))
            .onChange(of: pulse.visible && !reduce) { running in
                if running {
                    withAnimation(.easeOut(duration: 1.65).repeatForever(autoreverses: false)) { pulse.expanded = true }
                } else {
                    withAnimation(.linear(duration: 0)) { pulse.expanded = false }
                }
            }
    }
}

enum MetricTone {
    case good, caution, high
    var badgePulse: Bool { self != .good }
    var pointPulse: Bool { self == .caution }

    var color: Color {
        switch self {
        case .good: return Color(red: 0.19, green: 0.56, blue: 0.44)
        case .caution: return Color(red: 0.72, green: 0.44, blue: 0.15)
        case .high: return Color(red: 0.76, green: 0.31, blue: 0.32)
        }
    }
}

struct MetricBand: Identifiable {
    let id: Double
    let zh: String
    let en: String
    let tone: MetricTone

    var label: String {
        L10n.t(zh, en)
    }

    init(_ limit: Double, _ zh: String, _ en: String, _ tone: MetricTone) {
        id = limit
        self.zh = zh
        self.en = en
        self.tone = tone
    }
}

private struct MetricScale {
    let maximum: Double
    let bands: [MetricBand]

    func band(for value: Double) -> MetricBand? {
        bands.first { value <= $0.id }
    }

    func fraction(_ value: Double) -> Double {
        min(1, max(0, value / maximum))
    }
}

func currentGrade(_ display: DeviceDisplay, _ index: Int) -> MetricBand? {
    guard !display.stale, metricScales.indices.contains(index), display.readings.indices.contains(index),
          let value = display.readings[index].number else { return nil }
    return metricScales[index].band(for: value)
}

struct MetricBadge: View {
    let display: DeviceDisplay
    let index: Int
    let enabled: Bool
    var body: some View {
        if let grade = currentGrade(display, index) {
            let tint = grade.tone.color
            Text(grade.label).font(.caption2.weight(.semibold))
                .foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.78)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(tint.opacity(0.11), in: Capsule())
                .overlay {
                    if enabled && grade.tone.badgePulse { AdvisoryPulse(tint: tint).id(grade.id) }
                }
        }
    }
}

private let metricOrder = [1, 2, 0, 3, 4, 5]
private let metricScales: [MetricScale] = [
    .init(maximum: 2500, bands: [
        .init(1000, "舒适", "Good", .good),
        .init(1500, "偏高", "Elevated", .caution),
        .init(.infinity, "建议通风", "Ventilate", .high)
    ]),
    .init(maximum: 250, bands: [
        .init(35, "优", "Great", .good),
        .init(60, "良", "Good", .good),
        .init(115, "轻度", "Light", .caution),
        .init(150, "中度", "Moderate", .caution),
        .init(250, "重度", "Heavy", .high),
        .init(.infinity, "严重", "Severe", .high)
    ]),
    .init(maximum: 420, bands: [
        .init(50, "优", "Great", .good),
        .init(120, "良", "Good", .good),
        .init(250, "轻度", "Light", .caution),
        .init(350, "中度", "Moderate", .caution),
        .init(420, "重度", "Heavy", .high),
        .init(.infinity, "严重", "Severe", .high)
    ]),
    .init(maximum: 40, bands: [
        .init(18, "偏凉", "Cool", .caution),
        .init(26, "舒适", "Good", .good),
        .init(.infinity, "偏热", "Warm", .caution)
    ]),
    .init(maximum: 100, bands: [
        .init(40, "偏干", "Dry", .caution),
        .init(60, "舒适", "Good", .good),
        .init(.infinity, "偏湿", "Humid", .caution)
    ]),
    .init(maximum: 1000, bands: [
        .init(300, "参考内", "Normal", .good),
        .init(.infinity, "建议通风", "Ventilate", .caution)
    ])
]

func metricToneColor(index: Int, value: Double) -> Color? {
    guard metricScales.indices.contains(index) else { return nil }
    return metricScales[index].band(for: value)?.tone.color
}

struct GlassCardSurface: ViewModifier {
    let cornerRadius: CGFloat
    var highlighted = false
    var useGlass = true
    var enabled = true

    func body(content: Content) -> some View {
        if !enabled {
            content
        } else {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            if #available(macOS 26.0, *), useGlass {
                content
                    .background {
                        if highlighted {
                            shape.fill(Color.accentColor.opacity(0.08))
                        } else {
                            shape.fill(Color.primary.opacity(0.015))
                        }
                    }
                    .glassEffect(.regular, in: shape)
                    .overlay {
                        if highlighted {
                            shape.strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                        }
                    }
            } else {
                content
                    .background {
                        shape.fill(
                            highlighted
                                ? Color.accentColor.opacity(0.10)
                                : Color.primary.opacity(0.04)
                        )
                    }
                    .overlay {
                        shape.strokeBorder(
                            highlighted ? Color.accentColor.opacity(0.32) : Color.primary.opacity(0.08),
                            lineWidth: 1
                        )
                    }
            }
        }
    }
}

extension View {
    func glassCardSurface(cornerRadius: CGFloat, highlighted: Bool = false, useGlass: Bool = true) -> some View {
        modifier(GlassCardSurface(cornerRadius: cornerRadius, highlighted: highlighted, useGlass: useGlass))
    }
}

private struct CompactHoverMetricCard: View {
    @ObservedObject var meter: Meter
    let index: Int
    let display: DeviceDisplay
    @ObservedObject private var hoverController = HoverChartController.shared

    var body: some View {
        MetricCard(
            meter: meter,
            index: index,
            display: display,
            expanded: false,
            isHoverHighlighted: hoverController.activeMetric == index
        )
    }
}

private struct MetricCard: View {
    @ObservedObject var meter: Meter
    let index: Int
    let display: DeviceDisplay
    let expanded: Bool
    var isHoverHighlighted = false

    private var reading: Reading { display.readings[index] }
    private var history: [Sample] { display.history[index].samples }
    private var scale: MetricScale { metricScales[index] }
    private var grade: MetricBand? { currentGrade(display, index) }
    private var tint: Color { grade?.tone.color ?? Color(red: 0.22, green: 0.76, blue: 0.56) }
    private var recentChange: Double? {
        guard expanded, !display.stale, let latest = history.last,
              let earlier = history.last(where: {
                  $0.segment == latest.segment && latest.id.timeIntervalSince($0.id) >= 600
              }), latest.id.timeIntervalSince(earlier.id) <= 660 else { return nil }
        return latest.value - earlier.value
    }

    private func formatted(_ value: Double) -> String {
        String(format: index == 3 || index == 4 ? "%.1f" : "%.0f", value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: expanded ? 12 : 7) {
            HStack(spacing: 5) {
                Text(expanded && index == 0 ? L10n.t("二氧化碳 CO₂", "Carbon Dioxide CO₂") : titles[index])
                    .font(expanded ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                if expanded { Spacer(minLength: 0) }
                MetricBadge(display: display, index: index, enabled: meter.airEnabled)
                if !expanded { Spacer(minLength: 0) }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                let parts = reading.text.split(separator: " ", maxSplits: 1)
                Text(parts.first.map(String.init) ?? "—")
                    .font(.system(size: expanded ? 35 : 23, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(display.stale ? Color.secondary : Color.primary)
                if parts.count == 2 {
                    Text(String(parts[1]))
                        .font(expanded ? .callout : .caption)
                        .foregroundStyle(.secondary)
                }
                if let change = recentChange {
                    Spacer(minLength: 3)
                    Text((change > 0 ? "+" : "") + formatted(change) + L10n.t(" / 10 分钟", " / 10m"))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            referenceScale
            if expanded {
                Divider().opacity(0.55)
                trend
            }
        }
        .padding(expanded ? 17 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if expanded {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            }
        }
        .overlay {
            if expanded {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
        .modifier(
            GlassCardSurface(
                cornerRadius: 13,
                highlighted: isHoverHighlighted,
                useGlass: !expanded && meter.popoverBackground == .liquid,
                enabled: !expanded
            )
        )
        .overlay {
            if !expanded {
                CardWindowHoverTracker(metricIndex: index, meter: meter)
                    .allowsHitTesting(false)
            }
        }
    }

    private var referenceScale: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                ForEach(scale.bands.indices, id: \.self) { offset in
                    let band = scale.bands[offset]
                    let start = offset == 0 ? 0 : scale.fraction(scale.bands[offset - 1].id)
                    let end = scale.fraction(band.id)
                    if end > start {
                        Capsule()
                            .fill(band.tone.color.opacity(display.stale ? 0.22 : 0.56))
                            .frame(width: max(0, width * (end - start) - 2), height: expanded ? 6 : 4)
                            .offset(x: width * start)
                    }
                }
                if let value = reading.number, !display.stale {
                    Capsule()
                        .fill(Color.primary)
                        .frame(width: 3, height: expanded ? 14 : 10)
                        .offset(x: max(0, width - 3) * scale.fraction(value))
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: expanded ? 14 : 10)
        .accessibilityHidden(true)
    }

    private var trend: some View {
        let range = meter.overviewRange
        let points = meter.points(
            for: MetricDetailTarget(device: meter.selection, historyKey: meter.currentHistoryKey, metric: index),
            range: range
        )
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(range.localizedTitle).font(.caption)
                Spacer(minLength: 0)
                if let low = points.map(\.minimum).min(), let high = points.map(\.maximum).max() {
                    Text("\(formatted(low))–\(formatted(high)) \(units[index])")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.secondary)
            if points.isEmpty {
                Text(L10n.t("等待读数", "Waiting"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 88)
            } else {
                AreaGradientTrendChart(
                    points: points,
                    metricIndex: index,
                    range: range,
                    accent: tint,
                    pulsePoint: meter.airEnabled && grade?.tone.pointPulse == true,
                    compact: true,
                    interactive: false
                )
                .frame(height: 88)
                .accessibilityLabel("\(titles[index])\(range.rawValue)走势")
            }
        }
    }
}

private struct LiquidSliderRow: View {
    let title: String
    @Binding var value: Double
    let defaultValue: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if #available(macOS 26.0, *) {
                let firstMid = min(0.5, defaultValue)
                let secondMid = max(0.5, defaultValue)
                Slider(value: $value, in: 0...1) {
                    EmptyView()
                } ticks: {
                    SliderTick(0.0)
                    SliderTick(firstMid)
                    SliderTick(secondMid)
                    SliderTick(1.0)
                }
                .tint(.accentColor)
            } else {
                Slider(value: $value, in: 0...1)
            }
        }
    }
}

struct LiquidGlassSegmentItem<Option: Hashable> {
    let title: String
    let value: Option
}

enum NativeSegmentedRoleKind {
    case tabs
    case valueSelection
}

struct LiquidGlassSegmentedBar<Option: Hashable>: NSViewRepresentable {
    let items: [LiquidGlassSegmentItem<Option>]
    @Binding var selection: Option
    var controlSize: NSControl.ControlSize = .large
    var distribution: NSSegmentedControl.Distribution = .fillEqually
    var roleKind: NativeSegmentedRoleKind = .tabs

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: items.map(\.title),
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.changed(_:))
        )
        control.controlSize = controlSize
        control.segmentDistribution = distribution
        if #available(macOS 26.0, *) {
            control.borderShape = .capsule
        }
        if #available(macOS 27.0, *) {
            control.role = (roleKind == .tabs) ? .tabs : .valueSelection
        }
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if let idx = items.firstIndex(where: { $0.value == selection }) {
            control.selectedSegment = idx
        }
        // Resolve AppKit's internal label layout before SwiftUI places the
        // control. A zero-sized first layout can leave the labels at (0, 0).
        control.sizeToFit()
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.parent = self
        if control.segmentCount != items.count {
            control.segmentCount = items.count
        }
        for (index, item) in items.enumerated() {
            if control.label(forSegment: index) != item.title {
                control.setLabel(item.title, forSegment: index)
            }
        }
        if control.controlSize != controlSize {
            control.controlSize = controlSize
        }
        if control.segmentDistribution != distribution {
            control.segmentDistribution = distribution
        }
        let selected = items.firstIndex(where: { $0.value == selection }) ?? -1
        if control.selectedSegment != selected { control.selectedSegment = selected }
    }

    final class Coordinator: NSObject {
        var parent: LiquidGlassSegmentedBar

        init(parent: LiquidGlassSegmentedBar) {
            self.parent = parent
        }

        @MainActor @objc func changed(_ sender: NSSegmentedControl) {
            let idx = sender.selectedSegment
            guard parent.items.indices.contains(idx) else { return }
            let newValue = parent.items[idx].value
            if parent.selection != newValue {
                parent.selection = newValue
            }
        }
    }
}

struct LiquidGlassMenuDropdown<MenuItems: View>: View {
    let title: String
    var statusDotColor: Color? = nil
    var fontSize: CGFloat = 12
    var minWidth: CGFloat? = nil
    var maxWidth: CGFloat? = nil
    var horizontalPadding: CGFloat = 9
    var verticalPadding: CGFloat = 3.5
    @ViewBuilder let menuItems: () -> MenuItems

    var body: some View {
        let menuView = Menu {
            menuItems()
        } label: {
            HStack(spacing: 7) {
                if let dot = statusDotColor {
                    Circle()
                        .fill(dot)
                        .frame(width: 7, height: 7)
                }
                Text(title)
                    .font(.system(size: fontSize, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 6)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(minWidth: minWidth, maxWidth: maxWidth, alignment: .leading)
        }
        .menuIndicator(.hidden)

        if #available(macOS 26.0, *) {
            menuView
                .menuStyle(.button)
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .fixedSize(horizontal: maxWidth == nil, vertical: false)
        } else if #available(macOS 14.0, *) {
            menuView
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .fixedSize(horizontal: maxWidth == nil, vertical: false)
        } else {
            menuView
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .fixedSize(horizontal: maxWidth == nil, vertical: false)
        }
    }
}

protocol AppearanceChoice: CaseIterable, Hashable {
    var title: String { get }
}
extension PopoverBackgroundStyle: AppearanceChoice {}
extension AppearanceSection: AppearanceChoice {}
extension ActivitySection: AppearanceChoice {}
extension PanelHome: AppearanceChoice {}

struct AppearanceChoices<Option: AppearanceChoice>: View {
    @Binding var selection: Option
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Option.allCases), id: \.self) { style in
                let selected = style == selection
                Button {
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.17)) { selection = style }
                } label: {
                    Text(style.title)
                        .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                        .lineLimit(1).minimumScaleFactor(0.82)
                        .frame(maxWidth: .infinity, minHeight: 25)
                        .background {
                            if selected {
                                Capsule().fill(.regularMaterial)
                                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6))
                                    .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: Capsule())
    }
}

private struct ModeGlassSwitcher: View {
    @ObservedObject var meter: Meter

    static func width(for meter: Meter) -> CGFloat {
        let segment: CGFloat = meter.language == .en ? 72 : 64
        return CGFloat(meter.tabLayout.visible.count) * segment + 8
    }

    var body: some View {
        let tabs = meter.tabLayout.visible
        // Keep one native control alive while changing pages. AppKit owns the
        // moving selection, pointer tracking and keyboard navigation.
        LiquidGlassSegmentedBar(
            items: tabs.map { .init(title: $0.title, value: $0) },
            selection: Binding(get: { meter.activeTab }, set: { meter.setActiveTab($0) }),
            controlSize: .large, distribution: .fillEqually, roleKind: .tabs
        )
        .frame(width: Self.width(for: meter), height: 28)
    }
}

@MainActor
private final class HoverFlagModel: ObservableObject {
    @Published var hovering = false
}

private struct CircularGlassIconButton: View {
    let symbol: String
    let helpText: String
    var disabled = false
    var highlighted = false
    let action: () -> Void
    @StateObject private var hoverState = HoverFlagModel()

    var body: some View {
        coreButton
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.14)) {
                    hoverState.hovering = hovering
                }
            }
            .overlay(alignment: .trailing) {
                if hoverState.hovering {
                    Text(helpText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(.regularMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
                        .fixedSize()
                        .padding(.trailing, 36)
                        .allowsHitTesting(false)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .trailing)))
                }
            }
            .zIndex(hoverState.hovering ? 20 : 0)
    }

    @ViewBuilder
    private var coreButton: some View {
        if #available(macOS 26.0, *) {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 31, height: 31)
                    .contentShape(Circle())
                    .background {
                        Circle().fill(.clear).glassEffect(.regular.interactive(), in: Circle())
                    }
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6))
            }
            .buttonStyle(.plain)
            .foregroundStyle(highlighted ? Color.accentColor : Color.primary)
            .accessibilityLabel(helpText)
            .disabled(disabled)
            .help(helpText)
        } else if #available(macOS 14.0, *) {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .disabled(disabled)
            .help(helpText)
        } else {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.bordered)
            .clipShape(Circle())
            .disabled(disabled)
            .help(helpText)
        }
    }
}

private struct QuitPillButton: View {
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let _ = l10n.language
        let label = HStack(spacing: 6) {
            Image(systemName: "power")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text(L10n.t("退出", "Quit"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.88))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)

        if #available(macOS 26.0, *) {
            Button {
                NSApp.terminate(nil)
            } label: {
                label
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
        } else if #available(macOS 14.0, *) {
            Button {
                NSApp.terminate(nil)
            } label: {
                label
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        } else {
            Button {
                NSApp.terminate(nil)
            } label: {
                label
            }
            .buttonStyle(.bordered)
            .clipShape(Capsule())
        }
    }
}

private struct SubtleExternalLinkButton: View {
    let title: String
    let url: URL
    var showArrow = true
    @StateObject private var hoverState = HoverFlagModel()

    var body: some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            HStack(spacing: 3) {
                Text(title)
                if showArrow {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 8.5, weight: .semibold))
                }
            }
            .font(.caption)
            .foregroundStyle(hoverState.hovering ? Color.primary.opacity(0.85) : Color.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(hoverState.hovering ? 0.07 : 0.0))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoverState.hovering = hovering
            }
        }
        .help(url.absoluteString)
    }
}

private struct IoTCloudStatusRow: View {
    let statusText: String
    var url: URL = CloudNode.china.webURL
    @StateObject private var hoverState = HoverFlagModel()

    private var suffixText: String {
        if statusText.hasPrefix("IoTCloud") {
            return String(statusText.dropFirst("IoTCloud".count))
        }
        return statusText.isEmpty ? "" : " · " + statusText
    }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                HStack(spacing: 2.5) {
                    Text("IoTCloud")
                        .underline(hoverState.hovering)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(hoverState.hovering ? Color.primary.opacity(0.85) : Color.secondary)
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) {
                    hoverState.hovering = hovering
                }
            }
            .help(L10n.t("打开 IoTCloud 网页 (\(url.absoluteString))", "Open IoTCloud (\(url.absoluteString))"))

            if !suffixText.isEmpty {
                Text(suffixText)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .font(.caption)
    }
}

struct TrafficLightCloseCircleButton: View {
    let action: () -> Void
    @StateObject private var hoverState = HoverFlagModel()

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color(red: 1.0, green: 0.373, blue: 0.341))
                    .frame(width: 20, height: 20)
                Circle()
                    .strokeBorder(Color.black.opacity(0.14), lineWidth: 0.5)
                    .frame(width: 20, height: 20)
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Color.black.opacity(hoverState.hovering ? 0.72 : 0.48))
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoverState.hovering = hovering
            }
        }
        .help(L10n.t("关闭", "Close"))
    }
}

private struct SensorGlassSelector: View {
    @ObservedObject var meter: Meter
    let expanded: Bool

    private var currentTitle: String {
        let display = meter.displayed
        if let preferred = meter.preferred, let chosen = meter.devices[preferred] {
            return chosen.name.isEmpty ? preferred : chosen.name
        }
        if !display.name.isEmpty {
            return L10n.t("自动选择 · ", "Auto · ") + display.name
        }
        return L10n.t("自动选择", "Auto")
    }

    private var statusColor: Color {
        meter.displayed.channel == .offline
            ? Color(red: 0.92, green: 0.34, blue: 0.33)
            : Color(red: 0.22, green: 0.78, blue: 0.45)
    }

    var body: some View {
        let _ = meter.language
        LiquidGlassMenuDropdown(
            title: currentTitle,
            statusDotColor: statusColor,
            fontSize: expanded ? 13 : 12,
            minWidth: expanded ? 210 : 176,
            horizontalPadding: expanded ? 10 : 8,
            verticalPadding: expanded ? 4 : 3
        ) {
            Button {
                meter.select("")
            } label: {
                let autoLabel = L10n.t("自动选择", "Auto")
                if meter.preferred == nil {
                    Label(autoLabel, systemImage: "checkmark")
                } else {
                    Text(autoLabel)
                }
            }
            if !meter.deviceIDs.isEmpty {
                Divider()
                ForEach(meter.deviceIDs, id: \.self) { id in
                    let title = meter.devices[id]?.name ?? id
                    Button {
                        meter.select(id)
                    } label: {
                        if meter.preferred == id {
                            Label(title, systemImage: "checkmark")
                        } else {
                            Text(title)
                        }
                    }
                }
            }
        }
    }
}

private struct AdaptivePrimaryButton: View {
    let title: String
    var loading = false
    var compact = false
    let action: () -> Void

    var body: some View {
        let content = HStack(spacing: 5) {
            if loading {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
                    .frame(width: 12, height: 12)
            }
            Text(title)
                .font(compact ? .system(size: 12, weight: .medium) : .system(size: 13, weight: .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 5 : 6)
        .padding(.vertical, compact ? 1.5 : 2)

        if #available(macOS 26.0, *) {
            Button(action: action) { content }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .disabled(loading)
        } else if #available(macOS 14.0, *) {
            Button(action: action) { content }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(loading)
        } else {
            Button(action: action) { content }
                .buttonStyle(.borderedProminent)
                .clipShape(Capsule())
                .disabled(loading)
        }
    }
}

private struct AdaptiveCompactActionButton: View {
    let title: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        let content = Text(title)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)

        if #available(macOS 26.0, *) {
            Button(action: action) {
                content.padding(.horizontal, 8).padding(.vertical, 4)
                    .background { Capsule().fill(.clear).glassEffect(.regular.interactive(), in: Capsule()) }
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.13), lineWidth: 0.6))
            }
                .buttonStyle(.plain)
                .disabled(disabled)
        } else if #available(macOS 14.0, *) {
            Button(action: action) { content }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .disabled(disabled)
        } else {
            Button(action: action) { content }
                .buttonStyle(.bordered)
                .clipShape(Capsule())
                .disabled(disabled)
        }
    }
}

private struct ExactRectangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect)
    }
}

private struct AboutOutlineButton: View {
    let symbol: String
    let title: String
    let action: () -> Void
    @StateObject private var hoverState = HoverFlagModel()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.primary.opacity(hoverState.hovering ? 1.0 : 0.86))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        hoverState.hovering
                            ? Color.primary.opacity(0.08)
                            : Color(nsColor: .controlBackgroundColor).opacity(0.75)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(hoverState.hovering ? 0.22 : 0.14), lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoverState.hovering = hovering
            }
        }
    }
}

private struct ConnectionEntryPill: View {
    let title: String
    var badge: String? = nil
    let online: Bool
    let onDelete: () -> Void
    @StateObject private var deleteHover = HoverFlagModel()

    private var dotColor: Color {
        online
            ? Color(red: 0.22, green: 0.78, blue: 0.45)
            : Color(red: 0.92, green: 0.34, blue: 0.33)
    }

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)

            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)

            if let badge, !badge.isEmpty {
                Text(badge)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }

            Spacer(minLength: 6)

            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(deleteHover.hovering ? Color.primary : Color.secondary)
                    .frame(width: 18, height: 18)
                    .background(
                        Circle()
                            .fill(Color.primary.opacity(deleteHover.hovering ? 0.12 : 0.0))
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) {
                    deleteHover.hovering = hovering
                }
            }
            .help(L10n.t("删除", "Remove"))
        }
        .padding(.leading, 11)
        .padding(.trailing, 7)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.075), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
        )
    }
}

@MainActor
private final class FocusClearGuard: ObservableObject {
    var allowFocusClear = false
}

private struct CloudUsernameField: View {
    let defaultUsername: String
    @Binding var text: String
    @Binding var usingDefault: Bool
    var disabled: Bool = false
    @FocusState private var isFocused: Bool
    @StateObject private var focusGuard = FocusClearGuard()

    var body: some View {
        ZStack(alignment: .leading) {
            TextField(defaultUsername.isEmpty ? L10n.t("MQTT 用户名", "MQTT Username") : "", text: $text)
                .textFieldStyle(.roundedBorder)
                .disabled(disabled)
                .focused($isFocused)

            if usingDefault && !defaultUsername.isEmpty && text.isEmpty {
                Text(defaultUsername)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary.opacity(0.72))
                    .lineLimit(1)
                    .padding(.leading, 8)
                    .allowsHitTesting(false)
            }
        }
        .simultaneousGesture(
            TapGesture().onEnded {
                if usingDefault {
                    usingDefault = false
                }
            }
        )
        .onAppear {
            focusGuard.allowFocusClear = false
            if usingDefault && isFocused {
                isFocused = false
            }
            DispatchQueue.main.async { [focusGuard] in
                focusGuard.allowFocusClear = true
            }
        }
        .onChange(of: isFocused) { focused in
            if focused && usingDefault {
                if focusGuard.allowFocusClear {
                    usingDefault = false
                } else {
                    isFocused = false
                }
            }
        }
        .onChange(of: text) { newValue in
            if !newValue.isEmpty && usingDefault {
                usingDefault = false
            }
        }
    }
}

private struct AdaptiveSecondaryButton: View {
    let title: String
    var isCancel = false
    let action: () -> Void

    var body: some View {
        let content = Text(title)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
        if #available(macOS 26.0, *) {
            if isCancel {
                Button(action: action) { content }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .keyboardShortcut(.cancelAction)
            } else {
                Button(action: action) { content }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
            }
        } else if #available(macOS 14.0, *) {
            if isCancel {
                Button(action: action) { content }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .keyboardShortcut(.cancelAction)
            } else {
                Button(action: action) { content }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        } else {
            if isCancel {
                Button(title, action: action)
                    .buttonStyle(.bordered)
                    .clipShape(Capsule())
                    .keyboardShortcut(.cancelAction)
            } else {
                Button(title, action: action)
                    .buttonStyle(.bordered)
                    .clipShape(Capsule())
            }
        }
    }
}

private struct PopoverGaussianBlurEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct PopoverBackgroundSurface: View {
    let style: PopoverBackgroundStyle

    var body: some View {
        switch style {
        case .liquid:
            Color(nsColor: .windowBackgroundColor).opacity(0.44)
                .ignoresSafeArea()
        case .normal:
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()
        case .blur:
            ZStack {
                PopoverGaussianBlurEffect()
                Color(nsColor: .windowBackgroundColor).opacity(0.42)
            }
            .ignoresSafeArea()
        }
    }
}

private struct SettingsCategoryItemButton: View {
    let title: String
    let isSelected: Bool
    let vertical: Bool
    let action: () -> Void
    @StateObject private var hoverState = HoverFlagModel()

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: vertical ? 14 : 13, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(
                    isSelected
                        ? Color.primary
                        : Color.secondary.opacity(hoverState.hovering ? 0.88 : 0.54)
                )
                .padding(.vertical, vertical ? 3 : 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoverState.hovering = hovering
            }
        }
    }
}

private struct SettingsSubchoices<Option: AppearanceChoice>: View {
    @Binding var selection: Option
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        HStack(spacing: 22) {
            Spacer(minLength: 0)
            ForEach(Array(Option.allCases), id: \.self) { item in
                SettingsCategoryItemButton(title: item.title, isSelected: selection == item, vertical: false) {
                    withAnimation(reduce ? nil : .easeOut(duration: 0.16)) { selection = item }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct SettingsCategorySelector: View {
    @Binding var selection: SettingsCategory
    let vertical: Bool
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let _ = l10n.language
        if vertical {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(SettingsCategory.allCases) { category in
                    SettingsCategoryItemButton(
                        title: category.title,
                        isSelected: selection == category,
                        vertical: true
                    ) {
                        withAnimation(.easeOut(duration: 0.16)) {
                            selection = category
                        }
                    }
                }
            }
            .frame(width: 84, alignment: .leading)
        } else {
            HStack(spacing: 22) {
                Spacer(minLength: 0)
                ForEach(SettingsCategory.allCases) { category in
                    SettingsCategoryItemButton(
                        title: category.title,
                        isSelected: selection == category,
                        vertical: false
                    ) {
                        withAnimation(.easeOut(duration: 0.16)) {
                            selection = category
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct SettingsSwitchRow: View {
    let title: String
    @Binding var isOn: Bool
    var disabled = false

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(disabled ? .secondary : .primary)
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(disabled)
                .accessibilityLabel(title)
        }
    }
}

private struct ReadingIconSwitch: View {
    @ObservedObject var awake: AwakeManager
    var body: some View {
        SettingsSwitchRow(title: L10n.t("显示常醒状态", "Show Awake Status"), isOn: Binding(get: { awake.showMenuBarLED }, set: { awake.setStatusVisible($0) }))
    }
}

private struct AppIconPickerRow: View {
    @Binding var selection: AppIconChoice
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let _ = l10n.language
        HStack(alignment: .center, spacing: 12) {
            Text(L10n.t("应用图标", "App Icon"))
                .font(.system(size: 13))
            Spacer(minLength: 8)
            HStack(spacing: 5) {
                ForEach(AppIconChoice.allCases) { choice in
                    let isSelected = selection == choice
                    VStack(spacing: 4) {
                        Button {
                            withAnimation(.easeOut(duration: 0.14)) {
                                selection = choice
                            }
                        } label: {
                            Group {
                                if let nsImage = choice.image {
                                    Image(nsImage: nsImage)
                                        .resizable()
                                        .interpolation(.high)
                                        .aspectRatio(contentMode: .fit)
                                } else {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color.secondary.opacity(0.2))
                                }
                            }
                            .frame(width: 40, height: 40)
                            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help(choice.title)
                        .accessibilityLabel(choice.title)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])

                        Circle()
                            .fill(isSelected ? Color.accentColor : Color.clear)
                            .frame(width: 5, height: 5)
                    }
                }
            }
        }
    }
}

struct Panel: View {
    @ObservedObject var meter: Meter
    var openMainWindow: (() -> Void)? = nil
    var expanded = false
    var chromeMargin: CGFloat = 20
    var topMargin: CGFloat = 10
    var bottomMargin: CGFloat = 20

    private static let openWindowSymbol: String = {
        if NSImage(systemSymbolName: "app.grid.2x2", accessibilityDescription: nil) != nil {
            return "app.grid.2x2"
        }
        return "square.grid.2x2"
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: expanded ? 16 : 12) {
            if !expanded {
                HStack(alignment: .center, spacing: 6) {
                    ModeGlassSwitcher(meter: meter)
                    Spacer(minLength: 4)
                    if let openMainWindow {
                        CircularGlassIconButton(
                            symbol: Self.openWindowSymbol,
                            helpText: L10n.t("打开大窗口", "Open Window")
                        ) {
                            HoverChartController.shared.hideImmediately()
                            openMainWindow()
                        }
                    }
                    CircularGlassIconButton(
                        symbol: meter.editing ? "gearshape.fill" : "gearshape",
                        helpText: AppTab.settings.title, highlighted: meter.editing
                    ) { meter.toggleSettings() }
                    .foregroundStyle(meter.editing ? Color.accentColor : Color.primary)
                    CircularGlassIconButton(
                        symbol: "power",
                        helpText: L10n.t("关闭应用", "Quit App")
                    ) {
                        NSApp.terminate(nil)
                    }
                }
            }

            if expanded {
                selectedPage
            } else {
                // Transition only the page. The native slider must keep the
                // same NSView and tracking session when a tab changes.
                selectedPage
                    .id(meter.activeTab)
                    .transition(.opacity.combined(with: .offset(y: 5)))
            }

            if meter.activeTab != .air || meter.hasAnyDataSource || !meter.devices.isEmpty { footerSection }
        }
        .padding(.horizontal, expanded ? chromeMargin : 16)
        .padding(.top, expanded ? topMargin : 14)
        .padding(.bottom, expanded ? bottomMargin : 14)
        .frame(width: expanded ? nil : max(362, ModeGlassSwitcher.width(for: meter) + 162))
        .frame(maxWidth: expanded ? .infinity : nil, alignment: .leading)
        .background {
            if !expanded {
                PopoverBackgroundSurface(style: meter.popoverBackground)
            }
        }
    }

    @ViewBuilder
    private var selectedPage: some View {
        switch meter.activeTab {
        case .air:
            if meter.hasAnyDataSource || !meter.devices.isEmpty {
                readingsContent
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "sensor.fill").font(.largeTitle).foregroundStyle(Color.accentColor)
                    Text(L10n.t("连接大金空气传感器", "Connect a Daikin air sensor")).font(.headline)
                    Text(L10n.t("通过局域网或 IoTCloud 连接设备，查看空气质量和历史趋势。", "Connect over your local network or IoTCloud to see air quality and history."))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button(L10n.t("前往连接设置", "Open Connection Settings")) {
                        meter.activitySection = .connection
                        meter.settingsCategory = .activity
                        meter.setActiveTab(.settings)
                    }.buttonStyle(.borderedProminent)
                }.multilineTextAlignment(.center).padding(22).frame(maxWidth: .infinity)
            }
        case .awake:
            let dashboard = AwakeDashboardView(awake: meter.awake, expanded: expanded,
                                               cardStyle: meter.awakeCardStyle)
            if expanded { dashboard }
            else { FittedSettingsPane { dashboard } }
        case .traffic:
            TrafficDashboardView(
                traffic: meter.traffic,
                expanded: expanded,
                cardStyle: meter.awakeCardStyle,
                openMainWindow: openMainWindow
            )
        case .quota:
            let dashboard = QuotaDashboard(monitor: meter.quota, expanded: expanded, style: meter.awakeCardStyle)
            if expanded { dashboard }
            else { FittedSettingsPane { dashboard } }
        case .settings:
            settingsContent
        }
    }

    @ViewBuilder
    private var footerSection: some View {
        let display = meter.displayed
        if expanded {
            if meter.activeTab == .air {
                let cloudLine = (!meter.cloudStatus.isEmpty && meter.cloudStatus != display.detail)
                    ? meter.cloudStatus : ""
                HStack(alignment: .center, spacing: 14) {
                    IoTCloudStatusRow(statusText: cloudLine, url: meter.activeCloudWebURL)
                    if let url = meter.activeLANURL {
                        SubtleExternalLinkButton(title: L10n.t("设备网页", "Device Web"), url: url)
                    }
                    Spacer()
                }
                .padding(.top, 4)
            }
        } else {
            if meter.activeTab == .air {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 10) {
                        if !meter.cloudStatus.isEmpty && meter.cloudStatus != display.detail {
                            IoTCloudStatusRow(statusText: meter.cloudStatus, url: meter.activeCloudWebURL)
                        } else {
                            Text(meter.airEnabled ? display.detail : L10n.t("空气监测已关闭", "Air monitoring paused"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        if let url = meter.activeLANURL {
                            SubtleExternalLinkButton(title: L10n.t("设备网页", "Device Web"), url: url)
                                .padding(.trailing, -6)
                        }
                    }
                }
            }
        }
    }

    private var airHeroStatusCard: some View {
        let display = meter.displayed
        let activeGreen = Color(red: 0.22, green: 0.78, blue: 0.45)
        let warningAmber = Color(red: 0.94, green: 0.65, blue: 0.18)
        let ledState: AwakeLEDState = !meter.airEnabled ? .off : (display.stale ? .warning : .active)
        let badgeColor: Color = !meter.airEnabled ? .secondary : (display.stale ? warningAmber : activeGreen)
        let badgeText: String = {
            guard meter.airEnabled else { return L10n.t("已关闭", "Off") }
            if display.stale {
                return display.detail.isEmpty ? L10n.t("离线", "Offline") : display.detail
            }
            return L10n.t("\(display.channel.statusTitle) · 监测中", "\(display.channel.statusTitle) · Active")
        }()

        return HStack(alignment: .center, spacing: expanded ? 14 : 10) {
            AwakeLEDDot(state: ledState, size: expanded ? 12 : 10)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(L10n.t("空气", "Air"))
                        .font(expanded ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
                    Text(badgeText)
                        .font(.system(size: expanded ? 11.5 : 10.5, weight: .semibold))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(badgeColor.opacity(0.13), in: Capsule())
                        .lineLimit(1)
                }
                if expanded {
                    Text(
                        meter.airEnabled
                            ? L10n.t(
                                "采样间隔：\(refreshPresetLabel(meter.refreshInterval)) · 支持局域网与 IoTCloud 自动优选",
                                "Interval: \(refreshPresetLabel(meter.refreshInterval)) · Auto LAN & IoTCloud"
                            )
                            : L10n.t(
                                "已停止局域网与 IoTCloud 后台轮询，本地历史曲线仍可查看",
                                "LAN & IoTCloud polling stopped; local history remains viewable"
                            )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if expanded {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(meter.airEnabled ? refreshPresetLabel(meter.refreshInterval) : "—")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(meter.airEnabled ? .primary : .secondary)
                    Text(meter.airEnabled ? L10n.t("轮询周期", "Poll Interval") : L10n.t("已暂停轮询", "Polling Off"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.trailing, 6)
            }

            AwakeActionPillButton(
                title: meter.airEnabled ? L10n.t("关闭", "Turn Off") : L10n.t("开启", "Turn On"),
                symbol: meter.airEnabled ? "pause.circle.fill" : "aqi.medium",
                prominent: !meter.airEnabled,
                tint: activeGreen,
                compact: !expanded
            ) {
                withAnimation(.easeInOut(duration: 0.16)) {
                    meter.airEnabled.toggle()
                }
            }
        }
        .padding(expanded ? 16 : 12)
        .awakeCardSurface(cornerRadius: expanded ? 16 : 13, highlighted: meter.airEnabled, style: meter.awakeCardStyle)
    }

    private var readingsContent: some View {
        let display = meter.displayed
        return VStack(alignment: .leading, spacing: expanded ? 14 : 10) {
            airHeroStatusCard

            HStack(alignment: .center, spacing: expanded ? 12 : 8) {
                SensorGlassSelector(meter: meter, expanded: expanded)
                Spacer(minLength: 4)
                if expanded {
                    HistoryRangeSwitcher(selection: $meter.overviewRange, compact: true)
                        .frame(width: 248)
                    Text(meter.airEnabled ? display.detail : L10n.t("已暂停", "Paused"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                CircularGlassIconButton(
                    symbol: "arrow.clockwise",
                    helpText: L10n.t("刷新", "Refresh"),
                    disabled: meter.busy || !meter.airEnabled
                ) {
                    Task { await meter.refresh() }
                }
            }

            let columns = expanded
                ? [GridItem(.adaptive(minimum: 245), spacing: 14, alignment: .top)]
                : [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
            LazyVGrid(columns: columns, alignment: .leading, spacing: expanded ? 14 : 8) {
                ForEach(metricOrder, id: \.self) { index in
                    if expanded {
                        Button { meter.showDetail(index) } label: {
                            MetricCard(meter: meter, index: index, display: display, expanded: true)
                        }
                        .buttonStyle(.plain)
                        .disabled(meter.selection.isEmpty)
                    } else {
                        CompactHoverMetricCard(
                            meter: meter,
                            index: index,
                            display: display
                        )
                    }
                }
            }
            .opacity(meter.airEnabled ? 1.0 : 0.62)
        }
    }

    @ViewBuilder
    private var settingsContent: some View {
        if expanded {
            HStack(alignment: .top, spacing: 32) {
                SettingsCategorySelector(selection: $meter.settingsCategory, vertical: true)
                    .padding(.top, 2)
                activeSettingsPane
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 4)
            .padding(.bottom, 6)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                SettingsCategorySelector(selection: $meter.settingsCategory, vertical: false)
                    .padding(.top, 2)
                FittedSettingsPane { activeSettingsPane }
                    .id(meter.settingsCategory)
            }
        }
    }

    @ViewBuilder
    private var activeSettingsPane: some View {
        switch meter.settingsCategory {
        case .activity:
            VStack(alignment: .leading, spacing: 14) {
                SettingsSubchoices(selection: $meter.activitySection)
                if meter.activitySection == .display { dynamicDisplaySettings }
                else { connectionSettingsPane }
            }
        case .appearance:
            appearanceSettingsPane
        case .other:
            otherSettingsPane
        case .about:
            aboutSettingsPane
        }
    }

    private var connectionSettingsPane: some View {
        let _ = meter.language
        let channel = meter.displayed.channel
        let statusColor = channel == .offline
            ? Color(red: 0.92, green: 0.34, blue: 0.33)
            : Color(red: 0.22, green: 0.78, blue: 0.45)

        return VStack(alignment: .leading, spacing: 14) {
            Label(L10n.t("这里仅用于连接大金空气传感器。使用其他功能无需连接。", "These settings are only for Daikin air sensors. Other features work without one."), systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text(L10n.t("当前连接状态", "Connection Status"))
                        .font(.system(size: 13))
                    Spacer(minLength: 8)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 7, height: 7)
                        Text(channel.statusTitle)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(channel == .offline ? statusColor : .primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(statusColor.opacity(0.12), in: Capsule())
                }

                HStack(spacing: 10) {
                    Text(L10n.t("数据源", "Data Source"))
                        .font(.system(size: 13))
                    Spacer(minLength: 8)
                    LiquidGlassMenuDropdown(
                        title: meter.dataSourceButtonTitle,
                        fontSize: 12.5,
                        minWidth: 136,
                        maxWidth: expanded ? 280 : 210
                    ) {
                        if !meter.hasAnyDataSource {
                            Button(L10n.t("请先添加 IoTCloud的MQTT 或 局域网地址", "Add an IoTCloud MQTT account or LAN address first")) {}
                                .disabled(true)
                            Divider()
                            Button(L10n.t("自动", "Auto")) {}
                                .disabled(true)
                            Button(L10n.t("局域网", "LAN")) {}
                                .disabled(true)
                            Button("IoTCloud") {}
                                .disabled(true)
                        } else {
                            let autoTitle = L10n.t("自动（\(meter.autoResolvedSourceLabel)）", "Auto (\(meter.autoResolvedSourceLabel))")
                            Button {
                                meter.selectDataSource(.auto)
                            } label: {
                                if meter.dataSource == .auto {
                                    Label(autoTitle, systemImage: "checkmark")
                                } else {
                                    Text(autoTitle)
                                }
                            }

                            Divider()

                            if meter.lanEntries.isEmpty {
                                Button(L10n.t("局域网", "LAN")) {}
                                    .disabled(true)
                            } else {
                                ForEach(meter.lanEntries) { entry in
                                    let label = L10n.t("局域网 · \(entry.displayAddress)", "LAN · \(entry.displayAddress)")
                                    Button {
                                        meter.selectDataSource(.lan(entry.id))
                                    } label: {
                                        if meter.dataSource == .lan(entry.id) {
                                            Label(label, systemImage: "checkmark")
                                        } else {
                                            Text(label)
                                        }
                                    }
                                }
                            }

                            Divider()

                            if meter.cloudAccounts.isEmpty {
                                Button("IoTCloud") {}
                                    .disabled(true)
                            } else {
                                ForEach(meter.cloudAccounts) { account in
                                    let label = "IoTCloud · \(meter.cloudOptionLabel(for: account))"
                                    Button {
                                        meter.selectDataSource(.cloud(account.id))
                                    } label: {
                                        if meter.dataSource == .cloud(account.id) {
                                            Label(label, systemImage: "checkmark")
                                        } else {
                                            Text(label)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Divider().opacity(0.45)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    Text(L10n.t("局域网传感器", "LAN Sensors"))
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    AdaptiveCompactActionButton(
                        title: meter.isAddingLAN ? L10n.t("取消", "Cancel") : L10n.t("添加地址", "Add Address"),
                        disabled: meter.lanAddingBusy
                    ) {
                        meter.toggleAddingLAN()
                    }
                }

                if !meter.lanEntries.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(meter.lanEntries) { entry in
                            ConnectionEntryPill(
                                title: entry.displayAddress,
                                online: meter.lanOnline[entry.id] ?? true
                            ) {
                                meter.removeLANEndpoint(entry.id)
                            }
                        }
                    }
                }

                if meter.isAddingLAN {
                    HStack(spacing: 8) {
                        TextField(L10n.t("例如 192.168.1.35", "e.g. 192.168.1.35"), text: $meter.lanDraftAddress)
                            .textFieldStyle(.roundedBorder)
                            .disabled(meter.lanAddingBusy)
                            .onSubmit {
                                meter.submitLANAddress()
                            }
                        AdaptivePrimaryButton(
                            title: L10n.t("保存并刷新", "Save & Refresh"),
                            loading: meter.lanAddingBusy,
                            compact: true
                        ) {
                            meter.submitLANAddress()
                        }
                    }
                    if !meter.lanError.isEmpty {
                        Text(meter.lanError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            Divider().opacity(0.45)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 4) {
                    SubtleExternalLinkButton(title: "IoTCloud", url: meter.cloudDraftNode.webURL)
                        .font(.subheadline.weight(.semibold))
                        .padding(.leading, -6)

                    Menu {
                        ForEach(CloudNode.allCases) { node in
                            Button {
                                meter.cloudDraftNode = node
                            } label: {
                                if meter.cloudDraftNode == node {
                                    Label(node.menuTitle, systemImage: "checkmark")
                                } else {
                                    Text(node.menuTitle)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text("· \(meter.cloudDraftNode.shortTitle)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(.secondary.opacity(0.8))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Color.primary.opacity(0.05), in: Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .disabled(meter.cloudAddingBusy)

                    Spacer(minLength: 6)

                    AdaptiveCompactActionButton(
                        title: meter.isAddingCloud ? L10n.t("取消", "Cancel") : L10n.t("添加MQTT", "Add MQTT"),
                        disabled: meter.cloudAddingBusy
                    ) {
                        meter.toggleAddingCloud()
                    }
                }

                Text(L10n.t("自动发现账号下的大金设备。", "Auto-discover Daikin sensors under your account."))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !meter.cloudAccounts.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(meter.cloudAccounts) { account in
                            ConnectionEntryPill(
                                title: account.username,
                                badge: account.node.badgeTitle,
                                online: meter.cloudOnline[account.id] ?? true
                            ) {
                                meter.removeCloudAccount(account.id)
                            }
                        }
                    }
                }

                if meter.isAddingCloud {
                    CloudUsernameField(
                        defaultUsername: meter.defaultCloudUsername,
                        text: $meter.cloudDraftUsername,
                        usingDefault: $meter.cloudUsingDefaultUsername,
                        disabled: meter.cloudAddingBusy
                    )
                    SecureField(L10n.t("MQTT 密码（仅本次运行有效）", "MQTT Password (session only)"), text: $meter.cloudDraftPassword)
                        .textFieldStyle(.roundedBorder)
                        .disabled(meter.cloudAddingBusy)
                        .onSubmit {
                            meter.submitCloudAccount()
                        }
                    if !meter.cloudError.isEmpty {
                        Text(meter.cloudError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    AdaptivePrimaryButton(
                        title: L10n.t("保存并刷新", "Save & Refresh"),
                        loading: meter.cloudAddingBusy
                    ) {
                        meter.submitCloudAccount()
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private var appearanceSettingsPane: some View {
        let _ = meter.language
        return VStack(alignment: .leading, spacing: 12) {
            SettingsSubchoices(selection: $meter.appearanceSection)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L10n.t("外观分类", "Appearance section"))
            switch meter.appearanceSection {
            case .menuBar: menuBarAppearance
            case .notch: notchAppearance
            case .general: generalAppearance
            }
        }
    }

    private var menuBarAppearance: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(L10n.t("状态栏显示", "Menu Bar Display"))
                    .font(.system(size: 13))
                Spacer(minLength: 8)
                LiquidGlassMenuDropdown(
                    title: meter.menuReading.title,
                    fontSize: 12.5,
                    minWidth: 118
                ) {
                    ForEach(MenuReading.allCases) { choice in
                        Button {
                            meter.menuReading = choice
                        } label: {
                            if meter.menuReading == choice {
                                Label(choice.title, systemImage: "checkmark")
                            } else {
                                Text(choice.title)
                            }
                        }
                    }
                }
            }

            if meter.menuReading == .quota {
                MenuQuotaSettings(monitor: meter.quota)
            }
            HStack {
                Text(L10n.t("状态栏图标", "Menu Bar Icon"))
                Spacer()
                ForEach([true,false], id: \.self) { ribbon in
                    Button { meter.ribbonIcon = ribbon } label: {
                        VStack(spacing: 4) {
                            SkylightMenuBarGlyph(ribbon: ribbon, size: 23)
                                .frame(width: 40, height: 36)
                            Circle().fill(meter.ribbonIcon == ribbon ? Color.accentColor : .clear).frame(width: 5, height: 5)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .help(ribbon ? L10n.t("光环", "Ribbon") : L10n.t("拱窗", "Arch"))
                }
            }
            if meter.menuReading != .iconOnly {
                SettingsSwitchRow(title: L10n.t("读数旁显示图标", "Icon Beside Readings"), isOn: $meter.showReadingIcon)
            }
            ReadingIconSwitch(awake: meter.awake)

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("状态栏窗口背景", "Popover Background"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                AppearanceChoices(selection: $meter.popoverBackground)
                .frame(height: 28)
            }
        }
    }

    private var generalAppearance: some View {
        VStack(alignment: .leading, spacing: 12) {
            if expanded || meter.syncThemes {
                HStack(spacing: 10) {
                    Text(L10n.t("主题", "Theme"))
                        .font(.system(size: 13))
                    Spacer(minLength: 8)
                    ThemeSegmentedPicker(selection: $meter.windowTheme)
                }
                .zIndex(10)
            }

            if expanded {
                SettingsSwitchRow(title: L10n.t("同步状态栏窗口主题", "Sync menu bar window theme"), isOn: $meter.syncThemes)
                    .help(L10n.t("关闭后，状态栏窗口跟随系统。", "When off, the menu bar window follows the system."))
                HStack(spacing: 10) {
                    Text(L10n.t("边缘遮罩强度", "Edge shading"))
                    Slider(value: $meter.edgeStrength, in: 0...1).accessibilityLabel(L10n.t("边缘遮罩强度", "Edge shading"))
                    Text("\(Int((meter.edgeStrength * 100).rounded()))%")
                        .monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                }.font(.system(size: 12))
            }

            SettingsSwitchRow(title: L10n.t("在程序坞显示图标", "Show Dock Icon"), isOn: $meter.showDockIcon)

            AppIconPickerRow(selection: $meter.appIcon)

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("常醒、流量与额度材质", "Dashboard Card Material"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                AppearanceChoices(selection: $meter.awakeCardStyle)
                .frame(height: 28)
            }
        }
    }

    private var dynamicDisplaySettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 9) {
                SettingsSwitchRow(title: L10n.t("内建屏幕刘海面板", "Built-in Notch Panel"), isOn: $meter.notchEnabled)
                SettingsSwitchRow(title: L10n.t("无刘海屏幕顶部把手", "Top Handle on Displays Without a Notch"),
                                  isOn: $meter.edgeHandleEnabled)
                Text(L10n.t("外接屏和无刘海屏幕上，将指针移到屏幕顶边正中，停留约半秒展开。移开自动收起。",
                            "On external or notchless displays, hold the pointer at the top center edge for half a second. Move away to hide."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            IslandOptions(meter: meter)
            Divider()
            VStack(alignment: .leading, spacing: 9) {
                Text(L10n.t("面板内容与交互", "Panel content and controls")).font(.headline)
                SettingsSwitchRow(title: L10n.t("显示 AI 额度页", "Show AI Quota Page"), isOn: $meter.notchShowQuota)
                if meter.notchShowQuota {
                    DynamicQuotaOptions(monitor: meter.quota)
                    Divider()
                }
                SettingsSwitchRow(title: L10n.t("显示实时网速", "Show Live Speed"), isOn: $meter.notchShowTraffic)
                SettingsSwitchRow(title: L10n.t("触控板震动", "Trackpad Haptics"), isOn: $meter.notchHaptics)
                Text(L10n.t("刘海和顶部把手在展开、切页时轻震。悬浮球只在切页时轻震。", "The notch and handle give feedback on open and page changes. The orb only gives feedback on page changes."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if meter.notchShowQuota || meter.islandEnabled {
                    Text(L10n.t("默认首页", "Default Page")).font(.system(size: 13))
                    AppearanceChoices(selection: $meter.panelHome).frame(height: 28)
                    Text(meter.panelHome == .tasks
                         ? L10n.t("有 Codex 任务时优先展开 AI，空闲时显示空气。", "Open AI during Codex tasks and Air when idle.")
                         : L10n.t("刘海、顶部把手和悬浮球共用。系统实时活动也会优先显示所选内容。", "Shared by the notch, top handle and orb. Live Activities also prioritize this content."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var notchAppearance: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsSwitchRow(title: L10n.t("面板投影", "Panel Shadow"), isOn: $meter.notchShadow)
            HStack(spacing: 10) {
                Text(L10n.t("面板外观", "Panel Style"))
                    .font(.system(size: 13))
                Spacer(minLength: 8)
                LiquidGlassMenuDropdown(
                    title: meter.notchStyle.title,
                    fontSize: 12.5,
                    minWidth: 136
                ) {
                    ForEach(NotchStyle.allCases) { style in
                        Button {
                            meter.notchStyle = style
                        } label: {
                            if meter.notchStyle == style {
                                Label(style.title, systemImage: "checkmark")
                            } else {
                                Text(style.title)
                            }
                        }
                    }
                }
            }
            SettingsSwitchRow(title: L10n.t("预览效果", "Preview"), isOn: $meter.notchPreview)
                .onDisappear { meter.notchPreview = false }
            if meter.notchStyle == .liquid {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L10n.t("液态玻璃调节", "Liquid Glass Tuning"))
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Button(L10n.t("恢复默认", "Reset")) { meter.resetLiquidGlassDefaults() }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                    if #available(macOS 14, *), !meter.refractionPermission {
                        AdaptiveSecondaryButton(title: L10n.t("授权屏幕录制以启用实时边缘折射…", "Grant Screen Recording for Live Refraction…")) {
                            meter.enableNotchRefraction()
                        }
                        Text(L10n.t("授权后可实时采样并折射面板边缘画面；修改权限后请重启应用。", "Allows real-time edge sampling & refraction; relaunch after granting permission."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    LiquidSliderRow(title: L10n.t("背景压暗", "Darkening"), value: $meter.liquidDarkening,
                                    defaultValue: Meter.defaultLiquidDarkening)
                    LiquidSliderRow(title: L10n.t("高斯模糊", "Gaussian Blur"), value: $meter.liquidBlur,
                                    defaultValue: Meter.defaultLiquidBlur)
                    LiquidSliderRow(title: L10n.t("顶部黑晕", "Top Halo"), value: $meter.liquidHalo,
                                    defaultValue: Meter.defaultLiquidHalo)
                }
                .padding(.top, 2)
            }
        }
    }

    private static let appVersion: String = {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ChangelogRelease.all.first?.version.dropFirst().description ?? "—"
    }()
    private static let githubRepoSlug = "W-H-Chen/Skylight"
    private static let githubRepoURL = URL(string: "https://github.com/W-H-Chen/Skylight")!
    private static let githubReleasesURL = URL(string: "https://github.com/W-H-Chen/Skylight/releases")!

    private var otherSettingsPane: some View {
        let _ = meter.language
        let currentRefreshTitle = meter.customRefreshMode
            ? L10n.t("自定义", "Custom")
            : refreshPresetLabel(meter.refreshInterval)
        let launchAtLoginBinding = Binding(
            get: { meter.launchAtLogin },
            set: { meter.setLaunchAtLogin($0) }
        )
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                if meter.showingTabHint {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "slider.horizontal.3").foregroundStyle(Color.accentColor)
                        Text(L10n.t("关闭不用的标签，拖动右侧的双横线调整顺序。", "Hide unused tabs or drag the handles to reorder them."))
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button(L10n.t("知道了", "Got it")) { meter.showingTabHint = false }
                            .buttonStyle(.link).fixedSize()
                    }
                }
                TabArrangement(layout: $meter.tabLayout)
            }
            .padding(meter.showingTabHint ? 10 : 0)
            .background(Color.accentColor.opacity(meter.showingTabHint ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.accentColor.opacity(meter.showingTabHint ? 0.65 : 0), lineWidth: 1.5).allowsHitTesting(false))
            Divider().opacity(0.5)
            Button {
                meter.showStorageManager()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.accentColor.opacity(0.14))
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("历史存储", "History Storage"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                        Text(
                            meter.storageLimit == .unlimited
                                ? L10n.t("查看分类占用、按范围清理或压缩数据", "Inspect usage, clean by range, or compress history")
                                : L10n.t("上限 \(meter.storageLimit.title) · 超出后从最早数据开始清理", "Limit \(meter.storageLimit.title) · auto-cleans oldest data first")
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(HistoryMaintenance.formatBytes(meter.storageBytes))
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onAppear { meter.refreshStorageBreakdown() }
            BackupSettingsRow(meter: meter)
            Divider().opacity(0.5)
            HStack(spacing: 10) {
                Text(L10n.t("语言", "Language"))
                    .font(.system(size: 13))
                Spacer(minLength: 8)
                LiquidGlassMenuDropdown(
                    title: meter.language.title,
                    fontSize: 12.5,
                    minWidth: 104
                ) {
                    ForEach(AppLanguage.allCases) { lang in
                        Button {
                            meter.language = lang
                        } label: {
                            if meter.language == lang {
                                Label(lang.title, systemImage: "checkmark")
                            } else {
                                Text(lang.title)
                            }
                        }
                    }
                }
            }

            SettingsSwitchRow(title: L10n.t("开机自启", "Launch at Login"), isOn: launchAtLoginBinding)

            if meter.launchAtLoginRequiresApproval {
                HStack(spacing: 6) {
                    Text(L10n.t("请在「系统设置 → 登录项」中允许 Skylight", "Allow Skylight in System Settings → Login Items"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button(L10n.t("打开设置", "Open Settings")) {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            }

            if !meter.launchAtLoginError.isEmpty {
                Text(meter.launchAtLoginError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().opacity(0.45)

            HStack(spacing: 10) {
                Text(L10n.t("读取时间", "Polling Interval"))
                    .font(.system(size: 13))
                LiquidGlassMenuDropdown(
                    title: currentRefreshTitle,
                    fontSize: 12.5,
                    minWidth: 88
                ) {
                    ForEach(refreshPresets, id: \.self) { seconds in
                        let label = refreshPresetLabel(seconds)
                        Button {
                            meter.selectRefreshOption(seconds)
                        } label: {
                            if !meter.customRefreshMode && meter.refreshInterval == seconds {
                                Label(label, systemImage: "checkmark")
                            } else {
                                Text(label)
                            }
                        }
                    }
                    Divider()
                    Button {
                        meter.selectRefreshOption(customRefreshTag)
                    } label: {
                        let customLabel = L10n.t("自定义", "Custom")
                        if meter.customRefreshMode {
                            Label(customLabel, systemImage: "checkmark")
                        } else {
                            Text(customLabel)
                        }
                    }
                }

                if meter.customRefreshMode {
                    TextField(L10n.t("数值", "Value"), text: $meter.customRefreshText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 56)
                        .multilineTextAlignment(.trailing)
                    LiquidGlassMenuDropdown(
                        title: meter.customRefreshUnit.title,
                        fontSize: 12.5,
                        minWidth: 46,
                        horizontalPadding: 8
                    ) {
                        ForEach(RefreshUnit.allCases) { unit in
                            Button {
                                meter.customRefreshUnit = unit
                            } label: {
                                if meter.customRefreshUnit == unit {
                                    Label(unit.title, systemImage: "checkmark")
                                } else {
                                    Text(unit.title)
                                }
                            }
                        }
                    }
                }
            }

            Text(L10n.t(
                "采样数据将自动归档至本地数据库，支持 24h、7天、30天、6个月及全部周期历史曲线查询。",
                "Readings are archived locally in SQLite with 24h, 7D, 30D, 6M, and All-time history charts."
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var aboutSettingsPane: some View {
        let _ = meter.language
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let modalTheme: AppTheme = expanded ? meter.windowTheme : meter.menuTheme
        return VStack(spacing: 0) {
            // Top header: icon + name + version + check updates
            HStack(alignment: .center, spacing: 11) {
                Group {
                    if let nsImage = meter.appIcon.image {
                        Image(nsImage: nsImage)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                    } else {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.accentColor.opacity(0.2))
                    }
                }
                .frame(width: expanded ? 40 : 34, height: expanded ? 40 : 34)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Skylight")
                        .font(.system(size: expanded ? 15 : 14, weight: .semibold))
                    Text(L10n.t("版本 v\(Self.appVersion)", "Version v\(Self.appVersion)"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer(minLength: 8)

                AboutOutlineButton(symbol: "arrow.clockwise", title: L10n.t("检查更新", "Check Updates")) {
                    NSWorkspace.shared.open(Self.githubReleasesURL)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider().opacity(0.45)

            HStack(spacing: 8) {
                Label(L10n.t("新手引导", "Getting Started"), systemImage: "map")
                    .font(.system(size: 12.5, weight: .medium))
                Spacer(minLength: 6)
                AboutOutlineButton(symbol: "play.fill", title: L10n.t("重新查看", "Replay Guide")) {
                    meter.showGuide()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider().opacity(0.45)

            // Repository row
            HStack(spacing: 8) {
                Text(L10n.t("GitHub 仓库", "GitHub Repo"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 6)
                SubtleExternalLinkButton(
                    title: Self.githubRepoSlug,
                    url: Self.githubRepoURL
                )
                .padding(.trailing, -6)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider().opacity(0.45)

            // Quick links row (Changelog local modal + Releases + Sponsor QR modal)
            HStack(spacing: 7) {
                AboutOutlineButton(symbol: "doc.text", title: L10n.t("更新日志", "Changelog")) {
                    AboutModalController.shared.showChangelog(theme: modalTheme)
                }
                AboutOutlineButton(symbol: "tag", title: L10n.t("发布版本", "Releases")) {
                    NSWorkspace.shared.open(Self.githubReleasesURL)
                }
                Spacer(minLength: 6)
                AboutOutlineButton(symbol: "hand.thumbsup", title: L10n.t("鼓励一下", "Support")) {
                    AboutModalController.shared.showSponsor(theme: modalTheme)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            // Warm Star banner (sharp top corners, no leading orange star)
            if !meter.hideStarBanner {
                Divider().opacity(0.35)
                Group {
                    if expanded {
                        HStack(spacing: 8) {
                            Text(L10n.t("如果 Skylight 帮到了你，欢迎在 GitHub 点个 Star", "If Skylight helps you, please give it a Star on GitHub"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.primary.opacity(0.85))
                                .lineLimit(1)
                                .minimumScaleFactor(0.88)
                            Spacer(minLength: 6)
                            AboutOutlineButton(symbol: "star", title: L10n.t("去点 Star", "Star")) {
                                NSWorkspace.shared.open(Self.githubRepoURL)
                            }
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    meter.hideStarBanner = true
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18, height: 18)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help(L10n.t("关闭提示", "Dismiss"))
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 6) {
                                Text(L10n.t("如果 Skylight 帮到了你，欢迎在 GitHub 点个 Star", "If Skylight helps you, please give it a Star on GitHub"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 4)
                                Button {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        meter.hideStarBanner = true
                                    }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 16, height: 16)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .help(L10n.t("关闭提示", "Dismiss"))
                            }
                            AboutOutlineButton(symbol: "star", title: L10n.t("去点 Star", "Star")) {
                                NSWorkspace.shared.open(Self.githubRepoURL)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    ExactRectangleShape()
                        .fill(Color.orange.opacity(0.10))
                )
            }
        }
        .background(Color.primary.opacity(0.025), in: cardShape)
        .clipShape(cardShape)
        .overlay(
            cardShape.strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
        )
    }
}

@MainActor
private final class WindowChromeMetrics: ObservableObject {
    @Published var sideMargin: CGFloat = 19
    @Published var topMargin: CGFloat = 19
    @Published var titlebarHeight: CGFloat = 52
    weak var trailingToolbarView: NSView?
    var accessoryWidthConstraint: NSLayoutConstraint?
}

private struct TrafficLightMetricsReader: NSViewRepresentable {
    let metrics: WindowChromeMetrics

    func makeNSView(context: Context) -> MetricsProbeView {
        let view = MetricsProbeView()
        view.metrics = metrics
        return view
    }

    func updateNSView(_ nsView: MetricsProbeView, context: Context) {
        nsView.metrics = metrics
        nsView.measure()
    }

    final class MetricsProbeView: NSView {
        weak var metrics: WindowChromeMetrics?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in self?.measure() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in self?.measure() }
        }

        override func layout() {
            super.layout()
            measure()
        }

        func measure() {
            guard let window,
                  let metrics,
                  let closeBtn = window.standardWindowButton(.closeButton),
                  let superview = closeBtn.superview else { return }

            let closeRect = superview.convert(closeBtn.frame, to: nil)
            let winSize = window.frame.size
            let leading = round(closeRect.minX)
            let top = round(winSize.height - closeRect.maxY)
            let rawTitlebar = round(winSize.height - window.contentLayoutRect.height)

            let validSide = (leading >= 8 && leading <= 48) ? leading : metrics.sideMargin
            let validTop = (top >= 8 && top <= 40) ? top : validSide
            let validTitlebar = (rawTitlebar >= 38 && rawTitlebar <= 80) ? rawTitlebar : metrics.titlebarHeight

            // Sync top-right NSToolbarPlatterView outer glass border to match traffic light's left margin
            if let trailingView = metrics.trailingToolbarView,
               trailingView.window === window,
               let accWidth = metrics.accessoryWidthConstraint {
                var platterView: NSView = trailingView
                var cursor: NSView? = trailingView
                while let current = cursor {
                    if String(describing: type(of: current)).contains("Platter") {
                        platterView = current
                        break
                    }
                    cursor = current.superview
                }
                let platterRect = platterView.convert(platterView.bounds, to: nil)
                let currentTrailing = winSize.width - platterRect.maxX
                let currentSpacer = accWidth.constant
                let baseToolbarMargin = currentTrailing - currentSpacer
                let desiredSpacer = max(0, round(validSide - baseToolbarMargin))
                if abs(currentSpacer - desiredSpacer) > 0.5 {
                    accWidth.constant = desiredSpacer
                }
            }

            if abs(metrics.sideMargin - validSide) > 0.5
                || abs(metrics.topMargin - validTop) > 0.5
                || abs(metrics.titlebarHeight - validTitlebar) > 0.5 {
                DispatchQueue.main.async { [weak metrics] in
                    guard let metrics else { return }
                    if abs(metrics.sideMargin - validSide) > 0.5 {
                        metrics.sideMargin = validSide
                    }
                    if abs(metrics.topMargin - validTop) > 0.5 {
                        metrics.topMargin = validTop
                    }
                    if abs(metrics.titlebarHeight - validTitlebar) > 0.5 {
                        metrics.titlebarHeight = validTitlebar
                    }
                }
            }
        }
    }
}

private struct PanelHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

@MainActor
final class MainWindow: NSObject, ObservableObject, NSToolbarDelegate, NSWindowDelegate {
    private static let titleItemID = NSToolbarItem.Identifier("SkylightTitleItem")
    private static let modeItemID = NSToolbarItem.Identifier("SkylightModeItem")
    private static let settingsItemID = NSToolbarItem.Identifier("SkylightSettings")
    private var settingsButton: NSButton?
    private static let quitItemID = NSToolbarItem.Identifier("SkylightQuitItem")
    private static let savedDashboardSizeKey = "SkylightDashboardContentSize"
    private static let settingsTargetWidth: CGFloat = 584

    private var controller: NSWindowController?
    private weak var meter: Meter?
    private let chrome = WindowChromeMetrics()
    private var segmentedControl: NSSegmentedControl?
    private var quitButton: NSButton?
    private var modeCancellable: AnyCancellable?
    private var themeCancellable: AnyCancellable?
    private var languageCancellable: AnyCancellable?
    private var savedDashboardSize = NSSize(width: 900, height: 660)
    private var measuredPanelHeight: CGFloat = 0
    private var isProgrammaticResize = false
    private var wasEditing = false

    #if SKYLIGHT_TEST
    var captureFixture: ((NSWindow) -> Void)?
    private final class DashboardPanel: NSWindow {
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }
    #else
    private typealias DashboardPanel = NSWindow
    #endif

    func open(meter: Meter) {
        self.meter = meter
        if controller == nil {
            if let str = UserDefaults.standard.string(forKey: Self.savedDashboardSizeKey) {
                let parsed = NSSizeFromString(str)
                if parsed.width >= 640 && parsed.height >= 460 {
                    savedDashboardSize = parsed
                }
            }
            wasEditing = meter.editing

            let root = DashboardWindow(meter: meter, chrome: chrome) { [weak self] panelHeight in
                self?.handlePanelHeightChanged(panelHeight)
            }
            let host = NSHostingView(rootView: root)

            let initialSize = meter.editing
                ? NSSize(width: Self.settingsTargetWidth, height: 380)
                : savedDashboardSize

            let window = DashboardPanel(
                contentRect: NSRect(origin: .zero, size: initialSize),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.delegate = self
            window.title = "Skylight"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.toolbarStyle = .unified

            let toolbar = NSToolbar(identifier: "SkylightMainToolbar")
            toolbar.delegate = self
            toolbar.displayMode = .iconOnly
            toolbar.allowsUserCustomization = false
            toolbar.centeredItemIdentifiers = [Self.modeItemID]
            window.toolbar = toolbar

            let trailingAccessory = NSTitlebarAccessoryViewController()
            trailingAccessory.layoutAttribute = .right
            let spacerView = NSView(frame: NSRect(x: 0, y: 0, width: 11, height: 1))
            spacerView.translatesAutoresizingMaskIntoConstraints = false
            let widthConstraint = spacerView.widthAnchor.constraint(equalToConstant: 11)
            NSLayoutConstraint.activate([
                widthConstraint,
                spacerView.heightAnchor.constraint(equalToConstant: 1)
            ])
            chrome.accessoryWidthConstraint = widthConstraint
            trailingAccessory.view = spacerView
            window.addTitlebarAccessoryViewController(trailingAccessory)

            window.contentView = host
            window.appearance = meter.windowTheme.nsAppearance
            updateSizeConstraints(for: window, isEditing: meter.editing)
            window.isReleasedWhenClosed = false
            window.center()
            controller = NSWindowController(window: window)

            modeCancellable = Publishers.CombineLatest(
                meter.$activeTab.removeDuplicates(),
                meter.$settingsCategory.removeDuplicates()
            )
            .receive(on: RunLoop.main)
            .sink { [weak self] tab, _ in
                self?.syncToolbarAndWindow(tab: tab)
            }

            themeCancellable = meter.$windowTheme
                .removeDuplicates()
                .receive(on: RunLoop.main)
                .sink { [weak self] theme in
                    guard let window = self?.controller?.window else { return }
                    if window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                        let fade = CATransition()
                        fade.type = .fade
                        fade.duration = 0.32
                        window.contentView?.layer?.add(fade, forKey: "themeFade")
                    }
                    window.appearance = theme.nsAppearance
                }

            languageCancellable = Publishers.CombineLatest(meter.$language, meter.$tabLayout)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.updateTabs() }
        } else {
            controller?.window?.appearance = meter.windowTheme.nsAppearance
            updateTabs()
        }
        #if SKYLIGHT_TEST
        if let captureFixture, let window = controller?.window {
            captureFixture(window)
            return
        }
        #endif
        NSApp.activate(ignoringOtherApps: true)
        controller?.showWindow(nil)
        controller?.window?.makeKeyAndOrderFront(nil)
        if meter.activeTab == .settings {
            DispatchQueue.main.async { [weak self] in
                self?.resizeToSettingsContent(animated: false)
            }
        }
    }

    private func updateTabs() {
        guard let meter, let seg = segmentedControl else { return }
        let tabs = meter.tabLayout.visible
        if seg.segmentCount != tabs.count { seg.segmentCount = tabs.count }
        for (i, tab) in tabs.enumerated() {
            seg.setLabel(tab.title, forSegment: i)
            seg.setWidth(60, forSegment: i)
        }
        seg.selectedSegment = tabs.firstIndex(of: meter.activeTab) ?? -1
        seg.invalidateIntrinsicContentSize()
        settingsButton?.toolTip = AppTab.settings.title
        settingsButton?.contentTintColor = meter.editing ? .controlAccentColor : nil
        quitButton?.toolTip = L10n.t("关闭应用", "Quit App")
    }

    @objc private func toggleSettingsButton(_ sender: Any?) { meter?.toggleSettings() }

    @objc private func modeSegmentChanged(_ sender: NSSegmentedControl) {
        guard let tabs = meter?.tabLayout.visible, tabs.indices.contains(sender.selectedSegment) else { return }
        meter?.setActiveTab(tabs[sender.selectedSegment], animated: false)
    }

    func windowWillClose(_ notification: Notification) {
        AuxiliaryWindows.shared.closeAll()
        modeCancellable?.cancel()
        modeCancellable = nil
        themeCancellable?.cancel()
        themeCancellable = nil
        languageCancellable?.cancel()
        languageCancellable = nil
        controller?.window?.contentView = nil
        controller = nil
        segmentedControl = nil
        settingsButton = nil
        quitButton = nil
    }

    func windowDidResize(_ notification: Notification) {
        guard !isProgrammaticResize,
              let window = controller?.window,
              let meter, !meter.editing else { return }
        let contentSize = window.contentRect(forFrameRect: window.frame).size
        if contentSize.width >= 640 && contentSize.height >= 460 {
            savedDashboardSize = contentSize
        }
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard !isProgrammaticResize,
              let window = controller?.window,
              let meter, !meter.editing else { return }
        let contentSize = window.contentRect(forFrameRect: window.frame).size
        if contentSize.width >= 640 && contentSize.height >= 460 {
            savedDashboardSize = contentSize
            UserDefaults.standard.set(NSStringFromSize(contentSize), forKey: Self.savedDashboardSizeKey)
        }
    }

    private func handlePanelHeightChanged(_ height: CGFloat) {
        guard height > 80 else { return }
        let changed = abs(height - measuredPanelHeight) > 1.0
        measuredPanelHeight = height
        if changed, meter?.editing == true {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.meter?.editing == true else { return }
                self.resizeToSettingsContent(animated: self.controller?.window?.isVisible == true)
            }
        }
    }

    private func updateSizeConstraints(for window: NSWindow, isEditing: Bool) {
        window.standardWindowButton(.zoomButton)?.isEnabled = !isEditing
        if isEditing {
            window.contentMinSize = NSSize(width: Self.settingsTargetWidth, height: 200)
            window.contentMaxSize = NSSize(width: Self.settingsTargetWidth, height: 1200)
        } else {
            window.contentMinSize = NSSize(width: 640, height: 460)
            window.contentMaxSize = NSSize(width: 10000, height: 10000)
        }
    }

    private func syncToolbarAndWindow(tab: AppTab) {
        let isEditing = (tab == .settings)
        updateTabs()
        guard let window = controller?.window else { return }
        if tab != .air { AuxiliaryWindows.shared.close(.metric) }
        if isEditing {
            if !wasEditing {
                let currentContent = window.contentRect(forFrameRect: window.frame).size
                if currentContent.width >= 640 && currentContent.height >= 460 {
                    savedDashboardSize = currentContent
                    UserDefaults.standard.set(NSStringFromSize(currentContent), forKey: Self.savedDashboardSizeKey)
                }
            }
            wasEditing = true
            // Relax constraints during frame transition so AppKit never clamps or conflicts
            window.contentMinSize = NSSize(width: 480, height: 180)
            window.contentMaxSize = NSSize(width: 10000, height: 10000)
            window.standardWindowButton(.zoomButton)?.isEnabled = false
            DispatchQueue.main.async { [weak self] in
                self?.resizeToSettingsContent(animated: true)
            }
        } else if wasEditing {
            wasEditing = false
            updateSizeConstraints(for: window, isEditing: false)
            applyContentSize(savedDashboardSize, to: window, lockAfter: false, animated: true)
        }
    }

    private func resizeToSettingsContent(animated: Bool) {
        guard let window = controller?.window, meter?.editing == true else { return }
        window.contentView?.layoutSubtreeIfNeeded()
        let panelH = measuredPanelHeight > 80 ? measuredPanelHeight : 360
        let target = NSSize(width: Self.settingsTargetWidth, height: min(ceil(panelH), (window.screen?.visibleFrame.height ?? 900) - 64))
        applyContentSize(target, to: window, lockAfter: true, animated: animated)
    }

    private func applyContentSize(_ targetContentSize: NSSize, to window: NSWindow,
                                  lockAfter: Bool, animated: Bool) {
        let currentFrame = window.frame
        var newFrame = window.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize))
        // Keep top-right or top-center smoothly anchored inside visible screen bounds
        newFrame.origin.x = round(currentFrame.midX - newFrame.width * 0.5)
        newFrame.origin.y = round(currentFrame.maxY - newFrame.height)

        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
            if newFrame.width > visible.width { newFrame.size.width = visible.width }
            if newFrame.height > visible.height { newFrame.size.height = visible.height }
            newFrame.origin.x = max(visible.minX + 8, min(visible.maxX - newFrame.width - 8, newFrame.origin.x))
            newFrame.origin.y = max(visible.minY + 8, min(visible.maxY - newFrame.height, newFrame.origin.y))
        }

        guard abs(newFrame.width - currentFrame.width) > 1 || abs(newFrame.height - currentFrame.height) > 1 else {
            if lockAfter {
                window.contentMinSize = targetContentSize
                window.contentMaxSize = targetContentSize
            }
            return
        }

        if lockAfter {
            // Relax constraints before setFrame so dynamic settings height changes are never clamped
            window.contentMinSize = NSSize(width: 480, height: 180)
            window.contentMaxSize = NSSize(width: 10000, height: 10000)
        }
        isProgrammaticResize = true
        let shouldAnimate = animated && window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.setFrame(newFrame, display: true, animate: shouldAnimate)
        isProgrammaticResize = false
        if lockAfter, meter?.editing == true {
            let finalContent = window.contentRect(forFrameRect: window.frame).size
            window.contentMinSize = finalContent
            window.contentMaxSize = finalContent
        }
    }

    @objc private func quitButtonClicked(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.titleItemID, .flexibleSpace, Self.modeItemID, Self.settingsItemID, .space, Self.quitItemID]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.titleItemID, .flexibleSpace, Self.modeItemID, .flexibleSpace, Self.settingsItemID, .space, Self.quitItemID]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if itemIdentifier == Self.titleItemID {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            let label = NSTextField(labelWithString: "Skylight")
            label.font = .systemFont(ofSize: 14, weight: .semibold)
            label.textColor = .secondaryLabelColor
            item.view = label
            item.visibilityPriority = .high
            return item
        }
        if itemIdentifier == Self.quitItemID || itemIdentifier == Self.settingsItemID {
            let settings = itemIdentifier == Self.settingsItemID
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            let button = NSButton(title: "", target: self, action: settings ? #selector(toggleSettingsButton(_:)) : #selector(quitButtonClicked(_:)))
            let title = settings ? AppTab.settings.title : L10n.t("关闭应用", "Quit App")
            if let powerIcon = NSImage(systemSymbolName: settings ? "gearshape" : "power", accessibilityDescription: title) {
                let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
                button.image = powerIcon.withSymbolConfiguration(cfg) ?? powerIcon
            }
            button.imagePosition = .imageOnly
            button.bezelStyle = .texturedRounded
            button.controlSize = .large
            item.label = title
            button.toolTip = title
            if #available(macOS 26.0, *) {
                button.borderShape = .circle
            }
            if settings { settingsButton = button }
            else {
                self.quitButton = button
                self.chrome.trailingToolbarView = button
            }
            item.view = button
            item.visibilityPriority = .high
            return item
        }
        guard itemIdentifier == Self.modeItemID else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        let tabs = meter?.tabLayout.visible ?? TabLayout.defaults
        let seg = NSSegmentedControl(labels: tabs.map(\.title), trackingMode: .selectOne,
                                     target: self, action: #selector(modeSegmentChanged(_:)))
        seg.controlSize = .large
        seg.segmentDistribution = .fillEqually
        for i in tabs.indices { seg.setWidth(60, forSegment: i) }
        if #available(macOS 26.0, *) {
            seg.borderShape = .capsule
        }
        if #available(macOS 27.0, *) {
            seg.role = .tabs
        }
        seg.selectedSegment = tabs.firstIndex(of: meter?.activeTab ?? .air) ?? -1
        self.segmentedControl = seg
        item.view = seg
        item.visibilityPriority = .high
        return item
    }
}

#if !SKYLIGHT_TEST
@main
#endif
struct SkylightApp: App {
    @NSApplicationDelegateAdaptor(IslandDelegate.self) private var islandDelegate
    @StateObject private var meter: Meter
    @StateObject private var mainWindow: MainWindow
    @StateObject private var notch: NotchDisplay

    init() {
        let welcome = WelcomeGuide.shouldOffer(in: .standard)
        if welcome { WelcomeGuide.scheduleTabHint(in: .standard) }
        CloudSessionStore.loadSessionInput()
        let meter = Meter()
        let notch = NotchDisplay()
        let mainWindow = MainWindow()
        _mainWindow = StateObject(wrappedValue: mainWindow)
        _meter = StateObject(wrappedValue: meter)
        _notch = StateObject(wrappedValue: notch)
        Task { @MainActor [meter, notch, mainWindow, islandDelegate] in
            islandDelegate.route = { [weak meter, weak mainWindow] tab in
                guard let meter, meter.islandEnabled else { return }
                if meter.tabLayout.visible.contains(tab) { meter.setActiveTab(tab, animated: false) }
                mainWindow?.open(meter: meter)
            }
            meter.startLiveSession(islandDelegate)
            meter.applyDockIconPolicy(keepWindowFocus: false)
            meter.appIcon.applyToApplication(persistBundleIcon: false)
            notch.connect(meter, openWindow: { [weak meter, weak mainWindow] in
                if let meter { mainWindow?.open(meter: meter) }
            }) { [weak meter, weak mainWindow] in
                guard let meter, meter.tabLayout.visible.contains(.quota) else { return }
                meter.setActiveTab(.quota, animated: false)
                mainWindow?.open(meter: meter)
            }
            if welcome {
                islandDelegate.afterLaunch { [weak meter] in meter?.showGuide() }
            }
            meter.awake.startMonitoring()
            if meter.traffic.monitoringEnabled {
                meter.traffic.startMonitoring()
            }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(meter: meter, open: { mainWindow.open(meter: meter) })
        } label: {
            MenuBarStatusLabel(meter: meter, awake: meter.awake, traffic: meter.traffic)
        }.menuBarExtraStyle(.window)
    }
}

private struct SettingsHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

@MainActor
private final class FittedSettingsMeasure: ObservableObject {
    @Published var height: CGFloat = 0
}

private struct FittedSettingsPane<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @StateObject private var measure = FittedSettingsMeasure()
    @AppStorage("edgeMaskStrength") private var strength = 0.56
    var body: some View {
        let screenHeight = (NSApp.keyWindow?.screen ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame.height ?? 800
        let limit = max(180, screenHeight - 155)
        let viewport = min(limit, measure.height > 0 ? measure.height : 400)
        ScrollView {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 12)
                // Expanded overlay scroller occupies 17 pt. Keep 4 pt clear of controls.
                .padding(.trailing, 21)
                .background(GeometryReader { geo in
                    Color.clear.preference(key: SettingsHeightKey.self, value: ceil(geo.size.height))
                })
        }
        .frame(height: viewport)
        .onPreferenceChange(SettingsHeightKey.self) { value in
            if value > 0 && value != measure.height { measure.height = value }
        }
        // Fade the scrolling content into its own background, without a second material.
        .mask {
            let edge = measure.height > limit ? min(1, max(0, strength)) : 0
            VStack(spacing: 0) {
                LinearGradient(colors: [.white.opacity(1 - edge), .white], startPoint: .top, endPoint: .bottom)
                    .frame(height: 12)
                Color.white
                LinearGradient(colors: [.white, .white.opacity(1 - edge)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 12)
            }
        }
        .padding(.trailing, -16)
    }
}

struct MenuAppearanceProbe: NSViewRepresentable {
    let theme: AppTheme
    final class Probe: NSView {
        var theme = AppTheme.system
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            NotificationCenter.default.removeObserver(self)
            super.viewWillMove(toWindow: newWindow)
            if let newWindow {
                NotificationCenter.default.addObserver(self, selector: #selector(reapply(_:)),
                    name: NSWindow.didBecomeKeyNotification, object: newWindow)
            }
        }
        @objc private func reapply(_ note: Notification) { apply() }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }
        func apply() {
            guard let window else { return }
            let appearance = theme.nsAppearance
            if window.appearance?.name != appearance?.name { window.appearance = appearance }
            if window.contentView?.appearance?.name != appearance?.name { window.contentView?.appearance = appearance }
        }
    }
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {
        view.theme = theme
        view.apply()
    }
}

struct MenuPanel: View {
    @MainActor private final class Model: ObservableObject { @Published var value = false }
    @StateObject private var model = Model()
    @ObservedObject var meter: Meter
    let open: () -> Void
    var body: some View {
        Panel(meter: meter, openMainWindow: open)
            .fixedSize(horizontal: false, vertical: true)
            .background(MenuAppearanceProbe(theme: meter.menuTheme))
            .background(VisibilityProbe(visible: $model.value).allowsHitTesting(false))
            .onChange(of: model.value) { meter.menuVisibilityChanged($0) }
            .onDisappear {
                model.value = false
                meter.menuVisibilityChanged(false)
            }
            .transformEnvironment(\.colorScheme) { scheme in
                if meter.menuTheme == .dark { scheme = .dark }
                if meter.menuTheme == .light { scheme = .light }
            }
    }
}

struct MetricDetailTarget: Identifiable, Hashable {
    let device: String
    let historyKey: String
    let metric: Int
    var id: Self { self }
}

struct WindowEdges: View {
    let top: CGFloat
    let bottom: CGFloat
    @AppStorage("edgeMaskStrength") private var strength = 0.56
    var body: some View {
        VStack(spacing: 0) {
            ProgressiveEdgeBlurMask(edge: .top, height: top)
            Spacer(minLength: 0)
            ProgressiveEdgeBlurMask(edge: .bottom, height: bottom)
        }
        .opacity(min(1, max(0, strength)))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct ProgressiveEdgeBlurMask: View {
    let edge: VerticalEdge
    let height: CGFloat

    var body: some View {
        let isTop = (edge == .top)
        ZStack {
            MaskedBackdropBlurView(isTop: isTop)
            LinearGradient(
                stops: isTop
                    ? [
                        .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.92), location: 0.0),
                        .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.76), location: 0.42),
                        .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.34), location: 0.74),
                        .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.0), location: 1.0)
                    ]
                    : [
                        .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.0), location: 0.0),
                        .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.32), location: 0.28),
                        .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.74), location: 0.62),
                        .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.94), location: 1.0)
                    ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .allowsHitTesting(false)
    }
}

struct MaskedBackdropBlurView: NSViewRepresentable {
    let isTop: Bool

    private static let topMask = makeGradientMask(isTop: true)
    private static let bottomMask = makeGradientMask(isTop: false)
    private var mask: NSImage { isTop ? Self.topMask : Self.bottomMask }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .headerView
        view.blendingMode = .withinWindow
        view.state = .active
        view.maskImage = mask
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.maskImage !== mask { nsView.maskImage = mask }
    }

    private static func makeGradientMask(isTop: Bool) -> NSImage {
        let size = NSSize(width: 1, height: 128)
        let image = NSImage(size: size, flipped: true) { rect in
            let colors: [NSColor] = isTop
                ? [
                    NSColor.black.withAlphaComponent(1.0),
                    NSColor.black.withAlphaComponent(0.95),
                    NSColor.black.withAlphaComponent(0.55),
                    NSColor.black.withAlphaComponent(0.0)
                ]
                : [
                    NSColor.black.withAlphaComponent(0.0),
                    NSColor.black.withAlphaComponent(0.55),
                    NSColor.black.withAlphaComponent(0.95),
                    NSColor.black.withAlphaComponent(1.0)
                ]
            let locations: [CGFloat] = isTop ? [0.0, 0.45, 0.78, 1.0] : [0.0, 0.22, 0.55, 1.0]
            if let gradient = NSGradient(colors: colors, atLocations: locations, colorSpace: .genericRGB) {
                gradient.draw(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: rect.height), options: [])
            }
            return true
        }
        image.resizingMode = .stretch
        return image
    }
}

private struct DashboardWindow: View {
    @ObservedObject var meter: Meter
    @ObservedObject var chrome: WindowChromeMetrics
    var onPanelHeightChange: ((CGFloat) -> Void)? = nil

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                Panel(
                    meter: meter,
                    expanded: true,
                    chromeMargin: chrome.sideMargin,
                    topMargin: chrome.titlebarHeight + 8,
                    bottomMargin: meter.editing ? chrome.sideMargin : chrome.sideMargin + 26
                )
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .preference(key: PanelHeightKey.self, value: geo.size.height)
                    }
                )
            }
            .onPreferenceChange(PanelHeightKey.self) { height in
                onPanelHeightChange?(height)
            }
            .ignoresSafeArea(.container, edges: .top)

            WindowEdges(top: chrome.titlebarHeight + 14, bottom: meter.editing ? 18 : 38)
                .ignoresSafeArea(.container, edges: [.top, .bottom])

            TrafficLightMetricsReader(metrics: chrome)
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)

        }

    }
}

@MainActor
private final class DetailOptions: ObservableObject {
    @Published var range: HistoryRange
    @Published var points: [HistoryPoint]
    init(range: HistoryRange, points: [HistoryPoint]) {
        self.range = range
        self.points = points
    }
}

private struct MetricDetail: View {
    @ObservedObject var meter: Meter
    let target: MetricDetailTarget
    let onClose: () -> Void
    @StateObject private var options: DetailOptions

    init(meter: Meter, target: MetricDetailTarget, onClose: @escaping () -> Void) {
        self.meter = meter
        self.target = target
        self.onClose = onClose
        let initialRange = meter.overviewRange
        let initialPoints = meter.points(for: target, range: initialRange)
        _options = StateObject(wrappedValue: DetailOptions(range: initialRange, points: initialPoints))
    }

    private var index: Int { target.metric }
    private var title: String { index == 0 ? L10n.t("二氧化碳 CO₂", "Carbon Dioxide CO₂") : titles[index] }
    private var display: DeviceDisplay { meter.devices[target.device] ?? DeviceDisplay(name: "") }

    private var accentColor: Color {
        if let val = display.readings[index].number, !display.stale,
           let tone = metricToneColor(index: index, value: val) {
            return tone
        }
        return Color(red: 0.22, green: 0.78, blue: 0.56)
    }

    private func format(_ value: Double) -> String {
        let text = String(format: index == 3 || index == 4 ? "%.1f" : "%.0f", value)
        return text + " " + units[index]
    }

    var body: some View {
        let points = options.points
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        Text(title).font(.title2.weight(.semibold))
                        MetricBadge(display: display, index: index, enabled: meter.airEnabled)
                    }
                    if !display.name.isEmpty {
                        Text(display.name).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                TrafficLightCloseCircleButton(action: onClose)
            }
            .overlay(WindowGrip().padding(.trailing, 36))

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(display.readings[index].text)
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .foregroundStyle(display.stale ? .secondary : .primary)
                    .monospacedDigit()
                Text(display.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HistoryRangeSwitcher(selection: $options.range)
                .onChange(of: options.range) { _ in
                    loadPoints()
                }

            if points.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: "chart.xyaxis.line").font(.title2)
                    Text(L10n.t("暂无记录", "No history"))
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 240)
            } else {
                AreaGradientTrendChart(
                    points: points,
                    metricIndex: index,
                    range: options.range,
                    accent: accentColor,
                    pulsePoint: meter.airEnabled && currentGrade(display, index)?.tone.pointPulse == true,
                    compact: false,
                    interactive: true
                )
                .frame(height: 240)

                statistics(points)
            }
        }
        .padding(24)
        .frame(width: 640)
        .background {
            ZStack {
                PanelBackdrop()
                Color(nsColor: .windowBackgroundColor).opacity(0.48)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.85)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onChange(of: meter.historyRevision) { _ in loadPoints() }
    }

    private func loadPoints() {
        options.points = meter.points(for: target, range: options.range)
    }

    private func statistics(_ points: [HistoryPoint]) -> some View {
        let count = max(1, points.reduce(0) { $0 + $1.count })
        let average = points.reduce(0.0) { $0 + $1.average * Double($1.count) } / Double(count)
        return HStack {
            statistic(L10n.t("最低", "Min"), points.map(\.minimum).min().map(format) ?? "—")
            statistic(L10n.t("平均", "Avg"), format(average))
            statistic(L10n.t("最高", "Max"), points.map(\.maximum).max().map(format) ?? "—")
            statistic(L10n.t("采样数", "Samples"), String(points.reduce(0) { $0 + $1.count }))
        }
    }

    private func statistic(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
