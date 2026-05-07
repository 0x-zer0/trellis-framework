// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {TrellisSlots} from "./TrellisSlots.sol";

abstract contract SystemBase {
    function _trustedCaller() internal view returns (address c) {
        bytes32 slot = TrellisSlots.CALLER_SLOT;
        assembly {
            c := tload(slot)
        }
    }

    function _trustedAgent() internal view returns (uint256 agentId) {
        bytes32 slot = TrellisSlots.AGENT_SLOT;
        assembly {
            agentId := tload(slot)
        }
    }

    modifier onlyTrusted() {
        require(_trustedCaller() != address(0), "SystemBase: no trusted caller");
        _;
    }
}
