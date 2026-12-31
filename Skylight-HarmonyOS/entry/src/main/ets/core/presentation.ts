import { active, bestUnit, DAY, ErrorKey, METRICS, stamp, Tone } from './air';
import { Screen } from './controller';
import { Trend } from './history';

const messages: Record<ErrorKey, string[]> = {
  address: ['请输入局域网 IPv4 地址，可带端口，例如 192.168.1.20。', 'Enter a private IPv4 address, optionally with a port.'],
  offline: ['连接中断。请检查传感器电源和网络。', 'Offline. Check sensor power and network.'],
  timeout: ['读取超时，请检查网络后重试。', 'Timed out. Check the connection and try again.'],
  invalid: ['未收到有效的传感器响应，请检查地址和固件版本。', 'Unexpected response. Check the address and firmware.'],
  credentials: ['请检查节点、MQTT 用户名与密码。', 'Check your region, MQTT username and password.'],
  denied: ['该账号无权订阅设备，请检查云端授权。', 'This account cannot subscribe. Check device access.'],
  noDevices: ['这个节点没有发现大金设备，请检查设备是否已接入该账号。', 'No Daikin sensor found. Check your account and region.'],
  changed: ['设备标识不匹配，已停止写入。请检查 IP 或重新添加设备。', 'Sensor identity changed. Check the IP or pair again.'],
  cancelled: ['已取消', 'Cancelled'],
  storage: ['无法读写本机数据，请检查剩余空间后重试。', 'Local storage unavailable. Check free space and retry.'],
  empty: ['设备尚未返回读数。', 'Waiting for the sensor.'],
  relogin: ['云端会话已结束，请在设备设置里重新登录。', 'Sign in to IoTCloud again in device settings.'],
  limit: ['已达到设备数量上限，请先移除不用的设备。', 'Device limit reached. Remove an unused sensor first.'],
  redirect: ['局域网地址发生跳转，已拒绝访问。', 'Redirect blocked. Use a direct sensor address.'],
  auth: ['这台设备要求网页认证。请改用 IoTCloud。', 'This sensor requires HTTP credentials. Try IoTCloud.']
};
export function reason(key: string, english: boolean): string {
  return (messages[key as ErrorKey] || messages.offline)[english ? 1 : 0];
}
export function unitText(unit: number, en: boolean): string {
  if (unit === 86400) return en ? 'd' : '天';
  if (unit === 3600) return en ? 'hr' : '小时';
  if (unit === 60) return en ? 'min' : '分钟';
  return en ? 'sec' : '秒';
}
export function intervalText(seconds: number, en: boolean, unit: number = 0): string {
  if (!seconds) return en ? 'Off' : '关闭';
  const u = unit || bestUnit(seconds);
  return (seconds / u).toString() + ' ' + unitText(u, en);
}
export function periodText(index: number, en: boolean): string {
  return (en ? ['24h', '7d', '30d', '6 mo', 'All'] : ['24h', '7天', '30天', '6个月', '全部'])[index];
}
export function appTitle(en: boolean): string {
  return en ? 'Skylight Air' : 'Skylight · 空气';
}
export function deviceTitle(s: Screen, en: boolean): string {
  if (s.mode === 'demo') return en ? 'Living room' : '客厅';
  return active(s.settings)?.name || appTitle(en);
}
export function sourceText(s: Screen, en: boolean): string {
  if (s.mode === 'demo') return en ? 'Sample data' : '示例数据';
  if (s.status === 'paused') return en ? 'Paused' : '已暂停';
  if (s.status === 'offline') return en ? 'Offline' : '离线';
  if (s.status === 'warming') return en ? 'Warming up' : '等待读数';
  if (s.status === 'cached') return en ? 'Last reading' : '上次读数';
  if (s.status !== 'live') return en ? 'Connecting' : '连接中';
  return s.sample.source === 'lan' ? (en ? 'LAN' : '局域网') : 'IoTCloud';
}
export function sampledText(s: Screen, en: boolean): string {
  if (!s.sample.at) return en ? 'No samples' : '尚未采样';
  if (s.mode === 'demo') return en ? 'Offline preview' : '离线体验';
  const live = s.status === 'live';
  return (live ? (en ? 'Updated ' : '更新于 ') : (en ? 'Last response ' : '上次响应 ')) +
    stamp(s.sample.at, !live, live);
}
export function twoPanes(width: number, height: number): boolean {
  // A landscape phone or a small tablet can fit two 140 vp tiles and a readable plot.
  // Keep large portrait windows stacked, even if their short side is over 920 vp.
  if (height <= 0) return width >= 920;
  return width >= 920 ? width >= height : width >= 720 && width >= 1.2 * height;
}
export function compactPanes(width: number, height: number): boolean {
  return twoPanes(width, height) && (width < 920 || (height > 0 && height < 670));
}
export function columns(width: number, height: number = 0): number {
  return width < 310 ? 1 : width >= 600 && !twoPanes(width, height) ? 3 : 2;
}
export function pagePadding(width: number): number {
  return width >= 920 ? 28 : width >= 600 ? 22 : width >= 360 ? 16 : 10;
}

export function chartRGB(tone: Tone, dark: boolean): string {
  if (tone === 'watch') return dark ? '255,188,123' : '184,112,38';
  if (tone === 'high') return dark ? '255,145,151' : '194,79,82';
  return dark ? '99,214,177' : '47,145,116';
}

