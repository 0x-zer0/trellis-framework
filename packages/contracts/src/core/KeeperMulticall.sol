// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

contract KeeperMulticall {
    error CallFailed(uint256 index, bytes reason);

    function multicall(address world, bytes32[] calldata systemIds, bytes[] calldata callDatas) external {
        require(systemIds.length == callDatas.length, "KeeperMulticall: length mismatch");
        for (uint256 i = 0; i < systemIds.length; i++) {
            (bool ok, bytes memory reason) =
                world.call(abi.encodeWithSignature("execute(bytes32,bytes)", systemIds[i], callDatas[i]));
            if (!ok) revert CallFailed(i, reason);
        }
    }
}
