import { AirError, compactId, nameFor, Region, Sample, Wire } from './air';
import { BODY_LIMIT, decode, formatOf, fromUTF8, joinBytes, parseSample, query, utf8 } from './codec';

export class Account {
  region: Region;
  user: string;
  password: string;
  constructor(region: Region, user: string, password: string) {
    this.region = region;
    this.user = user.trim();
    this.password = password;
    if (!this.user || !this.password || this.user.length > 128 || password.length > 512 ||
      /[\x00-\x1f\x7f]/.test(this.user + password)) throw new AirError('credentials');
  }
}
export function broker(region: Region): string {
  return region === 'us' ? 'wss://mqtt.fjrcn.com/mqtt' : 'wss://mqtt.fjrcn.cn/mqtt';
}
export class Discovered {
  device: string;
  name: string;
  wire: Wire;
  constructor(device: string, name: string, wire: Wire) {
    this.device = device;
    this.name = name || 'DAIKIN · ' + device.slice(-6).toUpperCase();
    this.wire = wire;
  }
}
export class ExchangeResult {
  found: Discovered[] = [];
  sample?: Sample;
}
export class Packet {
  header: number;
  body: Uint8Array;
  constructor(header: number, body: Uint8Array) { this.header = header; this.body = body; }
}
export function packet(header: number, body: Uint8Array): Uint8Array {
  let remaining = body.length;
  const prefix = [header];
  do {
    const value = remaining % 128;
    remaining = Math.floor(remaining / 128);
    prefix.push(value | (remaining > 0 ? 128 : 0));
  } while (remaining > 0);
  return joinBytes([new Uint8Array(prefix), body]);
}
export function field(value: string): Uint8Array {
  const data = utf8(value);
  if (data.length > 65535) throw new AirError('invalid');
  return joinBytes([new Uint8Array([data.length >> 8, data.length & 255]), data]);
}
// MQTT frames can span WebSocket messages or arrive concatenated. Grow geometrically; cap both
// an individual frame and the total work of one short-lived query.
export class Reader {
  private bytes: Uint8Array = new Uint8Array(512);
  private size = 0;
  private total = 0;
  private packets = 0;
  push(chunk: Uint8Array): Packet[] {
    this.total += chunk.length;
    if (chunk.length === 0 || this.total > 2 * 1024 * 1024 ||
        this.size + chunk.length > 1024 * 1024) throw new AirError('invalid');
    if (this.bytes.length < this.size + chunk.length) {
      const next = new Uint8Array(Math.max(this.bytes.length * 2, this.size + chunk.length));
      next.set(this.bytes.subarray(0, this.size));
      this.bytes = next;
    }
    this.bytes.set(chunk, this.size);
    this.size += chunk.length;
    const result: Packet[] = [];
    let at = 0;
    while (at + 2 <= this.size) {
      let i = at + 1, n = 0, mul = 1, complete = false;
      while (i < this.size) {
        const b = this.bytes[i++];
        n += (b & 127) * mul;
        if (n > BODY_LIMIT + 2048) throw new AirError('invalid');
        if (!(b & 128)) { complete = true; break; }
        if (i - at > 4) throw new AirError('invalid');
        mul *= 128;
      }
      if (!complete || i + n > this.size) break;
      if (++this.packets > 160) throw new AirError('invalid');
      result.push(new Packet(this.bytes[at], this.bytes.slice(i, i + n)));
      at = i + n;
    }
    if (at) { this.bytes.copyWithin(0, at, this.size); this.size -= at; }
    return result;
  }
}
export function prefix(user: string): string {
  let hex = '';
  for (const byte of utf8(user)) hex += byte.toString(16).padStart(2, '0');
  return 'phicomm/v2/u_' + hex;
}
// One exchange = one clean session. Never reuse the client ID of another app or device.
// Discovery has a short quiet window. Reading an already selected device needs no discovery.
export class Exchange {
  private scope: string;
  private root: string;
  private target?: Discovered;
  private nonce: string;
  private phase: 'auth' | 'sub' | 'data' = 'auth';
  private reader = new Reader();
  readonly result = new ExchangeResult();
  constructor(user: string, nonce: string, target?: Discovered) {
    if (!/^[A-Za-z0-9_-]{8,14}$/.test(nonce) ||
        (target && (!target.device || compactId(target.device) !== target.device))) throw new AirError('invalid');
    this.scope = prefix(user);
    this.nonce = nonce;
    this.target = target;
    this.root = this.scope + (target ? '/daikin/' + target.device : '/discovery');
  }
  connect(a: Account): Uint8Array {
    return packet(0x10, joinBytes([field('MQTT'), new Uint8Array([4, 0xc2, 0, 15]),
      field('skylight-' + this.nonce), field(a.user), field(a.password)]));
  }
  receive(bytes: Uint8Array, now: number): Uint8Array[] {
    const out: Uint8Array[] = [];
    for (const p of this.reader.push(bytes)) {
      if (this.phase === 'auth') {
        if (p.header !== 0x20 || p.body.length !== 2 || p.body[0] !== 0) throw new AirError('invalid');
        if (p.body[1] !== 0) throw new AirError(p.body[1] >= 4 ? 'credentials' : 'offline');
        this.phase = 'sub';
        out.push(packet(0x82, joinBytes([new Uint8Array([0, 1]),
          field(this.root + (this.target ? '/#' : '/+')), new Uint8Array([0])])));
      } else if (p.header === 0x90 && this.phase === 'sub') {
        if (p.body.length !== 3 || p.body[0] !== 0 || p.body[1] !== 1) throw new AirError('invalid');
        if (p.body[2] !== 0) throw new AirError('denied');
        this.phase = 'data';
        if (this.target) {
          out.push(packet(0x32, joinBytes([field(this.root + '/command'), new Uint8Array([0, 2]),
            query(this.nonce, this.target.wire)])));
        }
      } else if ((p.header >> 4) === 3) {
        // MQTT permits a PUBLISH before SUBACK. Do not expose results until the SUBACK succeeds.
        this.publish(p, now);
      } else if (p.header === 0x40 && p.body.length === 2) {
        continue;
      } else throw new AirError('invalid');
    }
    return out;
  }
  ready(): boolean {
    return this.phase === 'data' && (!!this.result.sample || this.result.found.length > 0);
  }
  finish(): ExchangeResult {
    if (this.ready()) return this.result;
    if (!this.target && this.phase === 'data') throw new AirError('noDevices');
    throw new AirError('timeout');
  }
  private publish(p: Packet, now: number): void {
    if ((p.header & 6) !== 0 || p.body.length < 2) throw new AirError('invalid');
    const size = p.body[0] * 256 + p.body[1];
    if (!size || size > 1536 || size + 2 > p.body.length) throw new AirError('invalid');
    const topic = fromUTF8(p.body.subarray(2, 2 + size));
    if (!topic.startsWith(this.root + '/')) return;
    const suffix = topic.slice(this.root.length + 1);
    const payload = p.body.subarray(2 + size);
    const retained = (p.header & 1) === 1;
    if (!this.target) {
      if (compactId(suffix) !== suffix || !suffix || this.result.found.length >= 48 ||
        this.result.found.some(d => d.device === suffix)) return;
      try {
        const data = decode(payload);
        if (typeof data.model !== 'string' || !/^(DAIKIN|BRY88)/i.test(data.model)) return;
        const advertised = compactId(data.device_id);
        if (advertised && advertised !== suffix) return;
        this.result.found.push(new Discovered(suffix, nameFor(data.name), formatOf(payload)));
      } catch (_) { /* A malformed discovery record cannot block another device. */ }
      return;
    }
    // Availability alone, retained speeds/readings, and unrelated responses are not a new sample.
    if (retained || (suffix !== 'state' && suffix !== 'result')) return;
    const data = decode(payload);
    if (suffix === 'result' && (this.phase !== 'data' || data.request_id !== this.nonce || data.code !== 'ok')) return;
    const sample = parseSample(data, 'cloud', now);
    if (sample.device && sample.device !== this.target.device) throw new AirError('changed');
    sample.device = this.target.device;
    this.result.sample = sample;
  }
}
