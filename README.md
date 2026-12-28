<div align="center">

<img src="Resources/AppIcon-night.png" alt="Skylight 应用图标" width="96" height="96" />

# Skylight

**MacBook合盖不休眠，持续安全工作 · 大金空气监测（局域网 / IoTCloud）· 零权限网络流量监控 · 光学液态玻璃灵动刘海 · AI 订阅额度与 Codex 活动**

**简体中文** | [English](README_en.md)

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://github.com/W-H-Chen/Skylight/releases)
[![架构](https://img.shields.io/badge/架构-Apple%20Silicon%20%26%20Intel-blue)](https://github.com/W-H-Chen/Skylight/releases)
[![版本](https://img.shields.io/github/v/release/W-H-Chen/Skylight?color=orange)](https://github.com/W-H-Chen/Skylight/releases)
[![更新日志](https://img.shields.io/badge/更新日志-v3.8-green)](CHANGELOG.md)

</div>

---

**Skylight** 是原生 Swift 开发的 macOS 菜单栏与刘海工具。你可以按需使用空气监测、常醒、网络流量和 AI 订阅额度四个模块。

| 核心模块 | 解决什么问题 / 核心亮点 |
| :--- | :--- |
| **MacBook合盖不休眠，持续安全工作** | 让 MacBook 合盖继续跑编译、下载或本地服务；**无需付费开发者账号**即可启用受限合盖助手，配备 **主程序崩溃 / 120s 卡死 / 高温自动恢复休眠守护**、电源/电池双套独立策略、**观看视频自动暂停空闲计时**、开盖锁屏控制与平滑预览调暗。 |
| **大金空气传感器（LAN + IoTCloud）** | 专为大金空气检测仪（如 `BRY88AB151K` / BRY88 系列等）打造，支持 **多局域网直连 + 多账号 IoTCloud MQTT 云端**（中国 / 美国节点）自动优选在线源，实时监测 PM2.5 / PM10 / CO₂ / 温度 / 湿度 / TVOC 并永久归档本地趋势曲线。 |
| **零权限网络流量监控** | 无需关闭 SIP 或安装内核扩展，秒级按 **应用 / 网络 / 站点域名** 统计流量、自动识别代理去重、实时网速曲线、7×24 热力图、月度配额与异常上传告警，支持 **CSV / JSON 导出**。 |
| **AI 订阅额度** | 同时查看多个 Codex 账号和其他订阅的剩余额度、重置时间与重置卡。每个账号可单独设置刷新频率，支持额度提醒和刘海任务进度。 |
| **光学液态玻璃灵动刘海** | 专为 MacBook 刘海屏与顶部状态栏打造，基于 Metal 的实时屏幕边缘折射（液态玻璃 / 渐变 / 纯黑三风格），悬停即可展开实时空气读数、常醒快捷开关与网速微胶囊。 |
| **历史存储管理中心（v3.5）** | 借鉴 Telegram 存储管理体验，提供分类环形图、按时间范围精准清理、**无损汇总压缩**（压缩原理透明告知）与最大存储上限自动淘汰最旧记录。 |

---

## 实拍效果

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/photo-menubar-popover.jpg" alt="实拍效果：状态栏弹窗与悬停历史曲线" width="100%" /><br />
      <sub><b>状态栏弹窗与悬停趋势</b> — 通透玻璃卡片搭配侧边历史走势浮窗</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/photo-notch-liquid-glass.jpg" alt="实拍效果：光学液态玻璃灵动刘海" width="100%" /><br />
      <sub><b>光学液态玻璃灵动刘海</b> — 在 MacBook 顶部刘海处实时折射底层画面</sub>
    </td>
  </tr>
</table>

---

## 核心功能详解

### 1. MacBook合盖不休眠，持续安全工作（常醒模块）
- **键盘背光跟随内建屏** 默认开启。「不锁屏」配合空闲调暗至 0%，或确认仅使用外接显示器后，Skylight 会尝试熄灭内建键盘白色背光，退出这些状态时恢复。预调暗和普通非零调暗不会触发。手动调亮优先，Caps Lock 指示灯独立。依赖系统私有接口，无法核实时面板会显示提示。
- **实际状态** 显示当前供电配置下的防空闲休眠、防熄屏、暂停自动锁屏和热点结果。系统接受防空闲休眠请求后仍可能因合盖、软件主动请求或电量过低而休眠。开启低电量模式本身不会关闭常醒。
  - 「影响与增强」按应用列出可能受影响的设置，并显示今天及昨天最近三次非维护休眠。软件休眠只用此前两分钟内同一 PID 的本机电源记录推测来源。日志缺失时保留未知状态。
  - 本次自动修复默认关闭。打开后仅对连续两次未检测到的自身请求尝试补回，每次常醒最多两次。窗口隐藏时约每 30 秒核对一次，关闭后停刷。不干预其他进程或全局设置。视频保护可能暂停定时锁屏或调暗时，可选择本次照常计时。
  - 热点保活仅在常醒开启且当前配置允许时运行。识别常见本地网关后每分钟发送一个 ICMP 探测，无回应时短暂重试一次。回应只表示当时网关可达，无法保证外网、自动重连或休眠时不断线。
- **仅使用外接显示器（实验性）**。开盖连接扩展屏，关闭镜像，在外屏上选择「停用内建屏」。切换后请在 15 秒内确认保留。此功能独立于常醒和合盖助手，仅限本次使用。依赖 macOS 私有显示接口，兼容性可能随系统版本变化。
  - 「外屏不熄屏、不锁屏」默认关闭，仅建议在可信环境开启。手动锁屏仍可用，当前常醒的定时锁屏优先。若常醒已经保持亮屏，则由常醒配置控制。停止常醒会关闭额外常亮请求，显示布局仍独立保留。
  - 超时、目标外屏断开、合盖、系统睡眠或退出时会尝试恢复内建屏。恢复未确认时请开盖重试，必要时退出 Skylight。虚拟屏和欺骗器可能被识别为显示器，请在真实可见的外屏上操作。
- **其他应用的防休眠请求**。常醒面板可见时约每 10 秒更新一次，两个窗口共用采样。列表提示可能影响的行为，无法据此认定谁写入了系统全局禁止休眠开关。
- **合盖持续工作 + 多重安全兜底**：
  - **免付费账号开箱可用**：无签名 / 临时签名版通过安装至 `/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset` 的加固受限助手（仅接受 4 个固定动作、无 Shell 执行、单用户 `visudo` 校验 `sudoers`、每次调用校验属主与 SHA-256）配合 `SkylightLid --guard` 独立管道守护实现合盖不休眠；正式 Apple 签名版自动采用原生 `SMAppService` 后台服务。
  - **防过热与防失控恢复**：主程序异常退出 / `SIGKILL`、120 秒心跳超时、或机身达到危急高温 / 合盖严重高温时，守护进程自动撤销防休眠并恢复系统默认睡眠；支持随时一键移除授权。
  - **精准所有权管理**：只撤销 Skylight 自身持有的防休眠声明，检测到外部工具已有禁止睡眠声明时主动提示、外部取消后绝不抢回。
- **电源 / 电池双套独立策略**：
  - 分别配置「使用电源供电时」与「使用电池供电时」的定时关闭（`15m` ～ `8h` / 自定义）、合盖行为、锁屏策略、视频保护与空闲调暗，切换供电自动生效。
  - 支持提前勾选 **「本次合盖关闭常醒，恢复系统默认睡眠」**（单次跨供电生效，结束后自动还原预设，不覆盖常用配置）。
- **细粒度锁屏、开盖与屏幕保护**：
  - 四档屏幕策略：`系统默认`（遵循 macOS 锁定屏幕密码延迟）/ `锁屏`（自定义秒/分/时，最长 24 小时）/ `不锁屏` / `不熄屏不锁屏`。
  - **开盖时自动锁屏**可自由开关：关闭且启用合盖不休眠时，合盖仅将内建屏背光降至 0% 而不触发系统锁屏，开盖即亮；开启时开盖瞬间自动锁屏。
  - **观看视频时暂停空闲计时**：后台识别 Safari / WebKit、Chrome / Edge / Arc、Firefox、IINA / VLC / QuickTime 等视频防熄屏声明，看网页或本地视频时自动暂停调暗与定时锁屏，同时排除纯音频与暂停状态。
  - **空闲平滑调暗内建屏**：到达阈值前提前最多 5 秒预降 35% 亮度差作为提示，随后平滑降至目标亮度，动键鼠瞬间恢复。
  - 支持 **Caps Lock / 自定义全局快捷键**（内置密码框 Secure Input 防全大写与中英文输入法防误关）、按需探测本地热点网关，以及灵动刘海左上角免焦点快捷开关。

### 2. 大金空气传感器监测（局域网 + IoTCloud）
- **双通道多源自动切换**：支持同时管理 **多个局域网传感器地址**（严格校验私网/本地主机名）与 **多个 IoTCloud MQTT 账号**（内置 `中国节点 · mqtt.fjrcn.cn` 与 `美国节点 · mqtt.fjrcn.com`），自动发现设备并优选在线数据源。
- **六维实时读数与舒适度色带**：实时展示 **PM2.5、PM10、CO₂、温度、湿度、TVOC** 与统一分级徽章，支持状态栏自定义常驻指标。
- **全周期本地趋势曲线**：SQLite（WAL 模式）本地归档全部历史采样，提供 `24h / 7天 / 30天 / 6个月 / 全部` 五档面积渐变走势图，支持 **纯毛玻璃悬停侧窗 / 详情大窗** 与 **点随式悬停详情卡**（显示数值、完整时间以及聚合区间的最低/最高值与采样数）。

### 3. 零权限本机网络流量监控
- **开箱即用，免关 SIP**：零权限秒级监控本机每个进程与远端站点的实时上下行流量，自动识别常见本地代理端口与 Fake-IP TUN 并将代理流量还原归属到真实来源应用，杜绝重复计费。
- **多维视图**：
  - **总览**：本月总流量、月度配额进度与月底预测、近 7 天趋势、本月 Top 应用排行与点击下钻。
  - **分析**：`应用` / `网站与服务` 双维度切换、`10 分钟` ～ `本月` 任意时段、`趋势曲线` / `7×24 小时热力图`、按网络筛选（Wi-Fi / 有线 / 热点），支持 **CSV（防公式注入）/ JSON 一键导出**。
  - **实时**：`60s / 5m / 15m` 滚动速率曲线、局域网速率分离、活跃进程点击筛选；状态栏与灵动刘海均支持实时网速显示。
  - **配额与告警**：月 / 周 / 日全局配额、按网络月上限、单 App 规则与**持续异常上传速率告警**。

### 4. AI 订阅额度和本机 Codex 活动

在「额度」中开启要看的服务，之后可点「管理」调整。数字和进度条表示**剩余量**，悬停可看已用比例。各服务按实际返回的周期展示，只有周额度时只显示周额度。倒计时旁显示按 Mac 本地时区换算的日期时间。卡片右上角是最近一次成功更新的时间，点它只刷新这个账号。顶部刷新按钮检查所有已开启的账号。

| 订阅 | 如何接入 |
| --- | --- |
| Codex | 使用本机官方 Codex 工具，通过 [App Server](https://learn.chatgpt.com/docs/app-server) 读取本机账号或独立登录的限额、重置时间与[可用重置卡](https://help.openai.com/en/articles/20001498-how-resets-work-in-codex)。仅显示服务给出的数量和已知到期日，不兑换重置卡。 |
| Antigravity | 另需安装并登录 [Antigravity CLI](https://antigravity.google/docs/getting-started/?tab=cli)，建议当前版本。支持 1.5.22 起的 [`agy usage --json`](https://antigravity.google/docs/cli/commands/usage/)，按模型组显示配额。仅安装桌面版或使用 Gemini API 密钥时无法通过该命令取数。 |
| Claude、Gemini、GitHub Copilot、Cursor | 在 [CodexBar](https://github.com/steipete/CodexBar) 配置需要的服务，再展开「通过 CodexBar 接入更多订阅」逐项开启。使用其自带命令行工具和默认账号。可读字段、登录方式、钥匙串或浏览器权限取决于 CodexBar 配置与版本。 |

**添加账号**。在「额度 → 管理 → 添加 Codex 账号」输入简短别名，点「浏览器登录」，在官方页面确认要添加的 ChatGPT 账号。重复添加即可同时查看多个账号。别名会在刘海及通知中显示，建议用「工作」「个人」等名称。每个额外登录通过独立的 Codex 目录和系统钥匙串管理，不切换本机 Codex 账号。关闭账号开关会暂停查询。点账号旁的「…」可重命名、重新登录或确认退出并移除。Antigravity 读取 agy 当前登录，按[官方步骤](https://antigravity.google/docs/install/?tab=cli)换号后点卡片更新时间重新查询。

**设置刷新频率**。顶部设置默认值，点卡片上的频率可单独选择，改回「跟随默认」即可恢复联动。默认只在查看额度时查询。其他服务需在铃铛菜单中选择跟随默认，或直接在对应卡片设置后台频率。

| 选择 | 查询规则 |
| --- | --- |
| 仅查看时 | 打开额度页或 AI 刘海时按需读取，持续查看约每 3 分钟更新。关闭后不再查询。 |
| 自适应 | 只有本机 Codex 账号正在跑任务且已开启活动读取时，才按[官方终端的刷新策略](https://github.com/openai/codex/blob/966b4b198f0ab6743ef3b98460abec5cd198d910/codex-rs/tui/src/chatwidget/rate_limits.rs)加速。普通额度通常每 60 秒查一次，剩余不超过 25%、10%、1% 时分别约每 30、15、5 秒一次。Skylight 使用普通额度窗口，不知道桌面客户端正在使用的模型。 |
| 空闲或其他自适应账号 | 各自从 5 分钟开始，用量不变时依次延长到 1、2、5、12、24 小时。某个账号的用量变化只会让它回到 5 分钟。 |
| 固定间隔 | Codex 可选 1–1440 分钟，其他服务可选 5–1440 分钟。任务运行不会改变固定频率。 |

已知重置或重置卡到期时可提前复查。工具不可用或需要登录时暂停相应后台重试。系统睡眠和切换用户期间暂停工作。仅显示器熄灭、Mac 仍在运行时，已开启的后台查询继续。

**提醒**。点铃铛可分别开启低额度和消耗过快提醒。默认阈值为剩余不超过 10%，或 10 分钟内下降至少 10 个百分点，均可改为 5、10、15、20、25。提醒显示剩余量、重置倒计时、本地日期时间及已知的 Codex 重置卡数量。只比较 10 分钟内的真实读数，间隔过长时可能无法判断消耗速度。没有系统通知权限时仍有卡片提示。

悬停刘海后点右侧状态或双指左滑进入 AI 页。点「空气」或双指右滑返回。点服务名轮换账号、订阅和模型组，任务超过两个时点任务数翻页，右上方箭头打开额度大窗口。在「设置 → 外观」可停用 AI 页或开启任务优先。任务优先只影响展开时的选择。AI 页使用原生模糊或深色背景，不扩大空气页的屏幕采样范围。

本机活动默认只展示任务状态和时长。在「额度」可关闭活动读取，或选择显示标题与最近一条进度文字。开启原文后共享屏幕时也可能看到它。活动来自 Codex 本地索引的只读查询，兼容性受客户端版本影响。仅展示最近 10 分钟有更新且仍进行中的本机主任务，长时间静默的任务可能暂时消失。应用不会接管对话。

<p align="center">
  <img src="docs/screenshots/v38-zh-accounts.png" alt="本机 Codex 账号按任务刷新，工作账号每小时刷新" width="800" /><br />
  <img src="docs/screenshots/v38-zh-notch.png" alt="AI 刘海，显示两个本机任务及剩余额度" width="514" />
</p>
<p align="center"><em>模拟数据示例，已开启任务标题和进度原文。</em></p>

### 5. 光学液态玻璃灵动刘海 & 原生 macOS 细节
- **灵动刘海（Dynamic Notch）**：鼠标悬停 MacBook 刘海即展开空气质量读数、常醒一键开关与实时网速；提供 **纯黑 / 渐变 / 光学液态玻璃** 三种风格，液态玻璃模式基于 Metal 实时折射边缘画面，支持调节 **背景压暗 / 高斯模糊 / 顶部黑晕** 并在静态画面下自动降频省电。
- **高度个性化**：支持独立窗口与弹窗主题切换、**自定义模块排序与显示/隐藏**（拖拽调整 `空气 / 常醒 / 流量 / 额度` 标签顺序）、四款应用图标切换、菜单栏/Dock 图标独立开关、原生开机自启（`SMAppService`）以及 **实时中英文切换**。

---

## 界面预览

### 1. 状态栏与悬停历史浮窗

<p align="center">
  <img src="docs/screenshots/menubar-popover-trend.jpg" alt="状态栏实时读数与侧边悬停历史趋势窗" width="88%" />
</p>
<p align="center"><em>状态栏常驻读数 + 紧凑弹窗：鼠标悬停任意指标卡片，即可根据屏幕空间自动向侧边弹出 24h / 7天 / 30天 / 6个月 / 全部 历史走势与最低/平均/最高极值统计。</em></p>

### 2. 灵动刘海空气面板（Dynamic Notch）

鼠标悬停在 MacBook 顶部刘海区域，即可平滑展开实时空气质量读数与快捷控件。提供 **纯黑**、**渐变** 与 **光学液态玻璃** 三种外观风格。

| 风格 1 · 纯黑 | 风格 2 · 渐变 | 风格 3 · 光学液态玻璃 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/notch-pure-black.jpg" alt="刘海空气面板 - 纯黑风格" width="100%" /> | <img src="docs/screenshots/notch-gradient.jpg" alt="刘海空气面板 - 渐变风格" width="100%" /> | <img src="docs/screenshots/notch-liquid-glass.jpg" alt="刘海空气面板 - 光学液态玻璃风格" width="100%" /> |

### 3. 独立大窗口看板与设置

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/dashboard-window.png" alt="Skylight 独立窗口空气数据看板（浅色模式）" width="100%" /><br />
      <sub><b>空气质量全指标总览</b> — PM2.5、PM10、CO₂、温度、湿度、TVOC 与舒适度色带及趋势</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/dashboard-window-detail.png" alt="Skylight 独立窗口单指标详情弹窗（深色模式）" width="100%" /><br />
      <sub><b>单指标交互详情（深色模式）</b> — 展开大图历史走势与极值 / 采样数统计</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/settings-appearance-dark.png" alt="深色模式下的外观设置" width="100%" /><br />
      <sub><b>外观设置（深色模式）</b> — 主题、弹窗材质、Dock/菜单栏图标、应用图标与刘海液态玻璃参数</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/settings-connection.png" alt="独立窗口连接设置" width="100%" /><br />
      <sub><b>多源连接设置</b> — 实时连接徽章、数据源优选，支持多局域网地址与多 IoTCloud 账号</sub>
    </td>
  </tr>
</table>

---

## v2 大版本全新模块（v2.1 ～ v2.10）

从 **v2** 开始，Skylight 扩展为集 **「空气」·「常醒」·「流量」** 三大独立原生模块于一体的效率工具，每个模块配备独立主开关卡片：

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/v2-popover-air.jpg" alt="状态栏小窗口 · 空气页与独立主开关" width="88%" /><br />
      <sub><b>状态栏小窗口 · 空气页</b> — 顶部多标签切换、空气独立主开关与六项实时指标</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/v2-popover-awake.jpg" alt="状态栏小窗口 · 常醒页" width="88%" /><br />
      <sub><b>状态栏小窗口 · 常醒页</b> — 定时关闭、合盖不休眠、空闲调暗与可展开高级控制</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/v2-window-traffic.jpg" alt="独立大窗口 · 流量总览页" width="92%" />
</p>
<p align="center"><em>独立大窗口 · 流量总览页 — 居中导航、流量主开关、月度配额与预测、近 7 天趋势、本月 Top 应用排行与代理自动去重。</em></p>

---

## 往期版本回顾（v3.0 ～ v3.5）

从 **v3.0** 到 **v3.5**，Skylight 围绕 **合盖安全可靠性**、**视觉可读性** 与 **长期历史存储管理** 进行了全面重构与打磨：

### 1. 常醒大升级：双供电独立策略、免签名合盖守护与视频智能暂停（v3.0 ～ v3.4.4）
- **电池 / 电源独立配置**：分别保存两套定时、合盖、锁屏、视频保护与空闲调暗参数，拔插电源自动无缝切换。
- **合盖不休眠全面支持无签名版 + 独立守护兜底**：免付费开发者账号即可一次授权启用；`SkylightLid --guard`（或正式签名版的 `SMAppService`）持续监控心跳与机身温度，异常退出 / 120s 无响应 / 高温时自动恢复系统休眠。
- **本次合盖关闭常醒**：可提前勾选单次合盖自动停止常醒，跨供电生效且不改写常用配置。
- **精确开盖锁屏与网页视频识别**：关闭「开盖时自动锁屏」时合盖仅关内建屏背光不锁屏；全面识别 Safari / WebKit、Firefox、Chromium 及主流播放器网页/本地视频，观看视频期间自动暂停空闲调暗与定时锁屏。

<p align="center">
  <img src="docs/screenshots/v35-awake-expanded.jpg" alt="Skylight v3.5 常醒与合盖守护大窗口" width="90%" />
</p>
<p align="center"><em>独立大窗口 · 常醒与合盖守护（v3.5） — 电源/电池双套配置切换、本次合盖关闭预选、安全合盖不休眠与开盖锁屏策略、视频播放暂停空闲计时与空闲背光调暗。</em></p>

### 2. 纯毛玻璃图表窗口与点随式悬停详情卡（v3.5）
- **告别上下泛白**：悬停趋势侧窗与单指标详情大窗改用纯毛玻璃背景，移除上下泛白渐隐与液态玻璃反光，在复杂壁纸上依然清晰锐利。
- **紧随数据点的悬停详情卡**：取消原本字小且停靠顶部易遮挡范围栏的胶囊提示，改为紧随当前悬停数据点的浮动详情卡（自动左右/上下避让），大字展示数值、完整时间以及聚合区间的最低 / 最高值与采样数。

<p align="center">
  <img src="docs/screenshots/v35-frosted-chart.jpg" alt="Skylight v3.5 纯毛玻璃指标详情窗与点随式悬停详情卡" width="84%" />
</p>
<p align="center"><em>纯毛玻璃指标详情窗（v3.5） — 均匀通透的毛玻璃底板搭配紧随数据点浮动的详情卡片，清晰呈现当前读数、时间与区间极值/采样次数。</em></p>

### 3. 全新「历史存储」管理中心（v3.5）
- **可视化分类占用**：设置 → 其他点击 **「历史存储」** 即可查看总占用、本机磁盘占比，以及 **空气质量历史 / 流量应用统计 / 流量站点与域名 / 流量提醒记录** 四项分类的环形图、体积与记录数，支持按分类勾选操作。
- **按时间范围清理**：提供 `7 天前 / 30 天前 / 90 天前 / 1 年前 / 全部数据` 五档范围，仅清理已勾选分类并立即执行 `VACUUM` 与 WAL 截断回收磁盘空间。
- **无损汇总压缩数据**：提供 `1 周前 / 1 个月前 / 3 个月前 / 半年前 / 1 年前` 五档范围；空气质量 5 分钟明细按 1 小时汇总（完整保留加权均值、最低/最高与采样数），流量 1 分钟应用统计合并为 1 小时，零散 CDN 站点按主域名按本地日合并（完整保留总流量），随后回收空间，并在界面附小字透明说明压缩原理。
- **最大存储上限分段滑块**：支持 `100 MB / 256 MB / 512 MB / 1 GB / 无限制`；超出上限时自动从最早的记录开始分批清理并压缩至上限的 85% 以下，降低上限且当前超限时弹窗确认防误删。

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/v35-history-storage.jpg" alt="Skylight v3.5 历史存储分类环形图与占用统计" width="100%" /><br />
      <sub><b>历史存储 · 分类占用与环形图（v3.5）</b> — 直观展示空气、应用流量、站点域名与提醒记录占比，支持按项勾选</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/v35-history-storage-compress.jpg" alt="Skylight v3.5 历史存储清理、压缩与上限滑块" width="100%" /><br />
      <sub><b>清理、压缩与存储上限（v3.5）</b> — 多档时间范围清理、无损汇总压缩（含原理小字说明）与上限滑块</sub>
    </td>
  </tr>
</table>

### 4. 更多 v3 体验与安全加固
- **自定义模块排列**：在设置 → 其他中支持拖拽重排 `空气 / 常醒 / 流量 / 额度` 标签顺序，并可按需隐藏不需要的模块（至少保留 1 项）。
- **全面安全与性能加固**：应用图标切换不再修改已签名 `.app` 包；SQLite 数据库启用 `SQLITE_OPEN_NOFOLLOW` 防符号链接与 `0700/0600` 权限保护；导出 CSV 防公式注入；Metal 刘海折射静态画面自适应降频；隐藏窗口后主动释放视图降低内存占用。

---

## 运行环境

- **macOS 13.0 (Ventura)** 及以上版本
- **Universal Binary 通用架构** — 原生支持 **Apple Silicon** 与 **Intel** Mac
- **macOS 26+**：自动启用系统官方 Liquid Glass 液态玻璃组件
- *（可选）***屏幕录制权限**：仅在开启刘海 *液态玻璃* 风格的实时边缘折射时需要授权
- *（可选）***辅助功能权限**：仅在开启 Caps Lock / 全局快捷键高级防误触时需要授权

## 安装与快速开始

### 方式一：直接下载预编译版本
从 [GitHub Releases](https://github.com/W-H-Chen/Skylight/releases/latest) 下载 `Skylight-v3.8-macOS-Universal.zip`。退出旧版，解压后将 `Skylight-v3.8.app` 拖入「应用程序」。可从 v3.5 直接升级。此包使用本地临时签名，未经 Apple 公证。发布页提供 SHA-256 校验值。

### 方式二：从源码本地构建

```bash
git clone https://github.com/W-H-Chen/Skylight.git
cd Skylight
chmod +x build.sh test.sh verify-build.sh

# 运行全套回归测试（零修改宿主系统状态）
./test.sh

# 构建 Universal 通用版（默认临时签名，已完整支持合盖不休眠与管道守护）
SKYLIGHT_REGISTER=0 ./build.sh

# 校验架构、签名与助手 SHA-256 摘要
./verify-build.sh

open "build/Skylight-v3.8.app"
```

> **关于签名与合盖助手**：
> - **默认临时签名（Ad-hoc）构建**：无需付费 Apple 开发者账号即可完整使用「合盖不休眠」，首次开启时经管理员确认安装加固受限助手 `/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset` 与单用户 `sudoers` 规则，并通过 `SkylightLid --guard` 提供崩溃/卡死/高温自动恢复；可在常醒页面随时一键移除授权。
> - **Apple 签名构建**：使用 `Apple Development`（配合 `SKYLIGHT_LOCAL_DEVELOPMENT=1`）或 `Developer ID Application` 签名时，自动切换为 macOS 原生 `SMAppService` 后台服务，审核批准后无需另装外部可执行文件。

## 隐私、安全与本地数据

- **AI 隐私**。联网订阅、后台查询和系统提醒默认关闭。Skylight 记住别名、随机账号编号与偏好，不直接读写登录凭据，不保存额度或任务历史，不向订阅工具发送任务文字。额外账号的登录由官方 Codex 工具在独立目录和钥匙串中管理。后台检测本机活动时只检查状态。系统通知可能保留别名和额度信息。隐藏标签不等于停用订阅，停止查询请关闭相应账号开关。
- **本地历史**。空气历史保存于 `~/Library/Application Support/Skylight/history.sqlite`，流量历史保存于 `~/Library/Application Support/Skylight/traffic.sqlite`（目录 `0700`、文件 `0600`、防符号链接打开），所有统计、热力图与压缩均在本机完成。
- **凭据安全**：IoTCloud MQTT 密码仅保存在运行态内存中，**不落盘**；离开连接设置页面自动清空密码草稿。
- **最小权限受限助手**：合盖助手仅接受 4 个固定动作（`status` / `disable` / `enable` / `displaysleepnow`），直接 `execve("/usr/bin/pmset", ...)` 无 Shell 注入面，每次调用前校验 root 属主、防符号链接与精确 SHA-256。

## 仓库结构

```text
Skylight/
├── Sources/
│   ├── DaikinAir/          # 主应用源码（空气、常醒、流量、额度、灵动刘海、历史存储 UI 与核心引擎）
│   └── Helper/             # SkylightLid 后台/管道守护进程与 skylight-pmset 受限助手 (C)
├── Resources/              # 应用图标、Info.plist 与 LaunchDaemon 配置模板
├── Tests/                  # Swift 回归测试、守护状态机测试与旧助手清理隔离测试
├── docs/screenshots/       # README 展示截图
├── build.sh                # Universal (arm64 + x86_64) 一键编译打包脚本
├── test.sh                 # 严格并发测试套件运行脚本
├── verify-build.sh         # 构建产物架构、签名与摘要校验脚本
└── CHANGELOG.md            # 完整中英文版本更新日志
```

## 更新日志

完整版本变更记录请查看 [CHANGELOG.md](CHANGELOG.md)。

<p align="center">
  <img src="docs/screenshots/about-changelog.jpg" alt="关于页面与本地更新日志弹窗" width="84%" />
</p>
<p align="center"><em>「关于」页面与内置本地「近期更新」弹窗，支持一键检查更新与直达 GitHub Release。</em></p>

## 相关链接与致谢

本项目在空气监测模块依赖并集成了以下开源固件、社区 MQTT 协议与 IoTCloud 平台提供的能力，特此致谢：

- **Phicomm-IO 固件与文档站**：[https://phicomm-io.github.io](https://phicomm-io.github.io)
- **IoTCloud Community MQTT**：[https://github.com/phicomm-io/iotcloud-community-mqtt](https://github.com/phicomm-io/iotcloud-community-mqtt)
- **IoTCloud 云平台登录**：[https://mqtt.fjrcn.cn/#/login](https://mqtt.fjrcn.cn/#/login)
