# Server

The `trellis-server` package is the offchain layer. Event indexing, WebSocket sync, bot runner, intent processing.

```bash
pip install trellis-server
```

---

## Modules

| Module | What it does | You write code for it? |
|---|---|---|
| `SyncServer` | Poll events from chain, build state, broadcast via WebSocket | Yes — event handlers and state builders |
| `TxSender` | Async nonce management, session key signing | No — instantiate with config |
| `TxManager` | Multi-wallet management, batch sends | No — instantiate with config |
| `StateObserver` | WebSocket client for bots, auto-reconnect | No — instantiate with config |
| `AgentRunner` | Tick loop, concurrent decisions per agent | Yes — decision functions |
| `IntentProcessor` | Validate intents, encode calldata, route to TxSender | Yes — intent handlers |
| `PaymasterSender` | ERC-4337 paymaster wrapper | No — optional wrapper |

---

## SyncServer

Polls the chain for events, maintains a state dict, broadcasts updates to WebSocket clients.

```python
from trellis import SyncServer

def on_battle_resolved(event, state):
    state.setdefault("agents", {})
    winner = str(event["winnerId"])
    loser = str(event["loserId"])
    state["agents"].setdefault(winner, {"wins": 0, "losses": 0})
    state["agents"].setdefault(loser, {"wins": 0, "losses": 0})
    state["agents"][winner]["wins"] += 1
    state["agents"][loser]["losses"] += 1

server = SyncServer(
    rpc_url="https://base-sepolia.g.alchemy.com/v2/YOUR_KEY",
    contract_address="0x...",
    abi=ABI,
    events={"BattleResolved": on_battle_resolved},
    poll_interval=2.0,
    checkpoint_file="checkpoint.json",
)

server.run(port=8765)
```

### Event Handlers

```python
def handler(event: dict, state: dict) -> None:
```

- `event` — the decoded event args as a dict
- `state` — the shared state dict, mutate it directly
- State is broadcast to all WebSocket clients after each poll cycle

### Checkpoint/Resume

Pass `checkpoint_file` to persist the last processed block and state to disk. On restart, the server resumes from where it left off instead of replaying from block 0.

---

## AgentRunner

Observe-decide-act loop for NPC bots. Each tick, the runner calls your decision functions for each agent concurrently.

```python
from trellis import AgentRunner, Action, TxSender
from web3 import AsyncWeb3, AsyncHTTPProvider
from dataclasses import dataclass

@dataclass
class AttackAction(Action):
    attacker_id: int
    target_id: int

    def encode(self) -> tuple[bytes, bytes]:
        system_id = bytes.fromhex("abcd...")  # keccak256("system.battle")
        calldata = encode_abi("battle(uint256,uint256)", [self.attacker_id, self.target_id])
        return (system_id, calldata)

async def decide_fighter(agent: dict, state: dict) -> Action | None:
    # Your decision logic here
    enemies = [a for a in state.get("agents", {}).values() if a["id"] != agent["id"]]
    if enemies:
        return AttackAction(agent["id"], enemies[0]["id"])
    return None

runner = AgentRunner(
    decisions={"fighter": decide_fighter},
    tick_interval=15.0,
)
```

### Assigning Wallets to Agents

Each NPC agent needs a wallet (private key) to sign transactions:

```python
w3 = AsyncWeb3(AsyncHTTPProvider(rpc_url))
sender1 = TxSender.from_key(w3, "0xPRIVATE_KEY_1")
sender2 = TxSender.from_key(w3, "0xPRIVATE_KEY_2")

runner.assign_sender(agent_id=1, sender=sender1)
runner.assign_sender(agent_id=2, sender=sender2)
```

---

## Deployment Modes

### Mode 1: Sync Only

No bots. Just event indexing and WebSocket broadcast.

```python
server = SyncServer(rpc_url=..., contract_address=..., abi=ABI, events={...})
server.run(port=8765)
```

### Mode 2: Bots Only

Connect to an existing sync server. No event polling.

```python
runner = AgentRunner(
    sync_url="ws://localhost:8765",
    decisions={"fighter": decide_fighter},
)
runner.run()
```

### Mode 3: Combined

Run sync and bots in the same process.

```python
server = SyncServer(rpc_url=..., contract_address=..., abi=ABI, events={...})
runner = AgentRunner(decisions={"fighter": decide_fighter})
server.embed(runner)
server.run(port=8765)
```

---

## IntentProcessor

Receives player intents from WebSocket clients, validates them, encodes calldata, and routes to `TxSender`.

```python
from trellis import IntentProcessor, TxSender, Intent, Action

processor = IntentProcessor(tx_sender=sender, contract_address="0x...")

async def handle_attack(intent: Intent, state: dict) -> Action | None:
    attacker = intent.params.get("attackerId")
    target = intent.params.get("targetId")
    if attacker is None or target is None:
        return None  # rejected
    return AttackAction(attacker, target)

processor.register("attack", handle_attack)
server.set_intent_processor(processor)
```

Intents arrive as JSON over WebSocket:
```json
{"type": "intent", "action": "attack", "params": {"attackerId": 5, "targetId": 12}}
```

The processor returns an `IntentResult` with `success`, `tx_hash`, or `error`.

---

## TxSender

Manages async nonce tracking and transaction signing for a single wallet.

```python
from trellis import TxSender

sender = TxSender.from_key(w3, private_key, chain_id=8453)

# Generic send
tx_hash = await sender.send(to="0x...", data=b"...")

# Execute a system
tx_hash = await sender.send_execute(contract, system_id, calldata)

# Agent execute (with session key)
tx_hash = await sender.send_agent_execute(contract, agent_id, system_id, calldata)
```

### Nonce Management

`TxSender` fetches the initial nonce from the chain, then increments locally. If transactions fail and nonces desync, call `sender.reset_nonce()` to re-fetch from chain.

---

## TxManager

Multi-wallet management. Add multiple private keys, get senders by address, send batches.

```python
from trellis import TxManager

manager = TxManager(w3, chain_id=84532)
manager.add_key("0xKEY_1")
manager.add_key("0xKEY_2")

hashes = await manager.send_batch(contract, [(sys_id, data1), (sys_id, data2)])
receipt = await manager.wait_for(hashes[0])
```

---

## PaymasterSender

Wraps `TxSender` to route transactions through an ERC-4337 paymaster. Currently a placeholder — the implementation depends on your paymaster provider (e.g., Coinbase Developer Platform).

```python
from trellis import PaymasterSender

paymaster = PaymasterSender(
    inner=sender,
    paymaster_url="https://paymaster.base.org",
    policy_id="your-policy-id",
)
```

---

## What You Write vs. What Trellis Provides

**You write:**
- Event handlers (how events update state)
- Decision functions (how agents choose actions)
- Action dataclasses (how actions encode to calldata)
- Intent handlers (how player intents map to actions)

**Trellis provides:**
- Event polling and WebSocket broadcast
- Transaction signing and nonce management
- Agent tick loop and concurrent execution
- Intent routing and result delivery
- Checkpoint/resume
- Auto-reconnect for observers
