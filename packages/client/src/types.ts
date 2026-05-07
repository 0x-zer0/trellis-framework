export interface SyncClientConfig {
  wsUrl: string;
}

export interface IntentClientConfig {
  wsUrl: string;
}

export interface ContractClientConfig {
  contractAddress: `0x${string}`;
  abi: readonly unknown[];
  walletClient: unknown;
  publicClient?: unknown;
}

export interface SessionManagerConfig {
  contractAddress: `0x${string}`;
  abi: readonly unknown[];
  publicClient: unknown;
}

export interface SessionOptions {
  budget: number;
  duration: number;
}

export interface Intent {
  action: string;
  [key: string]: unknown;
}

export interface IntentResult {
  success: boolean;
  tx_hash?: string;
  error?: string;
}

export type StateChangeHandler = (state: Record<string, unknown>) => void;
export type IntentResultHandler = (result: IntentResult) => void;
export type SessionExpiredHandler = () => void;

export interface WsMessage {
  type: string;
  data?: unknown;
  error?: string;
  action?: string;
  params?: Record<string, unknown>;
  sender?: string;
}
