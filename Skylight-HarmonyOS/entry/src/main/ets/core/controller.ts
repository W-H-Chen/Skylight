import { active, AirError, copySettings, DEVICES_MAX, endpoint, errorKey, ErrorKey, hasData, savedUnit,
  validSeconds, Route, METRICS, nameFor, Profile, Region, Sample, Settings, WINDOWS } from './air';
import { Archive, Trend } from './history';
import { Account, Discovered } from './mqtt';
import { Cancellation, Sources } from './network';
import { example, exampleTrend } from './demo';

export type Mode = 'home' | 'setup' | 'demo';
export type Status = 'starting' | 'setup' | 'checking' | 'live' | 'cached' | 'paused' | 'warming' | 'offline' | 'demo';
export class Screen {
  settings: Settings = new Settings();
  sample: Sample = new Sample();
  trend: Trend = new Trend();
  mode: Mode = 'home';
  demoElevated: boolean = false;
  status: Status = 'starting';
  busy: boolean = false;
  loadingHistory: boolean = false;
  error: ErrorKey | '' = '';
  schedulingFailed: boolean = false;
  quickCard: boolean = false;
  archiveError: boolean = false;
  metric: number = 2;
  period: number = 0;
  devices: Discovered[] = [];
  authenticated: string[] = [];
  revision: number = 0;
}
export interface CardNotifier {
  update(): void;
}

