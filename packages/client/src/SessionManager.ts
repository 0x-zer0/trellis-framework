import {
  createPublicClient,
  createWalletClient,
  http,
  encodeFunctionData,
  type PublicClient,
  type WalletClient,
  type Abi,
  type Account,
} from 'viem';
import { base, baseSepolia } from 'viem/chains';
import type { SessionOptions } from './types.js';

export class SessionManager {
  private contractAddress: `0x${string}`;
  private abi: Abi;
  private publicClient: PublicClient;

  constructor(config: { contractAddress: `0x${string}`; abi: Abi; publicClient: PublicClient }) {
    this.contractAddress = config.contractAddress;
    this.abi = config.abi;
    this.publicClient = config.publicClient;
  }

  async create(
    walletClient: WalletClient,
    agentId: bigint,
    sessionKeyAddress: `0x${string}`,
    options: SessionOptions
  ): Promise<`0x${string}`> {
    const data = encodeFunctionData({
      abi: this.abi,
      functionName: 'createSession',
      args: [agentId, sessionKeyAddress, options.budget, BigInt(options.duration)],
    });

    const hash = await walletClient.sendTransaction({
      to: this.contractAddress,
      data,
      account: walletClient.account!,
      chain: walletClient.chain,
    });

    await this.publicClient.waitForTransactionReceipt({ hash });
    return hash;
  }

  async revoke(walletClient: WalletClient, agentId: bigint): Promise<`0x${string}`> {
    const data = encodeFunctionData({
      abi: this.abi,
      functionName: 'revokeSession',
      args: [agentId],
    });

    const hash = await walletClient.sendTransaction({
      to: this.contractAddress,
      data,
      account: walletClient.account!,
      chain: walletClient.chain,
    });

    await this.publicClient.waitForTransactionReceipt({ hash });
    return hash;
  }

  async getSession(agentId: bigint): Promise<{
    operator: `0x${string}`;
    sessionKey: `0x${string}`;
    actionsPerEpoch: number;
    actionsUsed: number;
    epochStart: bigint;
    expiresAt: bigint;
    active: boolean;
  }> {
    const result = await this.publicClient.readContract({
      address: this.contractAddress,
      abi: this.abi,
      functionName: 'getSession',
      args: [agentId],
    });
    return result as any;
  }
}
