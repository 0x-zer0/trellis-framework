# Getting Started

Deploy a working onchain game on Base Sepolia in 30 minutes.

This guide walks through building a minimal autobattler — mint fighters, battle them, earn rewards — using `TrellisAgentWorld` and two system contracts. No server required.

---

## Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation) installed
- A wallet with Base Sepolia ETH ([faucet](https://www.coinbase.com/faucets/base-ethereum-goerli-faucet))
- An RPC URL (Alchemy, Infura, or public Base Sepolia RPC)

---

## 1. Set Up the Project

```bash
mkdir my-game && cd my-game
forge init --no-git .
```

Install Trellis contracts as a dependency:

```bash
forge install trellis/trellis --no-git
```

Add the remapping to `remappings.txt`:

```
@trellis/=lib/trellis/packages/contracts/src/
```

---

## 2. Define Your Game Storage

Create `src/FighterStorage.sol`:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library FighterStorage {
    bytes32 constant STORAGE_SLOT =
        keccak256(abi.encode(uint256(keccak256("mygame.fighter.storage")) - 1))
        & ~bytes32(uint256(0xff));

    struct Stats {
        uint32 hp;
        uint32 atk;
        uint32 def;
        uint32 spd;
        uint32 wins;
        uint32 losses;
    }

    struct Layout {
        mapping(uint256 => Stats) fighters;
    }

    function layout() internal pure returns (Layout storage l) {
        bytes32 slot = STORAGE_SLOT;
        assembly { l.slot := slot }
    }
}
```

This uses its own ERC-7201 namespace — zero collision with Trellis internals.

---

## 3. Write System Contracts

Systems are where your game logic lives. They inherit `SystemBase` and are delegatecalled by the world contract, so they share storage.

### MintSystem

`src/systems/MintSystem.sol`:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {SystemBase} from "@trellis/core/SystemBase.sol";
import {FighterStorage} from "../FighterStorage.sol";

contract MintSystem is SystemBase {
    function mint(uint256 agentId) external onlyTrusted {
        FighterStorage.Stats storage stats = FighterStorage.layout().fighters[agentId];
        // Pseudo-random stats from block data
        uint256 seed = uint256(keccak256(abi.encodePacked(block.prevrandao, agentId)));
        stats.hp = uint32(50 + (seed % 50));
        stats.atk = uint32(10 + ((seed >> 8) % 20));
        stats.def = uint32(5 + ((seed >> 16) % 15));
        stats.spd = uint32(5 + ((seed >> 24) % 15));
    }
}
```

### BattleSystem

`src/systems/BattleSystem.sol`:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {SystemBase} from "@trellis/core/SystemBase.sol";
import {FighterStorage} from "../FighterStorage.sol";

contract BattleSystem is SystemBase {
    event BattleResolved(uint256 indexed winnerId, uint256 indexed loserId);

    function battle(uint256 attackerId, uint256 targetId) external onlyTrusted {
        FighterStorage.Layout storage store = FighterStorage.layout();
        FighterStorage.Stats storage a = store.fighters[attackerId];
        FighterStorage.Stats storage b = store.fighters[targetId];

        require(a.hp > 0 && b.hp > 0, "Fighters must exist");

        uint256 attackerPower = uint256(a.atk) * uint256(a.spd);
        uint256 defenderPower = uint256(b.def) * uint256(b.spd);

        if (attackerPower >= defenderPower) {
            a.wins++;
            b.losses++;
            emit BattleResolved(attackerId, targetId);
        } else {
            b.wins++;
            a.losses++;
            emit BattleResolved(targetId, attackerId);
        }
    }
}
```

---

## 4. Write the Deploy Script

`script/Deploy.s.sol`:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Script} from "forge-std/Script.sol";
import {TrellisAgentWorld} from "@trellis/core/TrellisAgentWorld.sol";
import {MintSystem} from "../src/systems/MintSystem.sol";
import {BattleSystem} from "../src/systems/BattleSystem.sol";

contract Deploy is Script {
    function run() external {
        vm.startBroadcast();

        TrellisAgentWorld world = new TrellisAgentWorld("Fighters", "FIGHT");

        MintSystem mintSystem = new MintSystem();
        BattleSystem battleSystem = new BattleSystem();

        world.setSystem(keccak256("system.mint"), address(mintSystem));
        world.setSystem(keccak256("system.battle"), address(battleSystem));

        vm.stopBroadcast();
    }
}
```

---

## 5. Deploy

```bash
# Set your private key and RPC
export PRIVATE_KEY=0x...
export RPC_URL=https://sepolia.base.org

forge build
forge script script/Deploy.s.sol --rpc-url $RPC_URL --private-key $PRIVATE_KEY --broadcast
```

Note the deployed `TrellisAgentWorld` address from the output.

---

## 6. Interact

Using `cast` (included with Foundry):

```bash
WORLD=0x...  # your deployed address

# Mint an agent (NFT)
cast send $WORLD "mintAgent(address)" $YOUR_ADDRESS --rpc-url $RPC_URL --private-key $PRIVATE_KEY

# Initialize fighter stats (agent ID = 1)
cast send $WORLD "execute(bytes32,bytes)" \
  $(cast keccak "system.mint") \
  $(cast abi-encode "mint(uint256)" 1) \
  --rpc-url $RPC_URL --private-key $PRIVATE_KEY

# Mint a second agent and init stats, then battle
cast send $WORLD "mintAgent(address)" $YOUR_ADDRESS --rpc-url $RPC_URL --private-key $PRIVATE_KEY
cast send $WORLD "execute(bytes32,bytes)" \
  $(cast keccak "system.mint") \
  $(cast abi-encode "mint(uint256)" 2) \
  --rpc-url $RPC_URL --private-key $PRIVATE_KEY

# Battle agent 1 vs agent 2
cast send $WORLD "execute(bytes32,bytes)" \
  $(cast keccak "system.battle") \
  $(cast abi-encode "battle(uint256,uint256)" 1 2) \
  --rpc-url $RPC_URL --private-key $PRIVATE_KEY
```

---

## What's Next

- **Add a server** — see [Server](server.md) for event syncing and NPC bots
- **Add a browser client** — see [Client](client.md) for WebSocket sync and gasless intents
- **Add session keys** — see [Session Keys](session-keys.md) for one-signature UX
- **Understand the architecture** — see [Architecture](architecture.md)
