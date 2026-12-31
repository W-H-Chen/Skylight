import { band, displayValue, METRICS, stamp, Tone } from '../core/air';
import { connected, Point, pointAt, Trend } from '../core/history';
import { Bubble, chartRGB, Scale, tangent } from '../core/presentation';

@Component
export struct HistoryChart {
  @Prop @Watch('changed') trend: Trend = new Trend();
  @Prop @Watch('dismiss') metric: number = 2;
  @Prop @Watch('dismiss') period: number = 0;
  @Prop @Watch('redraw') tone: Tone = 'good';
  @Prop tall: boolean = false;
  @Prop @Watch('redraw') english: boolean = false;
  @StorageProp('airDark') @Watch('redraw') dark: boolean = false;
  @StorageProp('airForeground') @Watch('dismiss') foreground: boolean = true;
  @State cursor: number = -1;
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private front: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private chartScale: Scale | undefined = undefined;
  private ready: boolean = false;
  private overlayReady: boolean = false;
  private pending: number = -1;
  private release: number = -1;
  private focusTime: number = 0;

  aboutToDisappear(): void {
    this.ready = false;
    this.overlayReady = false;
    clearTimeout(this.pending);
    clearTimeout(this.release);
  }
  private changed(): void {
    if (this.cursor >= 0 && this.trend.points.length) {
      this.cursor = pointAt(this.trend, (this.focusTime - this.trend.start) / Math.max(1, this.trend.end - this.trend.start));
    } else this.cursor = -1;
    this.redraw();
  }
  private dismiss(): void {
    clearTimeout(this.release);
    this.cursor = -1;
    this.focusTime = 0;
    this.redraw();
  }
  private linger(): void {
    clearTimeout(this.release);
    this.release = setTimeout(() => this.dismiss(), 1800);
  }
  private redraw(): void {
    if (!this.ready) return;
    clearTimeout(this.pending);
    this.pending = setTimeout(() => {
      if (this.ready) this.paint();
    }, 0);
  }
  private pick(x: number): void {
    clearTimeout(this.release);
    if (!this.ready || !this.trend.points.length || !Number.isFinite(x)) return;
    if (!this.chartScale) this.paint();
    const scale = this.chartScale;
    if (!scale) return;
    const next = pointAt(this.trend, scale.ratio(x));
    if (this.cursor === next || next < 0) return;
    this.cursor = next;
    this.focusTime = this.mid(this.trend.points[next]);
    this.paintSelection(scale);
  }
  private mid(p: Point): number { return (p.first + p.last) / 2; }
  private selected(): number {
    return this.cursor >= 0 && this.cursor < this.trend.points.length ? this.cursor : this.trend.points.length - 1;
  }
  private format(value: number): string {
    return displayValue(this.metric, value) + ' ' + METRICS[this.metric].unit;
  }
  private timeText(): string {
    const point = this.trend.points[this.selected()];
    if (!point) return '';
    const at = this.mid(point);
    return (this.period >= 3 ? new Date(at).getFullYear().toString() + '/' : '') + stamp(at);
  }
  private detail(): string {
    const p = this.trend.points[this.selected()];
    if (!p) return '';
    return (this.english ? 'L ' : '低 ') + displayValue(this.metric, p.min) +
      (this.english ? ' · H ' : ' · 高 ') + displayValue(this.metric, p.max) + ' · ' +
      p.count + (this.english ? '×' : '次');
  }
  private accessible(): string {
    const p = this.trend.points[this.selected()];
    return p ? this.format(p.value) + ' ' + this.timeText() + ' ' + this.detail() : '';
  }
  private paint(): void {
    const ctx = this.ctx;
    const width = ctx.width;
    const height = ctx.height;
    const t = this.trend;
    ctx.clearRect(0, 0, width, height);
    if (this.overlayReady) this.front.clearRect(0, 0, this.front.width, this.front.height);
    this.chartScale = undefined;
    if (width < 100 || height < 70 || t.points.length === 0) return;
    const scale = new Scale(t, width, height, this.metric);
    this.chartScale = scale;
    this.axes(scale);
    const rgb = chartRGB(this.tone, this.dark);
    const fill = ctx.createLinearGradient(0, scale.top, 0, scale.bottom);
    fill.addColorStop(0, 'rgba(' + rgb + ',0.34)');
    fill.addColorStop(0.62, 'rgba(' + rgb + ',0.11)');
    fill.addColorStop(1, 'rgba(' + rgb + ',0)');
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.lineWidth = width >= 420 ? 2.65 : 2.25;
    ctx.strokeStyle = 'rgb(' + rgb + ')';
    let start = 0;
    while (start < t.points.length) {
      let stop = start;
      while (stop + 1 < t.points.length && connected(t.points[stop], t.points[stop + 1], t.step)) stop++;
      if (stop === start) {
        const p = t.points[start];
        this.dot(ctx, scale.x(this.mid(p)), scale.y(p.value), 2.6, 'rgb(' + rgb + ')');
      } else {
        this.segment(scale, start, stop, fill);
      }
      start = stop + 1;
    }
    this.paintSelection(scale);
  }
  // ArkUI canvas geometry uses vp, while a font expressed in px uses physical pixels.
  // Keep the label and the surrounding bubble on the same logical size at every density.
  private pixels(size: number): number {
    return Math.round(this.getUIContext().vp2px(size));
  }
  private font(size: number, bold: boolean = false): string {
    return (bold ? 'bold ' : '') + this.pixels(size).toString() + 'px sans-serif';
  }
  private axes(scale: Scale): void {
    const ctx = this.ctx;
    const wide = ctx.width >= 420;
    ctx.font = this.font(wide ? 15 : 12);
    ctx.fillStyle = this.dark ? '#B9C3C6' : '#727678';
    ctx.strokeStyle = this.dark ? 'rgba(255,255,255,0.15)' : 'rgba(24,29,27,0.12)';
    ctx.lineWidth = 0.75;
    ctx.textBaseline = 'middle';
    ctx.textAlign = 'left';
    const lo = Math.ceil(scale.low / scale.tick);
    const hi = Math.floor(scale.high / scale.tick);
    for (let i = 0; i <= Math.min(12, hi - lo); i++) {
      const value = (lo + i) * scale.tick;
      ctx.fillText(value.toFixed(scale.tick < 1 ? 1 : 0), scale.right + 11, scale.y(value));
    }
    ctx.textAlign = 'center';
    ctx.setLineDash([3, 4]);
    let lastRight = -1;
    for (const at of scale.times()) {
      const x = scale.x(at);
      ctx.beginPath();
      ctx.moveTo(x, scale.top);
      ctx.lineTo(x, scale.bottom);
      ctx.stroke();
      const label = scale.axisTime(at);
      const half = label.length * (wide ? 4.6 : 3.7);
      const center = Math.min(ctx.width - half, Math.max(half, x));
      if (center - half > lastRight) {
        ctx.fillText(label, center, scale.bottom + 13);
        lastRight = center + half + 6;
      }
    }
    ctx.setLineDash([]);
    ctx.beginPath();
    ctx.moveTo(0, scale.bottom);
    ctx.lineTo(ctx.width, scale.bottom);
    ctx.stroke();
  }
  private segment(scale: Scale, start: number, end: number, fill: CanvasGradient): void {
    const ctx = this.ctx;
    const p = this.trend.points;
    const firstX = scale.x(this.mid(p[start]));
    let x = firstX;
    let y = scale.y(p[start].value);
    let previous = 0;
    ctx.beginPath();
    ctx.moveTo(x, y);
    for (let i = start + 1; i <= end; i++) {
      const nextX = scale.x(this.mid(p[i]));
      const nextY = scale.y(p[i].value);
      const dx = Math.max(0.0001, nextX - x);
      const slope = (nextY - y) / dx;
      const before = i === start + 1 ? slope : tangent(previous, slope);
      const after = i === end ? slope : tangent(slope, (scale.y(p[i+1].value) - nextY) /
        Math.max(0.0001, scale.x(this.mid(p[i+1])) - nextX));
      ctx.bezierCurveTo(x + dx / 3, y + before * dx / 3, nextX - dx / 3, nextY - after * dx / 3, nextX, nextY);
      previous = slope;
      x = nextX;
      y = nextY;
    }
    ctx.stroke();
    ctx.lineTo(x, scale.bottom);
    ctx.lineTo(firstX, scale.bottom);
    ctx.closePath();
    ctx.fillStyle = fill;
    ctx.fill();
  }
  private dot(ctx: CanvasRenderingContext2D, x: number, y: number, r: number, color: string): void {
    ctx.beginPath();
    ctx.arc(x, y, r, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
  }
  // Keep the plotted history on its own canvas. Scrubbing repaints just the rule, ring and callout.
  private paintSelection(scale: Scale): void {
    if (!this.overlayReady) return;
    const ctx = this.front;
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    const point = this.trend.points[this.selected()];
    if (!point) return;
    const rgb = chartRGB(this.tone, this.dark);
    const x = scale.x(this.mid(point));
    const y = scale.y(point.value);
    if (this.cursor >= 0) {
      ctx.strokeStyle = 'rgba(' + rgb + ',0.48)';
      ctx.lineWidth = 1.3;
      ctx.setLineDash([3, 3]);
      ctx.beginPath();
      ctx.moveTo(x, scale.top);
      ctx.lineTo(x, scale.bottom);
      ctx.stroke();
      ctx.setLineDash([]);
    }
    this.dot(ctx, x, y, 8.5, 'rgba(' + rgb + ',0.24)');
    this.dot(ctx, x, y, 5, 'rgb(' + rgb + ')');
    this.dot(ctx, x, y, 2.65, this.dark ? '#192329' : '#F6F7F6');
    if (this.cursor >= 0) this.callout(x, y, point);
  }
  private callout(x: number, y: number, p: Point): void {
    const ctx = this.front;
    const wide = ctx.width >= 420;
    const details = p.count > 1;
    const b = new Bubble(ctx.width, ctx.height, x, y, details);
    const r = wide ? 13 : 11;
    const right = b.x + b.w;
    const bottom = b.y + b.h;
    ctx.save();
    ctx.beginPath();
    ctx.moveTo(b.x + r, b.y);
    ctx.lineTo(right - r, b.y);
    ctx.quadraticCurveTo(right, b.y, right, b.y + r);
    ctx.lineTo(right, bottom - r);
    ctx.quadraticCurveTo(right, bottom, right - r, bottom);
    ctx.lineTo(b.x + r, bottom);
    ctx.quadraticCurveTo(b.x, bottom, b.x, bottom - r);
    ctx.lineTo(b.x, b.y + r);
    ctx.quadraticCurveTo(b.x, b.y, b.x + r, b.y);
    ctx.closePath();
    ctx.shadowColor = 'rgba(0,0,0,0.18)';
    ctx.shadowBlur = 12;
    ctx.shadowOffsetY = 3;
    ctx.fillStyle = this.dark ? 'rgba(43,52,57,0.98)' : 'rgba(247,248,247,0.97)';
    ctx.fill();
    ctx.shadowColor = 'rgba(0,0,0,0)';
    ctx.strokeStyle = this.dark ? 'rgba(255,255,255,0.18)' : 'rgba(0,0,0,0.11)';
    ctx.lineWidth = 0.75;
    ctx.stroke();
    const left = b.x + (wide ? 15 : 12);
    const first = b.y + (wide ? 24 : 20);
    this.dot(ctx, left + 3.5, first, wide ? 4 : 3.5, 'rgb(' + chartRGB(band(this.metric, p.value).tone, this.dark) + ')');
    ctx.textAlign = 'left';
    ctx.textBaseline = 'middle';
    ctx.font = this.font(wide ? 22 : 18, true);
    ctx.fillStyle = this.dark ? '#F4F8F8' : '#232625';
    ctx.fillText(this.format(p.value), left + 14, first, b.w - 38);
    ctx.font = this.font(wide ? 17 : 14);
    ctx.fillStyle = this.dark ? '#D3DEDE' : '#505657';
    ctx.fillText(this.timeText(), left, first + (wide ? 27 : 22), b.w - 24);
    if (details) {
      ctx.font = this.font(wide ? 15 : 12);
      ctx.fillText(this.detail(), left, first + (wide ? 50 : 41), b.w - 24);
    }
    ctx.restore();
  }

  @Builder
  stat(index: number) {
    Column({ space: 4 }) {
      Text(index === 0 ? (this.english ? 'Low' : '最低') : index === 1 ?
        (this.english ? 'Average' : '平均') : (this.english ? 'High' : '最高')).fontSize(this.tall ? 14 : 12).fontColor($r('app.color.note')).maxLines(1)
      Text(this.format(index === 0 ? this.trend.min : index === 1 ? this.trend.avg : this.trend.max))
        .fontSize(this.tall ? 18 : 14).fontWeight(FontWeight.Bold)
        .minFontSize(9).maxFontSize(this.tall ? 18 : 14).maxLines(1).fontColor($r('app.color.ink'))
    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: this.tall ? 16 : 12 }) {
      if (this.trend.points.length > 0) {
        Stack() {
          Canvas(this.ctx).width('100%').height(this.tall ? 246 : 182)
            .onReady(() => { this.ready = true; this.redraw(); }).onAreaChange(() => this.redraw())
            .onTouch((event: TouchEvent) => {
              if (event.touches.length && (event.type === TouchType.Down || event.type === TouchType.Move)) {
                this.pick(event.touches[0].x);
              } else if (event.type === TouchType.Up) this.linger();
              else if (event.type === TouchType.Cancel) this.dismiss();
            })
            .onMouse((event: MouseEvent) => {
              if (event.action === MouseAction.Move) this.pick(event.x);
            })
            .onHover((hover: boolean) => { if (!hover) this.dismiss(); })
            .accessibilityText(this.accessible())
          Canvas(this.front).width('100%').height(this.tall ? 246 : 182)
            .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
            .onReady(() => { this.overlayReady = true; this.redraw(); }).onAreaChange(() => this.redraw())
        }.width('100%')
        Row({ space: 4 }) {
          this.stat(0)
          this.stat(1)
          this.stat(2)
        }.width('100%')
      } else {
        Column({ space: 10 }) {
          Text(this.english ? 'No samples yet' : '暂无采样记录').fontSize(16)
            .fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          Text(this.english ? 'A chart appears after the first valid reading.' : '收到第一条有效读数后，这里会显示趋势。')
            .fontSize(13).fontColor($r('app.color.note')).textAlign(TextAlign.Center)
        }.width('100%').height(this.tall ? 308 : 230).justifyContent(FlexAlign.Center)
      }
    }.width('100%')
  }
}
