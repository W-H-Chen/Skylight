import { AirError, endpoint, errorKey, hasData, Profile, Sample, sameDevice, Wire } from './air';
import { decode, parseSample, query } from './codec';
import { Account, broker, Discovered, Exchange, ExchangeResult } from './mqtt';

export class Cancellation {
  cancelled = false;
  private listener?: () => void;
  watch(listener: () => void): void {
    this.listener = listener;
    if (this.cancelled) listener();
  }
  clear(): void { this.listener = undefined; }
  check(): void { if (this.cancelled) throw new AirError('cancelled'); }
  cancel(): void {
    if (this.cancelled) return;
    this.cancelled = true;
    const callback = this.listener;
    this.clear();
    try { callback?.(); } catch (_) { /* A failed close must not block cancelling UI work. */ }
  }
}
export interface Socket {
  start(url: string, onOpen: () => void, onData: (bytes: Uint8Array) => void, onError: () => void): void;
  send(bytes: Uint8Array): void;
  close(): void;
}
export class HttpReply {
  status: number;
  bytes: Uint8Array;
  constructor(status: number, bytes: Uint8Array) { this.status = status; this.bytes = bytes; }
}
export interface Transport {
  nonce(): string;
  post(url: string, wire: Wire, bytes: Uint8Array, cancel: Cancellation): Promise<HttpReply>;
  socket(): Socket;
}
export class Sources {
  private io: Transport;
  constructor(io: Transport) { this.io = io; }

  async lan(address: string, cancel: Cancellation): Promise<Sample> {
    const url = endpoint(address) + '/api/v1/command';
    const formats: Wire[] = ['json', 'msgpack'];
    for (const wire of formats) {
      cancel.check();
      const id = this.io.nonce();
      const reply = await this.io.post(url, wire, query(id, wire), cancel);
      cancel.check();
      if (reply.status === 401 || reply.status === 403) throw new AirError('auth');
      if (reply.status >= 300 && reply.status < 400) throw new AirError('redirect');
      if (wire === 'json' && [400, 406, 415, 422].includes(reply.status)) continue;
      if (reply.status < 200 || reply.status >= 300) throw new AirError('offline');
      const object = decode(reply.bytes);
      // Some MessagePack-only builds report a JSON request as a protocol error with HTTP 200.
      if (wire === 'json' && (object.code === 'invalid_format' || object.code === 'unsupported_encoding' ||
        object.code === 'invalid_request' || object.code === 'invalid_msgpack')) continue;
      return parseSample(object, 'lan', Date.now(), id);
    }
    throw new AirError('invalid');
  }
  async discover(account: Account, cancel: Cancellation): Promise<Discovered[]> {
    return (await this.exchange(account, undefined, cancel)).found;
  }
  async cloud(account: Account, device: Discovered, cancel: Cancellation): Promise<Sample> {
    const result = await this.exchange(account, device, cancel);
    if (!result.sample) throw new AirError('empty');
    return result.sample;
  }
  private exchange(account: Account, target: Discovered | undefined, cancel: Cancellation): Promise<ExchangeResult> {
    cancel.check();
    const session = new Exchange(account.user, this.io.nonce(), target);
    const socket = this.io.socket();
    return new Promise<ExchangeResult>((resolve, reject) => {
      let done = false;
      let settle = -1;
      let deadline = -1;
      const finish = (error?: AirError): void => {
        if (done) return;
        done = true;
        clearTimeout(deadline);
        clearTimeout(settle);
        cancel.clear();
        try { socket.close(); } catch (_) { /* Closure must not mask the original error. */ }
        if (error) { reject(error); return; }
        try { resolve(session.finish()); } catch (problem) { reject(problem); }
      };
      deadline = setTimeout(() => finish(), 8500);
      cancel.watch(() => finish(new AirError('cancelled')));
      if (done) return;
      try {
        socket.start(broker(account.region), () => {
          if (done) return;
          try { socket.send(session.connect(account)); } catch (_) { finish(new AirError('offline')); }
        }, bytes => {
          if (done) return;
          try {
            for (const frame of session.receive(bytes, Date.now())) socket.send(frame);
            if (session.ready()) {
              if (target) finish();
              else {
                clearTimeout(settle);
                settle = setTimeout(() => finish(), 900);
              }
            }
          } catch (e) { finish(new AirError(errorKey(e))); }
        }, () => finish(new AirError('offline')));
      } catch (_) { finish(new AirError('offline')); }
    });
  }
  async read(profile: Profile, account: Account | undefined, cancel: Cancellation): Promise<Sample> {
    cancel.check();
    let lanProblem: AirError | undefined;
    let pending: Sample | undefined;
    if (profile.route !== 'cloud' && profile.endpoint) {
      try {
        const sample = await this.lan(profile.endpoint, cancel);
        if (!sameDevice(profile, sample)) throw new AirError('changed');
        if (hasData(sample)) return sample;
        pending = sample;
      } catch (e) {
        cancel.check();
        lanProblem = new AirError(errorKey(e));
      }
    }
    if (profile.route !== 'lan' && profile.cloud && profile.device && account && account.region === profile.region) {
      try {
        const device = new Discovered(profile.device, profile.name, profile.wire);
        return await this.cloud(account, device, cancel);
      } catch (e) {
        cancel.check();
        if (pending) return pending;
        throw e;
      }
    }
    if (pending) return pending;
    if (lanProblem?.key === 'changed') throw lanProblem;
    if (profile.route !== 'lan' && profile.cloud) throw new AirError('relogin');
    throw lanProblem ?? new AirError('offline');
  }
}
