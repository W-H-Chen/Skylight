import { active, Route, Profile, shortAddress, shortBackground } from '../core/air';
import { AirController, Screen } from '../core/controller';
import { Discovered } from '../core/mqtt';
import { IntervalPicker } from './IntervalPicker';
import { reason } from '../core/presentation';

@Component
export struct DeviceSetup {
  @Prop radius: number = 22;
  @Prop screen: Screen = new Screen();
  @Prop english: boolean = false;
  @Prop wide: boolean = false;
  @StorageProp('airForeground') @Watch('visibilityChanged') foreground: boolean = true;
  controller: AirController | undefined = undefined;
  @State cloud: boolean = false;
  @State us: boolean = false;
  @State address: string = '';
  @State alias: string = '';
  @State user: string = '';
  @State secret: string = '';
  @State editing: string = '';
  @State newName: string = '';
  @State deleting: string = '';

  private t(zh: string, en: string): string { return this.english ? en : zh; }
  private eraseDraft(): void {
    this.secret = '';
    this.user = '';
    this.deleting = '';
    this.editing = '';
  }
  private visibilityChanged(): void {
    if (!this.foreground) this.eraseDraft();
  }
  aboutToDisappear(): void { this.eraseDraft(); }

  private route(p: Profile, route: Route): void {
    if (route === 'cloud' && !this.screen.authenticated.includes(p.key)) {
      this.eraseDraft();
      this.cloud = true;
      this.us = p.region === 'us';
      this.alias = '';
      this.controller?.clearDiscovery();
    }
    this.controller?.chooseRoute(p.key, route);
  }
  private canSample(): boolean {
    const p = active(this.screen.settings);
    return !!p?.endpoint && p.route !== 'cloud';
  }
  private connect(): void {
    if (this.cloud) {
      this.controller?.discover(this.us ? 'us' : 'cn', this.user, this.secret);
      this.secret = '';
    } else {
      this.controller?.connect(this.address, this.alias);
    }
  }

  private source(p: Profile): string {
    const lan = p.endpoint ? shortAddress(p.endpoint) : '';
    const cloud = (p.region === 'us' ? 'IoTCloud US' : 'IoTCloud CN') +
      (this.screen.authenticated.includes(p.key) ? '' : this.t(' · 待登录', ' · Sign in'));
    return p.cloud ? (lan ? lan + '  /  ' + cloud : cloud) : lan;
  }
  private linkLabel(item: Discovered): string {
    for (const p of this.screen.settings.profiles) {
      if (p.device === item.device) return this.t('关联至 ', 'Link to ') + p.name;
    }
    return this.t('添加', 'Add');
  }

  @Builder
  title(text: string) {
    Text(text).fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
  }

  @Builder
  note(text: string) {
    Text(text).fontSize(13).lineHeight(20).fontColor($r('app.color.note')).width('100%')
  }

  @Builder
  action(text: string, fn: () => void, destructive: boolean = false) {
    Button(text).fontSize(13).height(42).padding({ left: 12, right: 12 })
      .backgroundColor(destructive ? $r('app.color.high_bg') : $r('app.color.muted'))
      .fontColor(destructive ? $r('app.color.high') : $r('app.color.ink'))
      .enabled(!this.screen.busy).onClick(fn)
  }

  @Builder
  tab(text: string, selected: boolean, fn: () => void) {
    Button(text, { type: ButtonType.Normal }).height(44).borderRadius(14).fontSize(13)
      .padding({ left: 2, right: 2 })
      .fontColor(selected ? $r('app.color.on_primary') : $r('app.color.note'))
      .backgroundColor(selected ? $r('app.color.primary') : $r('app.color.muted'))
      .layoutWeight(1).enabled(!this.screen.busy).onClick(fn)
  }

