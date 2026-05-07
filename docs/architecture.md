# Architecture

Trellis has three independent packages that compose progressively. Each layer is optional.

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

## Progressive Layers

### Layer 1: Contracts Only

Deploy `TrellisWorld` or `TrellisAgentWorld` with your system contracts. Players interact directly through a wallet (MetaMask, Coinbase Wallet, etc.) or `cast`.

No server. No backend. The game works entirely onchain.

Best for: idle games, simple clickers, any game where the frontend can read state directly from the chain.

### Layer 2: + Server

Add `trellis-server` for:
- **Event indexing** — poll the chain, build a cached state object, broadcast to clients via WebSocket
- **NPC bots** — `AgentRunner` observes state, makes decisions, submits transactions through session keys
- **Faster reads** — clients get state snapshots over WebSocket instead of RPC calls

The server is a Python process. It doesn't hold authoritative state — the chain does. If the server dies, the game continues. Restart and it catches up from the last checkpoint.

### Layer 3: + Client SDK

Add `@trellis/client` for:
- **SyncClient** — WebSocket state receiver with auto-reconnect
- **IntentClient** — send player intents to the server, which validates and submits them onchain
- **SessionManager** — create/revoke session keys via viem
- **ContractClient** — direct contract interaction (for games without a server)

The client has no renderer opinions. Plug it into React, Phaser, PixiJS, Three.js, Godot, or vanilla JS.

---

## Dependency Rules

```
contracts ──── depends on nothing (pure Solidity + Foundry)
server ─────── depends on contracts ABIs only (reads JSON, never imports Solidity)
client ─────── depends on contracts ABIs only (reads JSON)
server ←─✕──→ client    (they don't depend on each other)
```

Server and client communicate via a WebSocket protocol, not shared code. You can run the server without the client SDK, or use the client SDK without a server (direct contract mode).

---

## Storage Model

Trellis uses ERC-7201 namespaced storage to isolate framework state from game state.

**Trellis namespace** (`TrellisStorage.sol`):
- `GameConfig` — epoch duration, paused flag
- `SessionData` — per-agent session keys, budgets, expiry
- `totalEntities` — entity counter

**Game namespace** (you define this):
- Your own structs, mappings, counters
- Your own ERC-7201 slot, derived from a unique string

Two namespaces, zero collision. Trellis can upgrade its internals without breaking your game. Your game can add whatever structs it needs without touching Trellis storage.

---

## System Dispatch

All game logic lives in **system contracts**. Systems inherit `SystemBase` and are called via `delegatecall` from the world contract.

```
Player → world.execute(systemId, calldata)
           │
           ├── inject msg.sender into transient storage (CALLER_SLOT)
           ├── delegatecall to system contract
           │     └── system reads _trustedCaller() and operates on shared storage
           └── clear transient storage
```

For agent-based games:

```
Session key → world.agentExecute(agentId, systemId, calldata)
                │
                ├── verify session key is valid, not expired, within budget
                ├── inject ownerOf(agentId) into CALLER_SLOT
                ├── inject agentId into AGENT_SLOT
                ├── delegatecall to system contract
                └── clear transient storage
```

Systems never know whether they were called by a human wallet or a bot's session key. The trusted caller is always the agent's owner.

---

## Transient Storage

Trellis uses EVM transient storage (`tstore`/`tload`, EIP-1153, available since Cancun) to pass context from the world to systems during delegatecall.

Two slots:
- `CALLER_SLOT` — the authorized address (msg.sender for `execute`, ownerOf for `agentExecute`)
- `AGENT_SLOT` — the agent ID (0 for non-agent calls)

Transient storage is automatically cleared at the end of each transaction, so there's no stale data risk across transactions. Trellis also explicitly clears after each delegatecall for safety during batch execution.

---

## WebSocket Protocol

The server broadcasts state to clients over WebSocket using a simple JSON protocol:

| Message | Direction | Purpose |
|---|---|---|
| `{"type": "snapshot", "data": {...}}` | Server → Client | Full state on connect |
| `{"type": "state", "data": {...}}` | Server → Client | State update after new events |
| `{"type": "intent", "action": "...", "params": {...}}` | Client → Server | Player intent |
| `{"type": "intentResult", "data": {...}}` | Server → Client | Intent outcome |
| `{"type": "error", "error": "..."}` | Server → Client | Error message |

The state object shape is entirely game-defined. Trellis doesn't prescribe a schema.
