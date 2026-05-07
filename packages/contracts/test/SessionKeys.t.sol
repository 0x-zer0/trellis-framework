// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {TrellisAgentWorld} from "../src/core/TrellisAgentWorld.sol";
import {TrellisStorage} from "../src/core/TrellisStorage.sol";
import {MockSystem} from "./mocks/MockSystem.sol";

contract SessionKeysTest is Test {
    TrellisAgentWorld world;
    MockSystem mockSystem;
    bytes32 constant SYSTEM_ID = keccak256("system.mock");

    address alice = makeAddr("alice");
    address sessionKey = makeAddr("sessionKey");
    address bob = makeAddr("bob");

    event SessionCreated(uint256 indexed agentId, address indexed sessionKey, uint32 actionsPerEpoch, uint64 expiresAt);
    event SessionRevoked(uint256 indexed agentId);
    event Pinged(address trustedCaller, uint256 agentId);

    function setUp() public {
        world = new TrellisAgentWorld("Trellis Agents", "AGENT");
        mockSystem = new MockSystem();
        world.setSystem(SYSTEM_ID, address(mockSystem));
    }

    function test_createSession() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(alice);
        world.createSession(agentId, sessionKey, 10, 1 days);

        TrellisStorage.SessionData memory session = world.getSession(agentId);
        assertEq(session.operator, alice);
        assertEq(session.sessionKey, sessionKey);
        assertEq(session.actionsPerEpoch, 10);
        assertEq(session.actionsUsed, 0);
        assertTrue(session.active);
        assertEq(session.expiresAt, uint64(block.timestamp) + 1 days);
    }

    function test_createSession_onlyOwner() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(TrellisAgentWorld.NotAgentOwner.selector, agentId));
        world.createSession(agentId, sessionKey, 10, 1 days);
    }

    function test_sessionKey_canExecute() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(alice);
        world.createSession(agentId, sessionKey, 10, 1 days);

        vm.prank(sessionKey);
        vm.expectEmit(true, false, false, true);
        emit Pinged(alice, agentId);
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_sessionKey_wrongKey() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(alice);
        world.createSession(agentId, sessionKey, 10, 1 days);

        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(TrellisAgentWorld.NotAuthorized.selector, agentId));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_sessionKey_expired() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(alice);
        world.createSession(agentId, sessionKey, 10, 1 days);

        vm.warp(block.timestamp + 1 days + 1);

        vm.prank(sessionKey);
        vm.expectRevert(abi.encodeWithSelector(TrellisAgentWorld.SessionExpired.selector, agentId));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_sessionKey_budgetExceeded() public {
        uint256 agentId = world.mintAgent(alice);
        world.setEpochDuration(1 hours);

        vm.prank(alice);
        world.createSession(agentId, sessionKey, 3, 1 days);

        vm.startPrank(sessionKey);
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));

        vm.expectRevert(abi.encodeWithSelector(TrellisAgentWorld.SessionBudgetExceeded.selector, agentId));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
        vm.stopPrank();
    }

    function test_sessionKey_epochReset() public {
        uint256 agentId = world.mintAgent(alice);
        world.setEpochDuration(1 hours);

        vm.prank(alice);
        world.createSession(agentId, sessionKey, 2, 1 days);

        vm.startPrank(sessionKey);
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));

        vm.expectRevert(abi.encodeWithSelector(TrellisAgentWorld.SessionBudgetExceeded.selector, agentId));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
        vm.stopPrank();

        vm.warp(block.timestamp + 1 hours + 1);

        vm.prank(sessionKey);
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));

        TrellisStorage.SessionData memory session = world.getSession(agentId);
        assertEq(session.actionsUsed, 1);
    }

    function test_revokeSession() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(alice);
        world.createSession(agentId, sessionKey, 10, 1 days);

        vm.prank(alice);
        vm.expectEmit(true, false, false, true);
        emit SessionRevoked(agentId);
        world.revokeSession(agentId);

        vm.prank(sessionKey);
        vm.expectRevert(abi.encodeWithSelector(TrellisAgentWorld.SessionNotActive.selector, agentId));
        world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
    }

    function test_revokeSession_onlyOwner() public {
        uint256 agentId = world.mintAgent(alice);

        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(TrellisAgentWorld.NotAgentOwner.selector, agentId));
        world.revokeSession(agentId);
    }

    function test_unlimitedBudget() public {
        uint256 agentId = world.mintAgent(alice);
        world.setEpochDuration(1 hours);

        vm.prank(alice);
        world.createSession(agentId, sessionKey, 0, 1 days);

        vm.startPrank(sessionKey);
        for (uint256 i = 0; i < 50; i++) {
            world.agentExecute(agentId, SYSTEM_ID, abi.encodeCall(MockSystem.ping, ()));
        }
        vm.stopPrank();
    }
}
