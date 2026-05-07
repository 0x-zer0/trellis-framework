# Trellis Framework — Design Spec

## Vision

A modular onchain game framework where agents — human or AI — are first-class players, the chain is invisible to the player, and games run 24/7 without anyone watching.

## The Problem

Onchain games in 2026 have two failure modes:

**Too heavy.** Fully onchain frameworks (MUD, Dojo) assume all state belongs on-chain. They require custom indexers, schema DSLs, codegen pipelines, and steep learning curves. For a solo dev building a game on Base, the framework is heavier than the game.

**Too thin.** Most "web3 games" are web2 servers with an NFT mint bolted on. The chain holds ownership and nothing else. There's no onchain game logic, no verifiable state, no composability. If the server dies, the game dies.

And both fail at the same UX wall: **transactions blocking gameplay.** Players click, sign, wait, confirm. Every action feels like a bank transfer. Session keys help, but the player is still in the transaction loop.

## The Solution

Trellis sits between these extremes. Three principles:

**1. Progressive layers, not all-or-nothing.** Start with just contracts — deploy a working game in an afternoon. Add a Python server when you want bots and fast sync. Add a TypeScript client SDK when you want gasless intents. Each layer is a "level up," not a requirement.

**2. Agents are first-class.** NFT agents that own assets, hold territory, and execute transactions through session keys. The contract doesn't distinguish between a human player and an AI bot. NPCs are onchain entities with wallets, not server-side simulations.

**3. Remove the player from the transaction loop.** Players sign once to create a session key. From there, agents (or the server) execute on their behalf. Paymaster sponsors gas. The player's experience is pure strategy — no signing, no waiting, no gas.

## Goal

An open-source, modular onchain game framework for Base. Three independent packages — Solidity contracts, Python server, TypeScript client — that compose progressively. Agent-first but flexible: NFT agents are the default path, but games without agents work too.

Trellis is not MUD. MUD is a full-stack framework for autonomous worlds. Trellis is a modular toolkit for agent-native games that don't need to be fully onchain. Lighter contracts, Python server (not TypeScript indexer), NPC/bot architecture built-in.

---

## Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Agent requirement | Agent-first but flexible — NFTs are default, not required | Don't block simpler games (idle, clicker) |
| Storage model | Separate ERC-7201 namespaces — Trellis base + game namespace | Zero collision, independent upgrades |
| Server distribution | Library core + template glue — pip library for plumbing, scaffolded templates for wiring | TxSender is stable; event handlers are game-specific |
| Getting started | Contract-first, progressive layers — each layer is a "level up" | Afternoon deploy with just contracts, add server/client later |
| Examples | Monorepo — all examples in one repo | One PR updates framework + examples together |
| Target chain | Base only | Solana account model is fundamentally different |

---

## Package Structure

```
trellis/
├── packages/
│   ├── contracts/          ← forge install / git submodule
│   ├── server/             ← pip install trellis-server
│   └── client/             ← npm install @trellis/client
├── examples/
│   ├── autobattler/        ← agents fight, simplest game loop
│   ├── idle-miner/         ← no agents, pure economy, rate×elapsed
│   └── arena/              ← PvP matchmaking, NPC bots, full stack
├── docs/
└── README.md
```

**Dependency rules:**
- `contracts` depends on nothing (pure Solidity + Foundry)
- `server` depends on `contracts` ABIs only (reads ABI JSON, never imports Solidity)
- `client` depends on `contracts` ABIs only (reads ABI JSON)
- `server` and `client` don't depend on each other — they communicate via WebSocket protocol
- Each example contains its own game-specific contracts that import from `packages/contracts`

---

## Build Order

| Phase | Package | Deliverable | Estimate |
|---|---|---|---|
| 1 | contracts | TrellisWorld, TrellisAgentWorld, TrellisStorage, SystemBase, KeeperMulticall, LazyMath, tests | 2 weeks |
| 2 | examples/autobattler | FighterStorage, MintSystem, BattleSystem, deploy script, vanilla JS client | 1 week |
| 3 | server | SyncServer, TxSender, TxManager, StateObserver, AgentRunner, types | 1.5 weeks |
| 4 | client | SyncClient, IntentClient, SessionManager, ContractClient, types | 1 week |
| 5 | examples/idle-miner | MinerStorage, systems, client-only (no server) | 3 days |
| 6 | examples/arena | GladiatorStorage, systems, server + NPC bots + intents, full client | 1 week |
| 7 | docs | All documentation files | 3 days |

**Total: ~7 weeks.** Contracts + autobattler ship first (3 weeks) as a usable framework. Server, client, and remaining examples follow.

---

## Success Criteria

- A developer with Solidity + Python experience can deploy a working game in one afternoon using the autobattler example
- The idle-miner example works with zero server infrastructure
- The arena example runs 20+ NPC bots on Base Sepolia with paymaster-sponsored gas
- All three packages are independently installable and independently useful
- No game-specific code from Eternal Kingdoms exists in any Trellis package
