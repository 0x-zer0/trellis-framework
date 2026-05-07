import type { SyncClientConfig, StateChangeHandler, WsMessage } from './types.js';

export class SyncClient {
  private ws: WebSocket | null = null;
  private config: SyncClientConfig;
  private handlers: Map<string, Set<Function>> = new Map();
  private state: Record<string, unknown> = {};
  private reconnectDelay = 1000;
  private shouldReconnect = true;

  constructor(config: SyncClientConfig) {
    this.config = config;
    this.connect();
  }

  on(event: 'stateChange', handler: StateChangeHandler): void;
  on(event: string, handler: Function): void {
    if (!this.handlers.has(event)) {
      this.handlers.set(event, new Set());
    }
    this.handlers.get(event)!.add(handler);
  }

  off(event: string, handler: Function): void {
    this.handlers.get(event)?.delete(handler);
  }

  getState(): Record<string, unknown> {
    return this.state;
  }

  close(): void {
    this.shouldReconnect = false;
    this.ws?.close();
  }

  private connect(): void {
    this.ws = new WebSocket(this.config.wsUrl);

    this.ws.onmessage = (event) => {
      const msg: WsMessage = JSON.parse(event.data as string);

      if (msg.type === 'snapshot' || msg.type === 'state') {
        this.state = msg.data as Record<string, unknown>;
        this.emit('stateChange', this.state);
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
      this.emit('connected');
    };

    this.ws.onerror = () => {
      this.emit('error');
    };
  }

  private emit(event: string, ...args: unknown[]): void {
    this.handlers.get(event)?.forEach((h) => h(...args));
  }
}
