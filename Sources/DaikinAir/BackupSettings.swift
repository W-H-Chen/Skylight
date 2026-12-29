import Foundation

enum BackupPart: String, Codable, CaseIterable, Identifiable, Sendable {
    case general, display, quota, awake, airSettings, trafficSettings
    case air, trafficApps, trafficHosts, trafficAlerts

    var id: Self { self }
    var history: StorageCategory? { StorageCategory(rawValue: rawValue) }
    static let settings = allCases.filter { $0.history == nil }
    static let records = allCases.filter { $0.history != nil }
    var title: String {
        switch self {
        case .general: return L10n.t("顶部标签、语言与外观", "Tabs, language and appearance")
        case .display: return L10n.t("灵动显示与面板交互", "Dynamic Display and controls")
        case .quota: return L10n.t("额度显示与板块排序", "Quota layout and section order")
        case .awake: return L10n.t("常醒计时、视频与键盘背光", "Awake timers, video and keyboard lighting")
        case .airSettings: return L10n.t("空气读数刷新间隔", "Air refresh interval")
        case .trafficSettings: return L10n.t("流量限额与提醒", "Traffic limits and alerts")
        default: return history?.title ?? rawValue
        }
    }
}

enum BackupFailure: Error {
    case invalid, unavailable, write, unsupported, busy
}

// Only these typed preferences are portable. No defaults dump, credentials, CLI
// locations, authorization, sleep assertions, lock policies or login items.
struct BackupSettings: Codable, Sendable {
    struct General: Codable {
        let tabs: [Int]
        let language, theme, background, card, reading: String
        let sync, ribbon, icon: Bool
        let edge: Double
    }
    struct Display: Codable {
        let notch, handle, orb, rotate, island, haptics, speed, quota, shadow: Bool
        let style, home: String
        let darkening, blur, halo: Double
        var dynamicAll, compact: Bool?
    }
    struct Quota: Codable {
        let layout: String
        var showAll: Bool?
        var preferences: QuotaDisplayPreferences? // 4.1 stored both modes in this field
    }
    struct Timer: Codable {
        let preset: AwakeTimerPreset
        let minutes: Int
        let video, led: Bool
        init(_ profile: AwakeManager.Profile) {
            preset = profile.timerPreset
            minutes = profile.customMinutes
            video = profile.protectVideo
            led = profile.showMenuBarLED
        }
    }
    struct Awake: Codable {
        let mains, battery: Timer
        let keyboard: Bool
    }
    var general: General?
    var display: Display?
    var quota: Quota?
    var awake: Awake?
    var airSeconds: Int?
    var traffic: TrafficQuotaConfig?

    var parts: Set<BackupPart> {
        var result = Set<BackupPart>()
        if general != nil { result.insert(.general) }
        if display != nil { result.insert(.display) }
        if quota != nil { result.insert(.quota) }
        if awake != nil { result.insert(.awake) }
        if airSeconds != nil { result.insert(.airSettings) }
        if traffic != nil { result.insert(.trafficSettings) }
        return result
    }

    func validate() throws {
        if let g = general {
            guard g.tabs.count == TabLayout.defaults.count, TabLayout(g.tabs).encoded == g.tabs,
                  AppLanguage(rawValue: g.language) != nil, AppTheme(rawValue: g.theme) != nil,
                  PopoverBackgroundStyle(rawValue: g.background) != nil, PopoverBackgroundStyle(rawValue: g.card) != nil,
                  MenuReading(rawValue: g.reading) != nil, (0...1).contains(g.edge) else { throw BackupFailure.invalid }
        }
        if let d = display {
            guard NotchStyle(rawValue: d.style) != nil, PanelHome(rawValue: d.home) != nil,
                  [d.darkening, d.blur, d.halo].allSatisfy({ (0...1).contains($0) }) else { throw BackupFailure.invalid }
        }
        if let quota {
            guard QuotaPanelLayout(rawValue: quota.layout) != nil, quota.showAll != nil || quota.preferences != nil else { throw BackupFailure.invalid }
        }
        if let awake, !(1...1440).contains(awake.mains.minutes) || !(1...1440).contains(awake.battery.minutes) {
            throw BackupFailure.invalid
        }
        if let airSeconds, !(1...2592000).contains(airSeconds) { throw BackupFailure.invalid }
        if let t = traffic {
            guard t.networkLimitsGB.isEmpty, (0...100).contains(t.alertThresholdPercent),
                  (1...86400).contains(t.abnormalUploadSeconds),
                  [t.monthlyLimitGB, t.weeklyLimitGB, t.dailyLimitGB, t.abnormalUploadMBps]
                    .allSatisfy({ (0...1_000_000_000).contains($0) }) else { throw BackupFailure.invalid }
        }
    }

