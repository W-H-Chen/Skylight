<div align="center">

<img src="Resources/AppIcon-night.png" alt="Skylight 应用图标" width="96" height="96" />

# Skylight

**集大金空气监测、合盖常醒与本机网络流量监控于一体的 macOS 原生液态玻璃灵动刘海与状态栏工具**

**简体中文** | [English](README_en.md)

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![架构](https://img.shields.io/badge/架构-Apple%20Silicon%20%26%20Intel-blue)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![版本](https://img.shields.io/github/v/release/W-H-Chen/daikin-air-notch?color=orange)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![更新日志](https://img.shields.io/badge/更新日志-v3.4.3-green)](CHANGELOG.md)

</div>

---

**Skylight** 是一款使用 Swift 原生开发的 macOS 空气质量监测工具，专为 **大金空气检测仪 / 空气传感器**（如 `BRY88AB151K` / BRY88 系列等支持局域网与 IoTCloud 固件的设备）打造。应用深度融入 macOS 原生 **液态玻璃（Liquid Glass）** 设计语言，将实时室内空气数据优雅呈现在 **顶部状态栏**、**MacBook 灵动刘海** 与 **独立大窗口看板** 中，并支持全周期本地历史曲线归档。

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

## 界面预览

### 1. 状态栏与悬停历史浮窗

<p align="center">
  <img src="docs/screenshots/menubar-popover-trend.jpg" alt="状态栏实时读数与侧边悬停历史趋势窗" width="88%" />
</p>
<p align="center"><em>状态栏常驻读数 + 紧凑弹窗：鼠标悬停任意指标卡片，即可根据屏幕空间自动向侧边弹出 24h / 7天 / 30天 / 6个月 / 全部 历史走势与最低/平均/最高极值统计。</em></p>

### 2. 灵动刘海空气面板（Dynamic Notch）

鼠标悬停在 MacBook 顶部刘海区域，即可平滑展开实时空气质量读数。提供 **纯黑**、**渐变** 与 **光学液态玻璃** 三种外观风格（液态玻璃风格支持实时屏幕边缘折射，并可自由调节背景压暗、高斯模糊与顶部黑晕）。

| 风格 1 · 纯黑 | 风格 2 · 渐变 | 风格 3 · 光学液态玻璃 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/notch-pure-black.jpg" alt="刘海空气面板 - 纯黑风格" width="100%" /> | <img src="docs/screenshots/notch-gradient.jpg" alt="刘海空气面板 - 渐变风格" width="100%" /> | <img src="docs/screenshots/notch-liquid-glass.jpg" alt="刘海空气面板 - 光学液态玻璃风格" width="100%" /> |

### 3. 独立大窗口看板

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/dashboard-window.png" alt="Skylight 独立窗口空气数据看板（浅色模式）" width="100%" /><br />
      <sub><b>全指标总览（浅色模式）</b> — 实时展示 PM2.5、PM10、CO₂、温度、湿度、TVOC 与舒适度分级色带及趋势曲线</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/dashboard-window-detail.png" alt="Skylight 独立窗口单指标详情弹窗（深色模式）" width="100%" /><br />
      <sub><b>单指标交互详情（深色模式）</b> — 点击任意卡片展开大图历史走势与最低 / 平均 / 最高 / 采样数统计</sub>
    </td>
  </tr>
</table>

---

## 核心功能

- **状态栏实时读数与悬停历史浮窗**
  - 状态栏支持自定义常驻指标（**温度 / 湿度**、**CO₂**、**TVOC**、**PM2.5 / PM10**）。
  - 状态栏小窗口提供 **正常 / 高斯模糊 / 液态玻璃** 三种背景材质自由切换。
  - 弹窗内悬停任意卡片即可在侧边弹出实时趋势图与极值统计。
- **光学液态玻璃灵动刘海**
  - 专为带刘海的 MacBook 内建显示屏优化，鼠标悬停刘海即可优雅展开六项空气读数。
  - 支持 **纯黑 / 渐变 / 液态玻璃** 三种风格与投影开关；液态玻璃模式支持实时背景折射及 **背景压暗 / 高斯模糊 / 顶部黑晕** 三项精细调节。
- **独立大窗口看板与本地全周期历史记录**
  - 基于本地 SQLite 数据库（启用 WAL 模式与内存查询缓存）自动归档全部采样数据，支持从旧版 `Daikin Air` 数据平滑迁移。
  - 支持 **24h / 7天 / 30天 / 6个月 / 全部** 五档时间跨度的面积渐变走势图与单指标大图交互查看。
- **双通道多源连接（局域网 + IoTCloud MQTT）**
  - 支持同时管理 **多个局域网传感器地址** 与 **多个 IoTCloud MQTT 账号**（内置 `中国节点 · mqtt.fjrcn.cn` 与 `美国节点 · mqtt.fjrcn.com`），自动发现账号下所有大金设备。
  - 支持 **自动优选在线数据源**，也可手动指定单个局域网或云端数据源。
- **原生 macOS 细节与个性化定制**
  - 全面适配 macOS 26+ 原生液态玻璃控件（胶囊分段选择器、液态玻璃菜单、渐进模糊滚动边缘）。
  - 支持独立窗口 **主题切换**（`跟随系统` / `浅色` / `深色`）、**菜单栏图标** 与 **程序坞（Dock）图标** 开关、四款 **应用图标** 切换、以及原生 **开机自启**（`SMAppService`）。
  - **实时中英文切换**：设置中一键切换 `中文` / `English`，全应用界面即时生效，无需重启。

---

## 更多界面展示

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/settings-appearance-dark.png" alt="深色模式下的外观设置" width="100%" /><br />
      <sub><b>外观设置（深色模式）</b> — 主题切换、状态栏样式、程序坞图标、应用图标选择及刘海液态玻璃参数调节</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/settings-connection.png" alt="独立窗口连接设置" width="100%" /><br />
      <sub><b>多源连接设置</b> — 实时连接状态徽章、数据源切换，支持多个局域网地址与 IoTCloud MQTT 账号管理</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/popover-connection.png" alt="状态栏弹窗连接设置" width="75%" /><br />
      <sub><b>状态栏紧凑连接配置</b> — 直接在状态栏弹窗内快捷添加局域网或 IoTCloud 节点</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/popover-other-glass.png" alt="液态玻璃状态栏弹窗与其他设置" width="85%" /><br />
      <sub><b>液态玻璃弹窗与通用设置</b> — 实时中英文切换、开机自启与灵活采样间隔（5s ～ 自定义周期）</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/about-changelog.jpg" alt="关于页面与本地更新日志弹窗" width="88%" />
</p>
<p align="center"><em>「关于」页面与内置本地「近期更新」弹窗，支持一键检查更新与直达 GitHub Release。</em></p>

---

## 运行环境

- **macOS 13.0 (Ventura)** 及以上版本
- **Universal Binary 通用架构** — 原生支持 **Apple Silicon** 与 **Intel** Mac（2020 年及以后机型）
- **macOS 26+**：自动启用系统官方 Liquid Glass 液态玻璃组件
- *（可选）***屏幕录制权限**：仅在开启刘海 *液态玻璃* 风格的实时边缘折射时需要授权

## 安装与快速开始

### 方式一：直接下载预编译版本
前往 [GitHub Releases](https://github.com/W-H-Chen/daikin-air-notch/releases) 下载最新版本，将 `Skylight.app` 拖入「应用程序（`/Applications`）」即可运行。

### 方式二：从源码本地构建

```bash
git clone https://github.com/W-H-Chen/daikin-air-notch.git
cd daikin-air-notch
chmod +x build.sh
./build.sh
open "build/Skylight-v3.4.3.app"
```

默认构建为临时签名，支持普通常醒与合盖关闭。启用特权助手需要有效签名。仅在本机开发时同时设置 `SKYLIGHT_LOCAL_DEVELOPMENT=1` 与 `SKYLIGHT_SIGN_ID="Apple Development:"`，验证时保留同一构建模式。面向分发时取消开发模式，指定 Developer ID Application 并单独完成公证。将签名应用放到稳定的「应用程序」目录后再申请授权。请先退出旧版并确认已恢复睡眠。系统设置中的后台项目需管理员批准。移除授权会注销服务，内嵌助手随应用保留，不会另装常驻可执行文件。

常醒新增「观看视频时暂停空闲计时」，电源、电池可分别设置。默认开启。识别到播放器的防熄屏请求时暂停应用调暗和定时锁屏，请求结束后重新计时。后台播放也可能延后锁屏，部分播放器无法识别。

## 隐私与本地数据

- **合盖助手**开发签名版与正式签名版改用 macOS 后台服务。管理员批准后无需按日续期，授权可移除。临时签名版不能启用合盖助手，普通常醒仍可用。 更新授权会先清理旧助手和旧规则，可能单独要求管理员确认。清理失败时不会启用新服务。双方校验签名，仅当前控制台用户的 Skylight 可申请合盖控制。
- 可提前选择「合盖关闭常醒，恢复系统默认睡眠」。本次选择跨供电切换，暂停其他定时和合盖防睡眠，保留电池与电源偏好。取消、手动结束或合盖后恢复原配置。
- **本地验证**可运行 `./test.sh`，它使用模拟电源状态、模拟采集器和临时数据库。构建后运行 `./verify-build.sh`，检查解压后的版本、双架构、签名和助手摘要。

- **历史数据库**：空气数据保存在 `~/Library/Application Support/Skylight/history.sqlite`，网络流量数据保存在 `~/Library/Application Support/Skylight/traffic.sqlite`，全部数据均在本机计算，不包含任何第三方统计或追踪代码。
- **账号安全**：IoTCloud MQTT 密码仅保存在本次运行的内存中，**不会写入本地磁盘**。

## 更新日志

完整版本变更记录请查看 [CHANGELOG.md](CHANGELOG.md)。

## 相关链接与致谢

本项目依赖并集成了以下开源固件、社区 MQTT 协议与 IoTCloud 平台提供的能力，特此致谢：

- **Phicomm-IO 固件与文档站**：[https://phicomm-io.github.io](https://phicomm-io.github.io)
- **IoTCloud Community MQTT**：[https://github.com/phicomm-io/iotcloud-community-mqtt](https://github.com/phicomm-io/iotcloud-community-mqtt)
- **IoTCloud 云平台登录**：[https://mqtt.fjrcn.cn/#/login](https://mqtt.fjrcn.cn/#/login)

---

## v2 大版本全新功能与界面预览（v2.1 ～ v2.6）

从 **v2** 大版本开始，Skylight 升级为集 **「空气」·「常醒」·「流量」** 三大原生模块于一体的 macOS 状态栏与灵动刘海工具，且三大模块各自配备独立的液态玻璃主开关卡片（关闭即彻底停止对应后台轮询或采集，零额外开销）：

- **全新「常醒」防休眠模块**：
  - 支持 **合盖不休眠**（签名版的 `SkylightLid` 服务）、**保持不熄屏、不锁屏**、以及 **空闲时调暗内建屏背光**（`0%～100%` 亮度调节与自定义空闲时间，仅调整 MacBook 内建屏）。保持亮屏时暂停空闲调暗和应用定时锁屏。
  - 锁屏模式按实际空闲时间请求锁定，可选择秒、分、时，最长 24 小时。非默认模式在常醒期间尝试暂缓普通自动锁屏，保持亮屏模式还暂停空闲调暗。退出常醒后释放临时请求，不修改系统锁定偏好。手动锁屏及强制策略仍优先，系统可能提前锁定。
  - 支持 **定时关闭**（`15m` ～ `8h` / 自定义或本次合盖关闭。到点释放 Skylight 的请求，由系统决定是否休眠）、**开盖自动锁屏**、**Caps Lock / 自定义全局快捷键**（内置密码框防全大写与中英文输入法防误关保护）、**零子进程手机热点保活**，以及菜单栏红 / 绿常醒图标与灵动刘海左上角免焦点快捷开关。
- **全新「流量」网络监控模块（零权限免关 SIP 开箱即用）**：
  - **总览**：本月总流量、月度配额剩余进度与月底预测、近 7 天日均与趋势曲线、本月 Top 应用排行与点击下钻。
  - **分析**：支持 `应用` / `网站与服务` 双维度切换、`10 分钟` ～ `本月` 任意时段、`曲线` / `7×24 热力图`、按网络筛选（Wi-Fi / 有线 / 个人热点）、单应用详情与远端主机展开、以及 **CSV / JSON 一键导出**。
  - **实时**：`60s` / `5m` / `15m` 滚动速率曲线、局域网（不计入）速率分离、活跃进程点击筛选；自动识别本地代理端口与 Fake-IP TUN 网段并排除代理/VPN 重复计费。
  - **规则与配额**：月 / 周 / 日全局上限、按网络月上限、单 App 配额、自定义预警阈值与**异常上传速率告警**；代码层预留 `TrafficControlEngine` 解耦协议接口，状态栏新增「实时网速」模式、灵动刘海新增实时网速微胶囊。
- **独立窗口全局交互升级**：
  - 顶部导航升级为四段式居中布局（`空气` ｜ `常醒` ｜ `流量` ｜ `设置`），右上角精简为左右边距对称的圆形纯图标退出按钮，并全局启用顶底硬件渐进模糊遮罩。

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/v2-popover-air.jpg" alt="v2 状态栏小窗口 · 空气页与独立主开关" width="88%" /><br />
      <sub><b>状态栏小窗口 · 空气页（v2）</b> — 四段式顶部切换、空气独立主开关卡片与六项实时指标</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/v2-popover-awake.jpg" alt="v2 状态栏小窗口 · 常醒页" width="88%" /><br />
      <sub><b>状态栏小窗口 · 常醒页（v2）</b> — 定时关闭、合盖不休眠、空闲调暗内建屏背光与可展开高级设置</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/v2-window-traffic.jpg" alt="v2 独立大窗口 · 流量总览页" width="92%" />
</p>
<p align="center"><em>独立大窗口 · 流量总览页（v2） — 居中四段导航、右上角对称电源图标、流量主开关卡片、月度统计、近 7 天趋势、本月 Top 应用与顶底渐进模糊遮罩。</em></p>
