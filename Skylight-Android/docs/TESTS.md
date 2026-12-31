# 构建与验收

## 1.0.1（构建 2）

- Android 8.0 起，目标 API 36。单一通用 APK，无应用原生 ABI 限制。安装包大小为 684,932 字节。
- APK SHA-256 为 `3838cc6d51ae71133f9dee452552090bb4d8b8172937f7eab9e341595a13b4a5`。这是交付文件的摘要，重新构建时 ZIP 时间和签名可能改变文件摘要。
- APK 更新证书 SHA-256 为 `4cfb703fb2cbe1c10d580069008af3f29dd70409b405ad5ca4c132aebe49423c`。后续升级沿用相同包名与签名，提升版本号和构建号。
- 发布包通过 Android apksigner v2 与 v3 验签、资源对齐、清单、权限、入口、小组件、DEX 类名和包内容检查。
- Java 离线检查共 116 项。包含私有 IPv4、HTTP 状态、协议回退、无效单位、空值、超时、取消、过期回复、配置版本、跨月加权统计、删除事务回滚和桌面卡片状态。
- 用单独的无界面 Chrome 进程直接读取 APK 内的页面，在本机模拟 Android 消息端口、传感器和 MQTT 服务。读写走实际 AirStore 和内存 SQLite。检查了首次启动、告警、触控拖动、时间与数值、五个范围、两套自定义单位、暂停与恢复、双来源切换、同一设备关联、改名、删除和前后台切换。
- 在 280 至 1244 像素宽的窗口中检查了横向溢出、卡片列数、单双栏切换和字体缩放。包含 390 × 850 与 844 × 390 的手机旋转、800 × 600 小平板、960 × 1440 大平板、窄分屏及双倍像素密度下的 1.35 倍系统字体。旋转前后核对选中的指标与时间范围。截图来自模拟渲染。
- 鸿蒙工程的共享逻辑和 ArkUI 测试共 68 项通过。

本次没有在 Android 真机或模拟器中安装。真实平台的 WebView 消息端口、系统栏、桌面卡片宿主、Wi-Fi 访问、云端凭据和后台调度需要真机确认。没有接入真实传感器或云账号。

## 构建

先下载完整的 [mobile 分支](https://github.com/W-H-Chen/Skylight/tree/mobile)，两个工程目录保持并列，在 `Skylight-Android` 中运行。已验证 OpenJDK 11、Node 26 和 TypeScript 6。TypeScript 可通过 `SKYLIGHT_TYPESCRIPT` 指向本地 typescript.js。默认查找本机 VS Code 内的 TypeScript。工具使用 Android SDK Platform 36 和 Build Tools 36.0.0。可指定 `ANDROID_HOME`，也可直接设置 `AIR_ANDROID_JAR` 和 `AIR_BUILD_TOOLS`。

本次使用 Google 的 [Platform 36 r02](https://dl.google.com/android/repository/platform-36_r02.zip) 和 [Build Tools 36 macOS](https://dl.google.com/android/repository/build-tools_r36_macosx.zip)。两个 ZIP 合计约 145 MB。下载后用 [官方索引](https://dl.google.com/android/repository/repository2-3.xml) 校验。独立解压时分别指向 `android-36/android.jar` 和 `android-16/`。保留 core-lambda-stubs.jar、lib、lib64、aapt2 和 zipalign。构建脚本自身不访问网络。

```sh
bash tools/build.sh --check
```

上面的命令只检查编译，不需要密钥。需要自用 APK 时，用 `AIR_SIGNING_DIR` 指向源码目录外的私有路径。仅首次建立自己的签名身份时执行 `bash tools/create-key.sh`，并妥善备份。然后执行 `bash tools/build.sh`，APK 会写入 `dist/`。后续更新应沿用同一签名。自行签名的版本不能直接覆盖签名不同的版本。

### 验证发行附件

从 [Releases](https://github.com/W-H-Chen/Skylight/releases) 下载 APK 后，可用以下命令核对项目发行证书和包内容。自签版本的证书指纹不同，需另行用 Android SDK 的 apksigner 核对。

```sh
python3 tools/audit.py dist/Skylight-Air-v1.0.1-Android.apk
```

## 离线测试

测试用的两个独立 JAR 来自 Maven Central，放入临时的 `AIR_TEST_LIBS` 目录。测试脚本校验 SHA-256，仅在桌面 JVM 使用。

- [Android JSON 0.0.20131108.vaadin1](https://repo.maven.apache.org/maven2/com/vaadin/external/google/android-json/0.0.20131108.vaadin1/android-json-0.0.20131108.vaadin1.jar)
- [SQLite JDBC 3.42.0.0](https://repo.maven.apache.org/maven2/org/xerial/sqlite-jdbc/3.42.0.0/sqlite-jdbc-3.42.0.0.jar)

```sh
bash tools/test-core.sh
bash tools/test-ui.sh dist/Skylight-Air-v1.0.1-Android.apk
(cd ../Skylight-HarmonyOS && node --test tests/*.test.cjs)
```

界面测试可用 `AIR_CHROME` 指向 Chrome 可执行文件。仅启动临时配置的实例，全部测试请求都在本机处理。运行截图放在 `build/ui/`。

## 真机回归建议

1. 确认图标与名称、系统栏、横竖屏、分屏及应用返回键。用示例触发告警，在图表左右两端拖动查看浮窗。
2. 在可信 Wi-Fi 下连接传感器，并在同一设备上关联 IoTCloud。验证三种来源、离线提示、暂停、重启和历史范围。
3. 添加并缩放桌面卡片。检查首次连接、切换房间、暂停和恢复时的时间与状态。选择后台间隔后回桌面，在 Wi-Fi、息屏和节电场景比较实际采样时间，不把最短间隔当作准点保证。
