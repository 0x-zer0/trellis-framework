# Onchain NPCs

In Trellis, NPCs are real onchain entities — not server-side simulations. They are ERC-721 agents with wallets, session keys, and budgets. They own territory, trade resources, and persist whether your server is running or not.

---

## Why Onchain NPCs

Most web3 games fake NPCs. The server simulates them and writes results onchain. If the server dies, the NPCs vanish.

Trellis NPCs are different:

- **They're NFTs.** Minted by the same `TrellisAgentWorld` contract as player agents.
- **They have wallets.** Each NPC gets a private key. Session keys authorize the bot server to act on their behalf.
- **They follow the same rules.** The contract can't distinguish between a human player calling `agentExecute` and a bot. Same auth, same budget, same game logic.
- **They persist.** If the bot server stops, the NPCs still exist onchain. Their assets, territory, and state are all onchain. Restart the server and they resume.

---

## Setup

### 1. Mint NPC Agents

NPCs are minted the same way as player agents. Typically during deployment or in a setup script.

```python
from trellis import TxSender
from web3 import AsyncWeb3, AsyncHTTPProvider
from eth_abi import encode

w3 = AsyncWeb3(AsyncHTTPProvider(rpc_url))
deployer = TxSender.from_key(w3, deployer_key)

# Mint 10 NPC agents owned by the NPC keeper wallet
for i in range(10):
    data = bytes.fromhex("6a627842") + encode(["address"], [npc_keeper_address])
    await deployer.send(contract_address, data)
```

### 2. Create Session Keys

Each NPC needs a session key so the bot server can execute on its behalf without the keeper wallet signing every transaction.

```python
# Create session for agent #1: 100 actions/epoch, 30 days
session_key_address = npc_bot_wallet.address
duration = 30 * 86400

data = encode_create_session(agent_id=1, session_key=session_key_address, budget=100, duration=duration)
await deployer.send(contract_address, data)
```

### 3. Wire Up AgentRunner

```python
from trellis import AgentRunner, TxSender

async def decide_npc(agent, state):
    # Your NPC decision logic
    if should_attack(agent, state):
        return AttackAction(agent["id"], find_target(agent, state))
    if should_trade(agent, state):
        return TradeAction(agent["id"], best_trade(agent, state))
    return None

runner = AgentRunner(
    decisions={"npc": decide_npc},
    tick_interval=15.0,
)

# One wallet per NPC, or share wallets across NPCs
for agent_id in range(1, 11):
    sender = TxSender.from_key(w3, npc_keys[agent_id])
    runner.assign_sender(agent_id, sender)

server.embed(runner)
server.run(port=8765)
```

---

## Decision Functions

A decision function receives the agent's data and the full game state, and returns an `Action` or `None`.

```python
async def decide_npc(agent: dict, state: dict) -> Action | None:
```

- `agent` — dict with at least `{"id": int}`, plus whatever your event handlers put in state
- `state` — the full game state dict (same one broadcast to WebSocket clients)
- Return `None` to skip this tick (NPC does nothing)
- Return an `Action` to execute onchain

Decision functions are called concurrently per agent. If you have 20 NPCs and 1 decision function, 20 coroutines run each tick.

### Tips

- **Keep decisions fast.** They run every tick. Do lookups, not heavy computation.
- **Randomize.** Add some randomness so NPCs don't all do the same thing simultaneously.
- **Respect budgets.** If the session key has a per-epoch budget, don't waste actions on low-value moves.
- **Handle missing state.** On first tick, state might be incomplete. Return `None` if data isn't ready.

---

## Wallet Management

Each NPC needs a wallet to sign transactions. Options:

### One Key Per NPC

Most straightforward. Generate keys offline, fund each with a small amount of ETH (or use a paymaster).

```python
keys = {
    1: "0xabc...",
    2: "0xdef...",
    # ...
}
```

### Shared Keeper Wallet

Use one wallet that owns all NPC agents. Create session keys per-agent that all map to the same bot wallet.

```python
bot_sender = TxSender.from_key(w3, bot_key)
for agent_id in npc_ids:
    runner.assign_sender(agent_id, bot_sender)
```

Simpler to manage, but all NPCs share one nonce sequence (transactions are serialized).

### Paymaster-Sponsored

Wrap the sender with `PaymasterSender` so NPC transactions are gas-free:

```python
from trellis import PaymasterSender

sponsored = PaymasterSender(inner=bot_sender, paymaster_url="...", policy_id="...")
runner.assign_sender(agent_id, sponsored)
```

---

## How It Looks Onchain

From the contract's perspective, an NPC action is identical to a player action:

```
NPC bot server
  → TxSender.send_agent_execute(contract, agentId=3, systemId, calldata)
    → world.agentExecute(3, systemId, calldata)
      → verify session key
      → inject ownerOf(3) as trusted caller
      → delegatecall to system
      → system reads _trustedCaller(), _trustedAgent()
      → game logic executes
```

The system contract doesn't know — and can't know — whether agent #3 is controlled by a human in a browser or a Python bot. Same auth path, same storage, same events.

---

## Lifecycle

1. **Deploy** — mint NPC agents, create session keys
2. **Run** — bot server ticks, NPCs make decisions, transactions land onchain
3. **Stop** — server stops, NPCs go dormant but still exist onchain
4. **Restart** — server resumes from checkpoint, NPCs pick up where they left off
5. **Expire** — session keys expire, renew them or let NPCs go permanently dormant
