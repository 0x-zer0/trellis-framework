# Gas Budget

Base L2 cost estimates for different game patterns. All estimates use Base mainnet pricing as of mid-2026.

---

## Base L2 Gas Context

Base is an L2 rollup on Ethereum. Transaction costs have two components:

- **L2 execution fee** — gas used on Base, priced at the L2 gas price (typically 0.001–0.01 gwei)
- **L1 data fee** — cost of posting transaction data to Ethereum L1

For most Trellis transactions, the L1 data fee dominates. L2 execution is near-free; the cost comes from the calldata posted to L1.

---

## Per-Action Estimates

| Action | Gas (L2) | Typical Cost (USD) | Notes |
|---|---|---|---|
| `execute` (simple system call) | ~80,000 | $0.001–0.01 | Depends on system complexity |
| `agentExecute` (session key) | ~100,000 | $0.001–0.01 | Adds session validation |
| `mintAgent` | ~150,000 | $0.002–0.02 | ERC-721 mint |
| `createSession` | ~70,000 | $0.001–0.01 | Storage writes for session data |
| `batchExecute` (3 calls) | ~200,000 | $0.002–0.02 | Amortizes overhead |
| KeeperMulticall (5 calls) | ~350,000 | $0.003–0.03 | External calls, no delegation |

These are rough estimates. Actual costs depend on L1 gas prices, Base congestion, and your system's storage operations.

---

## Per-Game-Type Budget

### Autobattler (Agent Game)

Typical session: mint 1 fighter, battle 10 times, upgrade twice.

| Action | Count | Est. Cost |
|---|---|---|
| Mint agent | 1 | $0.02 |
| Init stats | 1 | $0.01 |
| Battle | 10 | $0.10 |
| Upgrade | 2 | $0.02 |
| **Total per session** | | **~$0.15** |

With paymaster sponsorship: $0 to the player, ~$0.15 to the game operator.

### Idle Miner (No Agent, Lazy Evaluation)

Typical session: claim mine, upgrade 3 times over a week, prestige once.

| Action | Count | Est. Cost |
|---|---|---|
| Claim mine | 1 | $0.01 |
| Collect resources | 3 | $0.03 |
| Upgrade | 3 | $0.03 |
| Prestige | 1 | $0.01 |
| **Total per week** | | **~$0.08** |

Lazy evaluation means resources accumulate without transactions. Players only pay when they interact.

### Arena (Full Stack, NPC Bots)

20 NPC bots, 4 actions per bot per hour, 24/7 operation.

| | Per Hour | Per Day | Per Month |
|---|---|---|---|
| NPC actions | 80 | 1,920 | 57,600 |
| Est. cost | $0.80 | $19.20 | $576 |

With paymaster: the game operator sponsors all NPC gas.

---

## Paymaster Sponsorship

For the best player UX (zero gas), use an ERC-4337 paymaster:

- [Coinbase Developer Platform](https://www.coinbase.com/developer-platform) provides a paymaster for Base
- Set a gas policy to cap sponsored gas per user/session
- Only sponsor calls to your world contract to prevent abuse

### Cost Control

| Strategy | How |
|---|---|
| Per-session budget | Session key's `actionsPerEpoch` limits tx count |
| Paymaster policy | Cap sponsored gas per address per day |
| Epoch duration | Shorter epochs = tighter budget windows |
| Game design | Fewer actions = lower cost (lazy evaluation, batch actions) |

---

## Optimization Tips

### Reduce Storage Writes

Storage writes (`SSTORE`) are the most expensive operation. Minimize them:

- Use `LazyMath` for accumulating values (compute on read, not write)
- Batch related state changes into a single system call
- Use `batchExecute` instead of multiple `execute` calls

### Minimize Calldata

L1 data fee scales with calldata size. Keep function arguments small:

- Use `uint32` instead of `uint256` where the range allows
- Pack multiple values into a single `bytes32` using `EntityLib`
- Avoid passing large arrays — use IDs to reference onchain data

### Batch Execution

`batchExecute` saves gas vs. separate transactions:

- One transaction overhead instead of N
- One L1 data submission instead of N
- ~20% cheaper for 3+ calls vs. individual transactions

---

## Monitoring

Track gas costs in production:

```python
# In your server's event handler
def on_any_event(event, state):
    state.setdefault("gas_stats", {"total_gas": 0, "tx_count": 0})
    state["gas_stats"]["total_gas"] += event.get("gasUsed", 0)
    state["gas_stats"]["tx_count"] += 1
```

Or use BaseScan's gas tracker for your contract address.
