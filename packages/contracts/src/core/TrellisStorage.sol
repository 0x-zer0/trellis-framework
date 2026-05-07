// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library TrellisStorage {
    bytes32 constant STORAGE_SLOT =
        keccak256(abi.encode(uint256(keccak256("trellis.core.storage")) - 1)) & ~bytes32(uint256(0xff));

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

    function layout() internal pure returns (Layout storage l) {
        bytes32 slot = STORAGE_SLOT;
        assembly {
            l.slot := slot
        }
    }
}
