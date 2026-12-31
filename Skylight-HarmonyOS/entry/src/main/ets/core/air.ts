// Shared by ArkUI, the service card and the offline tests. No platform calls here.
export type Tone = 'good' | 'watch' | 'high' | 'none';
export type Link = 'lan' | 'cloud';
export type Region = 'cn' | 'us';
export type Wire = 'json' | 'msgpack';
export type ErrorKey = 'address' | 'offline' | 'timeout' | 'invalid' | 'credentials' | 'denied' |
  'noDevices' | 'changed' | 'cancelled' | 'storage' | 'empty' | 'relogin' | 'limit' | 'redirect' | 'auth';

export class AirError extends Error {
  key: ErrorKey;
  constructor(key: ErrorKey) {
    super(key);
    this.name = 'AirError';
    this.key = key;
  }
}
export function errorKey(error: unknown): ErrorKey {
  return error instanceof AirError ? error.key : 'offline';
}
export class Band {
  max: number;
  zh: string;
  en: string;
  tone: Tone;
  constructor(max: number, zh: string, en: string, tone: Tone) {
    this.max = max; this.zh = zh; this.en = en; this.tone = tone;
  }
}
export class Metric {
  id: string;
  zh: string;
  en: string;
  unit: string;
  decimals: number;
  scale: number;
  bands: Band[];
  constructor(id: string, zh: string, en: string, unit: string, decimals: number, scale: number, bands: Band[]) {
    this.id = id; this.zh = zh; this.en = en; this.unit = unit; this.decimals = decimals;
    this.scale = scale; this.bands = bands;
  }
}
const beyond = Number.POSITIVE_INFINITY;
function particles(a: number, b: number, c: number, d: number, e: number): Band[] {
  return [new Band(a, '优', 'Great', 'good'), new Band(b, '良', 'Good', 'good'),
    new Band(c, '轻度', 'Light', 'watch'), new Band(d, '中度', 'Moderate', 'watch'),
    new Band(e, '重度', 'Heavy', 'high'), new Band(beyond, '严重', 'Severe', 'high')];
}
// Keep the Mac dashboard order and inclusive upper bounds. These are display bands, not a daily AQI.
export const METRICS: Metric[] = [
  new Metric('pm25', 'PM2.5', 'PM2.5', 'µg/m³', 0, 250, particles(35, 60, 115, 150, 250)),
  new Metric('pm10', 'PM10', 'PM10', 'µg/m³', 0, 420, particles(50, 120, 250, 350, 420)),
  new Metric('co2', 'CO₂', 'CO₂', 'ppm', 0, 2500, [new Band(1000, '舒适', 'Good', 'good'),
    new Band(1500, '偏高', 'Elevated', 'watch'), new Band(beyond, '建议通风', 'Ventilate', 'high')]),
  new Metric('temperature', '温度', 'Temp', '°C', 1, 40, [new Band(18, '偏凉', 'Cool', 'watch'),
    new Band(26, '舒适', 'Good', 'good'), new Band(beyond, '偏热', 'Warm', 'watch')]),
  new Metric('humidity', '湿度', 'Humidity', '%', 1, 100, [new Band(40, '偏干', 'Dry', 'watch'),
    new Band(60, '舒适', 'Good', 'good'), new Band(beyond, '偏湿', 'Humid', 'watch')]),
  new Metric('tvoc', 'TVOC', 'TVOC', 'ppb', 0, 1000, [new Band(300, '参考内', 'Normal', 'good'),
    new Band(beyond, '建议通风', 'Ventilate', 'watch')])
];
export const INTERVALS: number[] = [5, 15, 30, 60, 300];
export const DAY = 86400000;
export const BUCKET = 300000;
export const ALL_TIME = 4;
// The fifth duration is used only by the offline tour; a live all-time chart fits its actual samples.
export const WINDOWS: number[] = [DAY, 7 * DAY, 30 * DAY, 182 * DAY, 365 * DAY];
export const STEPS: number[] = [BUCKET, 6 * BUCKET, 24 * BUCKET, DAY / 2, DAY];
export const DEVICES_MAX = 12;
export type Route = 'auto' | 'lan' | 'cloud';
export const BACKGROUND_MINUTES: number[] = [5, 10, 20, 30, 60];
export const UNITS: number[] = [1, 60, 3600, 86400];
export const MAX_SECONDS = 30 * 86400;
export function validSeconds(seconds: number, background: boolean): boolean {
  return Number.isSafeInteger(seconds) && seconds <= MAX_SECONDS &&
    (background ? seconds >= 300 && seconds % 60 === 0 : seconds >= 1);
}
export function customSeconds(raw: string, unit: number, background: boolean): number {
  if (!UNITS.includes(unit) || (background && unit === 1) || !/^\d{1,7}$/.test(raw.trim())) return 0;
  const seconds = Number(raw) * unit;
  return validSeconds(seconds, background) ? seconds : 0;
}
// Zero marks a preset. Preserve a user's choice of units even when 60 s equals a 1 min preset.
export function savedUnit(seconds: number, raw: unknown, background: boolean): number {
  if (!validSeconds(seconds, background)) return 0;
  if (typeof raw === 'number' && UNITS.includes(raw) && (!background || raw >= 60) && seconds % raw === 0) return raw;
  if (background ? BACKGROUND_MINUTES.includes(seconds / 60) : INTERVALS.includes(seconds)) return 0;
  return bestUnit(seconds);
}
export function bestUnit(seconds: number): number {
  if (seconds > 0 && seconds % 86400 === 0) return 86400;
  if (seconds > 0 && seconds % 3600 === 0) return 3600;
  return seconds > 0 && seconds % 60 === 0 ? 60 : 1;
}
export function shortBackground(minutes: number): boolean {
  return minutes >= 5 && minutes < 20;
}
export class Profile {
  route: Route = 'auto';
  key: string = '';
  name: string = '';
  endpoint: string = '';
  device: string = '';
  region: Region = 'cn';
  cloud: boolean = false;
  wire: Wire = 'json';
}
export class Settings {
  profiles: Profile[] = [];
  selected: string = '';
  enabled: boolean = true;
  backgroundMinutes: number = 0;
  widgetPoll: boolean = false;
  interval: number = 30;
  foregroundUnit: number = 0;
  backgroundUnit: number = 0;
  revision: number = 0;
}
export class Sample {
  at: number = 0;
  source: Link = 'lan';
  device: string = '';
  values: (number | null)[] = [null, null, null, null, null, null];
  name: string = '';
}
export function hasData(sample: Sample): boolean {
  return sample.values.some(v => typeof v === 'number' && Number.isFinite(v));
}
export function label(index: number, en: boolean): string {
  return en ? METRICS[index].en : METRICS[index].zh;
}
export function displayValue(index: number, value: number | null): string {
  return value === null || !Number.isFinite(value) ? '—' : value.toFixed(METRICS[index].decimals);
}
export function band(index: number, value: number | null): Band {
  const fallback = new Band(0, '等待数据', 'No data', 'none');
  if (value === null || !Number.isFinite(value)) return fallback;
  return METRICS[index].bands.find(b => value <= b.max) ?? fallback;
}
export function fraction(index: number, value: number | null): number {
  return value === null ? 0 : Math.min(1, Math.max(0, value / METRICS[index].scale));
}
export function compactId(raw: unknown): string {
  if (typeof raw !== 'string' || !/^(?:[a-fA-F0-9]{12}|(?:[a-fA-F0-9]{2}[:-]){5}[a-fA-F0-9]{2})$/.test(raw)) return '';
  return raw.replace(/[:-]/g, '').toLowerCase();
}
export function nameFor(text: unknown): string {
  return typeof text === 'string' ? Array.from(text.replace(/[\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]/g, '').trim()).slice(0, 32).join('') : '';
}
// Numeric private addresses only: no DNS, paths, credentials, proxy, loopback or public hosts.
export function endpoint(raw: string): string {
  const parts = /^(?:(https?):\/\/)?(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(?::([1-9]\d{0,4}))?\/?$/i.exec(raw.trim());
  if (!parts) throw new AirError('address');
  const bytes = parts.slice(2, 6).map(Number);
  if (bytes.some((n, i) => n > 255 || String(n) !== parts[i + 2]) ||
    !(bytes[0] === 10 || (bytes[0] === 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
      (bytes[0] === 192 && bytes[1] === 168)) || Number(parts[6]) > 65535) throw new AirError('address');
  return (parts[1] || 'http').toLowerCase() + '://' + bytes.join('.') + (parts[6] ? ':' + parts[6] : '');
}
export function shortAddress(value: string): string {
  return value.replace(/^http:\/\//, '');
}
export function active(s: Settings): Profile | undefined {
  return s.profiles.find(p => p.key === s.selected);
}
export function cardMinutes(s: Settings): number {
  const p = active(s);
  return s.enabled && p?.endpoint && p.route !== 'cloud' && shortBackground(s.backgroundMinutes) ?
    s.backgroundMinutes : 0;
}
export function sameDevice(p: Profile, s: Sample): boolean {
  return p.device === '' || p.device === s.device;
}
function object(raw: unknown): Record<string, unknown> {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new AirError('invalid');
  return raw as Record<string, unknown>;
}
// Whitelisting also prevents adding session credentials to persistent state by accident.
export function loadSettings(raw: string): Settings {
  if (!raw) return new Settings();
  const data = object(JSON.parse(raw));
  const s = new Settings();
  s.enabled = data.enabled === true;
  if (typeof data.backgroundMinutes === 'number' && validSeconds(data.backgroundMinutes * 60, true)) {
    s.backgroundMinutes = data.backgroundMinutes;
  }
  s.widgetPoll = data.widgetPoll === true;
  if (typeof data.interval === 'number' && validSeconds(data.interval, false)) {
    s.interval = data.interval;
    s.foregroundUnit = savedUnit(s.interval, data.foregroundUnit, false);
  }
  s.backgroundUnit = savedUnit(s.backgroundMinutes * 60, data.backgroundUnit, true);
  s.revision = Number.isSafeInteger(data.revision) && Number(data.revision) >= 0 ? Number(data.revision) : 0;
  if (!Array.isArray(data.profiles) || data.profiles.length > DEVICES_MAX) throw new AirError('storage');
  for (const rawProfile of data.profiles) {
    const item = object(rawProfile);
    const p = new Profile();
    if (typeof item.key !== 'string' || !/^[A-Za-z0-9-]{1,64}$/.test(item.key) ||
        s.profiles.some(q => q.key === item.key)) throw new AirError('storage');
    p.key = item.key;
    p.name = nameFor(item.name) || 'DAIKIN';
    p.endpoint = typeof item.endpoint === 'string' && item.endpoint ? endpoint(item.endpoint) : '';
    p.device = compactId(item.device);
    if (item.device && !p.device) throw new AirError('storage');
    p.region = item.region === 'us' ? 'us' : 'cn';
    p.cloud = item.cloud === true && !!p.device;
    if (item.route === 'lan' || item.route === 'cloud') p.route = item.route;
    p.wire = item.wire === 'msgpack' ? 'msgpack' : 'json';
    if (!p.endpoint && !p.cloud) throw new AirError('storage');
    s.profiles.push(p);
  }
  s.selected = s.profiles.find(p => p.key === data.selected)?.key || s.profiles[0]?.key || '';
  return s;
}
export function copySettings(settings: Settings): Settings {
  return loadSettings(JSON.stringify(settings));
}
export function loadSample(raw: string): Sample {
  if (!raw) return new Sample();
  const data = object(JSON.parse(raw));
  const sample = new Sample();
  if (!Array.isArray(data.values) || data.values.length !== METRICS.length ||
    typeof data.at !== 'number' || !Number.isSafeInteger(data.at) || data.at <= 0) throw new AirError('storage');
  sample.at = data.at;
  sample.source = data.source === 'cloud' ? 'cloud' : 'lan';
  sample.device = compactId(data.device);
  sample.values = data.values.map(v => typeof v === 'number' && Number.isFinite(v) ? v : null);
  return sample;
}
function pad(n: number): string { return n < 10 ? '0' + n : String(n); }
export function stamp(at: number, withDate: boolean = true, seconds: boolean = false): string {
  if (!at) return '—';
  const d = new Date(at);
  return (withDate ? pad(d.getMonth() + 1) + '/' + pad(d.getDate()) + ' ' : '') +
    pad(d.getHours()) + ':' + pad(d.getMinutes()) + (seconds ? ':' + pad(d.getSeconds()) : '');
}
export function dateLabel(at: number, period: number): string {
  const t = stamp(at);
  return period === 0 ? t.slice(6) : t.slice(0, 5);
}
