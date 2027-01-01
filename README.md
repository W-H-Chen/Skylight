<div align="center">

# <img src="docs/demos/skylight.png" width="44" height="44" align="absmiddle" alt="Skylight 图标" /> Skylight

**Mac 上的多功能菜单栏工具，四项功能可独立开启**

**AI 任务与订阅额度**　·　**定时常醒与合盖运行**　·　**网络流量统计**　·　**大金空气监测**

[**下载 Mac 完整版（通用 ZIP）**](https://github.com/W-H-Chen/Skylight/releases/download/air-2026.12.31/Skylight-v4.0-macOS-Universal.zip)　·　macOS 13+　·　Apple Silicon 与 Intel

**简体中文** · [English](README_en.md)　｜　[发布说明与校验值](https://github.com/W-H-Chen/Skylight/releases/latest) · [Mac 更新日志](CHANGELOG.md)

</div>

> **Skylight · 空气（Skylight Air）｜安卓与鸿蒙专版**
>
> 这款手机和平板应用**仅提供 Mac 版中的大金（Daikin）空气传感器监测功能**。可查看六项实时读数和历史趋势，也可把读数放到桌面小组件上，无需 Mac 保持开机。
>
> [**下载 Android APK**](https://github.com/W-H-Chen/Skylight/releases/download/air-2026.12.31/Skylight-Air-v1.0.1-Android.apk)　·　[**下载鸿蒙 HarmonyOS HAP**](https://github.com/W-H-Chen/Skylight/releases/download/air-2026.12.31/Skylight-Air-v1.2.4-HarmonyOS-unsigned.hap)（需[自行签名](https://github.com/W-H-Chen/Skylight/blob/mobile/Skylight-HarmonyOS/docs/DEVICE.md)）　·　[移动端源码与预览](https://github.com/W-H-Chen/Skylight/tree/mobile)

## Skylight for Mac

[正式版 v4.0](https://github.com/W-H-Chen/Skylight/releases/tag/v4.0) · 源码 v4.1.1

Skylight 是用 Swift 编写的原生 macOS 应用。你可以从菜单栏、灵动刘海或水晶悬浮球打开面板，在四项功能之间切换。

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

在「额度 → AI 活动」打开「读取任务状态」，不用先添加额度账号。想看到动图里的文字，再打开「显示任务标题和进度原文」。共享屏幕时，其他人也可能看到这些文字。

### 水晶悬浮球，把任务放在手边

在「设置 → 活动 → 灵动显示」打开「水晶悬浮球」。按住小球，把它拖到任意一块屏幕上，Skylight 会记住它的位置。**点一下就能查看任务，再点一下收起**。想看看室内空气，双指横滑就能切页。

<p align="center"><img src="docs/demos/zh-orb.gif" width="580" alt="拖动水晶悬浮球，点按展开面板，从空气页切到 AI 任务列表" /></p>

打开「AI 运行时旋转标志」，本机 Codex 执行任务时，球里的标志就会转动。所有任务都休眠或结束后，标志随之停下。需要暂时收起小球时，右键或双指点按，可以隐藏到明天。

### 灵动岛与无刘海屏幕

| MacBook Pro 灵动岛 | 外接屏或 Mac mini 的顶部把手 |
| :---: | :---: |
| <img src="docs/demos/zh-island.gif" width="410" alt="灵动岛展开后显示任务数、剩余额度和空气提醒" /> | <img src="docs/demos/zh-handle.gif" width="410" alt="指针停在屏幕顶部正中，面板展开后滚动查看任务" /> |
| 配备灵动岛的机型可通过系统实时活动查看任务数、额度和提醒。需要 macOS 27.3 或更高版本。 | 在无刘海屏幕上，把指针贴住屏幕上边缘正中约半秒，面板就会展开。移开即收起。 |

在「设置 → 活动 → 灵动显示」里可以分别开启这些功能。刘海、悬浮球和顶部把手默认先显示 AI，也可选「空气」或「跟随任务」。

### 顺手看一眼，还剩多少额度

「额度」默认先显示 **AI 活动**。点右上角「管理」，拖动双横线调整板块顺序，点减号隐藏暂时用不到的板块，之后可以再加回来。

点「账号」添加 Codex 账号，或查看 Antigravity CLI 当前账号。向下滚动就能对照各账号的 5 小时和每周剩余额度、重置时间及可用重置卡。

<p align="center"><img src="docs/demos/zh-quota.gif" width="640" alt="从流量切到额度，向下滚动对比两个示例账号的余量与重置时间" /></p>

**状态栏和灵动显示可以各选一种布局。** 例如，在「额度 → 管理」选择「点图标切换」，小窗里一次只看一个服务。再到「设置 → 活动 → 灵动显示」打开 AI 额度页，选「全部展示」并开启紧凑显示，就能在刘海、顶部把手或水晶悬浮球里每行对照两个账号。

<details>
<summary>查看紧凑布局与刷新设置</summary>

<p align="center"><img src="docs/demos/zh-notch-compact.png" width="514" alt="紧凑显示下，Codex 和 Antigravity 并排展示各自的额度环和剩余百分比" /></p>

- 用浏览器或设备代码添加账号，再按用途改名、分组或贴标签。额外登录由官方 Codex 工具独立管理，保留本机当前登录。
- 每个账号都有自己的更新时间和刷新频率。新账号默认只在查看时更新。选择「自适应」后，本机账号在执行任务时会更频繁地查询额度，其他账号仍按各自的用量变化调整。
- 可以把一个账号的余量放进菜单栏，开启低余量或消耗过快提醒。Skylight 只展示重置卡，不会替你使用。

</details>

## 让 Mac 保持唤醒，合盖也能继续运行

构建还剩二十分钟？在「常醒」里选半小时，点「开启」。倒计时结束后，Mac 恢复原来的睡眠设置。接电和用电池时可以分别设置。

<p align="center"><img src="docs/demos/zh-awake.gif" width="580" alt="从空气拖动玻璃滑块到常醒，点击开启，半小时倒计时开始" /></p>

**普通常醒**防止 Mac 因闲置而休眠。要合上 MacBook 继续跑任务，请另开「合盖不休眠」。首次开启需要管理员授权安装受限助手，可在常醒页移除授权。合盖运行时请保持通风，装包前先结束常醒。

在「常醒 → 高级设置」调整仅外屏模式、键盘背光和视频计时。识别到视频播放时，默认暂停空闲计时。将指针停在 ⓘ 上，可以了解每个开关的作用，以及哪些应用正在阻止 Mac 休眠。

## 用大金传感器看室内空气变化

如果你的大金空气传感器装有兼容的 Phicomm-IO 固件，可以在「设置 → 活动 → 连接」里选择局域网直连或 IoTCloud。

还没连接设备时，点「空气」页的连接提示即可前往设置。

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

默认顺序为「额度、常醒、空气、流量」，四个标签全部显示。首次打开菜单栏时，Skylight 会提示你调整标签。之后在 **设置 → 其他 → 顶部标签页**，用开关控制显示，拖动双横线调整顺序。至少保留一个标签页。

隐藏标签页只会收起入口，已有的监测和后台刷新仍按原设置运行。要停用某项功能，请在对应页面关闭它。

## 备份与恢复

换 Mac 时，可以只带走常用设置，也可以保留空气曲线和流量历史。在 **设置 → 其他 → 备份与恢复** 勾选项目，底部会显示已选历史的大小。导入时可重新选择，只有勾选的配置会被替换，已有的历史记录优先保留。

<details>
<summary>查看备份分类和示例</summary>

<p align="center"><img src="docs/demos/zh-backup.png" width="476" alt="选择三类配置、空气历史和应用流量，底部显示已选历史共 6.0 MB" /></p>

历史默认不勾选。空气、应用流量、站点与域名、流量提醒可以分别导出。文件未加密，可能包含设备标识、应用名称和访问过的域名，请妥善保管。登录凭据、对话内容、传感器连接、系统授权、合盖和锁屏策略不随备份转移。

</details>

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

## 在 Mac 上安装与使用

支持 **macOS 13 及以上**，兼容 Apple Silicon 和 Intel。

1. 从 [GitHub Releases](https://github.com/W-H-Chen/Skylight/releases/latest) 获取 Universal 压缩包，可用发布页列出的 SHA-256 核对压缩包。v4.0 使用临时签名，未经 Apple 公证。
2. 退出旧版，解压后将 Skylight 拖到「应用程序」并打开。
3. 首次启动可跟着引导试用，也可以直接跳过。之后可从「设置 → 关于 → 新手引导」重看。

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

## 使用许可

Skylight 是一款免费且源代码公开的 macOS 应用，欢迎大家使用、学习、交流和参与改进。

**本项目允许**

- 个人及企业内部免费使用。
- 查看、学习、修改源代码及二次开发。
- 在保留原作者信息及项目来源的前提下免费分享和分发。

**未经原作者书面授权，禁止**

- 将本项目用于销售、付费下载或付费分发。
- 将本项目修改、重新打包、更名后进行收费或销售。
- 将本项目或其衍生版本转为付费软件、会员专享软件或以其他形式变相收费。
- 冒充原作者或官方渠道进行发布及牟利。

**Skylight 官方版本始终免费。如果您通过付费渠道获取了本软件，请注意甄别。** 请从 [GitHub 官方仓库](https://github.com/W-H-Chen/Skylight) 获取软件。

## 免责声明

本软件按现状提供。作者及贡献者不对其安全性、稳定性、准确性、兼容性或适用性作任何明示或默示的保证。

请在使用前自行评估风险。在适用法律允许的最大范围内，作者及贡献者对因使用、修改或无法使用本软件而造成的任何直接或间接损失不承担责任，包括但不限于数据丢失、设备损坏、系统异常、账户问题及经济损失。

Skylight 是独立开发的第三方软件，与所涉及的品牌、厂商及服务提供商无官方隶属、授权或背书关系。相关商标及知识产权归各自权利人所有。

[查看完整许可与免责声明](LICENSE)
