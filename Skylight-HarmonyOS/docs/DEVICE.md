# 在自己的鸿蒙设备上运行 Skylight · 空气

[返回工程说明](../README.md) · [下载列表](https://github.com/W-H-Chen/Skylight/releases) · [华为签名说明](https://developer.huawei.com/consumer/cn/doc/App/agc-help-releasefaq-0000001110342644/)

GitHub 提供的 `Skylight-Air-v1.2.4-HarmonyOS-unsigned.hap` 是一个可供自行签名的 release 构建，不含特定设备的授权。**下载后需要签名才能在真机安装。** 在已授权的电脑上完成下面任意一条路径即可，不需要将设备号发给项目作者。没有开发环境时，可以下载完整源码，在浏览器中打开 `Skylight-HarmonyOS/Preview.html` 先体验示例。

## 第一次使用 DevEco Studio

1. 下载对应版本的源码，解压后在 DevEco Studio 中打开含 `AppScope/` 和 `entry/` 的 `Skylight-HarmonyOS` 目录。本版使用 DevEco Studio 26.0.1.450 编译，兼容版本为 HarmonyOS 6.1.0（API 23），目标 SDK 为 26.0.0。
2. 在自己的设备上启用开发者模式和 USB 调试，通过数据线连接电脑。解锁设备，确认对这台电脑的授权，在 DevEco Studio 中选择目标设备。
3. 在「项目结构 → 签名配置」登录自己的华为开发者账号，按[自动签名指引](https://developer.huawei.com/consumer/cn/doc/doccenter-deveco-studio/ide-signing-auto)为此项目和设备生成调试签名。若当前账号无法给原包名签名，在自己的源码副本里修改 `AppScope/app.json5` 中的 `bundleName`，再为新包名生成签名。新包名对应独立应用和数据。
4. 选择 `entry`、`debug` 和目标设备，运行应用。首次进入可点击「体验示例」，无需传感器或云账号。签名配置只保留在本机，不要把生成的证书、密钥、Profile 或含签名凭据的工程配置提交到仓库。
5. 更新时保留原来的包名和签名身份，提升构建号。遇到签名冲突请先核对证书和应用身份，卸载可能清除设备配置及本地历史。

## 已有匹配签名材料，直接使用下载的 HAP

1. 下载同一次发布的未签名 HAP 和 `SHA256SUMS.txt`，核对摘要。源码中的 `python3 tools/audit.py /path/to/unsigned.hap` 可在对应版本的工程里额外检查构建模式、权限、资源和文件清单。
2. 依照[华为命令行签名说明](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/ide-hmos-command-line-building-app/)使用 SDK 的 `hap-sign-tool`。将 `sign-app` 的输入指定为刚下载的 HAP，输出写到单独的文件。需要自己的密钥库、对应证书和适用于 `com.skylight.daikinair` 及目标设备的 Profile。若包名与授权不匹配，改用上面的源码方式。不要将签名材料、口令或带凭据的命令记录上传到网络。
3. 用 `verify-app` 检查签名，连接并授权目标设备后，使用 [HDC](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/hdc/) 安装签名后的文件。以下命令假设只连接了一台设备，且签名输出命名为 `Skylight-Air-local-signed.hap`。

```sh
hdc list targets
hdc install ./Skylight-Air-local-signed.hap
```

若提示设备未授权或签名校验失败，检查 Profile 是否包含目标设备、包名与证书是否匹配，以及有效期。带有 `signed` 字样的文件也可能仅适用于部分设备。普通用户免自行签名的公开分发需要另行安排[官方发布渠道](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/ide-publish-app/)。

## 从干净的工程构建未签名 HAP

在已配置 Hvigor 和目标 SDK 的环境中进入 `Skylight-HarmonyOS`，使用未添加签名配置的源码。构建和检查均不会连接设备。

```sh
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=release assembleHap --no-daemon
python3 tools/audit.py entry/build/default/outputs/default/entry-default-unsigned.hap
```

## 真机验证

| 顺序 | 操作 | 应看到的结果 |
| --- | --- | --- |
| 1 | 首次打开，进入“体验示例”，切换“模拟 CO₂ 偏高” | 普通示例为 682 ppm，偏高示例为 1682 ppm。切换后趋势一起变化，退出示例后无模拟历史。 |
| 2 | 横屏、竖屏、分屏、切换语言与颜色模式，调整系统字号 | 宽横屏两栏、竖屏三列读数、窄窗口两列或单列。标题、单位、触控目标、深浅色以及软键盘遮挡均需实际观察。 |
| 3 | 在家输入传感器私网地址，连接并读取 | 只查询状态。核对设备名称、六项值、单位、采样时间。预热中的无效值为“—”。可与同一时刻的传感器读数对照。 |
| 4 | 手动刷新、切换时段并拖动曲线 | 较早的时段可以为空。确认同一时段的样本数、时间范围、均值和极值，以及断采后缺口。 |
| 5 | 暂停、恢复、切到后台再返回 | 暂停不再定时读取，返回前台不会叠加计时器。设备暂时不可达时，保留上次采样时间，停止对旧数值显示实时分级。 |
| 6 | 添加两种桌面卡片，先关闭再开启后台读取 | 关闭时只显示最近记录。开启后等待真实系统调度，检查两种尺寸和时间戳。不要用短时间内没有回调判断失败。 |
| 7 | 按需验证云端发现、同一设备关联、注销、冷启动 | 关联后使用刚验证的来源。只有自动模式可以回退。注销后停止使用对应会话，冷启动应重新要求云端登录。 |
| 8 | 另找鸿蒙手机、电脑时再验证 | 检查手机软键盘、系统返回手势，电脑鼠标悬停、缩放窗口和键盘焦点。平板分屏不能替代这两类真机验证。 |

首次不需要删除设备或清空历史。结束后可在平板上关闭 USB 调试。手机和电脑适配目前只做了代码与离线布局验证。

## 验证范围

1.2.4（构建 8）通过编译和 68 项离线测试。测试包括内存 SQLite、模拟传感器、协议、历史统计、断网、采集调度与组件交互。[示例截图](air-tablet.png)来自浏览器对 ArkUI 布局的模拟。当前版本尚未完成真机验收，实际设备的系统栏、网络、桌面卡片配额与整日后台采集仍需实测。2in1 设备不调用仅手机和平板支持的系统栏配色接口。

### 复验方式

确认构建号及签名后，用同包名覆盖安装。现有设备可打开“设备与设置”中的“预览告警与趋势”，切换 PM2.5 和 CO₂，在五个范围间切换。拖动曲线到两侧确认浮窗会避开手指，检查底部三个统计量及单位跟随指标变化。无连接时可用“体验示例”。自定义前台可试 37 秒，后台可试 17 分钟。保存前记录原值，测试完恢复原设置，或只查看并点取消。

1. 在“我的设备”对同一传感器分别测试三种来源，选择后检查首页实际来源。退出云端后检查手动切换是否提示登录。修改前台间隔，切回首页观察两次成功响应时间。
2. 关闭卡片额外读取。后台采集设为 20 分钟，保持与传感器在同一可信 Wi-Fi。离开应用并观察至少两个周期，回到应用前先查桌面卡片时间，之后核对历史中的后台样本。检查系统延迟、断网和恢复。暂停后检查任务已取消。另用 5 或 10 分钟检查桌面卡片注册提示。回到前台时即时采集的新样本不能算作后台成功。
3. [锁屏卡片](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-guides/arkts-ui-lockscreen-form-development/)需申请并启用开放能力，使用包含该能力及调试设备的手动签名 Profile。获批后在独立构建副本运行 `node tools/lock-card.cjs --enable`，再手动签名构建。默认不注册 AirLock，运行 `node tools/lock-card.cjs --disable` 可撤销注册。
4. 在平板锁屏双指捏合，选择卡片位置，添加“锁屏空气”。检查 1×2 卡片只展示 CO₂、PM2.5、采样时间或状态，避免显示房间名。未取得能力前无法验证系统是否接纳该卡片。
