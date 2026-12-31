import { bundleManager } from '@kit.AbilityKit';
import { PageInsets, screenCornerVp } from '../platform/Corners';
import { Sampling } from '../platform/Sampling';
import { Settings, active, band, Band, displayValue, label, METRICS, Profile } from '../core/air';
import { AirController, Screen } from '../core/controller';
import { Sources } from '../core/network';
import { appTitle, cardRadius, compactPanes, deviceTitle, pagePadding, periodText, reason, sampledText, sourceText, twoPanes } from '../core/presentation';
import { DeviceSetup } from '../components/DeviceSetup';
import { MetricGrid } from '../components/MetricGrid';
import { HistoryChart } from '../components/HistoryChart';
import { Network } from '../platform/Network';
import { archiveFor } from '../platform/Database';
import { Cards, planPublishedCards } from '../platform/Cards';

function installedVersion(): string {
  try {
    const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    return info.versionName + ' (' + info.versionCode.toString() + ')';
  } catch (_) {
    return '';
  }
}

@Entry
@Component
struct Index {
  @StorageProp('airForeground') @Watch('activate') foreground: boolean = true;
  @StorageProp('airEnglish') english: boolean = false;
  @StorageProp('airInsets') insets: PageInsets = new PageInsets();
  @State screen: Screen = new Screen();
  @State physicalCorner: number = 0;
  @State windowWidth: number = 370;
  @State windowHeight: number = 0;
  @State failed: boolean = false;
  private versionLabel: string = installedVersion();
  private controller: AirController | undefined = undefined;
  private visible: boolean = false;
  private initializing: boolean = false;
  private disposed: boolean = false;
  private scroll: Scroller = new Scroller();

  private t(zh: string, en: string): string { return this.english ? en : zh; }
  private radius(): number { return cardRadius(this.physicalCorner, this.windowWidth); }
  private wide(): boolean { return twoPanes(this.windowWidth, this.windowHeight); }
  private spacious(): boolean {
    return this.wide() && !compactPanes(this.windowWidth, this.windowHeight);
  }
  private live(): boolean { return this.screen.status === 'live' || this.screen.mode === 'demo'; }
  private selectedTitle(): string { return label(this.screen.metric, this.english); }

  private grade(): Band {
    return band(this.screen.metric, this.live() ? this.screen.sample.values[this.screen.metric] : null);
  }
  private gradeColor(shade: boolean): Resource {
    const tone = this.grade().tone;
    if (tone === 'high') return shade ? $r('app.color.high_bg') : $r('app.color.high');
    if (tone === 'watch') return shade ? $r('app.color.watch_bg') : $r('app.color.watch');
    return shade ? $r('app.color.good_bg') : $r('app.color.good');
  }
  private titleValue(): string {
    const i = this.screen.metric;
    return displayValue(i, this.screen.sample.values[i]) + ' ' + METRICS[i].unit;
  }
  private sensorLine(): string {
    const name = deviceTitle(this.screen, this.english);
    if (this.screen.mode === 'demo') return name + this.t(' · 示例', ' · Demo');
    const id = active(this.screen.settings)?.device?.slice(-6).toUpperCase() || '';
    return id && !name.toUpperCase().includes(id) ? name + ' · ' + id : name;
  }

  private async start(): Promise<void> {
    if (this.initializing || this.disposed) return;
    this.initializing = true;
    this.failed = false;
    try {
      const context = this.getUIContext().getHostContext();
      if (context === undefined) { this.failed = true; return; }
      const archive = await archiveFor(context);
      if (this.disposed) return;
      const network = new Network();
      this.controller = new AirController(archive, new Sources(network), new Cards(archive),
        () => network.nonce() + network.nonce(), (state: Screen) => {
          if (this.disposed) return;
          const changed = state.mode !== this.screen.mode;
          this.screen = state;
          if (changed) this.scroll.scrollTo({ xOffset: 0, yOffset: 0 });
        });
      const sampling = new Sampling();
      this.controller.quickSchedule = planPublishedCards;
      this.controller.scheduler = (settings: Settings) => sampling.reconcile(settings);
      if (this.visible && this.foreground) await this.controller.show();
    } catch (_) {
      if (!this.disposed) this.failed = true;
    } finally { this.initializing = false; }
  }

