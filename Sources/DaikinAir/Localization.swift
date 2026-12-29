import Combine
import Foundation
import os

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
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

    private nonisolated static let activeLock = OSAllocatedUnfairLock<AppLanguage>(
        initialState: AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "") ?? .zh
    )

    @Published var language: AppLanguage {
        willSet {
            Self.activeLock.withLock { $0 = newValue }
        }
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "appLanguage")
        }
    }

    private init() {
        let saved = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "") ?? .zh
        Self.activeLock.withLock { $0 = saved }
        self.language = saved
    }

    nonisolated static var current: AppLanguage {
        activeLock.withLock { $0 }
    }

    nonisolated static func t(_ zh: String, _ en: String) -> String {
        current == .zh ? zh : en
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
    var localBuild = false

    var id: String { version }

    var releaseURL: URL {
        let project = "https://github.com/W-H-Chen/Skylight"
        // These changes shipped as part of a later public release. Link to
        // their own sections in the versioned log instead of missing tags.
        switch version {
        case "v3.7", "v3.6", "v3.4", "v3.3", "v3.2.1":
            let anchor = version.replacingOccurrences(of: ".", with: "-")
            return URL(string: "\(project)/blob/v3.8/CHANGELOG.md#\(anchor)")!
        default:
            return URL(string: "\(project)/releases/tag/\(version)")!
        }
    }

    static let all: [ChangelogRelease] = [
        ChangelogRelease(version: "v4.1.1", date: "2026-12-29", items: [
            ChangelogItem(tag: .added, zh: "在「设置 → 其他 → 备份与恢复」中，按需勾选配置和历史存储，导出为本地文件。历史分类显示记录数、大小和勾选合计。导入前可再次选择项目。配置仅替换所选项，历史记录合并时保留本机已有数据。", en: "In Settings → Other → Backup & Restore, choose settings and history to export to a local file. Review record counts and selected history size, then choose again on import. Selected settings are replaced and existing history takes precedence."),
            ChangelogItem(tag: .added, zh: "空气质量、应用流量、站点与域名、流量提醒可分别备份。文件未加密，请妥善保管。备份不含登录凭据、对话内容、传感器连接或系统授权。", en: "Back up air quality, traffic by app, sites and domains, and alerts separately. Keep the unencrypted file private. Credentials, chats, sensor connections and system permissions are excluded."),
            ChangelogItem(tag: .improved, zh: "额度页默认先显示 AI 活动。点「管理」拖动双横线排序、隐藏或恢复板块。点「账号」管理登录与分组。缺少 Codex 或 Antigravity 命令行工具时可选择安装方式。", en: "AI activity comes first in Quota. Use Manage to drag, hide or restore sections, and Accounts for sign-ins and groups. Choose an installation method for missing Codex or Antigravity command-line tools."),
            ChangelogItem(tag: .added, zh: "点图标切换 Codex 与 Antigravity，也可展示全部账号。在「活动 → 灵动显示」单独选择额度布局。选择「全部展示」后，刘海、顶部把手和水晶悬浮球可每行显示两个账号。菜单栏和独立窗口保留完整卡片。", en: "Switch between Codex and Antigravity by icon or show all accounts. Set the layout independently in Activity → Dynamic Display. With Show all, the notch, top handle and crystal orb can fit two per row. The menu bar and standalone window retain full cards."),
            ChangelogItem(tag: .improved, zh: "「设置 → 活动 → 灵动显示」集中管理刘海、顶部把手、水晶悬浮球和灵动岛，样式保留在「外观」。空气页可直达「活动 → 连接」设置大金传感器。", en: "Settings → Activity → Dynamic Display groups the notch, top handle, crystal orb and Dynamic Island. Styles stay in Appearance. Open Daikin connection settings directly from Air."),
            ChangelogItem(tag: .improved, zh: "常醒的仅外屏模式、键盘背光和视频计时移至高级设置。电源与电池模式默认在观看视频时暂停空闲计时，保留手动选择。悬停在 ⓘ 上可查看说明和其他应用的防休眠请求。", en: "External display mode, keyboard lighting and video timing are under Advanced Settings in Awake. Video pauses the idle timer by default on battery and AC power. Saved choices are preserved. Hover over ⓘ to learn about sleep requests from other apps."),
            ChangelogItem(tag: .improved, zh: "欢迎页可直接跳过引导，跳过后会提示如何重看。新用户默认显示额度、常醒、空气、流量四个标签。首次打开菜单栏可在「其他」中拖动排序或隐藏不用的标签。", en: "Skip the tour from the welcome page and see where to replay it. New installations start with Quota, Awake, Air and Traffic. The first menu visit highlights where to drag or hide tabs in Other.")
        ], localBuild: true),
        ChangelogRelease(version: "v4.0", date: "2026-12-28", items: [
            ChangelogItem(tag: .added, zh: "首次启动时，引导会在屏幕中央打开。跟着动画试切刘海页面、点开示例任务，最后选择常用标签。可暂停、跳过，或从「设置 → 关于」重看。", en: "The tour opens in the center of the screen on first launch. Try switching notch pages, opening a sample task and choosing tabs. Pause, skip or replay it from Settings → About."),
            ChangelogItem(tag: .added, zh: "菜单栏演示逐页展示查看 PM2.5 走势、开启常醒倒计时、查找活跃应用和对比账号额度。还可预览独立窗口、顶部把手和悬浮球。演示使用模拟数据。", en: "Follow the menu bar demos to inspect a PM2.5 reading, start an Awake timer, find active apps and compare quota across accounts. Preview the separate window, top handle and floating orb with sample data."),
            ChangelogItem(tag: .added, zh: "无刘海屏幕可开启顶部把手。把指针停在屏幕最上边缘正中约半秒，面板就在当前屏幕展开。经过菜单栏或拖动文件时不会触发。", en: "Enable the top handle on a display without a notch. Rest the pointer at the center of the very top edge for about half a second to open the panel there. Menu bar use and file drags do not trigger it."),
            ChangelogItem(tag: .added, zh: "在「设置 → 外观 → 刘海」开启悬浮球。点按展开，拖动可跨屏，位置会自动记住。右键可隐藏到明天或停用。还可让标志仅在本机 Codex 执行任务时旋转。", en: "Enable the orb in Settings → Appearance → Notch. Click to expand or drag across displays. Skylight remembers the position. Right-click to hide it for the day or disable it. The logo can rotate while local Codex tasks run."),
            ChangelogItem(tag: .added, zh: "在 macOS 27.3 及以上可单独开启实时活动，显示任务数、本机额度、空气提醒和常醒倒计时。展示位置由系统决定。摘要不含对话原文、账号或设备名。", en: "On macOS 27.3 or later, opt into Live Activities for task counts, local quota, air alerts and Awake timers. macOS controls placement. Summaries exclude conversations, account names and device names."),
            ChangelogItem(tag: .improved, zh: "刘海、顶部把手和悬浮球默认先显示 AI，也可选「空气」或「跟随任务」。外观设置分为状态栏、刘海和通用，触控板震动可单独关闭。", en: "The notch, top handle and orb open to AI by default. Choose Air or Follow Tasks instead. Appearance now groups menu bar, notch and general controls, including a separate haptics switch."),
            ChangelogItem(tag: .improved, zh: "同时显示最多三条完整任务，滚动可看更多。运行、持续模式和休眠有不同标记。完成后显示距今时间，收到已读记录后移除。点按任务可回到 Codex 对应对话。", en: "See three complete tasks at a time and scroll for more. Running, persistent and sleeping tasks have distinct indicators. Completed tasks show how long ago they finished and disappear once marked read. Click a task to open its Codex conversation."),
            ChangelogItem(tag: .improved, zh: "空气页将连接状态和更新时间放在一起，六项指标分三列对齐。需要留意的读数会泛起淡黄色呼吸光，开启「减弱动态效果」后保留静态高亮。", en: "Air shows the connection next to the timestamp and aligns six readings in three columns. Readings that need attention glow pale yellow. Reduce Motion keeps the highlight steady."),
            ChangelogItem(tag: .improved, zh: "通过浏览器或设备代码登录 Codex 后即可添加账号，之后再改名、分组或贴标签。可按组和标签筛选。保留 Antigravity CLI 当前账号，移除依赖 CodexBar 的订阅入口。", en: "Add Codex accounts with browser or device-code sign-in. Rename, group, tag and filter them later. The current Antigravity CLI account remains supported. Integrations that required CodexBar have been removed."),
            ChangelogItem(tag: .improved, zh: "每个账号单独设置刷新频率。升级保留已有频率和暂停状态，新账号默认仅在查看时刷新。自适应模式下，本机账号运行任务时更频繁地更新，其他账号按各自的用量变化调整。", en: "Each account has its own interval. Existing intervals and pauses carry over. New accounts refresh only while open. Adaptive refresh checks the local account more often during tasks. Other accounts adjust independently as their usage changes."),
            ChangelogItem(tag: .added, zh: "状态栏可显示指定账号的 AI 剩余额度，沿用该账号的刷新频率。超过 10 分钟的读数带有「~」标记。未开启额度时，刘海只显示一行设置入口。", en: "Show a selected account’s remaining quota in the menu bar using its existing refresh schedule. A tilde marks readings older than ten minutes. When quota is off, the notch shows a one-line setup hint."),
            ChangelogItem(tag: .fixed, zh: "恢复菜单栏小窗可拖动的玻璃滑块。修复双指横滑因惯性反复切页、任务悬停圆角被裁切等问题。点击悬浮球展开时不再重复震动，手动翻页仍可提供反馈。", en: "The draggable glass selector is back. Fixed trackpad momentum causing extra page changes and clipped hover highlights. Clicking the orb no longer adds a second haptic pulse. Manual page changes can still provide feedback.")
        ]),
        ChangelogRelease(version: "v3.8", date: "2026-12-28", items: [
            ChangelogItem(tag: .added, zh: "「额度」按订阅查看剩余比例、重置时间和 Codex 重置卡。每项单独开启，支持 Codex、Antigravity CLI 和可选的 CodexBar 服务。", en: "Quota shows remaining usage, reset times and banked Codex resets. Connect Codex, Antigravity CLI or optional CodexBar providers individually."),
            ChangelogItem(tag: .added, zh: "可添加多个 Codex 账号，分别设置刷新频率、查看更新时间。自适应只在本机账号运行任务时加速，可开启低额度与消耗过快提醒。", en: "Add Codex accounts with separate intervals and update times. Adaptive speeds up for active local tasks only. Opt into low quota and rapid-use alerts."),
            ChangelogItem(tag: .added, zh: "点击刘海右侧状态或双指横滑切换空气与 AI 页。可查看本机 Codex 任务和时长，标题与进度文字默认隐藏。", en: "Click the status or swipe between Air and AI in the notch. See local Codex activity and elapsed time. Titles and progress text are hidden by default."),
            ChangelogItem(tag: .improved, zh: "四个标签全部显示时自动加宽状态栏窗口。保留原标签顺序和隐藏设置，多个窗口共享查询。", en: "The menu widens for four tabs and preserves existing tab preferences. Windows share the same quota checks.")
        ]),
        ChangelogRelease(version: "v3.7", date: "2026-12-25", items: [
            ChangelogItem(tag: .fixed, zh: "修复内建屏调暗至 0% 后键盘背光仍亮。仅外屏也可联动，恢复时保留手动调亮。", en: "Sync the built-in keyboard light with 0% panel brightness and external-only mode. Preserve manual brightness increases."),
            ChangelogItem(tag: .added, zh: "常醒面板可核对实际请求、热点网关响应和近期休眠记录，并按应用说明可能受影响的功能。", en: "Verify Awake requests, local hotspot gateway replies and recent sleep causes. See which behaviors other apps may affect."),
            ChangelogItem(tag: .added, zh: "新增本次自动修复，只补回 Skylight 缺失的防空闲休眠或防熄屏请求。视频播放时可选择本次照常计时。", en: "Opt in to bounded repair of Skylight’s missing idle or display sleep requests. Optionally keep timers running during video playback.")
        ]),
        ChangelogRelease(version: "v3.6", date: "2026-12-24", items: [
            ChangelogItem(tag: .added, zh: "常醒面板显示其他应用的防休眠请求，以及对自动熄屏、定时锁屏和调暗的可能影响。仅在面板可见时刷新。", en: "The Awake dashboard shows other apps’ sleep requests and their possible effects on display sleep, timed locking and dimming. Updates only while visible."),
            ChangelogItem(tag: .added, zh: "新增仅使用外接显示器（实验性）。开盖切换，在目标外屏确认，可单独开启外屏常亮。", en: "Added experimental External Displays Only mode. Confirm on the external display with the lid open, then optionally keep it on and unlocked.")
        ]),
        ChangelogRelease(version: "v3.5", date: "2026-12-16", items: [
            ChangelogItem(tag: .improved, zh: "悬停趋势侧窗与指标详情窗改为纯毛玻璃背景，移除上下泛白渐隐与液态玻璃效果，大幅提升图表可读性。", en: "Switched the hover trend side panel and metric detail window to uniform frosted glass without top/bottom white glare or Liquid Glass distortion."),
            ChangelogItem(tag: .improved, zh: "重做折线图鼠标悬停详情卡：改为紧随数据点浮动的清晰卡片，更大字号展示数值、时间以及聚合区间的最低/最高值与采样数，不再遮挡顶部范围切换栏。", en: "Redesigned chart hover details into a larger point-tracking floating card showing value, timestamp, and aggregated min/max/sample count without overlapping the range switcher."),
            ChangelogItem(tag: .added, zh: "新增「历史存储」管理中心（设置 → 其他）：提供分类环形图与记录统计，支持按分类勾选与时间范围清理（7天/30天/90天/1年/全部）、按时间范围汇总压缩（1周/1月/3月/半年/1年，附压缩原理说明），以及 100 MB～1 GB / 无限制分段上限滑块（超限时自动从最早数据开始清理）。", en: "Added the History Storage manager (Settings → Other) with a category donut chart, selectable time-range cleanup (7D/30D/90D/1Y/All), lossless-aggregate compression (1W/1M/3M/6M/1Y with method explanation), and a stepped max storage slider (100 MB–1 GB / No Limit) that automatically prunes oldest records first.")
        ]),
        ChangelogRelease(version: "v3.4.4", date: "2026-12-16", items: [
            ChangelogItem(tag: .fixed, zh: "修复观看 Safari 等浏览器网页视频时仍触发空闲调暗的问题：全面识别 Safari/WebKit、Firefox、Chromium 及主流视频播放器的防熄屏声明，同时继续排除纯音频与暂停状态。", en: "Fixed Safari and browser web video still triggering idle dimming by recognizing WebKit, Firefox, Chromium, AVFoundation, and major video player display-sleep assertions while excluding pure audio and paused states."),
            ChangelogItem(tag: .fixed, zh: "修复「系统默认」开盖期间阻止系统按时关屏的逻辑冲突，并补充关屏后锁屏策略遵循 macOS「锁定屏幕」设置的提示说明。", en: "Fixed System mode blocking macOS display-off delay while open and added a caption explaining that display-off locking follows macOS Lock Screen settings.")
        ]),
        ChangelogRelease(version: "v3.4.3", date: "2026-12-16", items: [
            ChangelogItem(tag: .fixed, zh: "修复关闭「开盖时自动锁屏」后开盖仍锁屏的问题：合盖不休眠期间关闭此开关时，不再触发系统熄屏锁屏，改为合盖关闭内建屏背光并保持不锁屏，开盖直接恢复；开启时开盖立即锁屏。", en: "Fixed lid-open still locking when \"Lock on Lid Open\" is off: dims built-in backlight to 0% without triggering macOS display-off lock when off, and locks immediately on lid open when on."),
            ChangelogItem(tag: .fixed, zh: "硬件合盖/开盖事件实时同步状态机与背光控制，优化锁屏失败通知权限提示文案。", en: "Hardware clamshell close/open events now directly drive lock and backlight state without polling delay; clarified lock-failure notification warning text.")
        ]),
        ChangelogRelease(version: "v3.4.2", date: "2026-12-16", items: [
            ChangelogItem(tag: .improved, zh: "无签名 / 临时签名版本全面支持「合盖不休眠」，无需付费 Apple 开发者账号即可一次授权使用并随时移除。", en: "Full Closed-Lid Awake support on unsigned / Ad-hoc builds with one-time authorization and one-click revocation, no paid Apple Developer account required."),
            ChangelogItem(tag: .improved, zh: "受限助手升级安装至 `/Library/PrivilegedHelperTools`（仅接受 4 个固定动作、单用户 `sudoers` + `visudo` 校验 + 每次调用校验 SHA-256 与权限），并自动迁移旧版 `/usr/local/libexec` 助手。", en: "Restricted helper installs to `/Library/PrivilegedHelperTools` with 4 fixed actions, single-user `visudo`-validated `sudoers`, per-call SHA-256/ownership checks, and automatic legacy cleanup."),
            ChangelogItem(tag: .added, zh: "新增独立管道守护进程（`SkylightLid --guard`），无签名版同样支持主程序崩溃 / 卡死 / 高温时自动恢复系统休眠。", en: "Added an independent pipe guard (`SkylightLid --guard`) providing automatic sleep restoration on crash, hang, or overheating for unsigned builds.")
        ]),
        ChangelogRelease(version: "v3.4.1", date: "2026-12-16", items: [
            ChangelogItem(tag: .fixed, zh: "安全与签名加固：切换图标不再修改已签名 `.app` 包；移除硬编码默认 MQTT 账号并离开连接页清空密码草稿；局域网地址限定私网与本地主机名；数据库启用防符号链接打开与权限加固；导出 CSV 防公式注入；旧助手清理兼容 Homebrew `/usr/local`。", en: "Security & signing: icon switching no longer mutates the signed `.app` bundle; removed hardcoded default MQTT username; restricted LAN addresses to private/local hosts; hardened SQLite open flags and permissions; neutralized CSV formula injection; legacy cleanup now supports Homebrew `/usr/local`."),
            ChangelogItem(tag: .fixed, zh: "常醒与合盖守护修复：守护断连后客户端清理失效租约、服务端每 10 秒重试恢复；编辑备用供电定时不再取消实时「本次合盖关闭」；修复双窗口编辑与快捷键录制冲突、全角数字输入及未授权开关提示。", en: "Awake & lid helper: cleared stale XPC ownership and added 10s rollback retries on disconnect; editing inactive timers preserves live Stop-on-Close; fixed cross-window editing/hotkey conflicts, full-width digit input, and unauthorized toggle states."),
            ChangelogItem(tag: .fixed, zh: "流量与空气监测修复：聚合 `nettop` 重复 Socket 消除幽灵流量；精确匹配 `dae` 避免误杀 `*Daemon` 进程；保留新进程首帧流量；修复网络重命名被还原、时间轴/热力图时区与降采样统计、占比与域名聚合、`L10n` 并发竞争及多云端部分失败丢设备。", en: "Traffic & air: aggregated duplicate `nettop` sockets, matched `dae` exactly to protect `*Daemon` processes, kept first-frame traffic for new processes, preserved network renames, fixed timeline/heatmap timezone & downsampling, accurate shares/domains, thread-safe `L10n`, and partial cloud outages."),
            ChangelogItem(tag: .fixed, zh: "历史清理与交互修复：自动与手动清理均串行压缩并截断 WAL，增加 `bucket` 索引；修复拖拽中断卡死、图表悬停残留、辅助窗口主题同步与详情窗初始尺寸闪烁。", en: "History & UI: serialized auto/manual pruning with compaction, WAL truncation and a `bucket` index; fixed drag-cancellation freezes, stale hover tooltips, auxiliary window theme sync, and initial detail sizing."),
            ChangelogItem(tag: .improved, zh: "性能优化：刘海折射像素签名移出主线程，光晕改 1x 多槽缓存，刘海与常醒空闲自适应降频；隐藏悬停窗与关闭大窗口后释放视图与订阅；流量列表改 `LazyVStack` 并合并高频 SQLite 汇总查询。", en: "Performance: moved notch refraction hashing off `@MainActor`, added 1x multi-slot halo caching and adaptive idle polling, detached hidden hover/closed main windows, switched traffic rows to `LazyVStack`, and consolidated SQLite summary queries.")
        ]),
        ChangelogRelease(version: "v3.4", date: "2026-12-16", items: [
            ChangelogItem(tag: .improved, zh: "可提前选择「合盖关闭常醒，恢复系统默认睡眠」。本次选择跨供电切换，暂停其他定时和合盖防睡眠，保留电池与电源偏好。取消、手动结束或合盖后恢复原配置。", en: "Preselect Stop Awake on Lid Close. This one-time choice follows power changes and suspends other timers and closed-lid protection without overwriting either profile. Cancel, stop or close the lid to restore the presets."),
            ChangelogItem(tag: .improved, zh: "状态栏与独立窗口共用合盖控件。监听真实合盖事件并在睡眠前和唤醒时复查。只释放 Skylight 的请求，其他应用仍可能阻止休眠。", en: "Both windows share lid controls. Hardware events supplement checks before sleep and on wake. Skylight releases its own requests. Other apps can still prevent sleep."),
            ChangelogItem(tag: .added, zh: "空闲调暗前最多 5 秒先降低亮度差的 35%，短时限提前约三分之一。到时平滑降至目标，键鼠活动恢复，原亮度偏低时不会调亮。", en: "Preview 35% of the brightness drop up to five seconds early, or a third of short intervals. Fade to target at timeout and restore on input."),
            ChangelogItem(tag: .fixed, zh: "视频检测移至后台，锁屏前再次检查播放与输入。排除暂停和纯音频提示。未能确认锁屏时显示应用内警告并尝试发送通知，提示通知权限不足。", en: "Check playback in the background and recheck playback and input before idle lock. Exclude pause and audio hints. Warn in-app on unconfirmed lock or unavailable alerts."),
            ChangelogItem(tag: .improved, zh: "只撤销本次持有的常醒请求，不再强制整机睡眠。检测到原有禁止睡眠时提示，外部取消后不抢回。多个程序同时写入相同的系统设置时无法可靠区分来源。", en: "Release only our assertions and stop forcing sleep. Warn about existing sleep overrides and yield to external clearing. Concurrent identical system writes cannot be attributed reliably."),
            ChangelogItem(tag: .improved, zh: "高温危急或合盖时温度严重偏高会停止常醒。每 30 秒核对本次合盖防睡眠，主程序退出或 2 分钟无响应时独立守护尝试恢复并有限重试。", en: "Stop at critical thermal pressure or serious pressure with lid closed. Verify our lid override every 30 seconds and attempt rollback with bounded retries on exit or after two minutes without a heartbeat."),
            ChangelogItem(tag: .improved, zh: "开发签名版与正式签名版改用 macOS 后台服务。管理员批准后无需按日续期，授权可移除。临时签名版不能启用合盖助手，普通常醒仍可用。", en: "Apple Development and Developer ID builds use a macOS background service. Approval persists without daily renewal and can be revoked. Ad-hoc builds retain regular Awake but cannot enable the lid helper."),
            ChangelogItem(tag: .improved, zh: "更新授权会先清理旧助手和旧规则，可能单独要求管理员确认。清理失败时不会启用新服务。双方校验签名，仅当前控制台用户的 Skylight 可申请合盖控制。", en: "Updating removes the legacy helper and rule first and may require a separate admin confirmation. Cleanup failure blocks activation. Both endpoints verify signatures and only Skylight in the console session can acquire control."),
            ChangelogItem(tag: .added, zh: "设置 → 其他显示空气与流量数据库占用。可确认后清理 90 天前的历史并压缩文件，也可开启 512 MiB 触发的每日清理。默认不自动删除。", en: "Other settings show combined history size. Confirm to prune records older than 90 days and compact, or opt into daily checks at 512 MiB. Automatic deletion defaults off."),
            ChangelogItem(tag: .improved, zh: "按功能调整硬件轮询。流量保持秒级采集并减少数组复制。刘海折射改用 Metal，连续静态画面跳过重复渲染并降低采样频率。", en: "Adapt hardware polling and reduce copies in one-second traffic sampling. Metal refraction skips redundant frames and backs off on static content.")
        ]),
        ChangelogRelease(version: "v3.3", date: "2026-12-16", items: [
            ChangelogItem(tag: .added, zh: "常醒新增「观看视频时暂停空闲计时」，电源、电池可分别设置。默认开启。识别到播放器的防熄屏请求时暂停应用调暗和定时锁屏，请求结束后重新计时。后台播放也可能延后锁屏，部分播放器无法识别。", en: "A per-power video option pauses app dimming and idle lock during recognized video display requests. Enabled by default. Background playback may defer locking. Some players are not detected."),
            ChangelogItem(tag: .fixed, zh: "本次合盖防休眠由独立进程看护，主程序异常退出后尝试恢复并有限重试。不会接管启动前已有的禁止休眠状态。守护进程同时被终止或授权失效时仍可能无法恢复。", en: "A separate guard attempts rollback when the app exits unexpectedly, with bounded retries. It preserves pre-existing settings. Killing both processes or losing authorization can prevent restoration."),
            ChangelogItem(tag: .improved, zh: "合盖前检查助手文件、目录权限和摘要。锁屏请求失败时再次核对，最多请求两次。无法确认时在应用内提醒，并尝试发送系统通知。", en: "Verify helper ownership, permissions and digest. Request lock at most twice, then warn in-app and attempt a notification if unconfirmed."),
            ChangelogItem(tag: .improved, zh: "局域网读取禁用重定向、Cookie 和缓存，单次响应限制为 512 KiB。仅支持 HTTP 的设备仍需使用可信网络。", en: "LAN requests reject redirects, cookies and cache and limit responses to 512 KiB. Use a trusted network for HTTP devices."),
            ChangelogItem(tag: .improved, zh: "常醒及大写锁定触发均关闭时减少轮询。窗口被遮挡时暂停空气提醒，降低刘海检测与低电量模式折射刷新频率。", en: "Reduce inactive polling, pause occluded air pulses and lower notch and low-power refraction refresh rates."),
            ChangelogItem(tag: .improved, zh: "流量采集保留秒级统计，空闲时减少汇总查询、零流量写入和缓存占用。限制数据库日志保留大小，全部历史跨越两年以上时合并图表点，保留原始记录。", en: "Keep one-second traffic counters while reducing idle queries, zero-byte writes and cache use. Limit retained SQLite journals and aggregate long-range charts without deleting records.")
        ]),
        ChangelogRelease(version: "v3.2.1", date: "2026-12-16", items: [
            ChangelogItem(tag: .improved, zh: "插拔电源时，常醒页自动切换到实际供电配置。手动预编辑另一套设置时，重复通知不会打断编辑。插头或电池图标始终显示实际供电来源，绿色表示常醒已开启，灰色表示已关闭。", en: "The Awake selector follows adapter and battery transitions. Repeated notifications preserve manual edits. The plug or battery shows the actual power source, green when Awake is on and gray when off.")
        ]),
        ChangelogRelease(
            version: "v3.2",
            date: "2026-12-16",
            items: [
                ChangelogItem(tag: .added,
                              zh: "常醒开关下新增电源和电池两套配置。首次沿用旧设置，随后分别保存定时关闭、合盖运行、开盖锁屏、屏幕模式、调暗、热点、状态指示及快捷键。编辑另一套不会立即切换运行设置。",
                              en: "Separate adapter and battery profiles inherit previous preferences for timers, lid behavior, display, dimming, hotspot, status and shortcuts. Editing the inactive profile does not activate it."),
                ChangelogItem(tag: .improved,
                              zh: "切换供电后约 3 秒内自动应用对应配置，常醒已开启时按新时长重新倒计时。授权仍由本机共用。",
                              en: "Power changes apply the matching profile within about three seconds and restart an active countdown with the new duration. Permissions remain shared."),
                ChangelogItem(tag: .improved,
                              zh: "合并为系统默认、锁屏、不锁屏、不熄屏不锁屏四档。系统默认只读显示电源及电池的熄屏时间，缺失时标明未读取。熄屏时间不等于要求密码的时间。",
                              en: "Four display modes replace the previous toggles. System shows display sleep delays for both power sources when available. These are distinct from password delays."),
                ChangelogItem(tag: .added,
                              zh: "锁屏模式按实际空闲时间请求锁定，可选择秒、分、时，最长 24 小时。非默认模式在常醒期间尝试暂缓普通自动锁屏，保持亮屏模式还暂停空闲调暗。退出常醒后释放临时请求，不修改系统锁定偏好。手动锁屏及强制策略仍优先，系统可能提前锁定。",
                              en: "Lock uses idle seconds, minutes or hours up to 24 hours. Non-system modes request temporary idle lock deferral while Awake is active. Keep On also pauses dimming. Stopping releases requests without changing lock preferences. Manual locks and enforced policies take priority."),
                ChangelogItem(tag: .improved,
                              zh: "外观中直接预览光环和拱窗，选中项下方显示圆点。窗口背景和常醒、流量材质移至应用图标之后。",
                              en: "Appearance previews Ribbon and Arch with a selection dot. Background and card materials follow the app icons.")
            ]
        ),
        ChangelogRelease(
            version: "v3.1",
            date: "2026-12-16",
            items: [
                ChangelogItem(tag: .added,
                              zh: "新增「夜环」（默认）和「珠光」，恢复「流风」原方向，保留「晨曦」。原光旋、暮光和极光用户自动使用夜环。",
                              en: "Night is the new default, including for retired icons. Pearl, Breeze in its original orientation and Sunrise are available."),
                ChangelogItem(tag: .added,
                              zh: "状态栏图标可选光环或拱窗。关闭常醒状态时自动适应菜单栏黑白配色。开启时红色表示关闭，绿色表示开启。隐藏读数旁图标后，仅在显示常醒状态且常醒运行时出现绿点。",
                              en: "Choose Ribbon or Arch. Status tint is red when off and green when on, or monochrome when disabled. Hidden reading icons show a green dot only while status and Awake are both on."),
                ChangelogItem(tag: .added,
                              zh: "常醒可在空闲 1 至 1440 分钟后请求锁屏，默认关闭。系统锁定策略仍有效，无法确认锁屏时显示提示。开盖锁屏独立于保持亮屏。",
                              en: "Optional idle lock requests a lock after 1–1440 minutes. System policies remain in effect. Unconfirmed locks show a warning. Lid-open lock works independently."),
                ChangelogItem(tag: .improved,
                              zh: "空闲调暗独立于保持亮屏。保持不熄屏、不锁屏时暂停空闲锁屏与调暗，关闭后恢复原偏好。常醒菜单可滚动。",
                              en: "Keep Screen Awake pauses app idle locking and dimming without discarding preferences. Long Awake panels scroll.")
            ]
        ),
        ChangelogRelease(
            version: "v3.0",
            date: "2026-12-16",
            items: [
                ChangelogItem(tag: .added,
                              zh: "默认应用图标改为「流风」，外观设置新增「晨曦」「光旋」，保留「暮光」「极光」。快速切换时按选择顺序更新图标。",
                              en: "Breeze is the new default. Sunrise, Spectrum, Twilight and Aurora remain available in Appearance. Icon changes are applied in order."),
                ChangelogItem(tag: .improved,
                              zh: "温湿度等读数旁的状态点改为 10 点宽的常醒图标。关闭时为白色，开启时为绿色。外观与常醒页共用同一开关。",
                              en: "A 10-point icon replaces the dot beside menu readings. White means off and green means Awake is on. Appearance and Awake share one toggle."),
                ChangelogItem(tag: .fixed,
                              zh: "读数数量异常时保留上次完整读数并标记离线，防止写入历史记录时越界。",
                              en: "Incomplete samples now mark the device offline and preserve the last complete readings without indexing past the input."),
                ChangelogItem(tag: .fixed,
                              zh: "合盖传感器短暂读取失败时保留最近一次有效状态。常醒轮询复用同一次采样，避免重复访问硬件。",
                              en: "Keep the last confirmed lid state across missing samples and reuse one hardware reading per Awake poll.")
            ]
        ),
        ChangelogRelease(
            version: "v2.10",
            date: "2026-12-15",
            items: [
                ChangelogItem(tag: .added,
                              zh: "状态栏新增「仅显示图标」，首次使用时默认选中。常醒关闭时拱窗图标为白色，开启时变为绿色，无需额外状态点。升级保留原有读数选择。",
                              en: "Icon Only is the default for new installs. The arch turns from white to green when Awake is active, replacing the LED in this mode. Existing reading preferences are preserved."),
                ChangelogItem(tag: .fixed,
                              zh: "移除状态栏窗口重复叠加的边缘材质，修复深浅主题下的黑白色块。长设置页仅在滚动区边缘渐隐，右侧为滚动条留出独立空间。",
                              en: "Removed overlapping materials that caused dark and light bands in the menu panel. Long settings panes fade at the scroll edges and reserve space for the scroll bar."),
                ChangelogItem(tag: .improved,
                              zh: "常醒页将「系统行为与扩展」移至「定时关闭」下方，快捷键设置放在最后。",
                              en: "Moved System Behavior & Extras below the Awake timer and placed keyboard shortcuts last.")
            ]
        ),
        ChangelogRelease(
            version: "v2.9",
            date: "2026-12-15",
            items: [
                ChangelogItem(tag: .fixed,
                              zh: "状态栏窗口同步应用原生窗口和页面的主题。切换深色时背景、文字与控件同步更新，关闭同步后恢复跟随系统。",
                              en: "Apply the selected theme to the menu window and its content. Turning sync off restores the system appearance."),
                ChangelogItem(tag: .fixed,
                              zh: "状态栏的连接、外观、其他、关于四页按内容重新计算高度。添加设备或展开选项时自动调整，超过屏幕可用高度才需要滚动。",
                              en: "Size each menu settings page to its content, including expanded forms. Scroll only when the available screen height is exceeded."),
                ChangelogItem(tag: .improved,
                              zh: "状态栏、独立窗口、趋势图、更新日志、赞助与流量弹窗共用渐变模糊边缘。强度沿用「外观」中的遮罩设置，指标详情增加毛玻璃底层和圆角裁切。",
                              en: "Share adjustable gradient edge blur across the menu, main window, charts, changelog, support and traffic panels. Metric details use a frosted backdrop and rounded clipping."),
                ChangelogItem(tag: .improved,
                              zh: "在「其他 → 顶部标签页」按住双横线拖动排序，支持跨两行移动。保留隐藏开关、最后一页保护和恢复默认。",
                              en: "Drag the two-line handles to reorder tabs across one or two rows. Visibility controls, last-tab protection and reset remain available."),
                ChangelogItem(tag: .improved,
                              zh: "空气卡片、悬浮趋势和指标详情共用状态标识。黄色和红色标识持续轻柔扩散，绿色保持静止。图表圆点仅在黄色时扩散。过期或暂停时停止提醒，减弱动态效果时使用静态描边。",
                              en: "Cards and detail charts share status badges. Amber and red badges pulse continuously. Only amber chart points pulse. Stale or paused data stops the animation. Reduce Motion uses static outlines."),
                ChangelogItem(tag: .fixed,
                              zh: "修复部分二级窗口第一次拖动无响应的问题。可从标题区域拖动，关闭按钮和图表保留各自操作。",
                              en: "Handle first-click dragging in floating window headers while keeping close buttons and charts interactive."),
                ChangelogItem(tag: .added,
                              zh: "刘海外观下新增「预览效果」，默认关闭。打开外观设置不再自动展开刘海。离开外观页后结束预览，正常悬停行为不变。",
                              en: "Notch preview is now opt-in under Notch Appearance. Leaving Appearance ends the preview. Normal hover behavior is unchanged.")
            ]
        ),
        ChangelogRelease(
            version: "v2.8",
            date: "2026-12-15",
            items: [
                ChangelogItem(tag: .improved,
                              zh: "独立窗口的上下边缘更通透。遮罩强度默认 56%，可在「设置 → 外观」中调到 0% 至 100%。拖动时即时预览，0% 关闭额外遮罩。",
                              en: "The main window now has lighter edges. In Settings → Appearance, adjust edge shading from 0% to 100% with live feedback. The default is 56%."),
                ChangelogItem(tag: .improved,
                              zh: "刘海左上角用状态灯和「常醒」文字替代闪电，点击仍可开关常醒。移除中间重复的常醒和倒计时徽标，给设备名称、流量和更新时间留出空间。",
                              en: "The top-left notch switch now pairs the status light with Awake. Removing the duplicate center badge and countdown leaves more room for the device, traffic and timestamp."),
                ChangelogItem(tag: .improved,
                              zh: "空闲目标亮度从 0% 到 100% 共 11 个刻度，每 10% 吸附一次。原有亮度就近对齐，0% 仍表示关闭背光。",
                              en: "Idle brightness snaps to 11 stops in 10% increments. Existing values round to the nearest stop. Zero still turns off the backlight."),
                ChangelogItem(tag: .added,
                              zh: "状态栏和独立窗口的设置入口改为退出键左侧的圆形齿轮。再点一次可返回原页面。若原页面已隐藏，则回到第一个可见页。",
                              en: "Both windows now have a round settings button to the left of Quit. Click again to return to the prior tab or the first visible tab if it was hidden."),
                ChangelogItem(tag: .added,
                              zh: "在「设置 → 其他 → 顶部标签页」用上下箭头调整顺序，用开关隐藏页面。至少保留一个标签，隐藏页面不会关闭监测。「恢复默认」重新显示空气、常醒、流量。",
                              en: "Use the arrows and switches in Settings → Other → Top Tabs to reorder or hide tabs. One must stay visible. Hiding does not disable monitoring. Reset restores Air, Awake and Traffic."),
                ChangelogItem(tag: .added,
                              zh: "空气卡片出现「建议通风」或高等级提示时，徽标外缘轻柔扩散两次。过期读数不触发，开启系统「减弱动态效果」时使用静态描边。",
                              en: "Ventilation advice and high-level badges pulse twice. Stale readings do not animate. Reduce Motion replaces the pulse with a static outline."),
                ChangelogItem(tag: .improved,
                              zh: "主题选择器支持点击和拖动。玻璃滑块在太阳与月亮之间滑动，中途经过一圈暖光。左侧显示器按钮可切回跟随系统。",
                              en: "Click or drag to switch between sun and moon through a warm halo. The display button restores the system appearance."),
                ChangelogItem(tag: .added,
                              zh: "独立窗口「设置 → 外观」新增主题同步，默认开启。在任一窗口修改主题都会同步。关闭后状态栏窗口跟随系统并隐藏主题选择器。",
                              en: "Theme sync is on by default. Changes in either window apply to both. Turn sync off in the main window to hide the menu bar picker and follow the system there."),
                ChangelogItem(tag: .improved,
                              zh: "拖动标题可移动更新日志、赞助窗口、空气指标详情和悬浮趋势图。流量告警、配额编辑与清空历史确认改用可移动窗口，清空仍需单独确认。",
                              en: "Drag the headers of the changelog, support window, metric details and hover chart. Traffic alerts, quota editing and history confirmation now use movable panels. Clearing still requires confirmation.")
            ]
        ),
        ChangelogRelease(
            version: "v2.7",
            date: "2026-12-15",
            items: [
                ChangelogItem(tag: .fixed,
                              zh: "保留已有的系统睡眠设置，按顺序处理合盖开关。修复流量监测重启、退出保存、跨日统计和暂停空气监测后的数据写入问题。后台查询流量历史并复用窗口模糊遮罩。",
                              en: "Preserve pre-existing sleep settings and serialize lid changes. Fix traffic restarts, final writes, midnight accounting and late air readings. Query traffic history in the background and reuse window masks.")
            ]
        ),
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
