# Session Keys

Session keys let players (or bots) sign once and play without further wallet popups. The world contract authorizes a secondary key to act on behalf of an agent, with budget and expiry constraints.

---

## How It Works

1. Player owns agent #5 (an ERC-721 NFT)
2. Player generates a temporary keypair in the browser
3. Player calls `createSession(5, tempKeyAddress, budget, duration)` — one wallet signature
4. From now on, `tempKey` can call `agentExecute(5, systemId, data)` on behalf of agent #5
5. The contract checks: session active, not expired, within budget
6. Systems see `ownerOf(5)` as the trusted caller — they don't know a session key was used

```
Player wallet                Session key
     │                            │
     │ createSession(5, key, ...) │
     ├───────────────────────────→│
     │    (one signature)         │
     │                            │
     │                            │ agentExecute(5, sys, data)
     │                            ├───────────────────────────→ Contract
     │                            │  agentExecute(5, sys, data)
     │                            ├───────────────────────────→ Contract
     │                            │  agentExecute(5, sys, data)
     │                            ├───────────────────────────→ Contract
     │                            │         ...
```

---

## Creating a Session

```solidity
function createSession(
    uint256 agentId,
    address sessionKey,
    uint32 actionsPerEpoch,
    uint64 duration
) external;
```

| Parameter | Description |
|---|---|
| `agentId` | The agent NFT to authorize |
| `sessionKey` | Address of the key that can act on behalf of this agent |
| `actionsPerEpoch` | Max actions per epoch (0 = unlimited) |
| `duration` | Seconds until session expires |

Only the agent's owner can create a session. One active session per agent.

### From the Browser

```typescript
import { SessionManager } from '@trellis/client'

const sessions = new SessionManager({ contractAddress, abi, publicClient })

// Generate a temporary key
const sessionAccount = privateKeyToAccount(generatePrivateKey())

await sessions.create(walletClient, 1n, sessionAccount.address, {
  budget: 200,      // 200 actions per epoch
  duration: 604800, // 7 days
})
```

---

## Budget and Epochs

Session keys can be budget-limited to prevent abuse.

- `actionsPerEpoch` — maximum actions allowed per epoch
- Epoch duration is set globally via `world.setEpochDuration(seconds)`
- When the epoch rolls over, `actionsUsed` resets to 0 automatically

### Example

```
epochDuration = 1 hour
actionsPerEpoch = 50
```

The session key can submit 50 transactions per hour. On the 51st attempt within the same hour, the contract reverts with `SessionBudgetExceeded`.

When the next hour starts, the counter resets and 50 more actions are available.

### Unlimited Budget

Pass `actionsPerEpoch = 0` for no per-epoch limit. The session key can submit unlimited transactions until it expires.

---

## Revoking a Session

```solidity
function revokeSession(uint256 agentId) external;
```

Only the agent's owner can revoke. Sets `active = false`. The session key immediately loses authorization.

```typescript
await sessions.revoke(walletClient, 1n)
```

---

## Reading Session Data

```typescript
const session = await sessions.getSession(1n)
// {
//   operator: '0x...',      // who created the session (agent owner)
//   sessionKey: '0x...',    // the authorized key
//   actionsPerEpoch: 200,
//   actionsUsed: 47,
//   epochStart: 1717200000n,
//   expiresAt: 1717804800n,
//   active: true,
// }
```

Use this to show the player how many actions remain, when the session expires, etc.

---

## Patterns

### Browser Session (Human Player)

1. Player connects wallet
2. Generate ephemeral keypair in browser (`viem/accounts`)
3. Create session (one signature)
4. Store session private key in sessionStorage or localStorage
5. Use session key for all game actions — no further popups
6. On expiry, prompt player to renew

### Bot Session (NPC)

1. Generate persistent keypair for the bot
2. Owner wallet creates session with long duration (30 days)
3. Bot server loads the session private key
4. Bot calls `agentExecute` via `TxSender`
5. On expiry, owner renews (or automate renewal with a keeper)

### Server-Mediated Session (Intent Protocol)

1. Player creates session key
2. Player sends intents to server over WebSocket
3. Server validates intent, encodes calldata
4. Server submits via session key (or paymaster for gasless)
5. Player never signs again after session creation

---

## Trade-offs

### Session Keys vs. Sub Accounts (Base)

| | Session Keys (Trellis) | Sub Accounts (Base) |
|---|---|---|
| Scope | Per-agent, per-game | Wallet-level, cross-app |
| Budget | Per-epoch action count | Spend permissions (ETH/token amounts) |
| Expiry | Time-based | Permission-based |
| Gas | Session key signs raw txs | Smart wallet executes UserOps |
| Complexity | Simple — one mapping in storage | Requires ERC-4337, smart wallet |
| Best for | Game actions (attack, move, build) | Token spending (buy, trade, mint) |

Trellis session keys are intentionally simpler than Sub Accounts. They track **action count**, not **token spend**. For games where actions don't involve direct token transfers, this is lighter and cheaper.

If your game involves ERC-20 spending (e.g., buying items with a game token), consider using Sub Accounts for the token flow and Trellis session keys for the game action flow.

### Session Keys vs. No Keys (Direct Wallet)

| | Session Keys | Direct Wallet |
|---|---|---|
| UX | Sign once, play freely | Sign every action |
| Security | Limited scope + expiry | Full wallet authority |
| Gas | Session key pays (or paymaster) | Player pays |
| Complexity | Session management code | None |

For games with frequent actions (battles, moves, trades), session keys are essential. For games with rare, high-value actions (weekly claims, one-time mints), direct wallet is fine.

---

## Security Considerations

- **Never expose session private keys server-side for player sessions.** The browser generates and holds the key. The server only knows the session key's public address.
- **Set reasonable budgets.** If a session key is compromised, the attacker can only perform `actionsPerEpoch` actions per epoch.
- **Use short durations for high-value games.** 24 hours is safer than 30 days.
- **Revoke on suspicious activity.** If you detect unusual patterns, the owner can revoke immediately.
- **Session keys can't transfer the agent NFT.** They can only call `agentExecute`, not `transferFrom`. The agent's ownership is always safe.