  private activate(): void {
    if (this.disposed) return;
    if (!this.visible || !this.foreground) {
      this.controller?.hide();
      return;
    }
    if (this.controller === undefined) this.start();
    else this.controller.show();
  }

  onPageShow(): void { this.physicalCorner = screenCornerVp(); this.visible = true; this.activate(); }
  onPageHide(): void { this.visible = false; this.controller?.hide(); }
  aboutToDisappear(): void {
    this.disposed = true;
    this.controller?.dispose();
    this.controller = undefined;
  }
  onBackPress(): boolean {
    if (this.screen.mode === 'demo' ||
      (this.screen.mode === 'setup' && this.screen.settings.profiles.length > 0)) {
      this.controller?.home();
      return true;
    }
    if (this.screen.mode === 'setup' && this.screen.busy) {
      this.controller?.setup();
      return true;
    }
    return false;
  }

  @Builder
  header() {
    Row({ space: 12 }) {
      Image($r('app.media.skylight')).width(44).height(44).borderRadius(12).objectFit(ImageFit.Contain)
        .accessibilityLevel('no')
      Column({ space: 2 }) {
        Text(appTitle(this.english) + (this.versionLabel ? '  ' + this.versionLabel : ''))
          .fontSize(13).minFontSize(11).maxFontSize(13).maxLines(2).fontWeight(FontWeight.Medium).fontColor($r('app.color.note'))
        Text(this.screen.mode === 'setup' ? this.t('设备与设置', 'Sensors & settings') :
          this.t('室内空气', 'Indoor air')).fontSize(24).fontWeight(FontWeight.Bold)
          .minFontSize(16).maxFontSize(24).maxLines(2).fontColor($r('app.color.ink'))
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.screen.mode === 'home' && active(this.screen.settings)) {
        Button(this.t('设备与设置', 'Settings')).fontSize(14).height(44)
          .backgroundColor($r('app.color.card')).fontColor($r('app.color.ink'))
          .onClick(() => { this.controller?.setup(); })
      } else if (this.screen.mode === 'demo' ||
        (this.screen.mode === 'setup' && this.screen.settings.profiles.length > 0)) {
        Button(this.screen.mode === 'demo' ? this.t('退出示例', 'Exit demo') : this.t('返回', 'Back'))
          .fontSize(14).height(44).backgroundColor($r('app.color.card')).fontColor($r('app.color.ink'))
          .onClick(() => { this.controller?.home(); })
      }
    }.width('100%').padding({ top: 6, bottom: 4 })
  }

  @Builder
  controls() {
    if (this.screen.mode === 'demo') {
      Button(this.screen.demoElevated ? this.t('恢复普通示例', 'Reset sample') :
        this.t('模拟 CO₂ 偏高', 'Simulate high CO₂')).height(44).fontSize(14)
        .fontColor($r('app.color.accent')).backgroundColor($r('app.color.wash'))
        .onClick(() => { this.controller?.demo(!this.screen.demoElevated); })
    } else {
      this.monitorControls()
    }
  }

  @Builder
  monitorControls() {
    Row({ space: 9 }) {
      Button(this.screen.busy ? this.t('读取中', 'Reading') : this.t('刷新', 'Refresh'))
        .height(44).fontSize(14).fontColor($r('app.color.ink')).backgroundColor($r('app.color.muted'))
        .enabled(this.screen.settings.enabled && !this.screen.busy)
        .onClick(() => { this.controller?.refresh(); })
      Button(this.screen.settings.enabled ? this.t('暂停监测', 'Pause') : this.t('开始监测', 'Resume'))
        .height(44).fontSize(14).fontColor(this.screen.settings.enabled ? $r('app.color.accent') : $r('app.color.on_primary'))
        .backgroundColor(this.screen.settings.enabled ? $r('app.color.wash') : $r('app.color.primary'))
        .onClick(() => { this.controller?.enable(!this.screen.settings.enabled); })
    }
  }