  @Builder
  addDevice() {
    Column({ space: 14 }) {
      this.title(this.t('连接传感器', 'Connect a sensor'))
      Row({ space: 6 }) {
        this.tab(this.t('局域网', 'Local network'), !this.cloud, () => {
          this.eraseDraft();
          this.cloud = false;
          this.controller?.clearDiscovery();
        })
        this.tab('IoTCloud', this.cloud, () => {
          this.cloud = true;
          this.controller?.clearDiscovery();
        })
      }.width('100%')
      TextInput({ placeholder: this.t('名称（可选），例如客厅', 'Room name (optional)'), text: this.alias })
        .height(48).maxLength(32).fontSize(15).fontColor($r('app.color.ink')).backgroundColor($r('app.color.muted'))
        .enabled(!this.screen.busy)
        .onChange((v: string) => { this.alias = v; })
        .accessibilityText(this.t('设备名称', 'Device name'))
      if (!this.cloud) {
        TextInput({ placeholder: this.t('传感器 IP，例如 192.168.1.20', 'Sensor IP, e.g. 192.168.1.20'), text: this.address })
          .height(48).fontSize(15).fontColor($r('app.color.ink')).backgroundColor($r('app.color.muted')).maxLength(48)
          .enabled(!this.screen.busy).enableAutoFill(false)
          .onChange((v: string) => { this.address = v; })
          .accessibilityText(this.t('局域网地址', 'Local address'))
        this.note(this.t('在同一局域网内读取大金设备。支持私网 IPv4 和端口，默认使用 HTTP。请仅在可信网络使用。',
          'Enter a private IPv4 address, optionally with a port. HTTP is the default. Use a trusted local network.'))
      } else {
        Row({ space: 6 }) {
          this.tab(this.t('中国节点', 'China'), !this.us, () => {
            this.us = false;
            this.secret = '';
            this.controller?.clearDiscovery();
          })
          this.tab(this.t('美国节点', 'US'), this.us, () => {
            this.us = true;
            this.secret = '';
            this.controller?.clearDiscovery();
          })
        }.width('100%')
        TextInput({ placeholder: this.t('MQTT 用户名', 'MQTT username'), text: this.user })
          .height(48).fontSize(15).fontColor($r('app.color.ink')).backgroundColor($r('app.color.muted'))
          .enableAutoFill(false).enabled(!this.screen.busy).maxLength(128).copyOption(CopyOptions.None)
          .onChange((v: string) => {
            this.user = v;
            if (this.screen.devices.length > 0) this.controller?.clearDiscovery();
          })
        TextInput({ placeholder: this.t('MQTT 密码', 'MQTT password'), text: this.secret })
          .height(48).type(InputType.Password).fontSize(15).fontColor($r('app.color.ink'))
          .backgroundColor($r('app.color.muted')).maxLength(512).enableAutoFill(false).copyOption(CopyOptions.None)
          .enabled(!this.screen.busy)
          .onChange((v: string) => {
            this.secret = v;
            if (v.length > 0 && this.screen.devices.length > 0) this.controller?.clearDiscovery();
          })
        this.note(this.t('使用设备所在节点的 MQTT 凭据。密码只用于当前会话，应用进程结束后需重新登录。',
          'Use the MQTT login for your region. Credentials stay in memory until sign-out or process exit.'))
      }
      Button(this.screen.busy ? this.t('处理中…', 'Working…') :
        (this.cloud ? this.t('发现设备', 'Find devices') : this.t('连接并读取', 'Connect')))
        .height(48).width('100%').fontSize(16).fontColor($r('app.color.on_primary')).backgroundColor($r('app.color.primary'))
        .enabled(!this.screen.busy && (this.cloud ? this.user.trim().length > 0 && this.secret.length > 0 :
          this.address.trim().length > 0)).onClick(() => this.connect())
      if (this.cloud && this.screen.devices.length > 0) {
        ForEach(this.screen.devices, (item: Discovered) => {
          Column({ space: 6 }) {
            Text(item.name + ' · ' + item.device.slice(-6).toUpperCase()).fontSize(14)
              .fontColor($r('app.color.ink')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            Button(this.linkLabel(item)).fontSize(14).height(44).width('100%')
              .backgroundColor($r('app.color.wash')).fontColor($r('app.color.accent')).enabled(!this.screen.busy)
              .onClick(() => { this.controller?.link(item.device, this.alias); })
          }.alignItems(HorizontalAlign.Start).width('100%')
        }, (item: Discovered) => item.device)
      }
      if (this.screen.error.length > 0) {
        Text(reason(this.screen.error, this.english)).fontColor($r('app.color.high')).fontSize(14).lineHeight(21)
      }
      if (this.screen.busy) {
        Button(this.t('取消', 'Cancel')).fontSize(14).height(44).width('100%')
          .backgroundColor($r('app.color.muted')).fontColor($r('app.color.ink'))
          .onClick(() => { this.controller?.setup(); })
      }
    }.padding(20).borderRadius(this.radius).clip(true).width('100%').backgroundColor($r('app.color.card'))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  deviceRow(p: Profile) {
    Column({ space: 10 }) {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          Column({ space: 4 }) {
            Text(p.name).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.source(p)).fontSize(12).fontColor($r('app.color.note')).maxLines(3)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Text(p.key === this.screen.settings.selected ? this.t('当前', 'Current') : this.t('查看', 'Open'))
            .fontSize(13).fontColor($r('app.color.accent'))
        }.width('100%')
      }.padding(0).width('100%').borderRadius(14).clip(true).backgroundColor($r('app.color.card')).constraintSize({ minHeight: 48 })
      .enabled(!this.screen.busy).onClick(() => { this.controller?.select(p.key); })
      if (p.endpoint && p.cloud) {
        this.note(this.t('读取来源 · 自动会优先尝试局域网', 'Reading source · Auto tries LAN first'))
        Row({ space: 6 }) {
          this.tab(this.t('自动', 'Auto'), p.route === 'auto', () => this.route(p, 'auto'))
          this.tab(this.t('局域网', 'LAN'), p.route === 'lan', () => this.route(p, 'lan'))
          this.tab('IoTCloud', p.route === 'cloud', () => this.route(p, 'cloud'))
        }.width('100%')
      } else {
        this.note(p.cloud ? this.t('在上方添加同一设备的局域网地址即可切换。', 'Add its LAN address to enable switching.') :
          this.t('用 IoTCloud 发现并关联同一台设备后即可切换。', 'Link this sensor through IoTCloud to enable switching.'))
      }
      if (this.editing === p.key) {
        TextInput({ text: this.newName, placeholder: this.t('设备名称', 'Device name') })
          .maxLength(32).height(44).fontSize(15).fontColor($r('app.color.ink')).backgroundColor($r('app.color.muted'))
          .onChange((v: string) => { this.newName = v; })
        Row({ space: 8 }) {
          this.action(this.t('取消', 'Cancel'), () => { this.editing = ''; })
          this.action(this.t('保存', 'Save'), () => {
            if (this.newName.trim().length > 0) {
              this.controller?.rename(p.key, this.newName);
              this.editing = '';
            }
          })
        }
      } else if (this.deleting === p.key) {
        this.note(this.t('移除这台设备也会删除它在本机的历史记录。', 'This also deletes local history for this sensor.'))
        Row({ space: 8 }) {
          this.action(this.t('取消', 'Cancel'), () => { this.deleting = ''; })
          this.action(this.t('确认移除', 'Delete'), () => {
            this.controller?.remove(p.key);
            this.deleting = '';
          }, true)
        }
      } else {
        Flex({ wrap: FlexWrap.Wrap }) {
          this.action(this.t('改名', 'Rename'), () => {
            this.editing = p.key; this.newName = p.name; this.deleting = '';
          })
          if (p.cloud && this.screen.authenticated.includes(p.key)) {
            this.action(this.t('退出云端', 'Sign out'), () => { this.controller?.logout(p.key); })
          }
          this.action(this.t('移除', 'Remove'), () => { this.deleting = p.key; this.editing = ''; }, true)
        }.width('100%')
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  preferences() {
    Column({ space: 16 }) {
      if (this.screen.settings.profiles.length > 0) {
        this.title(this.t('我的设备', 'My sensors'))
        ForEach(this.screen.settings.profiles, (item: Profile) => {
          this.deviceRow(item)
          Divider().color($r('app.color.line'))
        }, (item: Profile) => item.key + '-' + this.screen.revision.toString())
      } else {
        this.title(this.t('第一次使用', 'Welcome'))
        this.note(this.t('连接传感器后，可查看六项读数和本机历史趋势。关联两种连接后，可在我的设备切换来源。',
          'Connect a sensor to see six readings and local history. Switch paired sources in My sensors.'))
        Button(this.t('体验示例', 'Explore sample data')).height(46).width('100%')
          .fontColor($r('app.color.accent')).backgroundColor($r('app.color.wash'))
          .enabled(!this.screen.busy).onClick(() => { this.controller?.demo(); })
        Divider().color($r('app.color.line'))
      }
      if (this.screen.settings.profiles.length > 0) {
        Button(this.t('预览告警与趋势', 'Preview alerts and trends')).height(40).width('100%')
          .fontColor($r('app.color.accent')).backgroundColor($r('app.color.wash'))
          .enabled(!this.screen.busy).onClick(() => { this.controller?.demo(true); })
      }
      IntervalPicker({ seconds: this.screen.settings.interval, unit: this.screen.settings.foregroundUnit,
        busy: this.screen.busy, english: this.english, onSet: (seconds: number, unit: number) => {
          const s = this.screen.settings;
          this.controller?.configure(seconds, s.widgetPoll, s.backgroundMinutes, unit, s.backgroundUnit);
        } })
      Divider().color($r('app.color.line'))
      IntervalPicker({ seconds: this.screen.settings.backgroundMinutes * 60, unit: this.screen.settings.backgroundUnit,
        busy: this.screen.busy, english: this.english, isBackground: true, onSet: (seconds: number, unit: number) => {
          const s = this.screen.settings;
          this.controller?.configure(s.interval, s.widgetPoll, seconds / 60, s.foregroundUnit, unit);
        } })
      if (!this.canSample()) {
        this.note(this.t('后台采集需要已配对的局域网设备，来源请选择局域网或自动。',
          'Background sampling requires a paired local sensor in LAN or Auto mode.'))
      } else if (!this.screen.settings.enabled) {
        this.note(this.t('监测已暂停，恢复后生效。', 'Monitoring is paused. Resume to start sampling.'))
      } else {
        if (this.screen.schedulingFailed) {
          this.note(this.t('后台任务注册失败，请重新打开应用重试。', 'Could not schedule sampling. Reopen the app to retry.'))
        }
        if (shortBackground(this.screen.settings.backgroundMinutes)) {
          if (this.screen.quickCard) {
            this.note(this.t('已向桌面卡片申请短间隔刷新。系统会限制每日次数，休眠或卡片不可见时可能延迟。',
              'Short updates requested through the widget. Daily limits, sleep and widget visibility can delay samples.'))
          } else {
            this.note(this.t('少于 20 分钟需要桌面卡片。请添加 Skylight · 空气 卡片后重新打开应用。未注册卡片时，仅尝试 20 分钟后台任务。',
              'Under 20 min requires a Skylight Air home widget. Add one and reopen the app. Otherwise only a 20 min fallback is requested.'))
          }
        } else {
          this.note(this.t('后台任务由系统调度，可能延后。采集成功会同步历史和桌面卡片，暂停监测会停止采集。',
            'System scheduling can delay samples. Readings sync to history and widgets. Pausing stops sampling.'))
        }
      }
      if (!shortBackground(this.screen.settings.backgroundMinutes)) {
        Row({ space: 10 }) {
          Text(this.t('桌面卡片额外读取', 'Extra widget refresh')).fontSize(16)
            .fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.screen.settings.widgetPoll })
            .selectedColor($r('app.color.primary')).enabled(!this.screen.busy)
            .accessibilityText(this.t('允许桌面卡片通过局域网刷新', 'Allow local widget refresh'))
            .onChange((value: boolean) => { this.controller?.configure(this.screen.settings.interval, value); })
        }.width('100%')
        this.note(this.t('开启后，卡片在系统刷新时还可单独读取局域网设备。关闭后只显示最近采集的读数。',
          'Allow additional local reads on system widget updates. Otherwise the widget mirrors the latest sample.'))
      }
    }.width('100%').padding(20).alignItems(HorizontalAlign.Start).borderRadius(this.radius).clip(true).backgroundColor($r('app.color.card'))
  }

  build() {
    Column({ space: 16 }) {
      if (this.wide) {
        Row({ space: 18 }) {
          Column() { this.addDevice() }.layoutWeight(1)
          Column() { this.preferences() }.layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Top)
      } else {
        this.addDevice()
        this.preferences()
      }
    }.width('100%')
  }
}
