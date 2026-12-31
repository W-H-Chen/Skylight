import { http, webSocket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { AirError, Wire } from '../core/air';
import { BODY_LIMIT } from '../core/codec';
import { Cancellation, HttpReply, Socket, Transport } from '../core/network';

class BrokerSocket implements Socket {
  private ws: webSocket.WebSocket = webSocket.createWebSocket();
  private stopped: boolean = false;
  private failure: () => void = () => {};

  start(url: string, onOpen: () => void, onData: (data: Uint8Array) => void, onError: () => void): void {
    this.failure = onError;
    this.ws.on('open', (error: BusinessError) => {
      if (this.stopped) return;
      if (error && error.code !== 0) onError();
      else onOpen();
    });
    this.ws.on('message', (error: BusinessError, data: string | ArrayBuffer) => {
      if (this.stopped) return;
      if ((error && error.code !== 0) || !(data instanceof ArrayBuffer)) onError();
      else onData(new Uint8Array(data));
    });
    this.ws.on('close', () => { if (!this.stopped) onError(); });
    this.ws.on('error', () => { if (!this.stopped) onError(); });
    const options: webSocket.WebSocketRequestOptions = { protocol: 'mqtt' };
    this.ws.connect(url, options).then((started: boolean) => {
      if (!started && !this.stopped) onError();
    }).catch(() => { if (!this.stopped) onError(); });
  }
  send(data: Uint8Array): void {
    if (this.stopped) return;
    this.ws.send(data.slice().buffer as ArrayBuffer).then((sent: boolean) => {
      if (!sent && !this.stopped) this.failure();
    }).catch(() => { if (!this.stopped) this.failure(); });
  }
  close(): void {
    if (this.stopped) return;
    this.stopped = true;
    this.failure = () => {};
    this.ws.off('open');
    this.ws.off('message');
    this.ws.off('close');
    this.ws.off('error');
    this.ws.close().catch(() => {});
  }
}

export class Network implements Transport {
  nonce(): string {
    return util.generateRandomUUID(true).replace(/-/g, '').slice(0, 12);
  }
  socket(): Socket { return new BrokerSocket(); }

  async post(url: string, wire: Wire, bytes: Uint8Array, cancel: Cancellation): Promise<HttpReply> {
    cancel.check();
    const request = http.createHttp();
    let destroyed = false;
    const destroy = (): void => {
      if (destroyed) return;
      destroyed = true;
      try { request.destroy(); } catch (_) { /* It may already have been released by Network Kit. */ }
    };
    cancel.watch(destroy);
    try {
      const response = await request.request(url, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': wire === 'json' ? 'application/json' : 'application/msgpack' },
        extraData: bytes.slice().buffer as ArrayBuffer,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        usingCache: false,
        usingProxy: false,
        maxRedirects: 0,
        connectTimeout: 2800,
        readTimeout: 4500,
        maxLimit: BODY_LIMIT
      });
      cancel.check();
      // Empty error bodies need not have the requested ArrayBuffer representation.
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return new HttpReply(response.responseCode, new Uint8Array(0));
      }
      if (!(response.result instanceof ArrayBuffer) || response.result.byteLength > BODY_LIMIT) {
        throw new AirError('invalid');
      }
      return new HttpReply(response.responseCode, new Uint8Array(response.result));
    } catch (problem) {
      cancel.check();
      if (problem instanceof AirError) throw problem;
      const code = (problem as BusinessError).code;
      if (code === 2300047) throw new AirError('redirect');
      if (code === 2300028) throw new AirError('timeout');
      throw new AirError('offline');
    } finally {
      cancel.clear();
      destroy();
    }
  }
}
