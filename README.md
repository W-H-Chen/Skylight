<div align="center">

<img src="Resources/AppIcon-night.png" alt="Skylight 应用图标" width="96" height="96" />

# Skylight

**安全合盖不休眠 · 大金空气监测（局域网 / IoTCloud）· 零权限网络流量监控 · 光学液态玻璃灵动刘海**

**简体中文** | [English](README_en.md)

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![架构](https://img.shields.io/badge/架构-Apple%20Silicon%20%26%20Intel-blue)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![版本](https://img.shields.io/github/v/release/W-H-Chen/daikin-air-notch?color=orange)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![更新日志](https://img.shields.io/badge/更新日志-v3.5-green)](CHANGELOG.md)

</div>

---

**Skylight** 是一款使用 Swift 原生开发的 macOS 全能状态栏与灵动刘海工具，围绕 **「让 Mac 安全可控地持续工作」**、**「室内空气质量监测」** 与 **「本机网络流量透明掌控」** 三大核心场景打造。三大模块均可独立开关，关闭即彻底停用后台轮询与采集，零多余开销：

| 核心模块 | 解决什么问题 / 核心亮点 |
| :--- | :--- |
| **常醒与安全合盖不休眠** | 让 MacBook 合盖继续跑编译、下载或本地服务；**无需付费开发者账号**即可启用受限合盖助手，配备 **主程序崩溃 / 120s 卡死 / 高温自动恢复休眠守护**、电源/电池双套独立策略、**观看视频自动暂停空闲计时**、开盖锁屏控制与平滑预览调暗。 |
| **大金空气传感器（LAN + IoTCloud）** | 专为大金空气检测仪（如 `BRY88AB151K` / BRY88 系列等）打造，支持 **多局域网直连 + 多账号 IoTCloud MQTT 云端**（中国 / 美国节点）自动优选在线源，实时监测 PM2.5 / PM10 / CO₂ / 温度 / 湿度 / TVOC 并永久归档本地趋势曲线。 |
| **零权限网络流量监控** | 无需关闭 SIP 或安装内核扩展，秒级按 **应用 / 网络 / 站点域名** 统计流量、自动识别代理去重、实时网速曲线、7×24 热力图、月度配额与异常上传告警，支持 **CSV / JSON 导出**。 |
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

### 1. 安全可控的「常醒」与合盖不休眠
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
  - 支持 **Caps Lock / 自定义全局快捷键**（内置密码框 Secure Input 防全大写与中英文输入法防误关）、零子进程手机热点保活，以及灵动刘海左上角免焦点快捷开关。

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

### 4. 光学液态玻璃灵动刘海 & 原生 macOS 细节
- **灵动刘海（Dynamic Notch）**：鼠标悬停 MacBook 刘海即展开空气质量读数、常醒一键开关与实时网速；提供 **纯黑 / 渐变 / 光学液态玻璃** 三种风格，液态玻璃模式基于 Metal 实时折射边缘画面，支持调节 **背景压暗 / 高斯模糊 / 顶部黑晕** 并在静态画面下自动降频省电。
- **高度个性化**：支持独立窗口与弹窗主题切换、**自定义模块排序与显示/隐藏**（拖拽调整 `空气 / 常醒 / 流量` 标签顺序）、四款应用图标切换、菜单栏/Dock 图标独立开关、原生开机自启（`SMAppService`）以及 **实时中英文切换**。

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

## v3 系列重大更新与界面预览（v3.0 ～ v3.5）

从 **v3.0** 到最新的 **v3.5**，Skylight 围绕 **合盖安全可靠性**、**视觉可读性** 与 **长期历史存储管理** 进行了全面重构与打磨：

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
- **自定义模块排列**：在设置 → 其他中支持拖拽重排 `空气 / 常醒 / 流量` 标签顺序，并可按需隐藏不需要的模块（至少保留 1 项）。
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
前往 [GitHub Releases](https://github.com/W-H-Chen/daikin-air-notch/releases) 下载最新 Universal 通用版，解压后将 `Skylight.app` 拖入「应用程序（`/Applications`）」即可运行。

### 方式二：从源码本地构建

```bash
git clone https://github.com/W-H-Chen/daikin-air-notch.git
cd daikin-air-notch
chmod +x build.sh test.sh verify-build.sh

# 运行全套回归测试（零修改宿主系统状态）
./test.sh

# 构建 Universal 通用版（默认临时签名，已完整支持合盖不休眠与管道守护）
SKYLIGHT_REGISTER=0 ./build.sh

# 校验架构、签名与助手 SHA-256 摘要
./verify-build.sh

open "build/Skylight-v3.5.app"
```

> **关于签名与合盖助手**：
> - **默认临时签名（Ad-hoc）构建**：无需付费 Apple 开发者账号即可完整使用「合盖不休眠」，首次开启时经管理员确认安装加固受限助手 `/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset` 与单用户 `sudoers` 规则，并通过 `SkylightLid --guard` 提供崩溃/卡死/高温自动恢复；可在常醒页面随时一键移除授权。
> - **Apple 签名构建**：使用 `Apple Development`（配合 `SKYLIGHT_LOCAL_DEVELOPMENT=1`）或 `Developer ID Application` 签名时，自动切换为 macOS 原生 `SMAppService` 后台服务，审核批准后无需另装外部可执行文件。

## 隐私、安全与本地数据

- **100% 本地运行，零遥测**：空气历史保存于 `~/Library/Application Support/Skylight/history.sqlite`，流量历史保存于 `~/Library/Application Support/Skylight/traffic.sqlite`（目录 `0700`、文件 `0600`、防符号链接打开），所有统计、热力图与压缩均在本机完成。
- **凭据安全**：IoTCloud MQTT 密码仅保存在运行态内存中，**不落盘**；离开连接设置页面自动清空密码草稿。
- **最小权限受限助手**：合盖助手仅接受 4 个固定动作（`status` / `disable` / `enable` / `displaysleepnow`），直接 `execve("/usr/bin/pmset", ...)` 无 Shell 注入面，每次调用前校验 root 属主、防符号链接与精确 SHA-256。

## 仓库结构

```text
daikin-air-notch/
├── Sources/
│   ├── DaikinAir/          # 主应用源码（空气、常醒、流量、灵动刘海、历史存储 UI 与核心引擎）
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
