<div align="center">

# <img src="docs/demos/skylight.png" width="44" height="44" align="absmiddle" alt="Skylight 图标" /> Skylight

**抬眼看 AI 任务的实时进度，点一下回到对应对话。**

**简体中文** · [English](README_en.md)　｜　[下载 Mac 通用版](https://github.com/W-H-Chen/Skylight/releases/latest) · [更新日志](CHANGELOG.md)

macOS 13+ · Apple Silicon & Intel · [v4.0](https://github.com/W-H-Chen/Skylight/releases/tag/v4.0)

</div>

Skylight 是一款用 Swift 开发的原生 macOS 菜单栏工具。你可以随时查看 AI 任务进度，让 Mac 在长时间运行任务时保持唤醒，接入大金传感器监测室内空气质量，也能查看网络流量。四项功能可按需启用。

| 核心功能 | 你可以做什么 |
| --- | --- |
| **AI 实时进度** | 在灵动刘海或水晶悬浮球里查看任务，点一下回到对应对话。支持多账号额度对比，配备灵动岛的 Mac 还能显示实时活动摘要。 |
| **Mac 常醒** | 为编译或下载设置常醒倒计时，也可以让 MacBook 合盖后继续运行。 |
| **大金空气监测** | 通过局域网或 IoTCloud 查看六项空气指标，留意异常读数，回看历史走势。 |
| **流量监控** | 查看实时上下行速度，找出正在占用带宽的应用。 |

## AI 实时进度

<div align="center">

<img src="docs/demos/zh-tasks.gif" width="720" alt="展开 MacBook 刘海，查看并行的 Codex 任务，点按第一条任务打开对应对话" />

<sub>取自 Skylight 新手引导，使用示例数据。任务标题和进度原文默认隐藏。</sub>

</div>

### 哪个任务还在跑，哪个已经完成？

一边写代码，一边等 Codex 检查构建结果。把指针移到 MacBook 刘海上，就能看到哪条对话有了新进展。**点一下任务，Codex 就会打开那条对话**，不用再去侧栏里找。

- **正在运行**　看已用时间和最新进度。持续模式用 ∞ 标记，休眠中的任务会显示还要等多久。
- **已完成，未查看**　任务会留在列表里，显示多久前完成。Codex 同步已读状态后，它就会消失。
- **多个任务**　一次最多显示三条，向下滚动查看更多。双指横滑可以切到空气页。

在「额度 → 本机 Codex 活动」打开「读取任务状态」，不用先添加额度账号。想看到动图里的文字，再打开「显示任务标题和进度原文」。共享屏幕时，其他人也可能看到这些文字。

### 水晶悬浮球，把任务放在手边

在「设置 → 外观 → 刘海」打开「水晶悬浮球」。按住小球，把它拖到任意一块屏幕上，Skylight 会记住它的位置。**点一下就能查看任务，再点一下收起**。想看看室内空气，双指横滑就能切页。

<p align="center"><img src="docs/demos/zh-orb.gif" width="580" alt="拖动水晶悬浮球，点按展开面板，从空气页切到 AI 任务列表" /></p>

打开「AI 运行时旋转标志」，本机 Codex 执行任务时，球里的标志就会转动。所有任务都休眠或结束后，标志随之停下。需要暂时收起小球时，右键或双指点按，可以隐藏到明天。

### 灵动岛与无刘海屏幕

| MacBook Pro 灵动岛 | 外接屏或 Mac mini 的顶部把手 |
| :---: | :---: |
| <img src="docs/demos/zh-island.gif" width="410" alt="灵动岛展开后显示任务数、剩余额度和空气提醒" /> | <img src="docs/demos/zh-handle.gif" width="410" alt="指针停在屏幕顶部正中，面板展开后滚动查看任务" /> |
| 配备灵动岛的机型可通过系统实时活动查看任务数、额度和提醒。需要 macOS 27.3 或更高版本。 | 在无刘海屏幕上，把指针贴住屏幕上边缘正中约半秒，面板就会展开。移开即收起。 |

在「设置 → 外观 → 刘海」里可以分别开启这些功能。刘海、悬浮球和顶部把手默认先显示 AI，也可选「空气」或「跟随任务」。

### 顺手看一眼，还剩多少额度

在「额度」里添加多个 Codex 账号，对照 5 小时和每周剩余额度、重置时间及可用重置卡。可以把最关心的账号放进菜单栏，也可以开启余量不足或消耗过快提醒。具体项目以服务返回的信息为准。

<details>
<summary>查看账号面板和刷新设置</summary>

<p align="center"><img src="docs/screenshots/v382-zh-quotas.png" width="640" alt="Codex 账号的剩余额度、重置时间和刷新设置" /></p>

- 用浏览器或设备代码添加账号，再按用途改名、分组或贴标签。额外登录由官方 Codex 工具独立管理，保留本机当前登录。
- 每个账号都有自己的更新时间和刷新频率。新账号默认只在查看时更新。选择「自适应」后，本机账号在执行任务时会更频繁地查询额度，其他账号仍按各自的用量变化调整。
- 也能查看 Antigravity CLI（`agy`）当前登录账号的额度。Skylight 只展示重置卡，不会替你使用。

</details>

## 让 Mac 保持唤醒，合盖也能继续运行

构建还剩二十分钟？在「常醒」里选半小时，点「开启」。倒计时结束后，Mac 恢复原来的睡眠设置。接电和用电池时可以分别设置。

<p align="center"><img src="docs/demos/zh-awake.gif" width="580" alt="从空气拖动玻璃滑块到常醒，点击开启，半小时倒计时开始" /></p>

**普通常醒**防止 Mac 因闲置而休眠。要合上 MacBook 继续跑任务，请另开「合盖不休眠」。首次开启需要管理员授权安装受限助手，可在常醒页移除授权。合盖运行时请保持通风，装包前先结束常醒。

## 用大金传感器看室内空气变化

如果你的大金空气传感器装有兼容的 Phicomm-IO 固件，可以在「设置 → 连接」里选择局域网直连或 IoTCloud。

**在刘海看当前空气质量**　展开刘海，双指横滑到「空气」页，就能同时看到 PM2.5、PM10、CO₂、温度、湿度和 TVOC。读数超出设定范围时，对应的数字会泛起淡黄色呼吸光。

<p align="center"><img src="docs/demos/zh-co2.gif" width="640" alt="从刘海的六项空气读数推近到 CO₂，1280 ppm 居中后泛起淡黄色呼吸光，随后回到全景" /></p>

**在菜单栏看历史走势**　点一张读数卡片，沿曲线移动指针，就能查到某个时刻的数值。可以从最近 24 小时切到 7 天、30 天、6 个月或全部记录。想对照六项走势，点菜单栏小窗右上角的四格按钮，打开独立窗口。

<p align="center"><img src="docs/demos/zh-air.gif" width="640" alt="点按 PM2.5 卡片，在左侧展开 24 小时曲线，沿曲线移动指针查看某一时刻的读数" /></p>

## 流量监控

在「流量」里看实时上传和下载速度。网速突然变慢时，往下滚到「活跃应用」，看看哪些应用正在用网。

<p align="center"><img src="docs/demos/zh-traffic.png" width="580" alt="菜单栏流量监控面板显示 Wi-Fi 实时下载、上传速度和网速曲线" /></p>

## 只留你常用的标签页

如果平时只看 AI 任务、让 Mac 保持唤醒，可以只留「额度」和「常醒」，把「额度」排在第一位。

<p align="center"><img src="docs/demos/zh-tabs.png" width="520" alt="顶部标签页设置中，额度排在常醒之前，空气和流量已隐藏。每行右侧有排序把手和显示开关。" /></p>

在新手引导的最后一步选择要显示的标签页。之后随时可以打开 **设置 → 其他 → 顶部标签页**，用右侧开关隐藏或重新显示标签页，按住双横线（＝）上下拖动来排序。至少保留一个标签页，点「恢复默认」可还原布局。

隐藏标签页只会收起入口，已有的监测和后台刷新仍按原设置运行。要停用某项功能，请在对应页面关闭它。

<details>
<summary>更多实拍和窗口截图（部分来自早期版本）</summary>

<p align="center">
  <img src="docs/screenshots/photo-notch-liquid-glass.jpg" width="68%" alt="MacBook 刘海上展开的空气面板实拍" />
  <img src="docs/screenshots/photo-menubar-popover.jpg" width="27%" alt="菜单栏小窗和传感器曲线实拍" />
</p>
<p align="center">
  <img src="docs/screenshots/v35-awake-expanded.jpg" width="48%" alt="常醒独立窗口中的计时与合盖设置" />
  <img src="docs/screenshots/v35-frosted-chart.jpg" width="48%" alt="空气历史曲线和悬停读数" />
</p>

</details>

## 安装与上手

支持 **macOS 13 及以上**，兼容 Apple Silicon 和 Intel。

1. 从 [GitHub Releases](https://github.com/W-H-Chen/Skylight/releases/latest) 获取 Universal 压缩包，可用发布页列出的 SHA-256 核对压缩包。v4.0 使用临时签名，未经 Apple 公证。
2. 退出旧版，解压后将 Skylight 拖到「应用程序」并打开。
3. 首次启动可跟着引导试用各项功能。之后可从「设置 → 关于 → 新手引导」重看。

<details>
<summary>数据与权限</summary>

- 任务状态取自本机 Codex 记录，显示进度和已读状态的时间取决于 Codex 何时更新。Skylight 不另存对话副本，也不会把任务文字发送给额度查询工具。
- 联网查询额度、后台刷新和系统通知默认关闭。要停止查询某个账号，请关闭该账号的开关。仅隐藏标签页仍会保留原有刷新设置。
- 空气和流量历史保存在本机。IoTCloud 的 MQTT 密码只保留在运行内存中。
- 刘海液态玻璃的实时边缘折射需要屏幕录制权限。Caps Lock 和全局快捷键的高级防误触功能需要辅助功能权限。

</details>

<details>
<summary>从源码构建</summary>

完整构建包含实时活动扩展，需要 macOS 27.3 或更高版本的 SDK。

```bash
git clone https://github.com/W-H-Chen/Skylight.git
cd Skylight
bash test.sh
SKYLIGHT_REGISTER=0 bash build.sh
bash verify-build.sh
```

</details>

感谢 [Phicomm-IO](https://phicomm-io.github.io)、[IoTCloud Community MQTT](https://github.com/phicomm-io/iotcloud-community-mqtt) 和 [IoTCloud](https://mqtt.fjrcn.cn/#/login) 为传感器接入提供支持。