export class AirController {
  private db: Archive;
  private sources: Sources;
  private notify: CardNotifier;
  private newKey: () => string;
  private redraw: (snapshot: Screen) => void;
  private state = new Screen();
  private sessions = new Map<string, Account>();
  private candidate?: Account;
  private operation = new Cancellation();
  private timer = -1;
  private historyId = 0;
  private visible = false;
  private disposed = false;
  private loaded = false;
  private editing = false;
  private committing: Promise<Settings> | undefined;
  constructor(db: Archive, sources: Sources, notifier: CardNotifier, newKey: () => string, redraw: (screen: Screen) => void) {
    this.db = db;
    this.sources = sources;
    this.notify = notifier;
    this.newKey = newKey;
    this.redraw = redraw;
  }
  scheduler?: (settings: Settings) => Promise<boolean>;
  quickSchedule?: (settings: Settings) => Promise<boolean>;
  private syncWork(): void {
    const settings = this.state.settings;
    this.state.quickCard = false;
    this.quickSchedule?.(settings).then((registered: boolean) => {
      if (this.state.settings !== settings || this.disposed) return;
      this.state.quickCard = registered;
      this.emit();
    }).catch(() => {});
    if (!this.scheduler) return;
    this.scheduler(settings).then((ok: boolean) => {
      if (this.state.settings !== settings || this.disposed) return;
      this.state.schedulingFailed = !ok && settings.backgroundMinutes > 0;
      this.emit();
    }).catch(() => {});
  }
  private emit(): void {
    if (!this.visible || this.disposed) return;
    this.state.revision++;
    this.state.authenticated = Array.from(this.sessions.keys());
    this.redraw(Object.assign(new Screen(), this.state));
  }
  private reset(): Cancellation {
    this.operation.cancel();
    if (this.timer !== -1) clearTimeout(this.timer);
    this.timer = -1;
    this.state.busy = false;
    this.state.error = '';
    this.operation = new Cancellation();
    return this.operation;
  }
  private async task(work: (token: Cancellation) => Promise<void>, poll: boolean = false): Promise<void> {
    if (!this.visible || this.disposed) return;
    const token = this.reset();
    this.state.busy = true;
    this.emit();
    try {
      await work(token);
    } catch (e) {
      if (token.cancelled) return;
      this.state.error = errorKey(e);
      if (!this.loaded) this.state.error = 'storage';
      if (this.state.mode === 'home') this.state.status = 'offline';
    } finally {
      if (!token.cancelled) {
        this.state.busy = false;
        if (poll) this.schedule();
        this.emit();
      }
    }
  }
  private schedule(): void {
    if (this.timer !== -1) clearTimeout(this.timer);
    this.timer = -1;
    const s = this.state;
    if (!this.visible || !s.settings.enabled || s.mode !== 'home' || !active(s.settings) ||
        s.error === 'credentials' || s.error === 'denied' || s.error === 'changed' || s.error === 'auth') return;
    if (s.error === 'relogin' && (!active(s.settings)?.endpoint || active(s.settings)?.route === 'cloud')) return;
    this.waitForRefresh(s.settings.interval * 1000);
  }
  private waitForRefresh(delay: number): void {
    // Split long user-defined intervals to avoid overflowing a signed 32-bit platform timer.
    const slice = Math.min(delay, 2147483647);
    this.timer = setTimeout(() => {
      this.timer = -1;
      if (!this.visible || this.disposed) return;
      if (delay > slice) this.waitForRefresh(delay - slice);
      else void this.refresh();
    }, slice);
  }
  async show(): Promise<void> {
    if (this.disposed || (this.visible && this.loaded)) return;
    this.visible = true;
    await this.task(async token => {
      if (this.committing) await this.committing;
      const settings = await this.db.settings();
      token.check();
      this.state.settings = settings;
      this.loaded = true;
      this.syncWork();
      if (this.state.mode === 'demo') return;
      if (!settings.profiles.length || this.editing) { this.toSetup(); return; }
      await this.loadHome(token);
    }, true);
  }
  hide(): void {
    this.visible = false;
    this.reset();
    this.historyId++;
    this.state.loadingHistory = false;
    this.clearDiscovery();
    if (this.state.mode !== 'demo') this.state.status = this.state.sample.at ? 'cached' : 'starting';
  }
  dispose(): void {
    this.hide(); this.disposed = true; this.sessions.clear();
    this.redraw = () => {};
  }
  private toSetup(): void {
    this.state.mode = 'setup';
    this.state.status = 'setup';
    this.historyId++;
    this.state.loadingHistory = false;
  }
  setup(): void {
    if (!this.visible || !this.loaded || this.committing) return;
    this.reset(); this.editing = true; this.toSetup(); this.clearDiscovery();
  }
  clearDiscovery(): void {
    this.candidate = undefined;
    this.state.devices = [];
    if (this.state.mode === 'setup' && this.state.error !== 'storage') this.state.error = '';
    this.emit();
  }
  demo(elevated: boolean = false): void {
    if (!this.visible || this.committing) return;
    this.reset(); this.clearDiscovery(); this.historyId++;
    this.state.mode = 'demo';
    this.state.status = 'demo';
    this.state.demoElevated = elevated;
    this.state.metric = 2;
    this.state.archiveError = false;
    this.state.loadingHistory = false;
    this.state.sample = example(Date.now(), elevated);
    this.state.trend = exampleTrend(this.state.metric, this.state.period, this.state.sample.at, elevated);
    this.emit();
  }
  async home(): Promise<void> {
    if (this.committing) return;
    this.editing = false;
    this.clearDiscovery();
    await this.task(token => this.loadHome(token), true);
  }
  private async loadHome(token: Cancellation): Promise<void> {
    const s = this.state;
    this.historyId++;
    s.trend = new Trend();
    s.sample = new Sample();
    s.archiveError = false;
    const profile = active(s.settings);
    if (!profile) { this.toSetup(); return; }
    s.mode = 'home';
    s.status = s.settings.enabled ? 'checking' : 'paused';
    this.emit();
    try {
      const cached = await this.db.latest(profile.key);
      token.check();
      s.sample = cached;
      if (cached.at && s.settings.enabled) s.status = 'cached';
    } catch (_) { token.check(); s.archiveError = true; }
    void this.history();
    if (s.settings.enabled) await this.poll(token);
  }
  async refresh(): Promise<void> {
    if (this.state.busy || this.state.mode !== 'home' || !this.state.settings.enabled || !this.loaded) return;
    await this.task(token => this.poll(token), true);
  }
  private async poll(token: Cancellation): Promise<void> {
    const config = this.state.settings;
    const p = active(config);
    if (!p || !config.enabled) return;
    const sample = await this.sources.read(p, this.sessions.get(p.key), token);
    token.check();
    if (sample.device && !p.device) {
      const updated = copySettings(config);
      const item = active(updated);
      if (item) item.device = sample.device;
      await this.save(updated, token);
    }
    await this.accept(sample, token);
  }
  private async accept(sample: Sample, token: Cancellation): Promise<void> {
    token.check();
    const s = this.state;
    s.status = hasData(sample) ? 'live' : 'warming';
    s.sample = sample;
    s.archiveError = false;
    this.emit();
    try {
      await this.db.record(s.settings, sample);
      token.check();
      this.notify.update();
      await this.history();
    } catch (_) { token.check(); s.archiveError = true; }
  }
  async focus(metric: number, period: number): Promise<void> {
    if (!this.visible || !METRICS[metric] || !WINDOWS[period] || this.state.mode === 'setup') return;
    this.state.metric = metric;
    this.state.period = period;
    this.state.trend = new Trend();
    if (this.state.mode === 'demo') {
      this.state.trend = exampleTrend(metric, period, this.state.sample.at, this.state.demoElevated);
      this.emit(); return;
    }
    await this.history();
  }
  private async history(): Promise<void> {
    const s = this.state;
    if (s.mode !== 'home' || !this.visible) return;
    const id = ++this.historyId;
    s.loadingHistory = true;
    this.emit();
    try {
      const result = await this.db.trend(s.settings.selected, s.metric, s.period, Date.now());
      if (this.visible && this.historyId === id) s.trend = result;
    } catch (_) {
      if (this.historyId === id) s.archiveError = true;
    } finally {
      if (this.historyId === id) { s.loadingHistory = false; this.emit(); }
    }
  }
  private async save(settings: Settings, token: Cancellation, remove: string = ''): Promise<void> {
    token.check();
    if (this.committing) throw new AirError('storage');
    const promise = this.db.save(settings, remove);
    this.committing = promise;
    try {
      this.state.settings = await promise;
      this.syncWork();
      if (remove) this.sessions.delete(remove);
      this.notify.update();
    } catch (_) { throw new AirError('storage'); }
    finally { this.committing = undefined; }
    token.check();
  }
  async chooseRoute(key: string, route: Route): Promise<void> {
    if (!this.loaded || this.state.busy || this.state.mode !== 'setup') return;
    const config = copySettings(this.state.settings);
    const item = config.profiles.find(p => p.key === key);
    if (!item || !item.endpoint || !item.cloud) return;
    if (route === 'cloud' && !this.sessions.has(key)) {
      this.state.error = 'relogin';
      this.emit();
      return;
    }
    item.route = route;
    config.selected = key;
    this.clearDiscovery();
    await this.task(async token => {
      await this.save(config, token);
      this.editing = false;
      await this.loadHome(token);
    }, true);
  }
  async configure(interval: number, widgetPoll: boolean,
    minutes: number = this.state.settings.backgroundMinutes,
    foregroundUnit: number = this.state.settings.foregroundUnit,
    backgroundUnit: number = this.state.settings.backgroundUnit): Promise<void> {
    if (!this.loaded || this.state.busy || this.state.mode !== 'setup') return;
    if (!validSeconds(interval, false) || (minutes !== 0 && !validSeconds(minutes * 60, true))) return;
    const value = copySettings(this.state.settings);
    value.foregroundUnit = savedUnit(interval, foregroundUnit, false);
    value.backgroundUnit = savedUnit(minutes * 60, backgroundUnit, true);
    value.backgroundMinutes = minutes;
    value.interval = interval; value.widgetPoll = widgetPoll;
    await this.task(t => this.save(value, t));
  }
  async enable(enabled: boolean): Promise<void> {
    if (this.committing || !this.loaded || this.state.mode !== 'home') return;
    const config = copySettings(this.state.settings);
    config.enabled = enabled;
    await this.task(async token => {
      await this.save(config, token);
      await this.loadHome(token);
    }, true);
  }
  async select(key: string): Promise<void> {
    if (this.committing || !this.loaded || this.state.mode === 'demo') return;
    const config = copySettings(this.state.settings);
    if (!config.profiles.some(p => p.key === key)) return;
    this.clearDiscovery();
    this.editing = false;
    config.selected = key;
    await this.task(async token => {
      if (key !== this.state.settings.selected) await this.save(config, token);
      await this.loadHome(token);
    }, true);
  }
  async rename(key: string, name: string): Promise<void> {
    if (this.state.busy || this.state.mode !== 'setup' || !nameFor(name)) return;
    const config = copySettings(this.state.settings);
    const item = config.profiles.find(p => p.key === key);
    if (!item) return;
    item.name = nameFor(name);
    await this.task(t => this.save(config, t));
  }
  async remove(key: string): Promise<void> {
    if (this.state.busy || this.state.mode !== 'setup') return;
    const config = copySettings(this.state.settings);
    config.profiles = config.profiles.filter(p => p.key !== key);
    if (config.selected === key) config.selected = config.profiles[0]?.key || '';
    if (!config.profiles.length) { config.widgetPoll = false; config.backgroundMinutes = 0; }
    await this.task(async t => {
      await this.save(config, t, key);
      this.clearDiscovery();
      this.state.sample = new Sample();
      this.state.trend = new Trend();
    });
  }
  logout(key: string): void {
    if (this.state.mode !== 'setup' || this.state.busy) return;
    this.sessions.delete(key);
    this.clearDiscovery();
  }
  async connect(address: string, alias: string): Promise<void> {
    if (this.state.busy || this.state.mode !== 'setup') return;
    this.clearDiscovery();
    await this.task(async t => {
      const url = endpoint(address);
      const sample = await this.sources.lan(url, t);
      t.check();
      await this.attach(t, sample, alias, url);
    }, true);
  }
  async discover(region: Region, user: string, password: string): Promise<void> {
    if (this.state.busy || this.state.mode !== 'setup') return;
    this.clearDiscovery();
    await this.task(async t => {
      const a = new Account(region, user, password);
      const found = await this.sources.discover(a, t);
      t.check();
      this.state.devices = found;
      this.candidate = a;
    });
  }
  async link(id: string, alias: string): Promise<void> {
    if (this.state.busy || this.state.mode !== 'setup') return;
    const a = this.candidate;
    const found = this.state.devices.find(d => d.device === id);
    if (!a || !found) return;
    await this.task(async t => {
      const sample = await this.sources.cloud(a, found, t);
      t.check();
      await this.attach(t, sample, alias, '', found, a);
    }, true);
  }
  private async attach(token: Cancellation, sample: Sample, alias: string, url: string,
    discovery?: Discovered, account?: Account): Promise<void> {
    const config = copySettings(this.state.settings);
    let p = config.profiles.find(item => sample.device && item.device === sample.device);
    const byURL = url ? config.profiles.find(item => item.endpoint === url) : undefined;
    if (byURL) {
      if ((byURL.device && byURL.device !== sample.device) || (p && p.key !== byURL.key)) throw new AirError('changed');
      p = byURL;
    }
    if (!p) {
      if (config.profiles.length >= DEVICES_MAX) throw new AirError('limit');
      p = new Profile(); p.key = this.newKey();
      p.name = sample.name || discovery?.name || (sample.device ? 'DAIKIN · ' + sample.device.slice(-6).toUpperCase() : 'DAIKIN');
      config.profiles.push(p);
    }
    p.name = nameFor(alias) || p.name;
    p.device = sample.device;
    if (url) p.endpoint = url;
    if (account && discovery) { p.region = account.region; p.cloud = true; p.wire = discovery.wire; }
    if (p.cloud && p.endpoint) p.route = account ? 'cloud' : 'lan';
    config.selected = p.key;
    await this.save(config, token);
    if (account) this.sessions.set(p.key, account);
    this.candidate = undefined;
    this.editing = false;
    this.state.devices = [];
    this.state.mode = 'home';
    this.state.trend = new Trend();
    // A manual connection test is one shot. Only the monitor switch may restart polling.
    if (config.enabled) await this.accept(sample, token);
    else await this.loadHome(token);
  }
}
