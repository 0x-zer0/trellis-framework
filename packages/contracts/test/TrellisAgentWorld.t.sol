// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {TrellisAgentWorld} from "../src/core/TrellisAgentWorld.sol";
import {TrellisWorld} from "../src/core/TrellisWorld.sol";
import {MockSystem} from "./mocks/MockSystem.sol";

contract TrellisAgentWorldTest is Test {
    TrellisAgentWorld world;
    MockSystem mockSystem;
    bytes32 constant SYSTEM_ID = keccak256("system.mock");

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    event AgentMinted(uint256 indexed agentId, address indexed owner);
    event Pinged(address trustedCaller, uint256 agentId);

    function setUp() public {
        world = new TrellisAgentWorld("Trellis Agents", "AGENT");
        mockSystem = new MockSystem();
        world.setSystem(SYSTEM_ID, address(mockSystem));
    }

    function test_mintAgent() public {
        vm.expectEmit(true, true, false, true);
        emit AgentMinted(1, alice);
        uint256 id = world.mintAgent(alice);
        assertEq(id, 1);
        assertEq(world.ownerOf(1), alice);
        assertEq(world.balanceOf(alice), 1);
    }

    function test_mintAgent_sequential() public {
        uint256 a = world.mintAgent(alice);
        uint256 b = world.mintAgent(bob);
        assertEq(a, 1);
        assertEq(b, 2);
    }

    function test_mintAgent_paused() public {
        world.setPaused(true);
        vm.expectRevert(TrellisWorld.WorldPaused.selector);
        world.mintAgent(alice);
    }

    function test_agentExecute_asOwner() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(alice);
        vm.expectEmit(true, false, false, true);
        emit Pinged(alice, agentId);
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_agentExecute_notOwnerNoSession() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(TrellisAgentWorld.SessionNotActive.selector, agentId));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_agentBatchExecute() public {
        uint256 agentId = world.mintAgent(alice);
        bytes32 keyA = keccak256("a");
        bytes32 keyB = keccak256("b");

        bytes32[] memory ids = new bytes32[](2);
        bytes[] memory datas = new bytes[](2);
        ids[0] = SYSTEM_ID;
        ids[1] = SYSTEM_ID;
        datas[0] = abi.encodeCall(MockSystem.setValue, (keyA, 100));
        datas[1] = abi.encodeCall(MockSystem.setValue, (keyB, 200));

        vm.prank(alice);
        world.agentBatchExecute(agentId, ids, datas);

        bytes memory r1 = world.execute(SYSTEM_ID, abi.encodeCall(MockSystem.getValue, (keyA)));
        assertEq(abi.decode(r1, (uint256)), 100);
    }

    function test_tokenURI_noMetadataSystem() public {
        world.mintAgent(alice);
        assertEq(world.tokenURI(1), "");
    }

    function test_supportsInterface() public view {
        assertTrue(world.supportsInterface(0x80ac58cd)); // ERC721
        assertTrue(world.supportsInterface(0x780e9d63)); // ERC721Enumerable
    }
}
