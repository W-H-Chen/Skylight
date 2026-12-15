import Combine
import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case zh
    case en

    var id: Self { self }

    var title: String {
        switch self {
        case .zh: return "中文"
        case .en: return "English"
        }
    }
}

@MainActor
final class L10n: ObservableObject {
    static let shared = L10n()

    nonisolated(unsafe) private static var activeCode: AppLanguage = {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "") ?? .zh
    }()

    @Published var language: AppLanguage {
        didSet {
            Self.activeCode = language
            UserDefaults.standard.set(language.rawValue, forKey: "appLanguage")
        }
    }

    private init() {
        let saved = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "") ?? .zh
        self.language = saved
        Self.activeCode = saved
    }

    nonisolated static var current: AppLanguage {
        activeCode
    }

    nonisolated static func t(_ zh: String, _ en: String) -> String {
        activeCode == .zh ? zh : en
    }
}

enum ChangelogTag {
    case added
    case fixed
    case improved

    var title: String {
        switch self {
        case .added: return L10n.t("新增", "Added")
        case .fixed: return L10n.t("修复", "Fixed")
        case .improved: return L10n.t("优化", "Improved")
        }
    }
}

struct ChangelogItem: Identifiable {
    let id = UUID()
    let tag: ChangelogTag
    let zh: String
    let en: String

    var text: String {
        L10n.t(zh, en)
    }
}

struct ChangelogRelease: Identifiable {
    let version: String
    let date: String
    let items: [ChangelogItem]

    var id: String { version }

    var releaseURL: URL {
        URL(string: "https://github.com/W-H-Chen/daikin-air-notch/releases/tag/\(version)")!
    }

