# Client

The `@trellis/client` package is the browser layer. WebSocket state sync, intent sending, session key management, and direct contract interaction.

```bash
npm install @trellis/client
```

No renderer opinions. Plug into React, Phaser, PixiJS, Three.js, Godot, or vanilla JS.

---

## Two Modes

### Mode 1: Direct (No Server)

For games that don't need a server. Use `ContractClient` to write and viem's `readContract`/`watchContractEvent` to read.

```typescript
import { ContractClient, SessionManager } from '@trellis/client'
import { createPublicClient, createWalletClient, http } from 'viem'
import { baseSepolia } from 'viem/chains'

const publicClient = createPublicClient({ chain: baseSepolia, transport: http() })
const walletClient = createWalletClient({ chain: baseSepolia, transport: http(), account })

const contract = new ContractClient({
  contractAddress: '0x...',
  abi: WORLD_ABI,
  walletClient,
  publicClient,
})

await contract.execute(BATTLE_SYSTEM_ID, battleCalldata)
```

### Mode 2: Server-Backed (WebSocket)

For games with a `trellis-server` running. Use `SyncClient` for state and `IntentClient` for actions.

```typescript
import { SyncClient, IntentClient } from '@trellis/client'

const sync = new SyncClient({ wsUrl: 'ws://localhost:8765' })
sync.on('stateChange', (state) => renderGame(state))

const intent = new IntentClient({ wsUrl: 'ws://localhost:8765' })
await intent.send({ action: 'attack', attackerId: 5, targetId: 12 })
```

---

## SyncClient

Connects to the sync server's WebSocket. Receives a full state snapshot on connect, then incremental updates.

```typescript
const sync = new SyncClient({ wsUrl: 'ws://localhost:8765' })

sync.on('stateChange', (state) => {
  // state is the full game state dict from the server
  updateUI(state)
})

// Read current state at any time
const currentState = sync.getState()

// Disconnect
sync.close()
```

### Auto-Reconnect

If the WebSocket drops, `SyncClient` automatically reconnects with exponential backoff (1s → 2s → 4s → ... → 30s max). On reconnect, it receives a fresh snapshot.

### Events

| Event | Payload | When |
|---|---|---|
| `stateChange` | `Record<string, unknown>` | New state snapshot or update from server |
| `connected` | — | WebSocket opened |
| `error` | — | WebSocket error |

---

## IntentClient

Sends player intents to the server over WebSocket. The server validates, encodes, and submits onchain.

```typescript
const intent = new IntentClient({ wsUrl: 'ws://localhost:8765' })

// Send returns a promise that resolves with the result
const result = await intent.send({
  action: 'attack',
  attackerId: 5,
  targetId: 12,
})

if (result.success) {
  console.log('Tx:', result.tx_hash)
} else {
  console.log('Failed:', result.error)
}
```

### Events

| Event | Payload | When |
|---|---|---|
| `result` | `IntentResult` | Any intent result received |
| `sessionExpired` | — | Server signals session expiry |

### Timeout

Intents timeout after 30 seconds if no result is received. The promise rejects with `"Intent timeout"`.

---

## ContractClient

Direct contract interaction without a server. Wraps viem for `execute`, `agentExecute`, `batchExecute`, and reads.

```typescript
const contract = new ContractClient({
  contractAddress: '0x...',
  abi: WORLD_ABI,
  walletClient,
  publicClient,
})

// Execute a system
await contract.execute(systemId, calldata)

// Execute as an agent
await contract.agentExecute(1n, systemId, calldata)

// Batch execute
await contract.batchExecute([
  { systemId: MINT_SYSTEM, calldata: mintData },
  { systemId: BATTLE_SYSTEM, calldata: battleData },
])

// Read contract state
const owner = await contract.read('ownerOf', [1n])
```

All write methods wait for the transaction receipt before resolving.

---

## SessionManager

Create, revoke, and read session keys for agents.

```typescript
import { SessionManager } from '@trellis/client'

const sessions = new SessionManager({
  contractAddress: '0x...',
  abi: WORLD_ABI,
  publicClient,
})

// Create a session key (200 actions/epoch, 7 days)
await sessions.create(walletClient, 1n, sessionKeyAddress, {
  budget: 200,
  duration: 86400 * 7,
})

// Read session data
const session = await sessions.getSession(1n)
console.log(session.active, session.actionsUsed, session.expiresAt)

// Revoke
await sessions.revoke(walletClient, 1n)
```

### Typical Session Flow

1. Player connects wallet
2. Generate a session key (random keypair) in the browser
3. Call `sessions.create(wallet, agentId, sessionKeyAddress, options)`
4. Player signs once — this is the only wallet popup
5. From now on, the server uses the session key to submit transactions
6. On session expiry, prompt the player to renew

---

## Types

```typescript
interface Intent {
  action: string;
  [key: string]: unknown;
}

interface IntentResult {
  success: boolean;
  tx_hash?: string;
  error?: string;
}

interface SessionOptions {
  budget: number;    // actions per epoch (0 = unlimited)
  duration: number;  // seconds until expiry
}
```
