import { Band, band, displayValue, fraction, label, METRICS, Sample, Tone } from '../core/air';
import { columns, compactPanes } from '../core/presentation';

@Component
export struct MetricGrid {
  @Prop radius: number = 22;
  @Prop @Watch('syncMotion') sample: Sample = new Sample();
  @Prop selected: number = 2;
  @Prop @Watch('syncMotion') fresh: boolean = false;
  @Prop english: boolean = false;
  @Prop windowWidth: number = 360;
  @Prop windowHeight: number = 0;
  onPick: (index: number) => void = () => {};

  @StorageProp('airForeground') @Watch('syncMotion') foreground: boolean = true;
  @State expanding: boolean = false;
  @State glowing: boolean = false;
  private visible: boolean = false;
  private running: number = 0;

  private warns(index: number): boolean {
    const tone = this.grade(index).tone;
    return tone === 'watch' || tone === 'high';
  }
  private syncMotion(): void {
    let mask = 0;
    if (this.foreground && this.visible && this.fresh) {
      for (let i = 0; i < METRICS.length; i++) {
        if (this.warns(i)) mask |= 1 << i;
      }
    }
    // A reading change within the same band must not restart a pulse. A new warning
    // creates an overlay and needs the same animation as the other active overlays.
    if (mask === this.running) return;
    const ui = this.getUIContext();
    if (this.running) {
      ui.animateTo({ duration: 0 }, () => { this.expanding = false; this.glowing = false; });
    }
    this.running = mask;
    if (!mask) return;
    ui.animateTo({ duration: 1650, curve: Curve.EaseOut, iterations: -1 }, () => { this.expanding = true; });
    ui.animateTo({ duration: 1650, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate },
      () => { this.glowing = true; });
  }
  aboutToDisappear(): void {
    this.visible = false;
    this.syncMotion();
  }

  private grade(index: number): Band {
    return band(index, this.fresh ? this.sample.values[index] : null);
  }
  private badge(index: number): string {
    if (!this.fresh) return '';
    const b = this.grade(index);
    return this.english ? b.en : b.zh;
  }
  private value(index: number): string { return displayValue(index, this.sample.values[index]); }
  private caption(index: number): string { return label(index, this.english); }
  private big(): boolean { return this.windowWidth >= 920 && !compactPanes(this.windowWidth, this.windowHeight); }
  private compact(): boolean { return this.windowWidth < 395 || (this.windowWidth < 820 && compactPanes(this.windowWidth, this.windowHeight)); }
  private ink(tone: Tone): Resource {
    if (tone === 'high') return $r('app.color.high');
    if (tone === 'watch') return $r('app.color.watch');
    if (tone === 'good') return $r('app.color.good');
    return $r('app.color.note');
  }
  private shade(tone: Tone): Resource {
    if (tone === 'high') return $r('app.color.high_bg');
    if (tone === 'watch') return $r('app.color.watch_bg');
    if (tone === 'good') return $r('app.color.good_bg');
    return $r('app.color.muted');
  }
  private strip(index: number, segment: number): Resource {
    if (!this.fresh || this.sample.values[index] === null) return $r('app.color.line');
    const tone = METRICS[index].bands[segment].tone;
    if (tone === 'watch') return $r('app.color.bar_watch');
    return tone === 'high' ? $r('app.color.bar_high') : $r('app.color.bar_good');
  }
  private span(index: number, n: number): number {
    const m = METRICS[index];
    const previous = n === 0 ? 0 : m.bands[n - 1].max;
    return Math.max(0.01, (Math.min(m.scale, m.bands[n].max) - previous) / m.scale);
  }

  @Builder
  metricScale(index: number) {
    Stack({ alignContent: Alignment.Start }) {
      Row({ space: 3 }) {
        ForEach(METRICS[index].bands, (item: Band, n: number) => {
          if (n === 0 || METRICS[index].bands[n - 1].max < METRICS[index].scale) {
            Row().layoutWeight(this.span(index, n)).height(5).borderRadius(3).backgroundColor(this.strip(index, n))
          }
        }, (item: Band, n: number) => index.toString() + '-' + n.toString())
      }.width('100%')
      if (this.fresh && this.sample.values[index] !== null) {
        Row().width(4).height(13).borderRadius(2).backgroundColor($r('app.color.ink'))
          .position({ x: (fraction(index, this.sample.values[index]) * 98 + 1).toString() + '%', y: 0 }).translate({ x: -2 })
      }
    }.height(13).width('100%')
  }

