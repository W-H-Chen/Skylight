const airCardStorage = new LocalStorage();

@Entry(airCardStorage)
@Component
struct AirCard {
  @LocalStorageProp('corner') corner: number = 28;
  @LocalStorageProp('wide') wide: boolean = false;
  @LocalStorageProp('title') title: string = '';
  @LocalStorageProp('sampled') sampled: string = '';
  @LocalStorageProp('paused') paused: boolean = false;
  @LocalStorageProp('offline') offline: boolean = false;
  @LocalStorageProp('pm25') pm25: string = '—';
  @LocalStorageProp('pm10') pm10: string = '—';
  @LocalStorageProp('co2') co2: string = '—';
  @LocalStorageProp('temperature') temperature: string = '—';
  @LocalStorageProp('humidity') humidity: string = '—';
  @LocalStorageProp('tvoc') tvoc: string = '—';

  @Builder
  cell(caption: ResourceStr, value: string, unit: string) {
    Column({ space: 1 }) {
      Text(caption).fontSize(10).fontColor($r('app.color.note')).maxLines(1)
      Text(value + (value === '—' ? '' : unit))
        .fontSize(16).minFontSize(10).maxFontSize(16).maxLines(1).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ink'))
    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row({ space: 6 }) {
        Row().width(7).height(7).borderRadius(4).backgroundColor(this.paused || this.offline || !this.sampled.length ?
          $r('app.color.note') : $r('app.color.accent'))
        Text(this.title.length > 0 ? this.title : $r('app.string.form_name')).fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.accent')).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%')
      if (this.sampled.length > 0) {
        Row({ space: 6 }) {
          this.cell('CO₂', this.co2, ' ppm')
          this.cell('PM2.5', this.pm25, ' µg/m³')
          if (this.wide) { this.cell('PM10', this.pm10, ' µg/m³') }
        }.width('100%').layoutWeight(1)
        Row({ space: 6 }) {
          this.cell($r('app.string.form_t'), this.temperature, '°C')
          this.cell($r('app.string.form_h'), this.humidity, '%')
          if (this.wide) { this.cell('TVOC', this.tvoc, ' ppb') }
        }.width('100%').layoutWeight(1)
      } else {
        Text(this.title.length > 0 ? $r('app.string.form_no_data') : $r('app.string.form_open'))
          .layoutWeight(1).fontSize(13).fontColor($r('app.color.note')).maxLines(2)
      }
      if (this.sampled.length > 0) {
        Row({ space: 4 }) {
          if (this.wide || this.paused || this.offline) {
            Text(this.paused ? $r('app.string.form_paused') :
              (this.offline ? $r('app.string.form_offline') : $r('app.string.form_last')))
              .maxLines(1).fontSize(10).minFontSize(9).maxFontSize(10)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1).fontColor($r('app.color.note'))
          }
          Text(this.sampled).maxLines(1).fontSize(10).fontColor($r('app.color.note'))
        }.width('100%')
      }
    }.width('100%').height('100%').padding(14).alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.card')).borderRadius(this.corner)
    .onClick(() => {
      postCardAction(this, { action: 'router', abilityName: 'EntryAbility' });
    })
  }
}
