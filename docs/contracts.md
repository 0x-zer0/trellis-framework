# Contracts

The `@trellis/contracts` package is the onchain layer. Five core contracts, two libraries, one interface.

---

## TrellisWorld

The base contract for all Trellis games. No NFTs, no session keys — just the system dispatch pattern.

```solidity
contract TrellisWorld is Ownable { ... }
```

### Functions

| Function | Access | Description |
|---|---|---|
| `execute(bytes32 systemId, bytes data)` | Anyone | Delegatecall a registered system. Injects `msg.sender` as trusted caller. |
| `batchExecute(bytes32[] systemIds, bytes[] datas)` | Anyone | Execute multiple systems in sequence. |
| `setSystem(bytes32 systemId, address impl)` | Owner | Register or replace a system. |
| `setSystems(bytes32[] ids, address[] impls)` | Owner | Batch register systems. |
| `setPaused(bool paused)` | Owner | Pause/unpause all execution. |
| `setEpochDuration(uint64 duration)` | Owner | Set epoch length for session key budgets. |

### Events

- `SystemSet(bytes32 indexed systemId, address indexed impl)`
- `Executed(bytes32 indexed systemId, address indexed caller)`

### When to use

Games where players are wallets, not agents. Idle games, clickers, pure economy games. No NFT minting, no session keys.

---

## TrellisAgentWorld

Extends `TrellisWorld` with the full agent stack. The default for most games.

```solidity
contract TrellisAgentWorld is TrellisWorld, ERC721Enumerable { ... }
```

### Additional Functions

| Function | Access | Description |
|---|---|---|
| `mintAgent(address to)` | Anyone | Mint an agent NFT. Returns the new agent ID. |
| `createSession(uint256 agentId, address sessionKey, uint32 actionsPerEpoch, uint64 duration)` | Agent owner | Create a session key for an agent. |
| `revokeSession(uint256 agentId)` | Agent owner | Revoke the active session. |
| `agentExecute(uint256 agentId, bytes32 systemId, bytes data)` | Owner or session key | Execute a system on behalf of an agent. |
| `agentBatchExecute(uint256 agentId, bytes32[] systemIds, bytes[] datas)` | Owner or session key | Batch execute for an agent. |
| `getSession(uint256 agentId)` | Anyone (view) | Read session data. |

### Additional Events

- `AgentMinted(uint256 indexed agentId, address indexed owner)`
- `SessionCreated(uint256 indexed agentId, address indexed sessionKey, uint32 actionsPerEpoch, uint64 expiresAt)`
- `SessionRevoked(uint256 indexed agentId)`
- `AgentExecuted(uint256 indexed agentId, bytes32 indexed systemId, address indexed caller)`

### Authorization Flow

When `agentExecute` is called:

1. If `msg.sender == ownerOf(agentId)` → authorized immediately
2. Otherwise, check the session:
   - Session must be active
   - Session must not be expired
   - `msg.sender` must match the session key
   - If epoch has rolled over, reset `actionsUsed`
   - If `actionsPerEpoch > 0`, check budget and increment

The trusted caller injected into transient storage is always `ownerOf(agentId)`, regardless of whether the owner or a session key made the call.

### Token URI

If a system is registered with ID `keccak256("system.metadata")`, `tokenURI()` delegates to it via `staticcall`. Otherwise returns empty string.

---

## TrellisStorage

ERC-7201 namespaced storage for Trellis internals. Games never write to this directly.

```solidity
library TrellisStorage {
    struct GameConfig {
        uint64 epochDuration;
        bool paused;
    }

    struct SessionData {
        address operator;
        address sessionKey;
        uint32 actionsPerEpoch;
        uint32 actionsUsed;
        uint64 epochStart;
        uint64 expiresAt;
        bool active;
    }

    struct Layout {
        GameConfig config;
        mapping(uint256 => SessionData) sessions;
        uint256 totalEntities;
    }
}
```

### Defining Your Own Storage

Create a library with its own ERC-7201 namespace:

```solidity
library MyGameStorage {
    bytes32 constant STORAGE_SLOT =
        keccak256(abi.encode(uint256(keccak256("mygame.v1.storage")) - 1))
        & ~bytes32(uint256(0xff));

    struct Layout {
        mapping(uint256 => uint256) scores;
        uint256 totalGames;
    }

    function layout() internal pure returns (Layout storage l) {
        bytes32 slot = STORAGE_SLOT;
        assembly { l.slot := slot }
    }
}
```

Use a unique string for `keccak256` to avoid collision. Convention: `"yourproject.module.storage"`.

---

## SystemBase

Abstract base contract for all game systems. Provides trusted caller context via transient storage.

```solidity
abstract contract SystemBase {
    function _trustedCaller() internal view returns (address);
    function _trustedAgent() internal view returns (uint256);
    modifier onlyTrusted();
}
```

| Function | Returns | Description |
|---|---|---|
| `_trustedCaller()` | `address` | The authorized address. `msg.sender` for `execute`, `ownerOf(agentId)` for `agentExecute`. |
| `_trustedAgent()` | `uint256` | The agent ID. `0` for non-agent calls. |
| `onlyTrusted` | modifier | Reverts if no trusted caller is set (prevents direct calls to system contracts). |

### Writing a System

```solidity
contract MySystem is SystemBase {
    function doSomething(uint256 entityId) external onlyTrusted {
        address who = _trustedCaller();
        uint256 agent = _trustedAgent();
        // Your game logic here
    }
}
```

Systems are delegatecalled by the world, so they share storage. Never deploy and call a system directly — it won't have the right storage context.

---

## KeeperMulticall

Batch execution wrapper for external keepers and bots.

```solidity
contract KeeperMulticall {
    function multicall(
        address world,
        bytes32[] calldata systemIds,
        bytes[] calldata callDatas
    ) external;
}
```

Unlike `batchExecute` on the world (which runs in a single transaction with a single trusted caller), `KeeperMulticall` makes separate `call`s. Each call has its own `msg.sender` context. Useful for keepers that need to execute multiple independent actions.

---

## EntityLib

Utility library for packing entity type and ID into a single `uint256`.

```solidity
library EntityLib {
    function encode(bytes16 entityType, uint128 id) internal pure returns (uint256);
    function decode(uint256 entity) internal pure returns (bytes16 entityType, uint128 id);
    function typeOf(uint256 entity) internal pure returns (bytes16);
    function idOf(uint256 entity) internal pure returns (uint128);
}
```

Useful when systems need to reference different entity types (fighters, buildings, resources) in a single mapping.

---

## LazyMath

Rate-times-elapsed helpers for idle game mechanics. Compute accumulated value without writing to storage every block.

```solidity
library LazyMath {
    function accrued(uint256 rate, uint256 lastUpdate) internal view returns (uint256);
    function accruedBetween(uint256 rate, uint256 start, uint256 end) internal pure returns (uint256);
    function accruedScaled(uint256 rate, uint256 lastUpdate, uint256 scale) internal view returns (uint256);
    function snapshot(uint256 accumulated, uint256 rate, uint256 lastUpdate)
        internal view returns (uint256 newAccumulated, uint256 newLastUpdate);
}
```

### Example: Idle Resource Generation

```solidity
struct Mine {
    uint256 resourceRate;   // resources per second
    uint256 lastClaim;
    uint256 accumulated;
}

function claimResources(uint256 mineId) external onlyTrusted {
    Mine storage mine = mines[mineId];
    (mine.accumulated, mine.lastClaim) = LazyMath.snapshot(
        mine.accumulated, mine.resourceRate, mine.lastClaim
    );
}
```

Only writes to storage when the player actually claims — not every block.
