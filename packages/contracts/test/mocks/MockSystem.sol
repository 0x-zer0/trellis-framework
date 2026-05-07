// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {SystemBase} from "../../src/core/SystemBase.sol";

contract MockSystem is SystemBase {
    event Pinged(address trustedCaller, uint256 agentId);
    event ValueSet(bytes32 key, uint256 value);

    mapping(bytes32 => uint256) public values;

    function ping() external onlyTrusted {
        emit Pinged(_trustedCaller(), _trustedAgent());
    }

    function setValue(bytes32 key, uint256 value) external onlyTrusted {
        values[key] = value;
        emit ValueSet(key, value);
    }

    function getValue(bytes32 key) external view returns (uint256) {
        return values[key];
    }

    function reverting() external pure {
        revert("MockSystem: intentional revert");
    }
}