  @Builder
  status() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Column({ space: 6 }) {
          Row({ space: 8 }) {
            Text(deviceTitle(this.screen, this.english)).fontSize(19).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
            Text(sourceText(this.screen, this.english)).fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(this.live() ? $r('app.color.accent') : $r('app.color.note'))
              .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(12)
              .backgroundColor(this.live() ? $r('app.color.wash') : $r('app.color.muted'))
          }.width('100%')
          Text(sampledText(this.screen, this.english)).fontSize(13).fontColor($r('app.color.note'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.windowWidth >= 530) { this.controls() }
      }.width('100%')
      if (this.windowWidth < 530) { this.controls() }
      if (this.screen.error.length > 0) {
        Text(reason(this.screen.error, this.english)).fontSize(14).lineHeight(20).fontColor($r('app.color.high'))
      } else if (this.screen.status === 'warming') {
        Text(this.t('传感器正在准备，暂时没有有效读数。', 'Waiting for valid sensor readings.'))
          .fontSize(13).fontColor($r('app.color.note'))
      }
      if (this.screen.archiveError) {
        Text(this.t('历史记录暂时不可用，请检查本机存储空间。', 'History unavailable. Check free space.'))
          .fontSize(13).fontColor($r('app.color.high'))
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(this.spacious() ? 20 : 16)
    .backgroundColor($r('app.color.card')).borderRadius(this.radius()).clip(true)
  }

  @Builder
  rooms() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.screen.settings.profiles, (p: Profile) => {
          Button(p.name).fontSize(14).height(44).constraintSize({ maxWidth: 210 })
            .backgroundColor(this.screen.settings.selected === p.key ? $r('app.color.primary') : $r('app.color.card'))
            .fontColor(this.screen.settings.selected === p.key ? $r('app.color.on_primary') : $r('app.color.ink'))
            .onClick(() => { this.controller?.select(p.key); })
        }, (p: Profile) => p.key + p.name)
      }
    }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start).scrollBar(BarState.Off)
  }

  @Builder
  grid() {
    MetricGrid({ radius: this.radius(), sample: this.screen.sample, selected: this.screen.metric, fresh: this.live(),
      english: this.english, windowWidth: this.windowWidth, windowHeight: this.windowHeight, onPick: (index: number) => {
        this.controller?.focus(index, this.screen.period);
      } })
  }

  @Builder
  ranges() {
    Row() {
      ForEach([0, 1, 2, 3, 4], (i: number) => {
        Button(periodText(i, this.english), { type: ButtonType.Normal })
          .height(this.spacious() ? 34 : 30).layoutWeight(1).borderRadius(18)
          .fontSize(this.spacious() ? 16 : (this.windowWidth < 350 ? 11 : 13))
          .fontWeight(this.screen.period === i ? FontWeight.Medium : FontWeight.Regular)
          .padding({ left: 1, right: 1 }).fontColor($r('app.color.chart_ink'))
          .backgroundColor(this.screen.period === i ? $r('app.color.picker_active') : $r('app.color.picker'))
          .border({ width: 0.8, radius: 18,
            color: this.screen.period === i ? $r('app.color.picker_edge') : $r('app.color.picker') })
          .onClick(() => { this.controller?.focus(this.screen.metric, i); })
      }, (i: number) => i.toString() + '-' + this.screen.period.toString() + '-' + this.english.toString() +
        '-' + this.spacious().toString() + '-' + (this.windowWidth < 350).toString())
    }.width('100%').padding(2).borderRadius(20).backgroundColor($r('app.color.picker'))
  }

  @Builder
  history() {
    Column({ space: this.spacious() ? 14 : 11 }) {
      Row({ space: 6 }) {
        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Text(this.selectedTitle()).fontSize(this.spacious() ? 21 : 16).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.chart_ink')).minFontSize(11).maxFontSize(this.spacious() ? 21 : 16)
              .maxLines(1).flexShrink(1)
            if (this.grade().tone !== 'none') {
              Text(this.english ? this.grade().en : this.grade().zh)
                .fontSize(this.spacious() ? 13 : 11).fontWeight(FontWeight.Medium)
                .minFontSize(9).maxFontSize(this.spacious() ? 13 : 11).maxLines(1)
                .padding({ left: 7, right: 7, top: 3, bottom: 3 }).borderRadius(14)
                .constraintSize({ maxWidth: '55%' })
                .fontColor(this.gradeColor(false)).backgroundColor(this.gradeColor(true))
            }
          }.width('100%')
          Text(this.sensorLine()).fontSize(this.spacious() ? 14 : 12).fontColor($r('app.color.note'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Text(this.titleValue()).fontSize(this.spacious() ? 29 : 21).fontWeight(FontWeight.Bold)
          .minFontSize(13).maxFontSize(this.spacious() ? 29 : 21).maxLines(1)
          .constraintSize({ maxWidth: '49%' }).textAlign(TextAlign.End)
          .fontColor(this.live() ? $r('app.color.chart_ink') : $r('app.color.note'))
      }.width('100%').alignItems(VerticalAlign.Top)
      this.ranges()
      if (this.screen.loadingHistory && this.screen.trend.points.length === 0) {
        Column() { LoadingProgress().width(28).height(28).color($r('app.color.accent')) }
          .height(this.spacious() ? 308 : 230).width('100%').justifyContent(FlexAlign.Center)
      } else {
        HistoryChart({ trend: this.screen.trend, metric: this.screen.metric, period: this.screen.period,
          tone: this.grade().tone, tall: this.windowWidth >= 600 && !compactPanes(this.windowWidth, this.windowHeight), english: this.english })
      }
    }.width('100%').padding(this.spacious() ? 22 : 16).borderRadius(this.radius()).clip(true)
    .border({ width: 0.8, radius: this.radius(), color: $r('app.color.chart_edge') })
    .backgroundColor($r('app.color.card')).alignItems(HorizontalAlign.Start)
  }

  @Builder
  dashboard() {
    if (this.screen.mode === 'home' && this.screen.settings.profiles.length > 1) { this.rooms() }
    this.status()
    if (this.wide()) {
      Row({ space: 18 }) {
        Column() { this.grid() }.layoutWeight(45)
        Column() { this.history() }.layoutWeight(55)
      }.width('100%').alignItems(VerticalAlign.Top)
    } else {
      this.grid()
      this.history()
    }
    Text(this.screen.mode === 'demo' ? this.t('示例数据仅供体验，不会联网或写入历史。',
      'Sample data is local and never saved.') : this.t('点选指标切换趋势。曲线仅显示已采集的数据，断开处表示缺少记录。',
      'Select a metric to see its trend. Gaps mark missing samples.'))
      .fontSize(12).fontColor($r('app.color.note')).lineHeight(18).width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Extend only the background. Keep scroll content and controls inside the system safe area.
      Column().width('100%').height('100%').backgroundColor($r('app.color.page'))
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
          [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      Scroll(this.scroll) {
        Column({ space: this.spacious() ? 18 : 14 }) {
          this.header()
          if (this.failed || (this.screen.mode === 'home' && !active(this.screen.settings) && this.screen.error.length > 0)) {
            Text(reason('storage', this.english)).fontColor($r('app.color.high')).fontSize(15)
            Button(this.t('重试', 'Retry')).backgroundColor($r('app.color.primary')).fontColor($r('app.color.on_primary'))
              .onClick(() => { this.controller?.dispose(); this.controller = undefined; this.start(); })
          } else if (this.screen.mode === 'setup') {
            DeviceSetup({ radius: this.radius(), screen: this.screen, english: this.english, wide: this.wide(), controller: this.controller })
          } else if (this.screen.status === 'starting') {
            LoadingProgress().width(32).height(32).color($r('app.color.accent'))
          } else {
            this.dashboard()
          }
        }.width('100%').constraintSize({ maxWidth: 1440 }).padding(pagePadding(this.windowWidth))
        .alignItems(HorizontalAlign.Start)
      }.width('100%').height('100%').align(Alignment.Top).backgroundColor($r('app.color.page'))
      .scrollBar(BarState.Auto)
      .onAreaChange((_oldArea: Area, area: Area) => {
        const width = Number(area.width);
        const height = Number(area.height);
        if (width !== this.windowWidth || height !== this.windowHeight) this.physicalCorner = screenCornerVp();
        if (width > 0 && Math.abs(this.windowWidth - width) >= 1) this.windowWidth = Math.floor(width);
        if (height > 0 && Math.abs(this.windowHeight - height) >= 1) this.windowHeight = Math.floor(height);
      })
    }.width('100%').height('100%').padding(this.insets).backgroundColor($r('app.color.page'))
  }
}
