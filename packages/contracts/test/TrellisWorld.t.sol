// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {TrellisWorld} from "../src/core/TrellisWorld.sol";
import {MockSystem} from "./mocks/MockSystem.sol";

contract TrellisWorldTest is Test {
    TrellisWorld world;
    MockSystem mockSystem;
    bytes32 constant SYSTEM_ID = keccak256("system.mock");
    bytes32 constant SYSTEM_ID_2 = keccak256("system.mock2");

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    event SystemSet(bytes32 indexed systemId, address indexed impl);
    event Executed(bytes32 indexed systemId, address indexed caller);
    event Pinged(address trustedCaller, uint256 agentId);
    event ValueSet(bytes32 key, uint256 value);

    function setUp() public {
        world = new TrellisWorld();
        mockSystem = new MockSystem();
        world.setSystem(SYSTEM_ID, address(mockSystem));
    }

    function test_setSystem() public {
        MockSystem newSystem = new MockSystem();
        vm.expectEmit(true, true, false, true);
        emit SystemSet(SYSTEM_ID_2, address(newSystem));
        world.setSystem(SYSTEM_ID_2, address(newSystem));
        assertEq(world.systems(SYSTEM_ID_2), address(newSystem));
    }

    function test_setSystem_onlyOwner() public {
        vm.prank(alice);
        vm.expectRevert();
        world.setSystem(SYSTEM_ID, address(mockSystem));
    }

    function test_setSystems() public {
        MockSystem sys1 = new MockSystem();
        MockSystem sys2 = new MockSystem();
        bytes32[] memory ids = new bytes32[](2);
        address[] memory impls = new address[](2);
        ids[0] = keccak256("sys.a");
        ids[1] = keccak256("sys.b");
        impls[0] = address(sys1);
        impls[1] = address(sys2);

        world.setSystems(ids, impls);
        assertEq(world.systems(ids[0]), address(sys1));
        assertEq(world.systems(ids[1]), address(sys2));
    }

    function test_setSystems_lengthMismatch() public {
        bytes32[] memory ids = new bytes32[](2);
        address[] memory impls = new address[](1);
        vm.expectRevert(TrellisWorld.LengthMismatch.selector);
        world.setSystems(ids, impls);
    }

    function test_execute() public {
        vm.prank(alice);
        vm.expectEmit(true, false, false, true);
        emit Pinged(alice, 0);
        world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_execute_unregisteredSystem() public {
        vm.expectRevert(abi.encodeWithSelector(TrellisWorld.SystemNotRegistered.selector, SYSTEM_ID_2));
        world.execute(SYSTEM_ID_2, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_execute_systemReverts() public {
        vm.expectRevert();
        world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.reverting, ()));
    }

    function test_execute_writesStorage() public {
        bytes32 key = keccak256("test.key");
        world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.setValue, (key, 42)));

        bytes memory result = world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.getValue, (key)));
        uint256 val = abi.decode(result, (uint256));
        assertEq(val, 42);
    }

    function test_batchExecute() public {
        bytes32 keyA = keccak256("a");
        bytes32 keyB = keccak256("b");

        bytes32[] memory ids = new bytes32[](2);
        bytes[] memory datas = new bytes[](2);
        ids[0] = SYSTEM_ID;
        ids[1] = SYSTEM_ID;
        datas[0] = abi.encodeCall(MockSystem.setValue, (keyA, 10));
        datas[1] = abi.encodeCall(MockSystem.setValue, (keyB, 20));

        world.batchExecute(ids, datas);

        bytes memory r1 = world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.getValue, (keyA)));
        bytes memory r2 = world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.getValue, (keyB)));
        assertEq(abi.decode(r1, (uint256)), 10);
        assertEq(abi.decode(r2, (uint256)), 20);
    }

    function test_batchExecute_lengthMismatch() public {
        bytes32[] memory ids = new bytes32[](2);
        bytes[] memory datas = new bytes[](1);
        vm.expectRevert(TrellisWorld.LengthMismatch.selector);
        world.batchExecute(ids, datas);
    }

    function test_paused() public {
        world.setPaused(true);
        vm.expectRevert(TrellisWorld.WorldPaused.selector);
        world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_unpause() public {
        world.setPaused(true);
        world.setPaused(false);
        world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_receivesEther() public {
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        (bool ok,) = address(world).call{value: 1 ether}("");
        assertTrue(ok);
        assertEq(address(world).balance, 1 ether);
    }
}
