import {
  encodeFunctionData,
  type PublicClient,
  type WalletClient,
  type Abi,
} from 'viem';

export class ContractClient {
  private contractAddress: `0x${string}`;
  private abi: Abi;
  private walletClient: WalletClient;
  private publicClient: PublicClient;

  constructor(config: {
    contractAddress: `0x${string}`;
    abi: Abi;
    walletClient: WalletClient;
    publicClient: PublicClient;
  }) {
    this.contractAddress = config.contractAddress;
    this.abi = config.abi;
    this.walletClient = config.walletClient;
    this.publicClient = config.publicClient;
  }

  async execute(systemId: `0x${string}`, calldata: `0x${string}`): Promise<`0x${string}`> {
    const data = encodeFunctionData({
      abi: this.abi,
      functionName: 'execute',
      args: [systemId, calldata],
    });

    const hash = await this.walletClient.sendTransaction({
      to: this.contractAddress,
      data,
      account: this.walletClient.account!,
      chain: this.walletClient.chain,
    });

    await this.publicClient.waitForTransactionReceipt({ hash });
    return hash;
  }

  async agentExecute(
    agentId: bigint,
    systemId: `0x${string}`,
    calldata: `0x${string}`
  ): Promise<`0x${string}`> {
    const data = encodeFunctionData({
      abi: this.abi,
      functionName: 'agentExecute',
      args: [agentId, systemId, calldata],
    });

    const hash = await this.walletClient.sendTransaction({
      to: this.contractAddress,
      data,
      account: this.walletClient.account!,
      chain: this.walletClient.chain,
    });

    await this.publicClient.waitForTransactionReceipt({ hash });
    return hash;
  }

  async batchExecute(
    calls: { systemId: `0x${string}`; calldata: `0x${string}` }[]
  ): Promise<`0x${string}`> {
    const systemIds = calls.map((c) => c.systemId);
    const datas = calls.map((c) => c.calldata);

    const data = encodeFunctionData({
      abi: this.abi,
      functionName: 'batchExecute',
      args: [systemIds, datas],
    });

    const hash = await this.walletClient.sendTransaction({
      to: this.contractAddress,
      data,
      account: this.walletClient.account!,
      chain: this.walletClient.chain,
    });

    await this.publicClient.waitForTransactionReceipt({ hash });
    return hash;
  }

  async read(functionName: string, args: unknown[] = []): Promise<unknown> {
    return this.publicClient.readContract({
      address: this.contractAddress,
      abi: this.abi,
      functionName,
      args,
    });
  }
}
