import { AirError, compactId, Link, METRICS, nameFor, Sample, Wire } from './air';

export const BODY_LIMIT = 512 * 1024;
type Dict = Record<string, unknown>;

export function joinBytes(chunks: Uint8Array[]): Uint8Array {
  let length = 0;
  for (const piece of chunks) length += piece.length;
  const out = new Uint8Array(length);
  let at = 0;
  for (const piece of chunks) { out.set(piece, at); at += piece.length; }
  return out;
}
export function utf8(text: string): Uint8Array {
  // encodeURIComponent rejects unmatched surrogates.
  const encoded = encodeURIComponent(text);
  const out = new Uint8Array(encoded.length);
  let count = 0;
  for (let i = 0; i < encoded.length; i++) {
    if (encoded[i] === '%') {
      out[count++] = parseInt(encoded.slice(i + 1, i + 3), 16);
      i += 2;
    } else out[count++] = encoded.charCodeAt(i);
  }
  return out.slice(0, count);
}
export function fromUTF8(bytes: Uint8Array): string {
  // No Node/DOM dependency. Decode ASCII runs cheaply and validate multibyte sequences.
  let text = '';
  let start = 0;
  for (let i = 0; i < bytes.length;) {
    const c = bytes[i++];
    if (c < 128) {
      if (i - start >= 1024) {
        text += String.fromCharCode(...bytes.subarray(start, i)); start = i;
      }
      continue;
    }
    text += String.fromCharCode(...bytes.subarray(start, i - 1));
    if (c < 194 || c > 244) throw new AirError('invalid');
    const count = c < 224 ? 1 : c < 240 ? 2 : 3;
    let cp = c & (63 >> count);
    if (i + count > bytes.length) throw new AirError('invalid');
    for (let j = 0; j < count; j++) {
      const b = bytes[i++];
      if ((b & 192) !== 128) throw new AirError('invalid');
      cp = cp * 64 + (b & 63);
    }
    if ((count === 2 && cp < 2048) || (count === 3 && cp < 65536) ||
      (cp >= 0xd800 && cp <= 0xdfff) || cp > 0x10ffff) throw new AirError('invalid');
    text += String.fromCodePoint(cp);
    start = i;
  }
  return text + String.fromCharCode(...bytes.subarray(start));
}
function map(value: unknown): Dict | undefined {
  return value !== null && typeof value === 'object' && !Array.isArray(value) && !(value instanceof Uint8Array)
    ? value as Dict : undefined;
}
class PackReader {
  private offset = 0;
  private remaining = 32768;
  private bytes: Uint8Array;
  private view: DataView;
  constructor(input: Uint8Array) {
    this.bytes = input;
    this.view = new DataView(input.buffer, input.byteOffset, input.length);
  }
  private take(n: number): number {
    const at = this.offset;
    if (n < 0 || n > this.bytes.length - at) throw new AirError('invalid');
    this.offset += n;
    return at;
  }
  private integer(size: number, signed: boolean = false): number {
    let start = this.take(size);
    let x = this.bytes[start];
    if (signed && (x & 128)) x -= 256;
    for (let i = 1; i < size; i++) x = x * 256 + this.bytes[start + i];
    return x;
  }
  private readString(length: number): string {
    const at = this.take(length);
    return fromUTF8(this.bytes.subarray(at, at + length));
  }
  private readContainer(count: number, depth: number, dict: boolean): unknown {
    if (count > this.remaining || count > this.bytes.length - this.offset) throw new AirError('invalid');
    if (!dict) {
      const result: unknown[] = [];
      for (let i = 0; i < count; i++) result.push(this.read(depth + 1));
      return result;
    }
    const result: Dict = Object.create(null);
    for (let i = 0; i < count; i++) {
      const key = this.read(depth + 1);
      if (typeof key !== 'string' || Object.prototype.hasOwnProperty.call(result, key)) throw new AirError('invalid');
      result[key] = this.read(depth + 1);
    }
    return result;
  }
  private read(depth: number): unknown {
    if (depth >= 28 || --this.remaining < 0) throw new AirError('invalid');
    const tag = this.integer(1);
    if (tag < 128) return tag;
    if (tag >= 224) return tag - 256;
    if (tag < 160) return this.readContainer(tag & 15, depth, tag < 144);
    if (tag < 192) return this.readString(tag & 31);
    if (tag === 192) return null;
    if (tag === 194 || tag === 195) return tag === 195;
    if (tag >= 196 && tag <= 198) {
      const size = this.integer(1 << (tag - 196));
      return this.bytes.subarray(this.take(size), this.offset);
    }
    if (tag === 202) return this.view.getFloat32(this.take(4), false);
    if (tag === 203) return this.view.getFloat64(this.take(8), false);
    if (tag >= 204 && tag <= 211) return this.integer(1 << ((tag - 204) % 4), tag >= 208);
    if (tag >= 217 && tag <= 219) return this.readString(this.integer(1 << (tag - 217)));
    if (tag >= 220 && tag <= 223) return this.readContainer(this.integer(tag % 2 ? 4 : 2), depth, tag >= 222);
    throw new AirError('invalid');
  }
  object(): unknown {
    const value = this.read(0);
    if (this.offset !== this.bytes.length) throw new AirError('invalid');
    return value;
  }
}
export function formatOf(bytes: Uint8Array): Wire {
  const tag = bytes[0];
  return (tag >= 128 && tag < 144) || tag === 222 || tag === 223 ? 'msgpack' : 'json';
}
export function decode(bytes: Uint8Array): Dict {
  if (!bytes.length || bytes.length > BODY_LIMIT) throw new AirError('invalid');
  try {
    const body = formatOf(bytes) === 'msgpack' ? new PackReader(bytes).object() :
      JSON.parse(fromUTF8(bytes).replace(/^\uFEFF/, ''));
    const result = map(body);
    if (result) return result;
  } catch (_) { /* Never surface a response body or parser message. */ }
  throw new AirError('invalid');
}
export function query(id: string, wire: Wire): Uint8Array {
  if (!/^[a-zA-Z0-9_-]{1,31}$/.test(id)) throw new AirError('invalid');
  if (wire === 'json') return utf8(JSON.stringify({ request_id: id, action: 'status.get', params: {} }));
  const body: number[] = [0x83];
  for (const field of ['request_id', id, 'action', 'status.get', 'params']) {
    body.push(0xa0 | field.length);
    for (let i = 0; i < field.length; i++) body.push(field.charCodeAt(i));
  }
  body.push(0x80);
  return new Uint8Array(body);
}
function matchingUnit(input: unknown, unit: string): boolean {
  if (input === undefined || input === null || input === '') return true;
  if (typeof input !== 'string') return false;
  const normalized = input.trim().toLowerCase().replace(/[µμ]/g, 'u').replace(/³|\^3/g, '3').replace(/\s/g, '');
  if (unit === 'µg/m³') return normalized === 'ug/m3';
  if (unit === '°C') return ['°c', 'c', '℃'].includes(normalized);
  if (unit === '%') return ['%', '%rh', 'rh%'].includes(normalized);
  return normalized === unit;
}
export function parseSample(payload: Dict, source: Link, now: number, expectedId: string = ''): Sample {
  if (payload.request_id !== undefined && expectedId !== '' && payload.request_id !== expectedId) throw new AirError('invalid');
  if (payload.code !== undefined && payload.code !== 'ok' && payload.code !== 0) throw new AirError('invalid');
  if (payload.ok === false || payload.success === false) throw new AirError('invalid');
  const state = map(payload.data) ?? payload;
  const sensors = map(state.sensors);
  const identity = map(state.identity) ?? state;
  const rawId = identity.device_id || identity.mac || state.device_id || state.mac;
  const output = new Sample();
  output.device = compactId(rawId);
  output.name = nameFor(state.name || identity.name);
  output.at = now;
  output.source = source;
  let recognized = false;
  METRICS.forEach((metric, i) => {
    const item = map(sensors?.[metric.id]);
    if (!item && !Object.prototype.hasOwnProperty.call(state, metric.id)) return;
    recognized = true;
    const number = item ? item.value : state[metric.id];
    const valid = item ? item.valid : state.sensor_valid;
    // Never substitute a neighbouring channel, coerce a boolean or mix units in a time series.
    if (valid !== true || typeof number !== 'number' || !Number.isFinite(number) ||
      !matchingUnit(item?.unit, metric.unit) || Math.abs(number) > 1e9 ||
      (metric.id !== 'temperature' && number < 0) || (metric.id === 'humidity' && number > 100)) return;
    output.values[i] = number;
  });
  if (!recognized) throw new AirError('invalid');
  return output;
}