    @MainActor static func capture(_ m: Meter, selected: Set<BackupPart>) -> Self {
        var result = Self()
        if selected.contains(.general) {
            result.general = General(tabs: m.tabLayout.encoded, language: m.language.rawValue, theme: m.windowTheme.rawValue,
                                     background: m.popoverBackground.rawValue, card: m.awakeCardStyle.rawValue,
                                     reading: m.menuReading.rawValue, sync: m.syncThemes, ribbon: m.ribbonIcon,
                                     icon: m.showReadingIcon, edge: m.edgeStrength)
        }
        if selected.contains(.display) {
            result.display = Display(notch: m.notchEnabled, handle: m.edgeHandleEnabled, orb: m.orbEnabled,
                                     rotate: m.animateOrb, island: m.islandEnabled, haptics: m.notchHaptics,
                                     speed: m.notchShowTraffic, quota: m.notchShowQuota, shadow: m.notchShadow,
                                     style: m.notchStyle.rawValue, home: m.panelHome.rawValue,
                                     darkening: m.liquidDarkening, blur: m.liquidBlur, halo: m.liquidHalo, dynamicAll: m.quota.displayPreferences.dynamicAll,
                                     compact: m.quota.displayPreferences.compact)
        }
        if selected.contains(.quota) {
            result.quota = Quota(layout: m.quota.panels.rawValue, showAll: m.quota.displayPreferences.showAll)
        }
        if selected.contains(.awake) { result.awake = m.awake.backupTimers }
        if selected.contains(.airSettings) { result.airSeconds = m.refreshInterval }
        if selected.contains(.trafficSettings) {
            result.traffic = m.traffic.quota
            result.traffic?.networkLimitsGB = [:]
        }
        return result
    }

    @MainActor func apply(to m: Meter, selected: Set<BackupPart>) throws {
        try validate()
        if selected.contains(.quota), m.quota.managing != nil { throw BackupFailure.busy }
        if selected.contains(.awake), m.awake.isActive { throw BackupFailure.busy }
        if selected.contains(.general), let g = general {
            m.tabLayout = TabLayout(g.tabs)
            m.windowTheme = AppTheme(rawValue: g.theme)!
            m.language = AppLanguage(rawValue: g.language)!
            m.popoverBackground = PopoverBackgroundStyle(rawValue: g.background)!
            m.awakeCardStyle = PopoverBackgroundStyle(rawValue: g.card)!
            m.menuReading = MenuReading(rawValue: g.reading)!
            m.syncThemes = g.sync
            m.ribbonIcon = g.ribbon
            m.showReadingIcon = g.icon
            m.edgeStrength = g.edge
        }
        if selected.contains(.display), let d = display {
            if let value = d.dynamicAll ?? quota?.preferences?.dynamicAll { m.quota.displayPreferences.dynamicAll = value }
            if let value = d.compact ?? quota?.preferences?.compact { m.quota.displayPreferences.compact = value }
            m.notchStyle = NotchStyle(rawValue: d.style)!
            m.panelHome = PanelHome(rawValue: d.home)!
            m.notchShadow = d.shadow
            m.notchHaptics = d.haptics
            m.notchShowTraffic = d.speed
            m.notchShowQuota = d.quota
            m.liquidDarkening = d.darkening
            m.liquidBlur = d.blur
            m.liquidHalo = d.halo
            m.animateOrb = d.rotate
            m.notchEnabled = d.notch
            m.edgeHandleEnabled = d.handle
            m.orbEnabled = d.orb
            if LiveIsland.supported { m.islandEnabled = d.island }
        }
        if selected.contains(.quota), let quota {
            m.quota.arrange(QuotaPanelLayout(rawValue: quota.layout)!)
            if let value = quota.showAll ?? quota.preferences?.showAll { m.quota.displayPreferences.showAll = value }
        }
        if selected.contains(.awake), let awake { m.awake.restoreTimers(awake) }
        if selected.contains(.airSettings), let seconds = airSeconds {
            if refreshPresets.contains(seconds) { m.selectRefreshOption(seconds) }
            else {
                m.customRefreshMode = false
                m.customRefreshText = String(seconds)
                m.customRefreshUnit = .seconds
                m.customRefreshMode = true
            }
        }
        if selected.contains(.trafficSettings), var config = traffic {
            config.networkLimitsGB = m.traffic.quota.networkLimitsGB
            m.traffic.quota = config
        }
    }
}
