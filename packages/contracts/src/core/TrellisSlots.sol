// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library TrellisSlots {
    bytes32 constant CALLER_SLOT = keccak256("trellis.trusted.caller");
    bytes32 constant AGENT_SLOT = keccak256("trellis.trusted.agent");
}
