import type { IntentClientConfig, Intent, IntentResult, IntentResultHandler, SessionExpiredHandler, WsMessage } from './types.js';

export class IntentClient {
  private ws: WebSocket | null = null;
  private config: IntentClientConfig;
  private handlers: Map<string, Set<Function>> = new Map();
  private pending: Map<number, (result: IntentResult) => void> = new Map();
  private nextId = 1;
  private shouldReconnect = true;
  private reconnectDelay = 1000;

  constructor(config: IntentClientConfig) {
    this.config = config;
    this.connect();
  }

  async send(intent: Intent): Promise<IntentResult> {
    return new Promise((resolve, reject) => {
      if (!this.ws || this.ws.readyState !== WebSocket.OPEN) {
        reject(new Error('Not connected'));
        return;
      }

      const id = this.nextId++;
      this.pending.set(id, resolve);

      this.ws.send(JSON.stringify({
        type: 'intent',
        id,
        action: intent.action,
        params: intent,
      }));

      setTimeout(() => {
        if (this.pending.has(id)) {
          this.pending.delete(id);
          reject(new Error('Intent timeout'));
        }
      }, 30000);
    });
  }

  on(event: 'result', handler: IntentResultHandler): void;
  on(event: 'sessionExpired', handler: SessionExpiredHandler): void;
  on(event: string, handler: Function): void {
    if (!this.handlers.has(event)) {
      this.handlers.set(event, new Set());
    }
    this.handlers.get(event)!.add(handler);
  }

  off(event: string, handler: Function): void {
    this.handlers.get(event)?.delete(handler);
  }

  close(): void {
    this.shouldReconnect = false;
    this.ws?.close();
  }

  private connect(): void {
    this.ws = new WebSocket(this.config.wsUrl);

    this.ws.onmessage = (event) => {
      const msg: WsMessage = JSON.parse(event.data as string);

      if (msg.type === 'intentResult') {
        const result = msg.data as IntentResult;
        this.emit('result', result);

        const firstPending = this.pending.entries().next().value;
        if (firstPending) {
          const [id, resolve] = firstPending;
          this.pending.delete(id);
          resolve(result);
        }
      }

      if (msg.type === 'sessionExpired') {
        this.emit('sessionExpired');
      }
    };

    this.ws.onclose = () => {
      if (this.shouldReconnect) {
        setTimeout(() => this.connect(), this.reconnectDelay);
        this.reconnectDelay = Math.min(this.reconnectDelay * 2, 30000);
      }
    };

    this.ws.onopen = () => {
      this.reconnectDelay = 1000;
    };
  }

  private emit(event: string, ...args: unknown[]): void {
    this.handlers.get(event)?.forEach((h) => h(...args));
  }
}
