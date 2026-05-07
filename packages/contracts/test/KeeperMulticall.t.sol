// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {TrellisWorld} from "../src/core/TrellisWorld.sol";
import {KeeperMulticall} from "../src/core/KeeperMulticall.sol";
import {MockSystem} from "./mocks/MockSystem.sol";

contract KeeperMulticallTest is Test {
    TrellisWorld world;
    KeeperMulticall keeper;
    MockSystem mockSystem;
    bytes32 constant SYSTEM_ID = keccak256("system.mock");

    event ValueSet(bytes32 key, uint256 value);

    function setUp() public {
        world = new TrellisWorld();
        keeper = new KeeperMulticall();
        mockSystem = new MockSystem();
        world.setSystem(SYSTEM_ID, address(mockSystem));
    }

    function test_multicall() public {
        bytes32 keyA = keccak256("a");
        bytes32 keyB = keccak256("b");

        bytes32[] memory ids = new bytes32[](2);
        bytes[] memory datas = new bytes[](2);
        ids[0] = SYSTEM_ID;
        ids[1] = SYSTEM_ID;
        datas[0] = abi.encodeCall(MockSystem.setValue, (keyA, 10));
        datas[1] = abi.encodeCall(MockSystem.setValue, (keyB, 20));

        keeper.multicall(address(world), ids, datas);

        bytes memory r1 = world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.getValue, (keyA)));
        bytes memory r2 = world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.getValue, (keyB)));
        assertEq(abi.decode(r1, (uint256)), 10);
        assertEq(abi.decode(r2, (uint256)), 20);
    }

    function test_multicall_lengthMismatch() public {
        bytes32[] memory ids = new bytes32[](2);
        bytes[] memory datas = new bytes[](1);
        vm.expectRevert("KeeperMulticall: length mismatch");
        keeper.multicall(address(world), ids, datas);
    }

    function test_multicall_revertPropagates() public {
        bytes32[] memory ids = new bytes32[](1);
        bytes[] memory datas = new bytes[](1);
        ids[0] = SYSTEM_ID;
        datas[0] = abi.encodeCall(MockSystem.reverting, ());

        vm.expectRevert();
        keeper.multicall(address(world), ids, datas);
    }
}