    static let all: [ChangelogRelease] = [
        ChangelogRelease(
            version: "v2.6",
            date: "2026-12-15",
            items: [
                ChangelogItem(
                    tag: .fixed,
                    zh: "修复独立窗口在 AppKit NSToolbar 下 .safeAreaBar(Color.clear) 导致顶底渐进模糊未生效且顶部卡片与标题栏重叠的问题：改用原生 NSVisualEffectView.maskImage 硬件渐进模糊 + 柔和窗口底色羽化层，全局覆盖独立窗口顶部与底部，并同步修正内容起始留白与设置页高度计算",
                    en: "Fixed top & bottom progressive blur not rendering under AppKit NSToolbar (and top card overlapping the titlebar): switched to hardware-accelerated NSVisualEffectView.maskImage progressive blur with soft window-background feathering globally on both top and bottom edges"
                )
            ]
        ),
        ChangelogRelease(
            version: "v2.5",
            date: "2026-12-15",
            items: [
                ChangelogItem(
                    tag: .improved,
                    zh: "独立窗口全局启用与更新日志弹窗同款的顶部与底部原生渐进模糊遮罩（macOS 26+ .scrollEdgeEffectStyle(.soft, for: .vertical) + 顶底 .safeAreaBar，低版本同步提供渐进毛玻璃过渡），所有页面上下滚动更加通透顺滑",
                    en: "Enabled native top & bottom progressive scroll blur masks globally across the standalone window (macOS 26+ .scrollEdgeEffectStyle(.soft, for: .vertical) with top/bottom .safeAreaBar, plus progressive blur fallback on older macOS)"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "独立窗口右上角退出按钮精简为圆形纯电源图标，悬停提示「关闭应用」，并通过动态标题栏留白对齐使窗口右侧边距与左侧红绿灯及卡片边距保持完全一致",
                    en: "Refined the top-right Quit button to a circular icon-only power button with a \"Quit App\" hover tooltip, dynamically aligned so right-side padding symmetrically matches the left traffic-light and card margin"
                )
            ]
        ),
        ChangelogRelease(
            version: "v2.4",
            date: "2026-12-15",
            items: [
                ChangelogItem(
                    tag: .improved,
                    zh: "「空气」与「流量」页面顶部开关全面统一为与「常醒」一致的液态玻璃主状态卡片（发光状态灯 + 状态徽章 + 副标题 + 实时摘要 + 液态玻璃胶囊「开启 / 关闭」按钮），视觉风格三页高度统一",
                    en: "Unified the Air and Traffic module toggles into the same Liquid Glass hero status card as Awake (glowing LED indicator, status badge, summary readout, and capsule Turn On / Turn Off button)"
                )
            ]
        ),
        ChangelogRelease(
            version: "v2.3",
            date: "2026-12-15",
            items: [
                ChangelogItem(
                    tag: .added,
                    zh: "为「空气」「常醒」「流量」三大模块补齐各自独立的功能启停开关：关闭「空气监测」将彻底停止局域网与 IoTCloud 后台轮询；关闭「流量监控」将立即落盘并终止后台 nettop 采集进程（零后台开销），两者关闭期间均保留历史图表查阅与导出，随时一键恢复",
                    en: "Added independent module switches for Air, Awake, and Traffic: turning off Air stops all LAN & IoTCloud polling, and turning off Traffic flushes and stops the background nettop collector (zero overhead) while keeping historical stats viewable"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "所有页面的「退出」按钮统一移至右上角并右对齐（独立窗口置入工具栏右上角胶囊按钮，状态栏小窗口置入顶部右侧电源按钮），底部区域更加干净紧凑",
                    en: "Moved the Quit button to the top-right corner (right-aligned) across all tabs—as a native capsule toolbar button in the standalone window and a top-right power icon in the popover"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "空气页底部的「IoTCloud ↗」与「设备网页 ↗」快捷外链调整为水平单行并排展示",
                    en: "Aligned the Air page's bottom IoTCloud and Device Web external links into a single horizontal row"
                )
            ]
        ),
        ChangelogRelease(
            version: "v2.2",
            date: "2026-12-15",
            items: [
                ChangelogItem(
                    tag: .added,
                    zh: "全新「流量」监控模块上线（路线 3 解耦架构，零权限免关 SIP 开箱即用）：支持总览（月度流量、月底预测、近 7 天曲线、本月 Top 应用）、分析（10分钟～本月任意时段、曲线 / 7×24 热力图、按网络筛选、单应用下钻与远端主机展开、CSV / JSON 导出）与实时速率（60s / 5m / 15m 滚动曲线、活跃进程、局域网/本地流量分离）",
                    en: "Launched the Network Traffic module (Route 3 decoupled zero-privilege architecture): Overview (monthly total, projection, 7-day trend, top apps), Analysis (10m–month ranges, curve & 7x24 heatmap, per-network filter, app drill-down & remote hosts, CSV/JSON export), and Live throughput (60s/5m/15m rolling graph, active processes, LAN separation)"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "内置代理与 VPN 自动去重归因（支持 Mihomo / Clash / Sing-box 等本地代理端口与 Fake-IP TUN 识别），将代理流量归算到源 App 名下，避免双倍计费",
                    en: "Added automatic proxy & VPN deduplication (recognizing local proxy ports and Fake-IP TUN ranges for Mihomo/Clash/Sing-box) to attribute proxied traffic back to originating apps without double counting"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "新增「规则与配额」：支持月/周/日全局上限、按网络月上限（含网络重命名）、单 App 配额规则、自定义预警阈值与异常上传速率告警；代码层预留 TrafficControlEngine 协议接口，后续可无缝接入已签名的 Network Extension 管控插件",
                    en: "Added Quotas & Alerts: monthly/weekly/daily global limits, per-network limits with custom aliases, per-app quota rules, custom threshold & abnormal upload spike alerts, plus decoupled TrafficControlEngine hooks reserved for a future signed Network Extension control plugin"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "独立窗口顶部导航升级为四段式居中布局「空气 / 常醒 / 流量 / 设置」，并新增页面内容上滑时的顶部渐进模糊过渡效果",
                    en: "Upgraded the standalone window toolbar to a centered 4-tab switcher (Air / Awake / Traffic / Settings) with a top progressive blur fade when scrolling content upward"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "状态栏新增「实时网速」显示模式，状态栏小窗口同步新增「流量」速览页，灵动刘海新增可选实时网速微胶囊显示",
                    en: "Added Live Speed mode in the menu bar, compact Traffic view in the popover, and an optional live speed ticker pill inside the Dynamic Notch"
                )
            ]
        ),
        ChangelogRelease(
            version: "v2.1",
            date: "2026-12-15",
            items: [
                ChangelogItem(
                    tag: .added,
                    zh: "全新「常醒」功能模块上线，顶部切换栏升级为三段式「空气 / 常醒 / 设置」，灵动刘海左上角图标升级为免焦点常醒快捷开关，菜单栏新增绿 / 灰 LED 状态灯（开启常醒恒亮绿灯）",
                    en: "Launched the Awake module with 3-tab navigation (Air / Awake / Settings), a non-activating Notch top-left Awake toggle, and a menu bar LED dot (always green when active)"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "新增「保持不熄屏、不锁屏」开关及「空闲时调暗内建屏背光」子选项：支持 0%～100% 目标亮度调节与秒/分/时自定义空闲时间，空闲时仅对 MacBook 内建屏执行非线性平滑渐暗（约 0.85s 感知三次缓出曲线），外接显示器保持常亮不锁屏；移动鼠标或按键约 0.28s 顺滑亮回原亮度（渐变中途可随时无缝打断）",
                    en: "Added Keep Screen Awake & Unlocked with Dim Built-In Display When Idle (0–100% slider + sec/min/hr delay): smoothly fades only the MacBook built-in display via a perceptual cubic ease-out curve (~0.85s) while external displays stay bright & unlocked, and crisply restores brightness (~0.28s, interruptible mid-fade) on input"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "快捷键设置重构为独立总开关（默认关闭并隐藏子项）；开启后可切换「Caps Lock / 自定义」模式，仅在选择 Caps Lock 时展示「防止大写转换」与「防 Caps Lock 同步关闭」",
                    en: "Redesigned shortcut controls behind a master switch (hidden when off) with Caps Lock vs. Custom mode switcher; Caps Lock–specific options only appear in Caps Lock mode"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "设置「外观」新增「常醒页面材质」切换（正常 / 高斯模糊 / 液态玻璃），同时将状态栏常醒页的「高级设置」与展开项整合为同一张平滑延展卡片",
                    en: "Added Awake Page Material picker (Normal / Blur / Liquid Glass) in Settings → Appearance, and unified the popover Advanced Settings header and expanded panel into one smoothly growing card"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "合盖屏幕背光保护：未开不熄屏/不锁屏且无外接屏时合盖自动调用 skylight-pmset display-sleep 熄屏；开启屏幕保护合盖时通过 DisplayServices 将内建屏亮度自动降至 0 并在开盖/退出/崩溃重启后恢复原亮度",
                    en: "Closed-lid thermal & backlight protection: sleeps display via skylight-pmset display-sleep when display protection is off, or auto-dims built-in brightness to 0 via DisplayServices with crash-safe restore when active"
                ),
                ChangelogItem(
                    tag: .fixed,
                    zh: "定时关闭（15m～8h / 自定义）在合盖状态到点恢复 disablesleep 0 后主动调用 pmset sleepnow，确保合盖到点真正进入休眠",
                    en: "Auto-off timer now explicitly invokes pmset sleepnow after restoring disablesleep 0 when expiring with the lid closed"
                ),
                ChangelogItem(
                    tag: .fixed,
                    zh: "密码框防全大写保护：引入 SecureInputDetector + AXObserver 监听密码输入框（kAXSecureTextFieldSubrole），输入密码时自动临时关闭硬件 Caps Lock 并保持常醒，离开后自动恢复",
                    en: "Password-field protection via SecureInputDetector + AXObserver: temporarily releases hardware Caps Lock inside secure text fields while keeping Awake active, then restores on exit"
                ),
                ChangelogItem(
                    tag: .fixed,
                    zh: "中文输入法切换防误关：监听 kTISNotifySelectedKeyboardInputSourceChanged 并加入 350ms 关闭防抖，避免中英文切换误清 Caps Lock 导致常醒中断",
                    en: "Protected against CJK input-source switches clearing Caps Lock via kTISNotifySelectedKeyboardInputSourceChanged recovery and 350ms off-debounce"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "硬件 Caps Lock 读写改用 IOKit IOHIDGetModifierLockState 复用连接与串行 3 次回读确认；「防止大写转换」事件掩码补全 .flagsChanged（KeyCode 57）吞并与未按 Shift 时 A-Z 字符兜底",
                    en: "Switched hardware Caps Lock reads/writes to IOHIDGetModifierLockState with serialized 3x confirmation; DedicatedCapsLockTap now suppresses Caps Lock flagsChanged (KeyCode 57) with ASCII lowercase fallback"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "热键录入暂停旧热键防误触并使用 kEventHotKeyExclusive 独占注册与冲突回滚；手机热点保活改为零子进程 SCDynamicStore 路由检测（普通 Wi-Fi 零开销）",
                    en: "Hotkey recorder suspends active hotkey during capture with exclusive registration & conflict rollback; Hotspot keep-alive uses zero-subprocess SCDynamicStore route inspection"
                ),
                ChangelogItem(
                    tag: .fixed,
                    zh: "重构并发排空管道与硬超时命令执行器防管道死锁，并新增 SIGINT / SIGTERM 信号兜底处理器（即使被 pkill 也会先恢复内建屏亮度与系统正常休眠）",
                    en: "Replaced subprocess execution with concurrent pipe-draining timeout runner and added SIGINT/SIGTERM handlers to restore display brightness and normal sleep even on pkill"
                )
            ]
        ),
        ChangelogRelease(
            version: "v1.23",
            date: "2026-12-10",
            items: [
                ChangelogItem(
                    tag: .added,
                    zh: "设置「其他」新增中英文语言切换（中文 / English），全应用与刘海面板实时响应",
                    en: "Added live Chinese / English language switch in Settings → Other across the entire app"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "独立窗口设置「外观」新增主题切换（跟随系统 / 浅色 / 深色）与程序坞图标显示开关",
                    en: "Added standalone window Theme picker (System / Light / Dark) and Show Dock Icon switch"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "新增本地「近期更新」与「鼓励一下」无标题栏弹窗，采用 macOS 26 渐进模糊滚动遮罩与液态玻璃胶囊按钮",
                    en: "Added local Changelog and Support modals with macOS 26 soft scroll edge blur and Liquid Glass capsule buttons"
                ),
                ChangelogItem(
                    tag: .fixed,
                    zh: "修复「关于」页底部 Star 提示条顶部圆角为直角，精简顶部图标与快捷按钮布局",
                    en: "Fixed About Star banner top corners to sharp 90° angles and streamlined action buttons"
                )
            ]
        ),
        ChangelogRelease(
            version: "v1.22",
            date: "2026-12-10",
            items: [
                ChangelogItem(
                    tag: .added,
                    zh: "连接设置顶部新增当前连接状态（局域网 / Cloud / 离线）与动态数据源选择器",
                    en: "Added live connection status (LAN / Cloud / Offline) and dynamic data source picker"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "支持添加并管理多个局域网地址与多个 IoTCloud MQTT 账号，保存时实时验证并展示加载状态",
                    en: "Support multiple LAN endpoints and multiple IoTCloud MQTT accounts with live verification on save"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "IoTCloud 新增中国节点与美国节点切换，优化默认用户名交互体验",
                    en: "Added China / US regional node switching for IoTCloud with streamlined default username input"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "设置「其他」新增原生开机自启开关（SMAppService），设置分类新增「关于」页面",
                    en: "Added native Launch at Login toggle (SMAppService) and About tab in Settings"
                ),
                ChangelogItem(
                    tag: .fixed,
                    zh: "修复构建打包过程中 Finder 偶发缓存空白应用图标的问题",
                    en: "Fixed Finder occasionally caching a blank app icon during builds"
                )
            ]
        ),
        ChangelogRelease(
            version: "v1.21",
            date: "2026-12-10",
            items: [
                ChangelogItem(
                    tag: .added,
                    zh: "全面升级 macOS 26+ 原生液态玻璃组件，状态栏弹窗支持正常 / 高斯模糊 / 液态玻璃背景",
                    en: "Adopted native macOS 26+ Liquid Glass UI with Standard / Blur / Liquid Glass popover backgrounds"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "刘海空气面板支持纯黑 / 渐变 / 光学折射液态玻璃三种风格及滑块精细调节",
                    en: "Notch Air Panel with Pure Black, Gradient, and live-refraction Liquid Glass styles"
                ),
                ChangelogItem(
                    tag: .added,
                    zh: "独立窗口切换「空气数据」与「设置」时平滑自适应伸缩尺寸，统一像素级边距对齐",
                    en: "Adaptive window sizing when toggling between Air Data and Settings with pixel-aligned margins"
                ),
                ChangelogItem(
                    tag: .improved,
                    zh: "新增 SQLite WAL 模式与历史曲线内存缓存，大幅降低轮询与渲染开销",
                    en: "Enabled SQLite WAL mode and in-memory chart caching for lower CPU and GPU usage"
                ),
                ChangelogItem(
                    tag: .fixed,
                    zh: "修复独立窗口切换设置页时偶发的布局闪退问题",
                    en: "Fixed a layout crash when switching between Air Data and Settings in the standalone window"
                )
            ]
        )
    ]
}
