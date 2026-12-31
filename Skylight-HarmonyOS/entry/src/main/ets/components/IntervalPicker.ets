import { BACKGROUND_MINUTES, bestUnit, customSeconds, INTERVALS } from '../core/air';
import { intervalText, unitText } from '../core/presentation';

@Component
export struct IntervalPicker {
  @Prop seconds: number = 30;
  @Prop unit: number = 0;
  @Prop isBackground: boolean = false;
  @Prop busy: boolean = false;
  @Prop english: boolean = false;
  @State editing: boolean = false;
  @State amount: string = '';
  @State draftUnit: number = 1;
  onSet: (seconds: number, unit: number) => void = () => {};

  private t(zh: string, en: string): string { return this.english ? en : zh; }
  private preset(i: number): number {
    return this.isBackground ? BACKGROUND_MINUTES[i] * 60 : INTERVALS[i];
  }
  private choose(seconds: number, unit: number): void {
    if (this.busy) return;
    this.editing = false;
    if (this.seconds !== seconds || this.unit !== unit) this.onSet(seconds, unit);
  }
  private edit(): void {
    const initial = this.seconds || 300;
    this.draftUnit = this.unit || bestUnit(initial);
    this.amount = (initial / this.draftUnit).toString();
    this.editing = true;
  }
  private parsed(): number { return customSeconds(this.amount, this.draftUnit, this.isBackground); }
  private submit(): void {
    const value = this.parsed();
    if (value > 0) this.choose(value, this.draftUnit);
  }

  @Builder
  option(title: string, selected: () => boolean, action: () => void) {
    Button(title, { type: ButtonType.Normal }).height(40).layoutWeight(1)
      .fontSize(14).padding({ left: 3, right: 3 }).borderRadius(13)
      .fontColor(selected() ? $r('app.color.on_primary') : $r('app.color.ink'))
      .backgroundColor(selected() ? $r('app.color.primary') : $r('app.color.muted'))
      .enabled(!this.busy).onClick(action)
  }
  @Builder
  item(i: number) {
    this.option(intervalText(this.preset(i), this.english, this.isBackground ? 60 : 0),
      () => !this.editing && !this.unit && this.seconds === this.preset(i), () => this.choose(this.preset(i), 0))
  }
  @Builder
  editor() {
    Column({ space: 9 }) {
      TextInput({ text: this.amount, placeholder: this.t('输入正整数', 'Positive integer') })
        .type(InputType.Number).maxLength(7).height(44).fontSize(18)
        .fontColor($r('app.color.ink')).backgroundColor($r('app.color.muted')).borderRadius(13)
        .accessibilityText(this.isBackground ? this.t('自定义后台间隔', 'Background interval') :
          this.t('自定义前台间隔', 'Foreground interval'))
        .enabled(!this.busy).onChange((text: string) => { this.amount = text; }).onSubmit(() => this.submit())
      Row({ space: 5 }) {
        if (!this.isBackground) {
          this.option(unitText(1, this.english), () => this.draftUnit === 1, () => { this.draftUnit = 1; })
        }
        this.option(unitText(60, this.english), () => this.draftUnit === 60, () => { this.draftUnit = 60; })
        this.option(unitText(3600, this.english), () => this.draftUnit === 3600, () => { this.draftUnit = 3600; })
        this.option(unitText(86400, this.english), () => this.draftUnit === 86400, () => { this.draftUnit = 86400; })
      }.width('100%')
      Text(this.isBackground ? this.t('请输入 5 分钟至 30 天之间的整数间隔。', 'Whole units, from 5 min to 30 days.') :
        this.t('请输入 1 秒至 30 天之间的整数间隔。', 'Whole units, from 1 second to 30 days.'))
        .fontSize(12).fontColor(this.parsed() > 0 ? $r('app.color.note') : $r('app.color.high')).width('100%')
      Row({ space: 6 }) {
        this.option(this.t('取消', 'Cancel'), () => false, () => { this.editing = false; })
        Button(this.t('应用', 'Apply'), { type: ButtonType.Normal }).height(40).layoutWeight(1)
          .fontSize(14).borderRadius(13).backgroundColor($r('app.color.primary')).fontColor($r('app.color.on_primary'))
          .enabled(this.parsed() > 0 && !this.busy).onClick(() => this.submit())
      }.width('100%')
    }.width('100%').padding({ top: 5 })
  }
  build() {
    Column({ space: 7 }) {
      Row({ space: 8 }) {
        Text(this.isBackground ? this.t('后台采集 · 局域网', 'Background · LAN') :
          this.t('前台刷新间隔', 'Refresh while open'))
          .fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
        Text(intervalText(this.seconds, this.english, this.unit || (this.isBackground ? 60 : 0)))
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent'))
          .maxLines(1).minFontSize(11).maxFontSize(14).constraintSize({ maxWidth: '45%' })
      }.width('100%').margin({ bottom: 3 })
      Row({ space: 6 }) {
        this.item(0)
        this.item(1)
        this.item(2)
      }.width('100%')
      Row({ space: 6 }) {
        this.item(3)
        this.item(4)
        this.option(this.t('自定义', 'Custom'), () => this.editing || this.unit > 0, () => this.edit())
      }.width('100%')
      if (this.editing) {
        this.editor()
      } else if (this.isBackground && this.seconds > 0) {
        Button(this.t('关闭后台采集', 'Turn off background sampling'), { type: ButtonType.Normal })
          .height(38).width('100%').fontSize(14).borderRadius(13).backgroundColor($r('app.color.card'))
          .fontColor($r('app.color.accent')).enabled(!this.busy).onClick(() => this.choose(0, 0))
      }
    }.width('100%')
  }
}
