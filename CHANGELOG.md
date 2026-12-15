# Changelog / 更新日志

All notable changes to **Skylight** (macOS menu bar & notch air quality monitor for **Daikin Air Sensors**) will be documented in this file.  
本文件记录 **Skylight**（面向**大金空气传感器**的 macOS 状态栏与刘海屏空气质量监测工具）的所有重要版本更新内容。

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
