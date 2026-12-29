# 更新日志 / Changelog

Skylight 是一个 macOS 菜单栏和刘海工具，支持空气监测、常醒、网络流量和 AI 订阅额度。

Skylight brings air quality, Awake, network traffic and AI quotas to the macOS menu bar and notch.

---

## v4.1.1 · Build 75 · 2026-12-29

### 备份与恢复

- 备份与历史存储共用窗口样式和彩色分类。勾选时同步显示历史合计。导出显示本机占用，导入按文件中的记录统计。若文件在预览后发生变化，将停止导入。

- 在「设置 → 其他 → 备份与恢复」中，按需勾选配置和历史存储，导出为本地文件。导入前可再次选择项目。配置仅替换所选项，历史记录合并时保留本机已有数据。
- 空气质量、应用流量、站点与域名、流量提醒可分别备份。文件未加密，请妥善保管。备份不含登录凭据、对话内容、传感器连接或系统授权。
- 配置分为通用外观与标签、灵动显示、额度布局、常醒计时、空气刷新和流量限额六类。不转移合盖与锁屏策略、单个网络限额和账号授权。常醒运行时可取消勾选常醒配置，继续恢复其他项目。
- 历史默认不导出。文件可能含设备标识、网络名称和访问过的域名，请仅从可信来源恢复。导入先校验文件完整性，再合并所选记录，重复恢复不会重复累计流量。

### 额度与灵动显示

- 额度页默认先显示 AI 活动。点「管理」拖动双横线排序、隐藏或恢复板块。点「账号」管理登录与分组。缺少 Codex 或 Antigravity 命令行工具时可选择安装方式。
- 点图标切换 Codex 与 Antigravity，也可展示全部账号。在「设置 → 活动 → 灵动显示」中单独选择「全部展示」和紧凑显示，可在刘海、顶部把手和水晶悬浮球中每行显示两个账号。菜单栏和独立窗口保留完整卡片。
- 「设置 → 活动 → 灵动显示」集中管理刘海、顶部把手、水晶悬浮球和灵动岛，样式保留在「外观」。空气页可直达「活动 → 连接」设置大金传感器。

### 常醒与新手引导

- 常醒的仅外屏模式、键盘背光和视频计时移至高级设置。电源与电池模式默认在观看视频时暂停空闲计时，保留手动选择。悬停在 ⓘ 上可查看说明和其他应用的防休眠请求。
- 欢迎页可直接跳过引导，跳过后会提示如何重看。新用户默认显示额度、常醒、空气、流量四个标签。首次打开菜单栏可在「其他」中拖动排序或隐藏不用的标签。

### English

- Backup and History Storage share a panel design and category colors. Review the selected history size, using local storage on export and the file contents on import. Restore stops if the file changes after preview.

- In Settings → Other → Backup & Restore, choose settings and history to export to a local file. Choose again on import. Selected settings are replaced and existing history takes precedence.
- Back up air quality, traffic by app, sites and domains, and alerts separately. Keep the unencrypted file private. Credentials, chats, sensor connections and system permissions are excluded.
- AI activity comes first in Quota. Use Manage to drag, hide or restore sections, and Accounts for sign-ins and groups. Choose an installation method for missing Codex or Antigravity command-line tools.
- Switch between Codex and Antigravity by icon or show all accounts. Set the layout independently in Activity → Dynamic Display. With Show all, the notch, top handle and crystal orb can fit two per row. The menu bar and standalone window retain full cards.
- Settings → Activity → Dynamic Display groups the notch, top handle, crystal orb and Dynamic Island. Styles stay in Appearance. Open Daikin connection settings directly from Air.
- External display mode, keyboard lighting and video timing are under Advanced Settings in Awake. Video pauses the idle timer by default on battery and AC power. Saved choices are preserved. Hover over ⓘ to learn about sleep requests from other apps.
- Skip the tour from the welcome page and see where to replay it. New installations start with Quota, Awake, Air and Traffic. The first menu visit highlights where to drag or hide tabs in Other.
- Choose among tabs and appearance, Dynamic Display, quota layout, Awake timers, air refresh intervals and traffic limits. Lid and lock policies, per-network limits and authorizations do not transfer. Deselect Awake to restore other settings while it is active.
- History is opt-in on export and can contain device IDs, network names and domains. Restore only trusted files. Import checks file integrity before merging. Repeated imports do not add the same traffic twice.

---

## [v4.0](https://github.com/W-H-Chen/Skylight/releases/tag/v4.0) · Build 71 · 2026-12-28

可从 v3.8 直接升级。已有用户可在「设置 → 关于 → 新手引导」中查看新功能。

### 从菜单栏到桌面

- **新手引导**　首次启动时，引导会在屏幕中央打开。跟着动画试切刘海页面、点开示例任务，最后选择常用标签。可暂停、跳过，或从「设置 → 关于」重看。
- **操作演示**　菜单栏演示逐页展示查看 PM2.5 走势、开启常醒倒计时、查找活跃应用和对比账号额度。还可预览独立窗口、顶部把手和悬浮球。演示使用模拟数据。
- **多屏使用**　无刘海屏幕可开启顶部把手。把指针停在屏幕最上边缘正中约半秒，面板就在当前屏幕展开。经过菜单栏或拖动文件时不会触发。
- **水晶悬浮球**　在「设置 → 外观 → 刘海」开启悬浮球。点按展开，拖动可跨屏，位置会自动记住。右键可隐藏到明天或停用。还可让标志仅在本机 Codex 执行任务时旋转。
- **实时活动**　在 macOS 27.3 及以上可单独开启实时活动，显示任务数、本机额度、空气提醒和常醒倒计时。展示位置由系统决定。摘要不含对话原文、账号或设备名。

### 刘海、空气和 Codex 任务

- **面板首页**　刘海、顶部把手和悬浮球默认先显示 AI，也可选「空气」或「跟随任务」。外观设置分为状态栏、刘海和通用，触控板震动可单独关闭。
- **任务列表**　同时显示最多三条完整任务，滚动可看更多。运行、持续模式和休眠有不同标记。完成后显示距今时间，收到已读记录后移除。点按任务可回到 Codex 对应对话。
- **空气提醒**　空气页将连接状态和更新时间放在一起，六项指标分三列对齐。需要留意的读数会泛起淡黄色呼吸光，开启「减弱动态效果」后保留静态高亮。
- **切换与触觉**　恢复菜单栏小窗可拖动的玻璃滑块。修复双指横滑因惯性反复切页、任务悬停圆角被裁切等问题。点击悬浮球展开时不再重复震动，手动翻页仍可提供反馈。

### 订阅与额度

- **账号管理**　通过浏览器或设备代码登录 Codex 后即可添加账号，之后再改名、分组或贴标签。可按组和标签筛选。保留 Antigravity CLI 当前账号，移除依赖 CodexBar 的订阅入口。
- **额度刷新**　每个账号单独设置刷新频率。升级保留已有频率和暂停状态，新账号默认仅在查看时刷新。自适应模式下，本机账号运行任务时更频繁地更新，其他账号按各自的用量变化调整。
- **状态栏**　状态栏可显示指定账号的 AI 剩余额度，沿用该账号的刷新频率。超过 10 分钟的读数带有「~」标记。未开启额度时，刘海只显示一行设置入口。

**兼容性**　支持 macOS 13 及以上、Apple Silicon 和 Intel。应用采用临时签名，未经 Apple 公证。实时活动需要系统允许并成功注册扩展。顶部把手和悬浮球可独立使用。

### English

Upgrade directly from v3.8. Existing users can replay the tour in **Settings → About → Getting Started**.

#### Menu bar and desktop

- **Getting started** · The tour opens in the center of the screen on first launch. Try switching notch pages, opening a sample task and choosing tabs. Pause, skip or replay it from Settings → About.
- **Guided demos** · Follow the menu bar demos to inspect a PM2.5 reading, start an Awake timer, find active apps and compare quota across accounts. Preview the separate window, top handle and floating orb with sample data.
- **Multiple displays** · Enable the top handle on a display without a notch. Rest the pointer at the center of the very top edge for about half a second to open the panel there. Menu bar use and file drags do not trigger it.
- **Crystal Orb** · Enable the orb in Settings → Appearance → Notch. Click to expand or drag across displays. Skylight remembers the position. Right-click to hide it for the day or disable it. The logo can rotate while local Codex tasks run.
- **Live Activities** · On macOS 27.3 or later, opt into Live Activities for task counts, local quota, air alerts and Awake timers. macOS controls placement. Summaries exclude conversations, account names and device names.

#### Notch, air and Codex tasks

- **First page** · The notch, top handle and orb open to AI by default. Choose Air or Follow Tasks instead. Appearance now groups menu bar, notch and general controls, including a separate haptics switch.
- **Task list** · See three complete tasks at a time and scroll for more. Running, persistent and sleeping tasks have distinct indicators. Completed tasks show how long ago they finished and disappear once marked read. Click a task to open its Codex conversation.
- **Air alerts** · Air shows the connection next to the timestamp and aligns six readings in three columns. Readings that need attention glow pale yellow. Reduce Motion keeps the highlight steady.
- **Navigation and haptics** · The draggable glass selector is back. Fixed trackpad momentum causing extra page changes and clipped hover highlights. Clicking the orb no longer adds a second haptic pulse. Manual page changes can still provide feedback.

#### Subscriptions and quota

- **Account management** · Add Codex accounts with browser or device-code sign-in. Rename, group, tag and filter them later. The current Antigravity CLI account remains supported. Integrations that required CodexBar have been removed.
- **Quota refresh** · Each account has its own interval. Existing intervals and pauses carry over. New accounts refresh only while open. Adaptive refresh checks the local account more often during tasks. Other accounts adjust independently as their usage changes.
- **Menu bar** · Show a selected account’s remaining quota in the menu bar using its existing refresh schedule. A tilde marks readings older than ten minutes. When quota is off, the notch shows a one-line setup hint.