export class Scale {
  low: number;
  high: number;
  left: number = 2;
  right: number;
  top: number = 9;
  bottom: number;
  tick: number;
  private start: number;
  private end: number;
  constructor(t: Trend, width: number, height: number, metric: number) {
    // Fit the plotted bucket means. Individual extrema stay in the footer and callout.
    let min = t.points.length ? t.points[0].value : 0;
    let max = min;
    for (const p of t.points) {
      min = Math.min(p.value, min);
      max = Math.max(p.value, max);
    }
    const decimal = METRICS[metric].decimals > 0;
    const floor = decimal ? 0.8 : 2;
    const span = Math.max(max - min, floor);
    this.low = Math.max(min >= 0 ? 0 : -Infinity, min - 0.22 * span);
    this.high = Math.max(this.low + floor * 0.5, max + 0.20 * span);
    this.bottom = Math.max(30, height - 25);
    this.start = t.start;
    this.end = Math.max(t.end, t.start + 1);
    const digits = Math.max(1, Math.floor(Math.log10(Math.max(1, Math.abs(this.low), this.high))) + 1);
    const target = Math.max(decimal ? 0.1 : 1, (this.high - this.low) /
      Math.max(3, Math.min(6, Math.floor((this.bottom - this.top) / 23))));
    const power = Math.pow(10, Math.floor(Math.log10(target)));
    const ratio = target / power;
    this.tick = power * (ratio < 1.5 ? 1 : ratio < 3.5 ? 2 : ratio < 7.5 ? 5 : 10);
    this.right = Math.max(this.left + 1, width - 17 -
      (digits + (this.tick < 1 ? 2 : 0) + (this.low < 0 ? 1 : 0)) * (width >= 420 ? 10 : 8));
  }
  x(t: number): number {
    return this.left + Math.max(0, Math.min(1, (t-this.start) / (this.end-this.start))) * (this.right-this.left);
  }
  y(v: number): number {
    return this.bottom - (v-this.low)/(this.high-this.low)*(this.bottom-this.top);
  }
  ratio(x: number): number { return (x - this.left) / (this.right - this.left); }
  times(): number[] {
    const span = this.end - this.start;
    const count = Math.max(2, Math.min(6, Math.floor((this.right - this.left) / (span > 90 * DAY ? 87 : 68))));
    const hour = 3600000;
    const units = [1000,5000,15000,30000,60000,300000,600000,900000,1800000,hour,2*hour,3*hour,4*hour,6*hour,
      8*hour,12*hour,DAY,2*DAY,3*DAY,5*DAY,7*DAY,10*DAY,14*DAY];
    const dates: number[] = [];
    if (span > 90 * DAY) {
      const d = new Date(this.start);
      const months = Math.max(1, Math.round(span / (30.44 * DAY * count)));
      let month = Math.ceil((d.getMonth() + d.getFullYear() * 12) / months) * months;
      for (let i = 0; i < count + 3; i++) {
        const at = new Date(Math.floor(month / 12), month % 12, 1).getTime();
        if (at > this.end) break;
        if (at > this.start) dates.push(at);
        month += months;
      }
    } else {
      const candidate = units.find(s => s >= span / (count + 0.5)) || Math.ceil(span / (DAY * count)) * DAY;
      const step = span > 2 * DAY ? Math.max(DAY, candidate) : candidate;
      const offset = new Date(this.start).getTimezoneOffset() * 60000;
      const first = Math.floor((this.start - offset) / step) * step + offset + step;
      for (let at = first; at <= this.end; at += step) dates.push(at);
    }
    return dates;
  }
  axisTime(at: number): string {
    const span = this.end - this.start;
    if (span < 300000) return stamp(at, false, true);
    if (span <= 2 * DAY) return stamp(at, false);
    if (span <= 90 * DAY) return stamp(at).slice(0,5);
    return new Date(at).getFullYear().toString() + '/' + stamp(at).slice(0,2);
  }
}

// A monotone cubic uses flat tangents at corners and extrema. It never creates a spike
// or a threshold crossing not present in the measured data.
export function tangent(left: number, right: number): number {
  if (left * right <= 0) return 0;
  return 2 * left * right / (left + right);
}

export class Bubble {
  x: number;
  y: number;
  w: number;
  h: number;
  constructor(width: number, height: number, x: number, y: number, details: boolean) {
    const wide = width >= 420;
    const inset = 6;
    const gap = wide ? 18 : 14;
    this.w = Math.min(width - 2 * inset, wide ? 222 : 181);
    this.h = (wide ? 74 : 62) + (details ? (wide ? 23 : 19) : 0);
    this.x = x + gap;
    this.y = y - this.h / 2 - 4;
    if (this.x + this.w > width - inset) {
      this.x = x - gap - this.w;
      if (this.x < inset) {
        // A narrow phone may have no room on either side. Move above or below the finger.
        this.x = Math.max(inset, Math.min(width - this.w - inset, x - this.w / 2));
        this.y = y > height / 2 ? y - gap - this.h : y + gap;
        if (this.h > height / 2 - inset - 2) this.h = height / 2 - inset - 2;
      }
    }
    this.y = Math.max(inset, Math.min(this.y, height - inset - this.h));
  }
}

export function cardRadius(physicalVp: number, width: number): number {
  if (physicalVp > 0 && Number.isFinite(physicalVp)) {
    // Keep the smallest tiles clear of their content even on large-radius displays.
    return Math.min(physicalVp, width < 360 ? 26 : 36);
  }
  return width >= 600 ? 28 : (width >= 360 ? 22 : 18);
}
