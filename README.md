# Skylight · 空气

**Skylight Air** 把 Skylight 的室内空气读数、趋势和桌面小组件带到手机和平板。可以直接连接兼容的大金空气传感器，无需让 Mac 保持开机。第一次打开可选「体验示例」，用离线数据试用。

[下载与版本记录 / Releases](https://github.com/W-H-Chen/Skylight/releases)　·　[Android](Skylight-Android/README.md)　·　[HarmonyOS](Skylight-HarmonyOS/README.md)　·　[Skylight for macOS](https://github.com/W-H-Chen/Skylight/tree/main)

| 平台 | 选择哪种文件 | 怎么使用 |
| --- | --- | --- |
| macOS 13+ | Skylight · Universal ZIP | [下载 v4.0](https://github.com/W-H-Chen/Skylight/releases/download/v4.0/Skylight-v4.0-macOS-Universal.zip)，适用于 Apple Silicon 和 Intel。包含 Mac 完整功能。 |
| Android 8.0+ | Skylight Air · `.apk` | 手机、平板共用一个签名包。下载后在 Android 设备上打开，需要可用的系统 WebView。 |
| HarmonyOS 6.1.0+ | Skylight Air · `-unsigned.hap` | 供开发者自行签名。需要与应用和设备匹配的授权，详见[安装指引](Skylight-HarmonyOS/docs/DEVICE.md)。 |

安装附件请在对应 Release 的 **Assets** 中选择。GitHub 自动生成的 Source code 压缩包只含源码。各平台独立安装、保存数据和更新，移动端专注于空气监测。

![Skylight Air 在平板横屏中显示六项读数与可拖动的 PM2.5 趋势](Skylight-Android/docs/landscape.png)

*离线示例。横向宽窗口左右分栏，竖屏先显示读数，再显示趋势。旋转屏幕或调整分屏宽度时，界面随可用空间重新排版。*

| 预览 | 手机竖屏 | 手机横屏 | 平板竖屏 | 平板横屏 |
| --- | --- | --- | --- | --- |
| Android | [查看](Skylight-Android/docs/phone.png) | [查看](Skylight-Android/docs/phone-landscape.png) | [查看](Skylight-Android/docs/tablet-portrait.png) | [查看](Skylight-Android/docs/landscape.png) |
| HarmonyOS | [查看](Skylight-HarmonyOS/docs/air-phone.png) | [查看](Skylight-HarmonyOS/docs/air-landscape.png) | [查看](Skylight-HarmonyOS/docs/air-portrait.png) | [查看](Skylight-HarmonyOS/docs/air-tablet.png) |

## 使用

- 连接可信局域网中的传感器，或使用兼容的 IoTCloud MQTT 凭据。支持手动选择来源，自动模式优先尝试局域网。
- 查看 PM2.5、PM10、CO₂、温度、湿度和 TVOC。按住图表拖动可查看时间与读数。没有采样的区间保留空档。
- 分别设置前台和后台查询间隔。后台局域网采集默认关闭，系统休眠、网络与功耗策略可能推迟刷新。桌面卡片显示最近读数及采样时间。
- 设备和历史记录保存在本机。云端凭据只保留在当前进程的会话中。请勿在问题反馈中贴出真实账号、凭据或设备标识。

## 从源码运行

下载整个 `mobile` 分支，保持这两个目录相邻。Android 在构建时复用鸿蒙工程的 TypeScript 逻辑、图标与配色，安装后两端独立运行。Mac 版的源码和发布历史保留在 [main](https://github.com/W-H-Chen/Skylight/tree/main)。

- [Android 构建、验签与测试](Skylight-Android/docs/TESTS.md)
- [HarmonyOS 构建、签名与测试](Skylight-HarmonyOS/docs/DEVICE.md)
- 在浏览器中打开本地 `Skylight-HarmonyOS/Preview.html` 可体验布局、曲线和告警示例，不会访问真实设备。

## English

Skylight Air is the air-monitoring companion to [Skylight for Mac](https://github.com/W-H-Chen/Skylight/tree/main). Its phone and tablet layouts adapt to rotation and window size. Use the offline demo, connect a compatible sensor over your LAN, or sign in with supported IoTCloud MQTT credentials. History stays on the device. Background refresh depends on the OS.

Choose the signed **APK** for Android or the **Universal ZIP** for macOS in the release assets. The **HarmonyOS HAP is unsigned**. Sign it with your own matching certificate and device profile, or open the HarmonyOS source project in DevEco Studio and enable automatic signing. No device ID needs to be sent to the maintainer.

[使用许可与免责声明 / License and disclaimer](LICENSE)