**Compatibility** · macOS 13 or later, Apple Silicon and Intel. The app is ad-hoc signed and has not been notarized by Apple. Live Activities require the system to register and allow the extension. The orb and top handle work independently.

---

## [v3.8](https://github.com/W-H-Chen/Skylight/releases/tag/v3.8) · Build 50 · 2026-12-28

从 v3.5 可直接升级。下方的 [v3.7](#v3-7) 和 [v3.6](#v3-6) 是中间构建，相关功能随 v3.8 首次公开发布。

### 额度与双页刘海

- **多账号**　「额度」可同时显示本机 Codex 账号和多个独立登录。为每个账号起一个别名，查看 5 小时、每周及各模型组的剩余额度。卡片显示上次成功更新时间，点时间只刷新该账号。
- **刷新频率**　每个账号可跟随默认、仅查看时查询、设置固定间隔或选择自适应。只有正在执行任务的本机 Codex 账号会加速，普通额度剩余不超过 25%、10%、1% 时，查询间隔从约 60 秒缩短至 30、15、5 秒。其他自适应账号和空闲账号各自从 5 分钟逐步延长到 1、2、5、12、24 小时，用量变化后回到 5 分钟。
- **提醒和重置**　可分别开启低额度及消耗过快提醒。初始阈值为剩余 10%，或 10 分钟内下降 10 个百分点。重置倒计时与本地日期时间同时展示。Codex 重置卡只显示服务提供的数量和已知到期日，不自动兑换。
- **其他订阅**　Antigravity 读取已登录的 agy 当前账号，换号后手动刷新。另可通过 CodexBar 接入 Claude、Gemini、GitHub Copilot 和 Cursor。周期和可读字段以服务实际返回为准。
- **刘海和菜单栏**　点刘海右侧状态或双指横滑切换空气和 AI。AI 页随任务数调整大小，可轮换账号和模型组。四个标签同时显示时，菜单栏小窗会加宽。原有标签顺序和隐藏设置保留。
- **隐私与开销**　联网订阅、后台查询、系统提醒和任务原文默认关闭。后台活动检测只读本机任务状态，多个界面共享查询。系统休眠和切换用户时暂停检查。
- **常醒**　新增外接显示器独立使用模式（实验性）、键盘背光联动、休眠记录和热点诊断。修复打包校验脚本偶尔误判临时签名的问题。

### Quota and two notch pages

You can upgrade directly from v3.5. This release includes the changes from the intermediate [v3.7](#v3-7) and [v3.6](#v3-6) builds.

- **Multiple accounts.** View your local Codex login alongside separate named accounts. Each card shows remaining five-hour, weekly and model-specific limits when reported. Click its last successful update time to refresh just that account.
- **Independent intervals.** Use the default, check while open, set a fixed interval or select Adaptive. Only local Codex tasks speed up checks. As ordinary quota reaches 25%, 10% and 1% remaining, the interval drops from about 60 seconds to 30, 15 and 5 seconds. Idle and additional adaptive accounts progress independently from 5 minutes to 1, 2, 5, 12 and 24 hours. Usage changes restart that account at 5 minutes.
- **Alerts and resets.** Optional warnings start at 10% remaining or a drop of 10 percentage points within 10 minutes. Check reset countdowns alongside local dates and times. Codex reset counts and known expirations are view-only.
- **Other services.** Antigravity follows the current agy login. Refresh after switching accounts. Connect Claude, Gemini, GitHub Copilot and Cursor through CodexBar. Available windows depend on provider reports.
- **Notch and menu bar.** Click the status or swipe horizontally between Air and AI. The AI page adapts to local task count and cycles through accounts and model groups. The menu widens for four tabs and preserves existing tab preferences.
- **Privacy and performance.** Network queries, background refresh, system alerts and task text are opt-in. Background detection reads local task status only. Views share results and checks pause during sleep or user switching.
- **Awake.** This release also adds experimental external-only display mode, keyboard backlight control, sleep records and hotspot diagnostics. The build verifier now correctly identifies ad-hoc signing.

<a name="v3-7"></a>

## [v3.7] - 2026-12-25

- 修复不锁屏、内建屏调到 0% 时键盘仍亮的问题。仅外屏模式也支持联动。默认开启，可单独关闭，保留 Caps Lock 状态和手动调亮。
- 新增常醒请求核对、低电量模式提示、逐个应用的影响分析、最近三次休眠原因及本地热点网关的实际探测结果。休眠来源为同一时段的进程匹配，可能无法识别。
- 在「影响与增强」中可单独开启本次自动修复和视频播放期间照常计时。仅尝试补回自身防空闲休眠或防熄屏请求，保留手动锁屏、主动休眠和系统保护。
- Sync the built-in keyboard light with full panel dimming and external-only mode. The option defaults on and respects Caps Lock and manual brightness changes.
- Verify Awake requests, show Low Power Mode, explain each app’s possible impact, and show up to three recent sleeps and the local hotspot gateway’s actual reply. Software sleep attribution is an estimate.
- Details & Repair adds opt-in session controls for bounded self-repair and counting video time. Manual locking, explicit sleep and system protection remain available.

<a name="v3-6"></a>

## [v3.6] - 2026-12-24

- 常醒面板列出其他应用的防休眠请求和可能受影响的设置。两窗口共用可见时采样，区分全局休眠设置和各进程的请求。
- 新增实验性「仅使用外接显示器」与单独的外屏常亮开关。切换前后需在外屏确认，自动恢复时保留定时锁屏，重新计算内建屏调暗时间。
- The Awake dashboard shares a visibility-driven list of sleep requests and their possible effects across both windows. Global sleep settings are reported separately.
- Added experimental External Displays Only with optional Keep On & Unlocked. Confirm on the target before and after switching. Restoration restarts the dimming delay while preserving timed locks.

## [v3.5] - 2026-12-16

- 悬停趋势侧窗与指标详情窗改用纯毛玻璃材质，移除上下泛白渐隐与液态玻璃反光，显著提升图表与数值在浅色/深色壁纸下的可读性。
- 优化折线图鼠标悬停详情卡片：取消原本停靠顶部且字号偏小、易与时间切换栏重叠的小胶囊提示，改为紧随当前悬停数据点的浮层详情卡（自动左右避让防裁切），更大字号展示当前数值、完整时间以及聚合区间的最低/最高值与采样数。
- 设置 → 其他中的「空气与流量历史」全面升级为「历史存储」管理中心（借鉴 Telegram 存储管理交互）：
  - 分类环形图与磁盘占比条：直观展示总占用、本机磁盘占比，以及「空气质量历史」「流量应用统计」「流量站点与域名」「流量提醒记录」4 项分类体积、比例与记录条数，支持按分类勾选操作。
  - 按时间范围清理：可选 `7 天前 / 30 天前 / 90 天前 / 1 年前 / 全部数据`，仅清理已勾选分类并立即执行 `VACUUM` + WAL 截断回收空间。
  - 无损汇总压缩数据：可选 `1 周前 / 1 个月前 / 3 个月前 / 半年前 / 1 年前`；界面附小字详细说明压缩方式（空气质量 5 分钟明细按 1 小时汇总并精确保留加权均值/最低/最高/采样数，流量 1 分钟应用统计按 1 小时汇总，零散 CDN 站点按主域名按天合并，随后回收数据库空间）。
  - 最大存储上限分段滑块：支持 `100 MB / 256 MB / 512 MB / 1 GB / 无限制`；超出上限时自动从最早的历史记录开始分批清理并压缩至上限的 85% 以下，兼容迁移旧版自动清理开关。

- Switched the hover trend side panel and metric detail window to uniform frosted glass without Liquid Glass glare or top/bottom white fade edges for much better readability.
- Redesigned chart hover tooltips: replaced the small top-anchored capsule (which sat far from the hovered point and overlapped the range switcher) with a larger, point-tracking floating detail card that auto-clamps inside plot bounds and displays prominent value, timestamp, and min/max/sample count for aggregated buckets.
- Upgraded "Air and traffic history" in Settings → Other to a dedicated **History Storage** manager (inspired by Telegram Storage Usage):
  - Donut chart & disk usage bar with selectable categories (*Air Quality History*, *Traffic App Usage*, *Traffic Sites & Hosts*, *Traffic Alerts*), showing size, percentage, and record counts.
  - Time-range cleanup (`7D / 30D / 90D / 1Y / All Data`) for selected categories with immediate `VACUUM` + WAL truncation.
  - Lossless-aggregate history compression (`1W / 1M / 3M / 6M / 1Y`) with an inline caption explaining the exact rollup method (air 5m→1h keeping exact weighted avg/min/max/count; traffic 1m→1h; CDN hosts merged daily by canonical domain; followed by `VACUUM`).
  - Stepped Maximum Storage Size slider (`100 MB / 256 MB / 512 MB / 1 GB / No Limit`) that automatically prunes starting from the oldest records down to 85% of the limit when exceeded, migrating legacy auto-cleanup settings seamlessly.

---

## [v3.4.4] - 2026-12-16

- 修复观看 Safari 网页视频时仍触发空闲调暗的问题：扩展 `IOPMCopyAssertionsByProcess` 视频防熄屏检测，准确识别 Safari / WebKit（`WebKit Media Playback`、`HTMLMediaElement`）、Firefox、Chromium 系浏览器、AVFoundation / CoreMedia 及主流视频播放器的 `PreventUserIdleDisplaySleep` 声明，同时继续排除纯音频、暂停状态和常醒工具本身。
- 修复「系统默认」模式开盖期间提前持有防熄屏声明导致系统关屏时间不生效的冲突：开盖期间严格交由 macOS 管理关屏与锁屏，仅在合盖瞬间切入合盖不锁屏与 0% 背光保护；并在「系统默认」下方补充小字说明「关屏后是否锁屏遵循 macOS 锁定屏幕密码延迟设置」。

- Fixed Safari web video playback still triggering idle dimming: expanded `IOPMCopyAssertionsByProcess` video display-sleep detection to recognize Safari / WebKit (`WebKit Media Playback`, `HTMLMediaElement`), Firefox, Chromium browsers, AVFoundation / CoreMedia, and major video players while still excluding pure audio, paused states, and keep-awake utilities.
- Fixed `.system` mode holding a display-awake assertion while the lid is open (which blocked macOS's configured display-off delay): `.system` now respects macOS display sleep while open and activates closed-lid backlight-off protection on lid close; added an inline caption explaining that display-off locking follows macOS Lock Screen password delay settings.

---

## [v3.4.3] - 2026-12-16

- 修复关闭「开盖时自动锁屏」后开盖仍锁屏的问题：启用合盖不休眠且关闭「开盖时自动锁屏」时，合盖不再调用 `pmset displaysleepnow`（避免触发 macOS 熄屏即锁屏），改为持有显示唤醒声明并将内建屏背光立即降至 0%，同时在合盖期间维持防锁屏脉冲，开盖即恢复亮屏且不锁屏；开启该开关时开盖立即锁屏。
- 修复硬件合盖/开盖事件监听漏接：`observeLid()` 与睡前通知现在同步更新合盖状态并实时驱动背光与开盖锁屏，无需等待轮询间隔；优化通知权限提示文案，避免误解为锁屏功能不可用。

- Fixed lid-open still locking when "Lock on Lid Open" is turned off: when Closed-Lid Awake is active and "Lock on Lid Open" is off, Skylight no longer invokes `pmset displaysleepnow` (which triggers macOS display-off locking), instead holding a display-awake assertion, dimming the built-in backlight to 0% while closed, and keeping user-activity pulses alive so reopening restores the screen unlocked; enabling the toggle locks immediately on lid open.
- Connected hardware clamshell close/open events and pre-sleep notifications directly to `lidTracker`, display dimming, and instant lid-open lock without waiting for polling; clarified the notification-permission warning text.

---

## [v3.4.2] - 2026-12-16

- 无签名 / 临时签名（Ad-hoc）版本全面恢复「合盖不休眠」支持，无需付费 Apple 开发者账号即可开箱即用。
- 临时签名版采用加固的独立受限助手（安装至 `/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset`，仅接受 4 个固定动作、无 Shell 执行），配合单用户最小权限 `sudoers` 规则（`visudo -cf` 校验并原子落盘），每次调用均校验 root 属主、防符号链接及 SHA-256 摘要，并自动清理旧版 `/usr/local/libexec/skylight-pmset`。
- 新增独立管道守护模式（`SkylightLid --guard`），在无签名版本下同样提供主程序异常退出 / `SIGKILL` 立即恢复、120 秒心跳超时恢复及高温自动保护；正式签名版仍自动使用 macOS 原生 `SMAppService` 后台服务。

- Restored full Closed-Lid Awake support on unsigned / Ad-hoc builds — no paid Apple Developer account required.
- Unsigned builds install a hardened restricted helper at `/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset` (accepting only 4 fixed actions via direct `execve`, no shell) with a single-user `sudoers` rule verified by `visudo -cf`, verifying root ownership, no symlinks, and exact SHA-256 on every call while migrating away from legacy `/usr/local/libexec/skylight-pmset`.
- Added an independent pipe guard mode (`SkylightLid --guard`) so unsigned builds retain immediate rollback on unexpected exit/`SIGKILL`, 120s heartbeat timeout rollback, and thermal protection; Apple-signed builds continue using `SMAppService`.

---

## [v3.4.1] - 2026-12-16

- 安全与签名加固：切换应用图标仅更新运行态图标，不再写入 `.app` 包破坏 Hardened Runtime 签名；移除硬编码默认 MQTT 用户名并在离开连接设置时清空密码草稿；局域网地址校验限定私网与本地主机名并规范化大小写和默认端口；数据库启用防符号链接打开及 `0700/0600` 权限加固；导出 CSV 防公式注入；旧助手清理兼容 Homebrew `/usr/local` 权限并修复 `0750 /etc/sudoers.d` 误判。
- 常醒与合盖守护修复：守护断连后客户端清理失效租约，服务端每 10 秒立即重试恢复；编辑备用供电配置的定时项不再取消当前生效的「本次合盖关闭」；修复弹窗与独立窗口相互覆盖编辑状态及中断快捷键录制；修正备用配置徽标、全角数字输入及通知权限恢复重检；未授权或临时签名版在合盖开关上明确提示状态。
- 流量与空气监测修复：聚合 `nettop` 重复 Socket 消除空闲幽灵流量；精确匹配 `dae`/`daed` 避免误杀 `*Daemon` 进程；保留新进程首帧流量；反向 DNS 增加容量淘汰并跳过 `UDP:*`；修复含逗号进程名、PID 复用、网络重命名被还原、时间轴本地时区与降采样求和、热力图夏令时对齐、应用占比与域名聚合截断；`L10n` 加锁消除跨线程数据竞争。
- 历史清理与界面交互修复：自动与手动清理均通过活跃连接串行压缩并截断 WAL，增加 `bucket` 索引消除锁冲突与重复触发；修复局域网 JSON→MsgPack 回退、多云端部分失败清空设备与幽灵 LAN 项；修复主题与标签拖拽中断卡死、悬停图表单位残留、辅助窗口主题同步与详情窗首次尺寸闪烁。
- 性能优化：刘海折射像素签名移出主线程并取消滑块积压渲染，光晕改 1x 多槽缓存，刘海与常醒空闲自适应降频；解除侧边悬停窗循环引用并在隐藏时释放视图，大窗口关闭后释放并按结束缩放落盘；流量分析列表改为 `LazyVStack`、合并 SQLite 汇总查询并增加 `(network_id, bucket)` 索引、缓存二维码图片与缺失图标。

- Security & signing: app icon switching now updates only the running app icon without mutating the signed `.app` bundle; removed hardcoded default MQTT username and cleared draft password on leaving Connection settings; restricted LAN addresses to private/local hosts with normalization; added `SQLITE_OPEN_NOFOLLOW` and `0700/0600` permissions for SQLite databases; neutralized CSV formula injection; legacy cleanup now supports Homebrew `/usr/local` permissions and handles `0750 /etc/sudoers.d`.
- Awake & lid helper: clear stale ownership on dead XPC connections and retry rollback every 10s when the owner disconnects; editing the inactive profile's timer no longer cancels live Stop-on-Close; prevented popover and standalone windows from clobbering profile selection or hotkey recording; fixed inactive-profile badges, full-width digit parsing, notification permission refresh, and unauthorized/ad-hoc lid toggle states.
- Traffic & air monitoring: aggregated duplicate `nettop` sockets to eliminate idle phantom traffic; matched `dae`/`daed` exactly so `*Daemon` processes are not misclassified as proxies; captured first-frame traffic for new/short-lived processes; added bounded eviction to reverse DNS and skipped `UDP:*`; fixed comma process headers, PID reuse, network rename persistence, local-midnight/summed timeline downsampling, DST-safe heatmaps, accurate app share/domain totals, and thread-safe `L10n`.
- History & UI: serialized auto and manual pruning with compaction and `wal_checkpoint(TRUNCATE)` plus a `bucket` index; fixed JSON-to-MsgPack fallback, multi-cloud partial-outage preservation, drag-cancellation freezes, stale chart hover tooltips, auxiliary window theme sync, and initial detail panel sizing.
- Performance: moved notch refraction pixel hashing off `@MainActor` with task cancellation, switched halo cache to 1x multi-slot, adapted idle notch/Awake polling, broke hover-panel retain cycles and detached hidden views, released closed main windows, switched traffic app rows to `LazyVStack`, consolidated SQLite summary queries with `(network_id, bucket)` index, and cached QR/missing-icon lookups.

---

<a name="v3-4"></a>

## [v3.4] - 2026-12-16

- 可提前选择「合盖关闭常醒，恢复系统默认睡眠」。本次选择跨供电切换，暂停其他定时和合盖防睡眠，保留电池与电源偏好。取消、手动结束或合盖后恢复原配置。
- 状态栏与独立窗口共用合盖控件。监听真实合盖事件并在睡眠前和唤醒时复查。只释放 Skylight 的请求，其他应用仍可能阻止休眠。
- 空闲调暗前最多 5 秒先降低亮度差的 35%，短时限提前约三分之一。到时平滑降至目标，键鼠活动恢复，原亮度偏低时不会调亮。
- 视频检测移至后台，锁屏前再次检查播放与输入。排除暂停和纯音频提示。未能确认锁屏时显示应用内警告并尝试发送通知，提示通知权限不足。
- 只撤销本次持有的常醒请求，不再强制整机睡眠。检测到原有禁止睡眠时提示，外部取消后不抢回。多个程序同时写入相同的系统设置时无法可靠区分来源。
- 高温危急或合盖时温度严重偏高会停止常醒。每 30 秒核对本次合盖防睡眠，主程序退出或 2 分钟无响应时独立守护尝试恢复并有限重试。
- 开发签名版与正式签名版改用 macOS 后台服务。管理员批准后无需按日续期，授权可移除。临时签名版不能启用合盖助手，普通常醒仍可用。
- 更新授权会先清理旧助手和旧规则，可能单独要求管理员确认。清理失败时不会启用新服务。双方校验签名，仅当前控制台用户的 Skylight 可申请合盖控制。
- 设置 → 其他显示空气与流量数据库占用。可确认后清理 90 天前的历史并压缩文件，也可开启 512 MiB 触发的每日清理。默认不自动删除。
- 按功能调整硬件轮询。流量保持秒级采集并减少数组复制。刘海折射改用 Metal，连续静态画面跳过重复渲染并降低采样频率。

- Preselect Stop Awake on Lid Close. This one-time choice follows power changes and suspends other timers and closed-lid protection without overwriting either profile. Cancel, stop or close the lid to restore the presets.
- Both windows share lid controls. Hardware events supplement checks before sleep and on wake. Skylight releases its own requests. Other apps can still prevent sleep.
- Preview 35% of the brightness drop up to five seconds early, or a third of short intervals. Fade to target at timeout and restore on input.
- Check playback in the background and recheck playback and input before idle lock. Exclude pause and audio hints. Warn in-app on unconfirmed lock or unavailable alerts.
- Release only our assertions and stop forcing sleep. Warn about existing sleep overrides and yield to external clearing. Concurrent identical system writes cannot be attributed reliably.
- Stop at critical thermal pressure or serious pressure with lid closed. Verify our lid override every 30 seconds and attempt rollback with bounded retries on exit or after two minutes without a heartbeat.
- Apple Development and Developer ID builds use a macOS background service. Approval persists without daily renewal and can be revoked. Ad-hoc builds retain regular Awake but cannot enable the lid helper.
- Updating removes the legacy helper and rule first and may require a separate admin confirmation. Cleanup failure blocks activation. Both endpoints verify signatures and only Skylight in the console session can acquire control.
- Other settings show combined history size. Confirm to prune records older than 90 days and compact, or opt into daily checks at 512 MiB. Automatic deletion defaults off.
- Adapt hardware polling and reduce copies in one-second traffic sampling. Metal refraction skips redundant frames and backs off on static content.

<a name="v3-3"></a>

## [v3.3] - 2026-12-16

- 常醒新增「观看视频时暂停空闲计时」，电源、电池可分别设置。默认开启。识别到播放器的防熄屏请求时暂停应用调暗和定时锁屏，请求结束后重新计时。后台播放也可能延后锁屏，部分播放器无法识别。
- 本次合盖防休眠由独立进程看护，主程序异常退出后尝试恢复并有限重试。不会接管启动前已有的禁止休眠状态。守护进程同时被终止或授权失效时仍可能无法恢复。
- 合盖前检查助手文件、目录权限和摘要。锁屏请求失败时再次核对，最多请求两次。无法确认时在应用内提醒，并尝试发送系统通知。
- 局域网读取禁用重定向、Cookie 和缓存，单次响应限制为 512 KiB。仅支持 HTTP 的设备仍需使用可信网络。
- 常醒及大写锁定触发均关闭时减少轮询。窗口被遮挡时暂停空气提醒，降低刘海检测与低电量模式折射刷新频率。
- 流量采集保留秒级统计，空闲时减少汇总查询、零流量写入和缓存占用。限制数据库日志保留大小，全部历史跨越两年以上时合并图表点，保留原始记录。

- A per-power video option pauses app dimming and idle lock during recognized video display requests. Enabled by default. Background playback may defer locking. Some players are not detected.
- A separate guard attempts rollback when the app exits unexpectedly, with bounded retries. It preserves pre-existing settings. Killing both processes or losing authorization can prevent restoration.
- Verify helper ownership, permissions and digest. Request lock at most twice, then warn in-app and attempt a notification if unconfirmed.
- LAN requests reject redirects, cookies and cache and limit responses to 512 KiB. Use a trusted network for HTTP devices.
- Reduce inactive polling, pause occluded air pulses and lower notch and low-power refraction refresh rates.
- Keep one-second traffic counters while reducing idle queries, zero-byte writes and cache use. Limit retained SQLite journals and aggregate long-range charts without deleting records.

---

<a name="v3-2-1"></a>

## [v3.2.1] - 2026-12-16

- 插拔电源时，常醒页自动切换到实际供电配置。手动预编辑另一套设置时，重复通知不会打断编辑。插头或电池图标始终显示实际供电来源，绿色表示常醒已开启，灰色表示已关闭。
- The Awake selector follows adapter and battery transitions. Repeated notifications preserve manual edits. The plug or battery shows the actual power source, green when Awake is on and gray when off.

---

## [v3.2] - 2026-12-16

### 中文更新说明

- 常醒开关下新增电源和电池两套配置。首次沿用旧设置，随后分别保存定时关闭、合盖运行、开盖锁屏、屏幕模式、调暗、热点、状态指示及快捷键。编辑另一套不会立即切换运行设置。
- 切换供电后约 3 秒内自动应用对应配置，常醒已开启时按新时长重新倒计时。授权仍由本机共用。
- 合并为系统默认、锁屏、不锁屏、不熄屏不锁屏四档。系统默认只读显示电源及电池的熄屏时间，缺失时标明未读取。熄屏时间不等于要求密码的时间。
- 锁屏模式按实际空闲时间请求锁定，可选择秒、分、时，最长 24 小时。非默认模式在常醒期间尝试暂缓普通自动锁屏，保持亮屏模式还暂停空闲调暗。退出常醒后释放临时请求，不修改系统锁定偏好。手动锁屏及强制策略仍优先，系统可能提前锁定。
- 外观中直接预览光环和拱窗，选中项下方显示圆点。窗口背景和常醒、流量材质移至应用图标之后。

### English Release Notes

- Separate adapter and battery profiles inherit previous preferences for timers, lid behavior, display, dimming, hotspot, status and shortcuts. Editing the inactive profile does not activate it.
- Power changes apply the matching profile within about three seconds and restart an active countdown with the new duration. Permissions remain shared.
- Four display modes replace the previous toggles. System shows display sleep delays for both power sources when available. These are distinct from password delays.
- Lock uses idle seconds, minutes or hours up to 24 hours. Non-system modes request temporary idle lock deferral while Awake is active. Keep On also pauses dimming. Stopping releases requests without changing lock preferences. Manual locks and enforced policies take priority.
- Appearance previews Ribbon and Arch with a selection dot. Background and card materials follow the app icons.

---

## [v3.1] - 2026-12-16

### 中文更新说明

- 新增「夜环」（默认）和「珠光」，恢复「流风」原方向，保留「晨曦」。原光旋、暮光和极光用户自动使用夜环。
- 状态栏图标可选光环或拱窗。关闭常醒状态时自动适应菜单栏黑白配色。开启时红色表示关闭，绿色表示开启。隐藏读数旁图标后，仅在显示常醒状态且常醒运行时出现绿点。
- 常醒可在空闲 1 至 1440 分钟后请求锁屏，默认关闭。系统锁定策略仍有效，无法确认锁屏时显示提示。开盖锁屏独立于保持亮屏。
- 空闲调暗独立于保持亮屏。保持不熄屏、不锁屏时暂停空闲锁屏与调暗，关闭后恢复原偏好。常醒菜单可滚动。

### English Release Notes

- Night is the new default, including for retired icons. Pearl, Breeze in its original orientation and Sunrise are available.
- Choose Ribbon or Arch. Status tint is red when off and green when on, or monochrome when disabled. Hidden reading icons show a green dot only while status and Awake are both on.
- Optional idle lock requests a lock after 1–1440 minutes. System policies remain in effect. Unconfirmed locks show a warning. Lid-open lock works independently.
- Keep Screen Awake pauses app idle locking and dimming without discarding preferences. Long Awake panels scroll.

---

## [v3.0] - 2026-12-16

### 中文更新说明

- 默认应用图标改为「流风」，外观设置新增「晨曦」「光旋」，保留「暮光」「极光」。快速切换时按选择顺序更新图标。
- 温湿度等读数旁的状态点改为 10 点宽的常醒图标。关闭时为白色，开启时为绿色。外观与常醒页共用同一开关。
- 读数数量异常时保留上次完整读数并标记离线，防止写入历史记录时越界。
- 合盖传感器短暂读取失败时保留最近一次有效状态。常醒轮询复用同一次采样，避免重复访问硬件。

### English Release Notes

- Breeze is the new default. Sunrise, Spectrum, Twilight and Aurora remain available in Appearance. Icon changes are applied in order.
- A 10-point icon replaces the dot beside menu readings. White means off and green means Awake is on. Appearance and Awake share one toggle.
- Incomplete samples now mark the device offline and preserve the last complete readings without indexing past the input.
- Keep the last confirmed lid state across missing samples and reuse one hardware reading per Awake poll.

---

## [v2.10] - 2026-12-15

### 中文更新说明

- 状态栏新增「仅显示图标」，首次使用时默认选中。常醒关闭时拱窗图标为白色，开启时变为绿色，无需额外状态点。升级保留原有读数选择。
- 移除状态栏窗口重复叠加的边缘材质，修复深浅主题下的黑白色块。长设置页仅在滚动区边缘渐隐，右侧为滚动条留出独立空间。
- 常醒页将「系统行为与扩展」移至「定时关闭」下方，快捷键设置放在最后。

### English Release Notes

- Icon Only is the default for new installs. The arch turns from white to green when Awake is active, replacing the LED in this mode. Existing reading preferences are preserved.
- Removed overlapping materials that caused dark and light bands in the menu panel. Long settings panes fade at the scroll edges and reserve space for the scroll bar.
- Moved System Behavior & Extras below the Awake timer and placed keyboard shortcuts last.

---

## [v2.9] - 2026-12-15

### 中文更新说明

- 状态栏窗口同步应用原生窗口和页面的主题。切换深色时背景、文字与控件同步更新，关闭同步后恢复跟随系统。
- 状态栏的连接、外观、其他、关于四页按内容重新计算高度。添加设备或展开选项时自动调整，超过屏幕可用高度才需要滚动。
- 状态栏、独立窗口、趋势图、更新日志、赞助与流量弹窗共用渐变模糊边缘。强度沿用「外观」中的遮罩设置，指标详情增加毛玻璃底层和圆角裁切。
- 在「其他 → 顶部标签页」按住双横线拖动排序，支持跨两行移动。保留隐藏开关、最后一页保护和恢复默认。
- 空气卡片、悬浮趋势和指标详情共用状态标识。黄色和红色标识持续轻柔扩散，绿色保持静止。图表圆点仅在黄色时扩散。过期或暂停时停止提醒，减弱动态效果时使用静态描边。
- 修复部分二级窗口第一次拖动无响应的问题。可从标题区域拖动，关闭按钮和图表保留各自操作。
- 刘海外观下新增「预览效果」，默认关闭。打开外观设置不再自动展开刘海。离开外观页后结束预览，正常悬停行为不变。

### English Release Notes

- Apply the selected theme to the menu window and its content. Turning sync off restores the system appearance.
- Size each menu settings page to its content, including expanded forms. Scroll only when the available screen height is exceeded.
- Share adjustable gradient edge blur across the menu, main window, charts, changelog, support and traffic panels. Metric details use a frosted backdrop and rounded clipping.
- Drag the two-line handles to reorder tabs across one or two rows. Visibility controls, last-tab protection and reset remain available.
- Cards and detail charts share status badges. Amber and red badges pulse continuously. Only amber chart points pulse. Stale or paused data stops the animation. Reduce Motion uses static outlines.
- Handle first-click dragging in floating window headers while keeping close buttons and charts interactive.
- Notch preview is now opt-in under Notch Appearance. Leaving Appearance ends the preview. Normal hover behavior is unchanged.

---

## [v2.8] - 2026-12-15

### 中文更新说明

- 独立窗口的上下边缘更通透。遮罩强度默认 56%，可在「设置 → 外观」中调到 0% 至 100%。拖动时即时预览，0% 关闭额外遮罩。
- 刘海左上角用状态灯和「常醒」文字替代闪电，点击仍可开关常醒。移除中间重复的常醒和倒计时徽标，给设备名称、流量和更新时间留出空间。
- 空闲目标亮度从 0% 到 100% 共 11 个刻度，每 10% 吸附一次。原有亮度就近对齐，0% 仍表示关闭背光。
- 状态栏和独立窗口的设置入口改为退出键左侧的圆形齿轮。再点一次可返回原页面。若原页面已隐藏，则回到第一个可见页。
- 在「设置 → 其他 → 顶部标签页」用上下箭头调整顺序，用开关隐藏页面。至少保留一个标签，隐藏页面不会关闭监测。「恢复默认」重新显示空气、常醒、流量。
- 空气卡片出现「建议通风」或高等级提示时，徽标外缘轻柔扩散两次。过期读数不触发，开启系统「减弱动态效果」时使用静态描边。
- 主题选择器支持点击和拖动。玻璃滑块在太阳与月亮之间滑动，中途经过一圈暖光。左侧显示器按钮可切回跟随系统。
- 独立窗口「设置 → 外观」新增主题同步，默认开启。在任一窗口修改主题都会同步。关闭后状态栏窗口跟随系统并隐藏主题选择器。
- 拖动标题可移动更新日志、赞助窗口、空气指标详情和悬浮趋势图。流量告警、配额编辑与清空历史确认改用可移动窗口，清空仍需单独确认。

### English Release Notes

- The main window now has lighter edges. In Settings → Appearance, adjust edge shading from 0% to 100% with live feedback. The default is 56%.
- The top-left notch switch now pairs the status light with Awake. Removing the duplicate center badge and countdown leaves more room for the device, traffic and timestamp.
- Idle brightness snaps to 11 stops in 10% increments. Existing values round to the nearest stop. Zero still turns off the backlight.
- Both windows now have a round settings button to the left of Quit. Click again to return to the prior tab or the first visible tab if it was hidden.
- Use the arrows and switches in Settings → Other → Top Tabs to reorder or hide tabs. One must stay visible. Hiding does not disable monitoring. Reset restores Air, Awake and Traffic.
- Ventilation advice and high-level badges pulse twice. Stale readings do not animate. Reduce Motion replaces the pulse with a static outline.
- Click or drag to switch between sun and moon through a warm halo. The display button restores the system appearance.
- Theme sync is on by default. Changes in either window apply to both. Turn sync off in the main window to hide the menu bar picker and follow the system there.
- Drag the headers of the changelog, support window, metric details and hover chart. Traffic alerts, quota editing and history confirmation now use movable panels. Clearing still requires confirmation.

---

## [v2.7] - 2026-12-15

保留已有的系统睡眠设置，按顺序处理合盖开关。修复流量监测重启、退出保存、跨日统计和暂停空气监测后的数据写入问题。后台查询流量历史并复用窗口模糊遮罩。构建时校验双架构，安装助手时检查签名和摘要。

Preserve pre-existing sleep settings and serialize lid changes. Fix traffic restarts, final writes, midnight accounting and late air readings. Query traffic history in the background and reuse window masks. Verify both architectures during packaging and check the helper signature and digest at install time.

---

## [v2.6] - 2026-12-15

### 中文更新说明

#### 🐛 修复独立窗口顶底渐进模糊遮罩
- **根因修复**：在带 AppKit `NSToolbar` 的独立窗口中，空内容 `.safeAreaBar(Color.clear)` 会被系统跳过，导致顶部与底部渐进模糊未生效且顶部卡片与红绿灯重叠。
- **硬件渐进模糊遮罩（全局生效）**：改为基于 AppKit 原生 `NSVisualEffectView` + `maskImage` 渐变遮罩叠加柔和窗口底色羽化层（`ProgressiveEdgeBlurMask`），在独立窗口顶部（标题栏全宽）与底部全局实时渲染平滑渐进模糊，同时修正首屏起始留白与「设置」页自适应窗口高度。

---

### English Release Notes

#### 🐛 Fixed Global Top & Bottom Progressive Blur Masks
- Replaced empty `.safeAreaBar(Color.clear)` (skipped by AppKit `NSToolbar` windows) with hardware-accelerated `NSVisualEffectView.maskImage` progressive blur layers + soft window-background feathering globally across both the top titlebar band and bottom viewport edge, and aligned initial top inset and Settings window height.

---

## [v2.5] - 2026-12-15

### 中文更新说明

#### ✨ 独立窗口全局顶底渐进模糊与右上角图标对称对齐
- **全局顶部 & 底部渐进模糊遮罩**：
  - 独立窗口滚动容器全面采用与「近期更新」弹窗一致的 macOS 26+ 原生 `.scrollEdgeEffectStyle(.soft, for: .vertical)` 配合顶部（精确对齐标题栏高度）与底部 `.safeAreaBar` 渐进模糊遮罩，应用于空气 / 常醒 / 流量全部可滚动页面（macOS 13–25 同步提供平滑渐进毛玻璃遮罩）。
- **右上角纯图标退出按钮与左右对称留白**：
  - 独立窗口右上角退出按钮移除文字、精简为圆形液态玻璃电源图标，鼠标悬停显示提示「**关闭应用**」（状态栏小窗口提示文案同步统一）。
  - 恢复并绑定右侧动态标题栏留白测量（`TrafficLightMetricsReader`），使右上角退出按钮外沿与窗口右边界的距离与左侧红绿灯及所有卡片的左右留白宽度完全一致。

---

### English Release Notes

#### ✨ Global Top & Bottom Progressive Blur + Symmetric Top-Right Quit Button
- **Global Top & Bottom Progressive Scroll Blur**:
  - Applied native macOS 26+ `.scrollEdgeEffectStyle(.soft, for: .vertical)` paired with top (exact titlebar height) and bottom `.safeAreaBar` pockets globally across the standalone window (with progressive frosted gradient fallbacks on macOS 13–25).
- **Icon-Only Top-Right Quit Button & Symmetric Margins**:
  - Streamlined the standalone window's top-right Quit button to a circular icon-only Liquid Glass power button with a **"Quit App"** hover tooltip.
  - Dynamically matched its trailing toolbar margin via `TrafficLightMetricsReader` so left and right window margins align symmetrically with the traffic lights and page cards.

---

## [v2.4] - 2026-12-15

### 中文更新说明

#### 🎨 视觉统一：空气 / 常醒 / 流量 三页统一液态玻璃主开关卡片
- 将「空气」与「流量」页面的普通蓝色拨动开关替换为与「常醒」页完全一致的**顶部主状态卡片**：
  - 开启时卡片呈现柔和绿色高亮材质、发光绿灯、状态徽章（如 `局域网 · 监测中` / `实时采集 · 代理去重`）、右侧关键摘要（轮询周期 / 当前总速率）与玻璃胶囊「关闭」按钮；
  - 关闭时切换为中性静音卡片与醒目绿色胶囊「开启」按钮，独立窗口与状态栏小窗口视觉体验保持一致。

---

### English Release Notes

#### 🎨 Unified Hero Status Cards Across Air, Awake & Traffic
- Replaced the standard blue toggle switches in the **Air** and **Traffic** pages with the same **Liquid Glass Hero Status Card** used in **Awake**:
  - Displays a glowing LED status dot, tinted status badge, descriptive subtitle, live readout (poll interval / total throughput), and a Liquid Glass capsule **Turn On / Turn Off** button across both the standalone window and menu bar popover.

---

## [v2.3] - 2026-12-15

### 中文更新说明

#### ✨ 模块独立启停开关与界面布局优化
- **三大功能模块各自独立开关（空气 / 常醒 / 流量）**：
  - **空气监测开关**：独立窗口与状态栏小窗口的「空气」页顶部新增开关（默认开启，持久化记忆）。关闭后彻底停止局域网定时轮询与 IoTCloud 请求，同时仍可查阅本地历史趋势，开启后立即恢复刷新。
  - **流量监控开关**：独立窗口与状态栏小窗口的「流量」页顶部新增开关（默认开启，持久化记忆）。关闭后立即同步落盘并终止后台 `nettop` 采集进程（零后台 CPU 与进程开销），历史统计、热力图与 CSV/JSON 导出仍可正常使用；关闭时灵动刘海网速微胶囊自动隐藏。
  - **常醒开关**：沿用「常醒」页既有主开关，至此三大核心功能均可按需单独启停。
- **右上角统一退出按钮**：
  - 独立窗口将「退出」按钮从底部统一移至**工具栏右上角并右对齐**（原生液态玻璃胶囊样式，覆盖空气 / 常醒 / 流量 / 设置全部页面），状态栏小窗口同步将退出电源图标移至顶部右侧，移除底部冗余退出栏。
- **空气页底部外链单行排布**：
  - 将独立窗口「空气」页左下角的 `IoTCloud ↗` 与 `设备网页 ↗` 调整为单行水平并排显示。

---

### English Release Notes

#### ✨ Independent Module Switches & Layout Refinement
- **Independent Enable/Disable Switches for Air, Awake, and Traffic**:
  - **Air Monitor Switch**: Added a persistent toggle in both the standalone window and popover Air tab; turning it off halts all LAN and IoTCloud background polling while keeping local historical charts viewable.
  - **Traffic Monitor Switch**: Added a persistent toggle in both the standalone window and popover Traffic tab; turning it off flushes pending data and stops the background `nettop` collector completely (zero overhead) while preserving history & export, and hides the Notch speed ticker.
  - **Awake Switch**: Retains its dedicated top toggle, giving every core module independent on/off control.
- **Top-Right Quit Button Across All Pages**:
  - Moved the Quit action to the **top-right corner (right-aligned)** of the standalone window toolbar (native Liquid Glass capsule button) and the top-right of the menu bar popover, decluttering the bottom footer across all tabs.
- **Single-Row Air Footer Links**:
  - Arranged the Air page's bottom-left `IoTCloud ↗` and `Device Web ↗` links into a clean horizontal row.

---

## [v2.2] - 2026-12-15

### 中文更新说明

#### ✨ 全新「流量」监控模块（路线 3 解耦架构 · 零权限开箱即用）
- **四段式居中顶部导航与上滑渐进模糊**：
  - 独立窗口顶部切换栏升级为四段式并改为**居中对齐**：**`空气` ｜ `常醒` ｜ `流量` ｜ `设置`**，状态栏小窗口同步适配四段式切换。
  - 独立窗口新增**顶部渐进模糊效果**：页面内容向上滚动经过标题栏区域时自动呈现平滑渐进模糊与柔和羽化过渡（macOS 26+ 原生 `scrollEdgeEffectStyle(.soft, for: .top)` 叠加滚动渐进模糊遮罩，低版本 macOS 同步兼容）。
- **总览（Overview）**：
  - 展示本月总流量、月度配额剩余进度与月底流量预测、今日累计与实时下载/上传速率。
  - **近 7 天趋势卡**：展示日均与 7 天合计流量、平滑面积曲线及每日统计柱项。
  - **本月流量最高的应用**：带原生 macOS 应用图标与应用占比，点击卡片直接下钻进入该应用的详细分析页。
- **分析（Analysis）**：
  - 支持 **`应用` ｜ `网站与服务`** 双维度切换，提供 **`10 分钟` / `1 小时` / `今天` / `7 天` / `30 天` / `本月`** 时间区间。
  - 支持 **`曲线` ｜ `热力图`**（近 7 天 × 24 小时分时热力矩阵，悬停查看每小时流量）、**按网络筛选**（Wi-Fi / 有线 / 个人热点）以及 **CSV / JSON 一键导出**。
  - 单应用详情页展示下载 / 上传 / 总计 KPI、流量时间轴（带告警标记 `▲`）、可展开的远端主机/域名网络活动以及该应用的进程与本机/局域网流量明细。
- **实时（Live）**：
  - 支持 **`60s` / `5m` / `15m`** 实时滚动速率曲线（下载蓝线 + 上传橙线），单独展示局域网（不计入）速率。
  - 实时活跃进程列表按速率排序，标注 `本地`、`经代理`、`代理 · 未计入` 标签，点击任意应用即可单独聚焦该应用的实时曲线。
- **代理与 VPN 自动去重归因**：
  - 基于 `nettop` 流式采集（常驻单进程免每秒 fork）+ `SCDynamicStore` 代理端口检测，自动识别本地代理端口（如 Mihomo / Clash / Sing-box 等）与 Fake-IP TUN 网段（`198.18.0.0/15`），将经代理出网流量归算到源 App 名下，同时排除代理进程本身避免双倍统计。
- **规则、配额与告警（路线 3 预留扩展接口）**：
  - 立即生效的能力：月 / 周 / 日全局上限、按网络月度上限（支持自定义网络别名）、单 App 配额规则、自定义预警阈值（50%～100%）、**异常上传速率告警**（系统通知 + 告警铃铛历史记录）。
  - 架构解耦：抽象 `TrafficCollectorEngine` 与 `TrafficControlEngine` 协议，默认零权限免关 SIP 运行；代码层预留系统扩展管控接口，后续接入已签名的 Network Extension 插件即可无缝解锁单 App 断网、限速、屏蔽指定网站与超额自动响应。
- **状态栏与灵动刘海联动**：
  - 设置「状态栏显示」新增 **`实时网速`** 选项（双行紧凑显示 `↓` / `↑`）。
  - 灵动刘海新增 **`刘海显示实时网速`** 开关，展开刘海时可在顶部微胶囊实时查看当前网速。
  - 独立 SQLite 数据库 `~/Library/Application Support/Skylight/traffic.sqlite`（WAL 模式、每 5 秒批量落盘、退出同步保存）。

---

### English Release Notes

#### ✨ New Network Traffic Module (Route 3 Decoupled Zero-Privilege Architecture)
- **Centered 4-Tab Navigation & Top Scroll Progressive Blur**:
  - Upgraded the standalone window toolbar to a **centered** 4-tab switcher (**Air / Awake / Traffic / Settings**), with matching 4-tab navigation in the menu bar popover.
  - Added a **top progressive gradient blur** when scrolling content upward beneath the transparent titlebar (combining macOS 26+ `.scrollEdgeEffectStyle(.soft, for: .top)` with a smooth scroll-driven progressive blur veil).
- **Overview**:
  - Monthly total usage, monthly quota remaining progress & projected month-end total, live down/up throughput, last-7-days daily average & smooth trend curve, and Top Apps grid with real macOS app icons and drill-down.
- **Analysis**:
  - Switch between **Apps** and **Sites & Services** across **10m / 1h / Today / 7D / 30D / Month**, toggle **Curve** vs. **7×24 Hourly Heatmap**, filter by **Network** (Wi-Fi / Ethernet / Hotspot), inspect per-app remote hosts & local traffic, and export **CSV / JSON**.
- **Live Throughput**:
  - Rolling **60s / 5m / 15m** dual-series speed chart, separate LAN (excluded) throughput readout, and active process list with Local / Proxied / Proxy-Excluded badges (click any app to isolate its live graph).
- **Proxy & VPN Deduplication**:
  - Streams `/usr/bin/nettop` in a single persistent process (no root, no SIP changes), automatically detecting local proxy ports (via `SCDynamicStoreCopyProxies` and proxy process listeners) and Fake-IP TUN ranges (`198.18.0.0/15`) so proxied traffic is attributed to the originating app without double counting.
- **Rules, Quotas & Decoupled Control Hooks**:
  - Active out of the box: monthly/weekly/daily global quotas, per-network monthly limits with custom aliases, per-app quota rules, custom alert threshold, and sustained abnormal upload spike alerts.
  - Decoupled `TrafficCollectorEngine` & `TrafficControlEngine` protocols keep the app zero-privilege by default while remaining ready for a future signed Network Extension plugin (per-app block, throttle, domain block, auto-enforcement).
- **Menu Bar & Dynamic Notch Integration**:
  - Added **Live Speed** mode in Menu Bar Display, a compact **Traffic** tab in the popover, and an optional **Live Speed** pill inside the Dynamic Notch.

---

## [v2.1] - 2026-12-15

### 中文更新说明

#### ✨ 全新「常醒」模块与界面升级
- **三段式顶部导航与多材质「常醒」界面**：
  - 独立窗口与状态栏弹窗顶部切换栏统一升级为 2 字三段式：**`空气` ｜ `常醒` ｜ `设置`**，在「设置 → 外观」新增 **常醒页面材质** 选择（`正常` / `高斯模糊` / `液态玻璃`，默认液态玻璃），状态栏「高级设置」改为单一卡片一体平滑展开。
  - 灵动刘海左上角图标升级为**常醒快捷开关**（悬停刘海后可直接点击开关，不抢占当前窗口焦点，外围阴影区保持点击穿透）；菜单栏新增常醒 LED 指示灯，**开启防休眠后统一亮绿灯**（仅真实执行报错亮红灯）。
- **「保持不熄屏、不锁屏」与「空闲时调暗内建屏背光」**：
  - 统一提供 **保持不熄屏、不锁屏** 开关（`PreventUserIdleDisplaySleep` + 周期性 `IOPMAssertionDeclareUserActivity` 维持活跃）。
  - 开启后可展开 **空闲时调暗内建屏背光**：支持 **0%～100% 亮度拖动条**（`0%` 即关闭内建屏背光黑屏）与 **秒 / 分 / 时自定义空闲时间**；到达空闲时间后仅对 MacBook 内建屏执行 **非线性平滑渐暗**（约 `0.85s` 感知三次缓出曲线，贴近人眼对数亮度感知），**外接显示器始终保持常亮且不锁屏**。
  - 移动鼠标或按键时以约 `0.28s` 顺滑亮回原亮度（渐暗中途可随时无缝打断，过渡完成后即销毁定时器、平时零 CPU 占用；合盖、退出、被 `pkill` 或崩溃重启时同步即时恢复原亮度）。
  - 同时提供 **开盖时自动锁屏** 保护开关。
- **折叠整合式快捷键控制**：
  - 新增独立的 **快捷键开关** 总开关（默认关闭并隐藏相关子设置）；开启后展开 **`Caps Lock` ｜ `自定义`** 切换器：
    - 选择 **Caps Lock**（默认）时展示 **防止大写转换** 与 **防 Caps Lock 同步关闭**；
    - 选择 **自定义** 时自动隐藏上述两项，展示全局自定义快捷键录入器。
  - 底部预留 **Skylight CLI & Skill** 占位栏（后续版本加入）。

#### 🛡️ 底层可靠性与防休眠细节打磨
- **合盖时屏幕背光保护（防止合盖发烫 / 烧屏）**：
  - 未开启不熄屏/不锁屏且无外接显示器时，合盖自动通过受限助手 `skylight-pmset display-sleep`（执行 `pmset displaysleepnow`）熄灭内建屏背光。
  - 开启不熄屏或不锁屏合盖时，通过 `DisplayServices` 仅将内建屏亮度自动降至 `0`，并在开盖、关闭常醒、退出或异常崩溃重启后自动恢复原亮度（原亮度持久化至 `UserDefaults` 兜底）。
- **定时关闭合盖到点主动休眠**：
  - 支持 `关闭 (∞)` / `15m` / `30m` / `1h` / `2h` / `4h` / `8h` / `自定义` 定时关闭；当定时在合盖状态到期时，先恢复屏幕亮度与 `disablesleep 0`，再主动调用 `pmset sleepnow`，确保合盖后真正进入休眠。
- **密码框输入防全大写（Secure Input 保护）**：
  - 引入 `SecureInputDetector` 与 `AXObserver` 焦点监听，进入系统密码框（`kAXSecureTextFieldSubrole`）时自动临时关闭硬件 Caps Lock（逻辑常醒与防休眠不断开），离开密码框后自动恢复硬件 Caps Lock，并带崩溃恢复标记。
- **中文输入法切换防误关（CJK Input Source 保护）**：
  - 监听 `kTISNotifySelectedKeyboardInputSourceChanged` 并加入 350ms 关闭防抖；当中文拼音与英文切换导致 macOS 误清 Caps Lock 状态时，120ms 后自动恢复，不中断常醒。
- **硬件 Caps Lock IOKit 真实状态读取与串行确认**：
  - 采用复用连接的 `IOHIDGetModifierLockState` 读取真实硬件状态，写入走串行后台队列并做连续 3 次回读确认（最多 500ms）。
- **「防止大写转换」补全 `.flagsChanged`（KeyCode 57）吞并**：
  - 事件过滤掩码扩展至 `[.flagsChanged, .keyDown, .keyUp]`，剥离 `.maskAlphaShift` 的同时吞掉 Caps Lock 修饰键变更事件，并保留未按 Shift 时 `A-Z → a-z` 字符级兜底。
- **热键录入防冲突与回滚**：
  - 录入新热键时暂停旧热键防误触；采用 `kEventHotKeyExclusive` 独占注册，若与系统或其他应用冲突自动回滚旧热键并给出明确提示。
- **手机热点保活零子进程检测**：
  - 改用 `SystemConfiguration` 的 `SCDynamicStore` 直接读取默认路由与接口 IP（普通 Wi-Fi 零子进程开销），精准匹配手机个人热点网段，带防重入锁与 5 秒超时。
- **开盖自动锁屏状态校验**：
  - 仅在捕捉到明确的 `合盖 → 开盖` 跳变且通过 `CGSessionCopyCurrentDictionary` 确认当前未锁屏时才调用 `SACLockScreenImmediate()`，避免重复锁屏。
- **并发排空管道超时执行器 + `SIGINT` / `SIGTERM` 信号兜底**：
  - 重构 `AwakeCommandRunner` 并发排空 stdout/stderr 管道并设硬超时，杜绝管道死锁；同时注册 `SIGINT` / `SIGTERM` 信号处理器，即使被终端 `pkill` 也会先恢复内建屏亮度并执行 `skylight-pmset off` 还原正常休眠。

---

### English Release Notes

#### ✨ New Awake Module & UI Refinement
- **3-Tab Navigation & Customizable Awake Material**:
  - Upgraded the toolbar and popover switcher to 3 concise tabs (**Air / Awake / Settings**), added an **Awake Page Material** selector (`Normal` / `Blur` / `Liquid Glass`, default Liquid Glass) in Settings → Appearance, and unified the popover's Advanced Settings into a single smoothly expanding card.
  - Upgraded the Notch top-left icon into a **non-activating Awake toggle**, and added a menu bar LED dot that **always glows green when Awake is active** (red only on actual helper errors).
- **Keep Screen Awake & Unlocked + Nonlinear Idle Built-In Display Dimming**:
  - Provides a unified **Keep Screen Awake & Unlocked** switch (`PreventUserIdleDisplaySleep` + periodic `IOPMAssertionDeclareUserActivity`), revealing **Dim Built-In Display When Idle** with a **0%–100% brightness slider** (`0%` = backlight off) and **sec / min / hr** custom idle delay.
  - Uses a **perceptual nonlinear cubic ease-out fade (~0.85s)** to smoothly dim only the MacBook's built-in display while keeping external displays bright and unlocked, and a **crisp interruptible ~0.28s ease-out wake** on user input (zero steady-state CPU overhead; synchronous restore on quit/signal/crash).
  - Also includes **Lock Screen When Lid Opens**.
- **Collapsible Unified Shortcut Controls**:
  - Added a dedicated **Keyboard Shortcut** master switch (off by default, hiding sub-controls). When enabled, reveals a **Caps Lock / Custom** mode switcher: **Prevent All-Caps Typing** and **Ignore Remote Caps Lock Off** appear only in Caps Lock mode, while **Custom** mode reveals the global shortcut recorder.
  - Reserved a **Skylight CLI & Skill** placeholder for future updates.

#### 🛡️ Low-Level Reliability & Power Management Hardening
- **Closed-Lid Backlight & Thermal Protection**: Automatically requests `skylight-pmset display-sleep` (`pmset displaysleepnow`) when closed without an external display and screen protection is off; when Keep Display Awake or Prevent Screen Lock is active, automatically dims the built-in display to 0 via `DisplayServices` and restores the persisted brightness on lid open, turn-off, exit, or crash recovery.
- **Closed-Lid Auto-Off Sleep**: Explicitly invokes `pmset sleepnow` after restoring brightness and `disablesleep 0` when an auto-off timer expires with the lid closed.
- **Password-Field Secure Input Protection**: Uses `SecureInputDetector` + `AXObserver` (`kAXSecureTextFieldSubrole`) to temporarily release hardware Caps Lock while typing in password fields without interrupting Awake, restoring automatically upon focus exit.
- **CJK Input-Source Switch Protection**: Observes `kTISNotifySelectedKeyboardInputSourceChanged` with a 350ms off-debounce so Chinese/English input switching never accidentally cancels Awake.
- **IOKit Hardware Caps Lock Reader & Serialized Confirmation**: Uses a persistent `IOHIDGetModifierLockState` connection and serialized 3x read-back confirmation on writes.
- **Complete Dedicated Caps Lock Filtering**: Intercepts `[.flagsChanged, .keyDown, .keyUp]`, strips `.maskAlphaShift`, suppresses Caps Lock `flagsChanged` (KeyCode 57), and includes an ASCII `A-Z → a-z` safety net when Shift is not held.
- **Exclusive Hotkey Registration & Rollback**: Suspends the active shortcut during recording, registers with `kEventHotKeyExclusive`, and rolls back cleanly with inline error feedback on conflict.
- **Zero-Subprocess Hotspot Keep-Alive**: Uses `SystemConfiguration` `SCDynamicStore` (zero subprocess overhead on ordinary Wi-Fi) with exact hotspot gateway/prefix matching and an in-flight guard.
- **Verified Lid-Open Lock**: Confirms a clean `closed → open` transition and unlocked session via `CGSessionCopyCurrentDictionary` before invoking `SACLockScreenImmediate()`.
- **Deadlock-Free Command Runner & POSIX Signal Cleanup**: Drains stdout/stderr pipes concurrently with hard timeouts, and handles `SIGINT` / `SIGTERM` so even `pkill` restores display brightness and `disablesleep 0`.

---

## [v1.23] - 2026-12-10

### 中文更新说明

#### ✨ 新功能与改进
- **全应用中英文切换**：
  - 在「设置 → 其他」新增**语言**选项（`中文` / `English`，默认 `中文`），无需重启即可实时切换独立窗口、状态栏弹窗、工具栏、刘海空气面板、历史曲线窗与关于弹窗的全部文案。
- **独立窗口主题与程序坞图标控制**：
  - 在独立窗口「设置 → 外观」顶部新增**主题**三图标分段选择器（`跟随系统` / `浅色` / `深色`，默认跟随系统，悬停展示提示气泡），仅作用于独立窗口及关于弹窗。
  - 在「显示菜单栏图标」下方新增**在程序坞显示图标**开关，实时切换 Dock 图标显示并自动记忆偏好。
- **「关于」页面与原生液态玻璃弹窗**：
  - **本地更新日志弹窗**：点击「更新日志」直接以本地弹窗展示各版本更新摘要与 `新增` / `修复` / `优化` 标签，各版本右侧「详情」直达对应 GitHub Release。
  - **鼓励一下弹窗**：新增「鼓励一下」入口，内置支付宝与微信支付收款码。
  - 弹窗移除冗余顶部标题栏与关闭按钮，采用 macOS 26 官方 `scrollEdgeEffectStyle(.soft)` + `safeAreaBar` 渐进模糊滚动边缘遮罩及液态玻璃大圆角胶囊按钮。

#### 🐛 修复与细节打磨
- 修复「关于」页底部 Star 提示条顶部左右圆角异常，改为与分割线齐平的直角，并移除文案前的橙色五角星及冗余「项目主页」按钮。

---

### English Release Notes

#### ✨ New Features & Improvements
- **Live Chinese / English Localization**:
  - Added a **Language** selector (`中文` / `English`, default `中文`) in Settings → Other that updates the entire app in real time without relaunching—covering the standalone window, menu bar popover, toolbar, notch panel, hover trend window, and About modals.
- **Standalone Window Theme & Dock Icon Toggle**:
  - Added a 3-icon **Theme** picker (`System` / `Light` / `Dark`, default `System`, with hover tooltips) at the top of Settings → Appearance in the standalone window only.
  - Added a **Show Dock Icon** switch below Show Menu Bar Icon to toggle Dock visibility on the fly and persist preference across launches.
- **About Page & Native Liquid Glass Modals**:
  - **Local Changelog Modal**: Displays structured release notes locally with `Added` / `Fixed` / `Improved` tags and direct links to each version's GitHub Release.
  - **Support Modal**: Added a **Support** button displaying bundled Alipay and WeChat Pay QR codes.
  - Removed unnecessary modal titlebar chrome and adopted official macOS 26 `scrollEdgeEffectStyle(.soft)` + `safeAreaBar` progressive blur edge effects and Liquid Glass capsule buttons.

#### 🐛 Bug Fixes & Polish
- Fixed unintended rounded top corners on the About page's Star banner (now flush 90° angles along the divider), removed the leading orange star icon, and streamlined the quick-action buttons.

---

## [v1.22] - 2026-12-10

### 中文更新说明

#### ✨ 新功能与改进
- **连接设置全面升级（独立窗口与状态栏窗口同步）**：
  - 顶部新增**当前连接状态**展示（`局域网` / `Cloud` / `离线`）与**数据源**下拉切换，支持 `自动（动态展示当前数据源）` 及指定单个局域网地址或 MQTT 账号。
  - 支持添加并管理**多个局域网地址**与**多个 IoTCloud MQTT 账号**：点击「添加地址」/「添加MQTT」展开表单，保存时按钮显示加载状态并验证连接，成功后以状态圆点胶囊展示并支持一键 `×` 删除，同时自动同步刷新数据源列表。
  - **IoTCloud 多节点支持**：新增 `China · 中国`（`mqtt.fjrcn.cn`，默认）与 `US · 美国`（`mqtt.fjrcn.com`）节点切换；优化默认用户名输入交互（灰色默认展示、点击即清空、直接输密码自动沿用）。
- **开机自启**：
  - 在「设置 → 其他」中新增原生 **开机自启** 开关（基于 macOS `SMAppService`），支持实时同步登录项状态与快捷跳转系统设置授权。
- **新增「关于」设置页**：
  - 展示应用图标、当前版本号、GitHub 仓库地址（`W-H-Chen/daikin-air-notch`），提供检查更新、项目主页、更新日志与发布版本快捷入口。

#### 🐛 修复
- **应用图标缓存修复**：优化 `build.sh` 为临时目录完整组装后原子替换 `.app` 并刷新 LaunchServices，修复打包后 Finder 偶发显示默认空白图标的问题。

---

### English Release Notes

#### ✨ New Features & Improvements
- **Upgraded Connection Settings (Synced Across Popover & Standalone Window)**:
  - Added a live **Connection Status** badge (`LAN` / `Cloud` / `Offline`) and a **Data Source** dropdown at the top of Connection Settings, supporting `Auto` (dynamically showing the active source) or pinning to a specific LAN endpoint or MQTT account.
  - Added **multi-endpoint LAN** and **multi-account IoTCloud MQTT** management with expandable add forms, loading & verification states on save, status-dot pills with one-click removal, and automatic Data Source menu updates.
  - Added **IoTCloud Regional Node** selection (`China · mqtt.fjrcn.cn` by default and `US · mqtt.fjrcn.com`) along with streamlined default username input handling.
- **Launch at Login**:
  - Added a native **Launch at Login** toggle in Settings → Other powered by macOS `SMAppService`, with automatic status sync and direct System Settings link when approval is required.
- **New About Page**:
  - Added an **About** tab in Settings displaying the app icon, version number, GitHub repository (`W-H-Chen/daikin-air-notch`), and quick links for Releases, Changelog, and Star.

#### 🐛 Bug Fixes
- **App Icon Cache Fix**: Updated `build.sh` to assemble `.app` bundles in a staging directory before atomic swap and LaunchServices refresh, preventing Finder from caching a blank placeholder icon during builds.

---

## [v1.21] - 2026-12-10

### 中文更新说明

**Skylight** 是专为**大金空气传感器**（如 BRY88 系列等）打造的原生 macOS 状态栏与刘海屏空气质量监测应用。

#### ✨ 核心功能与界面升级
- **macOS 原生液态玻璃（Liquid Glass）视觉重构**：
  - 全面采用 macOS 26+ 官方原生液态玻璃组件，包括 Apple 日历同款胶囊分段选择器（`NSSegmentedControl`）、胶囊液态玻璃下拉菜单与大圆角胶囊按钮。
  - 状态栏小面板支持 **正常 / 高斯模糊 / 液态玻璃** 三种窗口背景自由切换。
- **刘海空气面板（Notch Air Panel）**：
  - 支持带刘海的 MacBook 内建显示屏，鼠标悬停刘海区域自动优雅展开实时空气读数。
  - 提供 **纯黑 / 渐变 / 液态玻璃** 三种刘海外观风格，支持刘海投影开关。
  - 液态玻璃风格支持屏幕录制实时边缘折射，并提供 **背景压暗 / 高斯模糊 / 顶部黑晕** 三项精细滑块调节与一键恢复默认。
- **多指标实时监测与历史趋势分析**：
  - 实时展示 **PM2.5、PM10、CO₂、温度、湿度、TVOC** 六项空气质量指标与舒适度分级色带。
  - 本地 SQLite 数据库自动归档历史数据，支持 **24h / 7天 / 30天 / 6个月 / 全部** 周期交互式面积渐变走势图与最低/平均/最高统计。
  - 状态栏小面板悬停任意指标卡片即可在侧边弹出实时趋势小窗；独立大窗口点击卡片可查看全尺寸交互详情。
- **双通道连接与灵活采样**：
  - 同时支持 **局域网直连** 与 **IoTCloud（MQTT）自动发现多设备**，支持手动选择或自动优选在线传感器。
  - 支持预设（5s ～ 2小时）及自定义单位（秒/分/时/天）的数据读取间隔，并可自定义状态栏常驻显示指标。
- **自适应窗口与像素级对齐**：
  - 独立窗口切换「空气数据」与「设置」时自动平滑伸缩窗口尺寸（类似系统设置体验），消除设置页大面积空白；切回空气数据时自动恢复上次窗口大小。
  - 以系统红绿灯边距为基准，统一校准顶部工具栏液态玻璃外边框、四周留白及内部组件对齐。

#### 🐛 修复与性能优化
- **修复闪退**：解决独立窗口在「空气数据」与「设置」之间切换时可能触发的布局闪退问题。
- **SQLite 查询缓存与 WAL 模式**：为历史曲线查询增加内存缓存并启用 SQLite WAL 模式，彻底消除主线程高频查询导致的卡顿。
- **渲染与后台开销优化**：增加菜单栏读数位图缓存、消除刘海鼠标轮询高频异步任务分配、优化实时折射截屏帧率，并在 MQTT 收齐设备读数后提前收敛返回，大幅降低 CPU/GPU 占用。

---

### English Release Notes

**Skylight** is a native macOS menu bar and notch air quality monitor built specifically for **Daikin Air Sensors** (such as the BRY88 series).

#### ✨ Features & UI Redesign
- **Native macOS Liquid Glass UI**:
  - Adopted official macOS 26+ Liquid Glass controls across the app, including native capsule segmented tab bars (`NSSegmentedControl`), glass dropdown menus, and capsule buttons.
  - Added **Normal / Gaussian Blur / Liquid Glass** background styles for the menu bar popover.
- **Notch Air Panel**:
  - Hover over the MacBook notch to smoothly reveal live indoor air quality readings.
  - Supports **Pure Black / Gradient / Liquid Glass** styles with optional drop shadow.
  - Liquid Glass notch supports live screen-edge refraction (via Screen Recording permission) with customizable **Darkening / Gaussian Blur / Top Halo** sliders and one-click reset.
- **Real-Time Monitoring & Historical Charts**:
  - Tracks **PM2.5, PM10, CO₂, Temperature, Humidity, and TVOC** with color-coded comfort bands.
  - Automatically archives readings to a local SQLite database with interactive gradient area charts and min/avg/max statistics across **24h / 7D / 30D / 6M / All** ranges.
  - Hover any card in the menu bar popover for a side trend popup, or click any card in the standalone window for a detailed interactive view.
- **Dual-Channel Connectivity & Flexible Polling**:
  - Supports both **Local LAN** direct polling and **IoTCloud (MQTT)** multi-device auto-discovery with automatic or manual sensor selection.
  - Configurable polling intervals (5s to 2h or custom seconds/minutes/hours/days) and customizable menu bar readout display.
- **Adaptive Window Sizing & Alignment**:
  - Smoothly resizes the standalone window when switching between Air Data and Settings (System Settings style), remembering your preferred dashboard window size.
  - Pixel-aligned margins across the traffic lights, top-right glass segmented control, and all content panels.

#### 🐛 Bug Fixes & Performance
- **Crash Fix**: Fixed a crash when switching between Air Data and Settings in the standalone window.
- **Database & Rendering Optimization**: Added in-memory caching for history chart queries with SQLite WAL mode, cached menu bar bitmap rendering, removed per-tick Task allocations in notch pointer tracking, tuned live refraction capture cadence, and enabled early MQTT return once all device readings arrive.