  @Builder
  tile(index: number) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Column({ space: this.big() ? 13 : 7 }) {
        Row({ space: 4 }) {
          Text(this.caption(index)).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            .maxLines(1).minFontSize(11).maxFontSize(14).layoutWeight(1)
          if (this.fresh) {
            Stack() {
              if (this.warns(index)) {
                Text(this.badge(index)).fontSize(11).fontWeight(FontWeight.Medium)
                  .fontColor('#00000000').maxLines(1).minFontSize(9).maxFontSize(11)
                  .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                  .border({ width: 1, radius: 20, color: this.ink(this.grade(index).tone) }).borderRadius(20)
                  .scale({ x: this.expanding ? 1 + 8 / (12 + this.badge(index).length * (this.english ? 6 : 11)) : 1,
                    y: this.expanding ? 1.4 : 1 }).opacity(this.expanding ? 0 : 0.48).accessibilityLevel('no')
              }
              Text(this.badge(index)).fontSize(11).fontWeight(FontWeight.Medium)
                .fontColor(this.ink(this.grade(index).tone)).maxLines(1).minFontSize(9).maxFontSize(11)
                .padding({ left: 6, right: 6, top: 3, bottom: 3 }).borderRadius(20)
                .backgroundColor(this.shade(this.grade(index).tone))
            }.constraintSize({ maxWidth: '54%' })
          }
        }.width('100%')
        Row({ space: 5 }) {
          Stack({ alignContent: Alignment.Start }) {
            if (this.warns(index)) {
              Text(this.value(index)).fontSize(this.big() ? 34 : 28).fontWeight(FontWeight.Medium)
                .fontColor('#FFE482').textShadow({ radius: 3.5, color: '#FFE482', offsetX: 0, offsetY: 0 })
                .minFontSize(14).maxFontSize(this.big() ? 34 : 28).maxLines(1).width('100%')
                .opacity(this.glowing ? 0.64 : 0.14).accessibilityLevel('no')
            }
            Text(this.value(index)).fontSize(this.big() ? 34 : 28).fontWeight(FontWeight.Medium)
              .fontColor(this.fresh ? $r('app.color.ink') : $r('app.color.note'))
              .minFontSize(14).maxFontSize(this.big() ? 34 : 28).maxLines(1).width('100%')
          }.layoutWeight(1)
          Text(METRICS[index].unit).fontSize(12).fontColor($r('app.color.note')).margin({ bottom: 4 })
        }.width('100%').alignItems(VerticalAlign.Bottom)
        this.metricScale(index)
      }.width('100%').padding(this.big() ? 16 : (this.compact() ? 10 : 14)).alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).height(this.big() ? 145 : (this.compact() ? 108 : 119)).padding(0)
    .backgroundColor(this.selected === index ? $r('app.color.wash') : $r('app.color.card'))
    .border({ width: 1.5, radius: this.radius, color: this.selected === index ? $r('app.color.accent') : $r('app.color.card') })
    .borderRadius(this.radius).clip(true)
    .accessibilityText(this.caption(index) + ' ' + this.value(index) + ' ' + METRICS[index].unit + ' ' +
      this.badge(index) + (this.selected === index ? (this.english ? ', selected' : '，已选择') : ''))
    .onClick(() => this.onPick(index))
  }

  build() {
    Column({ space: this.big() ? 14 : 10 }) {
      if (columns(this.windowWidth, this.windowHeight) === 3) {
        Row({ space: 10 }) {
          this.tile(0)
          this.tile(1)
          this.tile(2)
        }.width('100%')
        Row({ space: 10 }) {
          this.tile(3)
          this.tile(4)
          this.tile(5)
        }.width('100%')
      } else if (columns(this.windowWidth, this.windowHeight) === 2) {
        Row({ space: 12 }) {
          this.tile(0)
          this.tile(1)
        }.width('100%')
        Row({ space: 12 }) {
          this.tile(2)
          this.tile(3)
        }.width('100%')
        Row({ space: 12 }) {
          this.tile(4)
          this.tile(5)
        }.width('100%')
      } else {
        ForEach([0, 1, 2, 3, 4, 5], (i: number) => {
          Row() { this.tile(i) }.width('100%')
        }, (i: number) => i.toString())
      }
    }.width('100%').onVisibleAreaChange([0], (visible: boolean) => {
      this.visible = visible;
      this.syncMotion();
    })
  }
}
