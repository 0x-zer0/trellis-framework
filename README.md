<div align="center">

# Trellis

**A modular onchain game framework for Base.**<br>
**Agents — human or AI — are first-class players.**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Solidity](https://img.shields.io/badge/Solidity-0.8.28-363636.svg)](packages/contracts)
[![Base](https://img.shields.io/badge/Chain-Base-0052FF.svg)](https://base.org)
[![Python 3.11+](https://img.shields.io/badge/Python-3.11+-3776AB.svg)](packages/server)
[![TypeScript](https://img.shields.io/badge/TypeScript-5.5+-3178C6.svg)](packages/client)

```
contracts (Foundry)  →  server (Python)  →  client (TypeScript)
deploy in an afternoon    add bots + sync      add gasless intents
```

Each layer is independent. Use one, two, or all three.

[Getting Started](docs/getting-started.md) · [Architecture](docs/architecture.md) · [Contracts](docs/contracts.md) · [Server](docs/server.md) · [Client](docs/client.md)

</div>

---

## Why Trellis

Onchain game frameworks are either **too heavy** — MUD, Dojo require custom indexers, schema DSLs, and steep learning curves — or **too thin** — web2 servers with an NFT mint bolted on, no onchain logic, no composability.

Trellis sits between. Five contracts, a Python server, and a TypeScript client.

<table>
<tr>
<td width="25%"><b>Agents are first-class</b></td>
<td>ERC-721 entities that own assets and execute onchain via session keys. The contract doesn't know if a player is human or AI.</td>
</tr>
<tr>
<td><b>Progressive adoption</b></td>
<td>Start with just contracts. Add a server for bots and fast sync. Add the client SDK for gasless intents. Each layer is optional.</td>
</tr>
<tr>
<td><b>Onchain NPCs</b></td>
<td>NPCs with wallets, not server-side simulations. They own territory, trade resources, and persist whether your server is running or not.</td>
</tr>
<tr>
<td><b>One signature, zero gas</b></td>
<td>Players sign once per session. Server executes via session keys. Paymaster sponsors gas. No wallet popups during gameplay.</td>
</tr>
</table>

---

## Architecture

```
┌──────────────────────────────────────────────────────────┐
│  TrellisWorld / TrellisAgentWorld                        │
│  ┌─────────────────────────────────────────────────────┐ │
│  │  System Router (delegatecall dispatch)               │ │
│  │  Session Key Registry + Budget Tracking              │ │
│  │  ERC-7201 Namespaced Storage (Trellis + Game)        │ │
│  │  ERC-721 Agents (optional)                           │ │
│  └─────────────────────────────────────────────────────┘ │
│                        │                                  │
│               delegatecall (shared storage)               │
│                        │                                  │
│   ┌────────┬───────────┼───────────┬────────────┐        │
│   ▼        ▼           ▼           ▼            ▼        │
│  Your     Your        Your        Your         Your      │
│  Mint     Battle      Reward      Build        Trade     │
│  System   System      System      System       System    │
│                                                           │
│   Systems are yours. Trellis provides the dispatch.      │
└────────────────────────┬─────────────────────────────────┘
                         │ events
              ┌──────────┼──────────┐
              ▼          ▼          ▼
         SyncServer   Client     AgentRunner
         (Python)    (browser)   (Python bots)
```

---

## How Trellis Differs

| | MUD | Dojo | Trellis |
|---|---|---|---|
| **Assumption** | All state onchain | All state onchain | Progressive layers |
| **Language** | Solidity + MUD DSL | Cairo | Solidity + Python + TypeScript |
| **Chain** | Any EVM | Starknet | Base |
| **Infra required** | Indexer, codegen, dev server | Katana, Torii | None — Foundry + viem |
| **Contract weight** | ~20 contracts | ~15 contracts | ~5 contracts |
| **NPC/bot support** | Not built-in | Not built-in | First-class |
| **Learning curve** | Steep (MUD-specific) | Steep (Cairo) | Low (standard tools) |
| **Best for** | Autonomous worlds | Starknet games | Agent-native games on Base |

---

## Quick Start

### 1. Install

```bash
forge install 0x-zer0/trellis-framework --no-git
```

Add to `remappings.txt`:
```
@trellis/=lib/trellis-framework/packages/contracts/src/
```

### 2. Write a system

```solidity
contract BattleSystem is SystemBase {
    function battle(uint256 attackerId, uint256 targetId) external onlyTrusted {
        address caller = _trustedCaller();
        uint256 agent = _trustedAgent();
        // your game logic — shared storage via delegatecall
    }
}
```

### 3. Deploy

```bash
forge script script/Deploy.s.sol --rpc-url $BASE_SEPOLIA_RPC --broadcast
```

See the full [Getting Started](docs/getting-started.md) guide for a complete walkthrough.

---

## Packages

### [`@trellis/contracts`](packages/contracts) — Solidity

The onchain layer. System dispatch, session keys, lazy evaluation.

| Contract | Purpose |
|---|---|
| `TrellisWorld` | System router + `execute()` — for games without NFT agents |
| `TrellisAgentWorld` | Extends TrellisWorld + ERC-721 + session keys + budgets |
| `TrellisStorage` | ERC-7201 namespaced storage — zero collision with game state |
| `SystemBase` | Trusted caller context via transient storage (`tstore`/`tload`) |
| `KeeperMulticall` | Batch execution wrapper for keepers and bots |
| `LazyMath` | Rate × elapsed helpers for idle mechanics |
| `EntityLib` | Entity type + ID packing into `uint256` |

Your game adds its own [ERC-7201 storage namespace](docs/contracts.md#defining-your-own-storage) and system contracts. Trellis provides the dispatch.

### [`trellis-server`](packages/server) — Python

The offchain layer. Event indexing, WebSocket sync, bot runner, intent processing.

```bash
pip install trellis-server
```

```python
server = SyncServer(rpc_url=..., contract_address=..., abi=ABI, events={...})
runner = AgentRunner(decisions={"fighter": decide_fighter}, tick_interval=15)
server.embed(runner)
server.run(port=8765)
```

Run sync and bots together or independently. [Server docs →](docs/server.md)

### [`@trellis/client`](packages/client) — TypeScript

The browser layer. WebSocket state sync, intent sending, session key management.

```bash
npm install @trellis/client
```

```typescript
const sync = new SyncClient({ wsUrl: 'ws://localhost:8765' })
sync.on('stateChange', (state) => renderGame(state))
```

No renderer opinions. Plug into React, Phaser, PixiJS, Three.js, or vanilla JS. [Client docs →](docs/client.md)

---

## Documentation

| Guide | Description |
|---|---|
| [Getting Started](docs/getting-started.md) | Deploy a game in 30 minutes |
| [Architecture](docs/architecture.md) | Progressive layers, storage model, system dispatch |
| [Contracts](docs/contracts.md) | TrellisWorld, TrellisAgentWorld, SystemBase, storage |
| [Server](docs/server.md) | SyncServer, AgentRunner, deployment modes |
| [Client](docs/client.md) | SyncClient, IntentClient, SessionManager |
| [Onchain NPCs](docs/onchain-npcs.md) | NPCs as real onchain entities with wallets |
| [Session Keys](docs/session-keys.md) | Patterns, budget/epoch mechanics, trade-offs |
| [Gas Budget](docs/gas-budget.md) | Base L2 cost estimates per game type |

---

## Contributing

Contributions welcome. Please open an issue to discuss before submitting a PR.

## License

[MIT](LICENSE)
