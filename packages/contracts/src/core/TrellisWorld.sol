// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {TrellisStorage} from "./TrellisStorage.sol";
import {TrellisSlots} from "./TrellisSlots.sol";

contract TrellisWorld is Ownable {
    mapping(bytes32 => address) public systems;

    event SystemSet(bytes32 indexed systemId, address indexed impl);
    event Executed(bytes32 indexed systemId, address indexed caller);

    error SystemNotRegistered(bytes32 systemId);
    error SystemCallFailed(bytes32 systemId, bytes reason);
    error WorldPaused();
    error LengthMismatch();

    modifier whenNotPaused() {
        if (TrellisStorage.layout().config.paused) revert WorldPaused();
        _;
    }

    constructor() Ownable(msg.sender) {}

    function setSystem(bytes32 systemId, address impl) external onlyOwner {
        systems[systemId] = impl;
        emit SystemSet(systemId, impl);
    }

    function setSystems(bytes32[] calldata systemIds, address[] calldata impls) external onlyOwner {
        if (systemIds.length != impls.length) revert LengthMismatch();
        for (uint256 i = 0; i < systemIds.length; i++) {
            systems[systemIds[i]] = impls[i];
            emit SystemSet(systemIds[i], impls[i]);
        }
    }

    function execute(bytes32 systemId, bytes calldata data) external whenNotPaused returns (bytes memory) {
        return _execute(systemId, data, msg.sender, 0);
    }

    function batchExecute(bytes32[] calldata systemIds, bytes[] calldata datas)
        external
        whenNotPaused
        returns (bytes[] memory results)
    {
        if (systemIds.length != datas.length) revert LengthMismatch();
        results = new bytes[](systemIds.length);
        for (uint256 i = 0; i < systemIds.length; i++) {
            results[i] = _execute(systemIds[i], datas[i], msg.sender, 0);
        }
    }

    function setPaused(bool paused) external onlyOwner {
        TrellisStorage.layout().config.paused = paused;
    }

    function setEpochDuration(uint64 duration) external onlyOwner {
        TrellisStorage.layout().config.epochDuration = duration;
    }

    function _execute(bytes32 systemId, bytes calldata data, address trustedCaller, uint256 agentId)
        internal
        returns (bytes memory)
    {
        address impl = systems[systemId];
        if (impl == address(0)) revert SystemNotRegistered(systemId);

        bytes32 callerSlot = TrellisSlots.CALLER_SLOT;
        bytes32 agentSlot = TrellisSlots.AGENT_SLOT;
        assembly {
            tstore(callerSlot, trustedCaller)
            tstore(agentSlot, agentId)
        }

        (bool ok, bytes memory result) = impl.delegatecall(data);
        if (!ok) revert SystemCallFailed(systemId, result);

        assembly {
            tstore(callerSlot, 0)
            tstore(agentSlot, 0)
        }

        emit Executed(systemId, trustedCaller);
        return result;
    }

    receive() external payable {}
}
