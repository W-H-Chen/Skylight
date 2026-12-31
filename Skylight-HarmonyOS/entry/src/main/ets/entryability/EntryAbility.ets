import { Configuration, ConfigurationConstant, UIAbility } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { contentInsets } from '../platform/Corners';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined = undefined;
  private dark: boolean = false;
  private updateInsets = (): void => {
    if (!this.mainWindow) return;
    try { AppStorage.setOrCreate('airInsets', contentInsets(this.mainWindow)); }
    catch (_) { /* The UI context becomes available when content has loaded. */ }
  };

  onCreate(): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (_) { console.warn('Using default application colors.'); }
    this.updateAppearance(this.context.config);
    AppStorage.setOrCreate('airForeground', false);
  }

  private updateAppearance(config: Configuration): void {
    if (config.language !== undefined) {
      AppStorage.setOrCreate('airEnglish', !config.language.toLowerCase().startsWith('zh'));
    }
    if (config.colorMode !== undefined) {
      this.dark = config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      AppStorage.setOrCreate('airDark', this.dark);
      this.matchBars();
    }
  }

  onConfigurationUpdate(config: Configuration): void {
    this.updateAppearance(config);
  }

  private matchBars(): void {
    const win = this.mainWindow;
    if (!win) return;
    this.updateInsets();
    const ink = this.dark ? '#FFFFFF' : '#172A33';
    try {
      win.setWindowBackgroundColor(this.dark ? '#0E151A' : '#F1F5F6');
      // A 2-in-1 window keeps its desktop chrome. Only phones and tablets own mobile bars.
      if (deviceInfo.deviceType === 'phone' || deviceInfo.deviceType === 'tablet') {
        win.setWindowSystemBarProperties({
          statusBarColor: '#00000000', navigationBarColor: '#00000000',
          statusBarContentColor: ink, navigationBarContentColor: ink
        }).catch(() => {});
      }
    } catch (_) { /* Floating windows may not expose system bars. */ }
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    try {
      this.mainWindow = stage.getMainWindowSync();
      this.mainWindow.on('avoidAreaChange', this.updateInsets);
      this.mainWindow.setWindowLayoutFullScreen(true).then(() => this.matchBars()).catch(() => this.matchBars());
    } catch (_) { /* Keep loading the page even without window controls. */ }
    stage.loadContent('pages/Index').then(() => this.matchBars()).catch(() => {
      console.error('Skylight could not open the air dashboard.');
    });
  }

  onWindowStageDestroy(): void {
    try { this.mainWindow?.off('avoidAreaChange', this.updateInsets); } catch (_) {}
    this.mainWindow = undefined;
  }
  onForeground(): void { AppStorage.setOrCreate('airForeground', true); }
  onBackground(): void { AppStorage.setOrCreate('airForeground', false); }
  onDestroy(): void { AppStorage.setOrCreate('airForeground', false); }
}
