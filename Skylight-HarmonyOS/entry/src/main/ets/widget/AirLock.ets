const lockStorage = new LocalStorage();

@Entry(lockStorage)
@Component
struct AirLock {
  @LocalStorageProp('co2') co2: string = '—';
  @LocalStorageProp('pm25') pm25: string = '—';
  @LocalStorageProp('sampled') sampled: string = '';
  @LocalStorageProp('offline') offline: boolean = false;
  @LocalStorageProp('paused') paused: boolean = false;

  build() {
    Column({ space: 2 }) {
      Row({ space: 8 }) {
        Text('CO₂ ' + this.co2).fontSize(14).fontWeight(FontWeight.Medium)
          .minFontSize(10).maxFontSize(14).maxLines(1).fontColor('#FFFFFFFF')
        Text('PM2.5 ' + this.pm25).fontSize(14).fontWeight(FontWeight.Medium)
          .minFontSize(10).maxFontSize(14).maxLines(1).fontColor('#FFFFFFFF')
      }.width('100%').justifyContent(FlexAlign.Center)
      Text(this.paused ? $r('app.string.form_paused') :
        (this.offline ? $r('app.string.form_offline') :
        (this.sampled ? this.sampled : $r('app.string.form_no_data'))))
        .fontSize(11).maxLines(1).fontColor('#FFFFFFFF')
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
    .onClick(() => {
      postCardAction(this, { action: 'router', abilityName: 'EntryAbility' });
    })
  }
}
