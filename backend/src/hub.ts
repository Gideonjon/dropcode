import { DurableObject } from 'cloudflare:workers';
import type { Env } from './types';
import { syncOrder } from './orders';

/**
 * One Hub per room ("order:<id>", "user:<id>", "riders").
 * - Holds the WebSocket connections for that room (hibernation API, so idle sockets cost nothing).
 * - For order rooms, polls Fiber with an alarm until the payment reaches a final state.
 */
export class Hub extends DurableObject<Env> {
  async fetch(req: Request): Promise<Response> {
    const url = new URL(req.url);

    if (req.headers.get('Upgrade') === 'websocket') {
      const pair = new WebSocketPair();
      this.ctx.acceptWebSocket(pair[1]);
      pair[1].send(JSON.stringify({ type: 'hello', at: Date.now() }));
      return new Response(null, { status: 101, webSocket: pair[0] });
    }

    if (url.pathname === '/broadcast') {
      const msg = await req.text();
      for (const ws of this.ctx.getWebSockets()) {
        try {
          ws.send(msg);
        } catch {
          /* socket already closed */
        }
      }
      return new Response('ok');
    }

    if (url.pathname === '/watch') {
      const orderId = await req.text();
      await this.ctx.storage.put('order', orderId);
      await this.ctx.storage.put('watchUntil', Date.now() + 15 * 60 * 1000);
      await this.ctx.storage.setAlarm(Date.now() + 800);
      return new Response('watching');
    }

    return new Response('not found', { status: 404 });
  }

  async alarm() {
    const orderId = await this.ctx.storage.get<string>('order');
    const until = (await this.ctx.storage.get<number>('watchUntil')) ?? 0;
    if (!orderId) return;
    let keep = false;
    try {
      keep = await syncOrder(this.env, orderId);
    } catch {
      keep = true;
    }
    // While waiting for the buyer's payment, poll quickly. Once locked, slow down:
    // the lock can only end by settle/cancel (which we trigger) or by expiry.
    if (keep && Date.now() < until) {
      await this.ctx.storage.setAlarm(Date.now() + 1500);
    } else if (keep) {
      await this.ctx.storage.setAlarm(Date.now() + 60_000);
    }
  }

  webSocketMessage(ws: WebSocket, message: string | ArrayBuffer) {
    if (message === 'ping') ws.send('pong');
  }

  webSocketClose(ws: WebSocket, code: number) {
    try {
      ws.close(code, 'bye');
    } catch {
      /* ignore */
    }
  }
}
