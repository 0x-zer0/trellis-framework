// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {ERC721Enumerable, ERC721} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721Enumerable.sol";
import {TrellisWorld} from "./TrellisWorld.sol";
import {TrellisStorage} from "./TrellisStorage.sol";
import {SystemBase} from "./SystemBase.sol";

contract TrellisAgentWorld is TrellisWorld, ERC721Enumerable {
    bytes32 public constant METADATA_SYSTEM = keccak256("system.metadata");

    uint256 private _nextTokenId = 1;

    event AgentMinted(uint256 indexed agentId, address indexed owner);
    event SessionCreated(uint256 indexed agentId, address indexed sessionKey, uint32 actionsPerEpoch, uint64 expiresAt);
    event SessionRevoked(uint256 indexed agentId);
    event AgentExecuted(uint256 indexed agentId, bytes32 indexed systemId, address indexed caller);

    error NotAgentOwner(uint256 agentId);
    error SessionNotActive(uint256 agentId);
    error SessionExpired(uint256 agentId);
    error SessionBudgetExceeded(uint256 agentId);
    error NotAuthorized(uint256 agentId);

    constructor(string memory name, string memory symbol) ERC721(name, symbol) {}

    function mintAgent(address to) external whenNotPaused returns (uint256 agentId) {
        agentId = _nextTokenId++;
        _mint(to, agentId);
        TrellisStorage.layout().totalEntities++;
        emit AgentMinted(agentId, to);
    }

    function createSession(uint256 agentId, address sessionKey, uint32 actionsPerEpoch, uint64 duration)
        external
    {
        if (ownerOf(agentId) != msg.sender) revert NotAgentOwner(agentId);

        TrellisStorage.SessionData storage session = TrellisStorage.layout().sessions[agentId];
        session.operator = msg.sender;
        session.sessionKey = sessionKey;
        session.actionsPerEpoch = actionsPerEpoch;
        session.actionsUsed = 0;
        session.epochStart = uint64(block.timestamp);
        session.expiresAt = uint64(block.timestamp) + duration;
        session.active = true;

        emit SessionCreated(agentId, sessionKey, actionsPerEpoch, session.expiresAt);
    }

    function revokeSession(uint256 agentId) external {
        if (ownerOf(agentId) != msg.sender) revert NotAgentOwner(agentId);

        TrellisStorage.layout().sessions[agentId].active = false;
        emit SessionRevoked(agentId);
    }

    function agentExecute(uint256 agentId, bytes32 systemId, bytes calldata data)
        external
        whenNotPaused
        returns (bytes memory)
    {
        _authorizeAgent(agentId);
        bytes memory result = _execute(systemId, data, ownerOf(agentId), agentId);
        emit AgentExecuted(agentId, systemId, msg.sender);
        return result;
    }

    function agentBatchExecute(uint256 agentId, bytes32[] calldata systemIds, bytes[] calldata datas)
        external
        whenNotPaused
        returns (bytes[] memory results)
    {
        if (systemIds.length != datas.length) revert LengthMismatch();
        _authorizeAgent(agentId);

        address owner = ownerOf(agentId);
        results = new bytes[](systemIds.length);
        for (uint256 i = 0; i < systemIds.length; i++) {
            results[i] = _execute(systemIds[i], datas[i], owner, agentId);
        }
        emit AgentExecuted(agentId, systemIds[0], msg.sender);
    }

    function getSession(uint256 agentId) external view returns (TrellisStorage.SessionData memory) {
        return TrellisStorage.layout().sessions[agentId];
    }

    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        _requireOwned(tokenId);
        address metadataSystem = systems[METADATA_SYSTEM];
        if (metadataSystem == address(0)) return "";

        (bool ok, bytes memory result) =
            metadataSystem.staticcall(abi.encodeWithSignature("tokenURI(uint256)", tokenId));
        if (!ok) return "";
        return abi.decode(result, (string));
    }

    function _authorizeAgent(uint256 agentId) internal {
        address owner = ownerOf(agentId);

        if (msg.sender == owner) return;

        TrellisStorage.SessionData storage session = TrellisStorage.layout().sessions[agentId];
        if (!session.active) revert SessionNotActive(agentId);
        if (block.timestamp >= session.expiresAt) revert SessionExpired(agentId);
        if (session.sessionKey != msg.sender) revert NotAuthorized(agentId);

        TrellisStorage.GameConfig storage config = TrellisStorage.layout().config;
        uint64 epochDuration = config.epochDuration;
        if (epochDuration > 0 && block.timestamp >= session.epochStart + epochDuration) {
            session.actionsUsed = 0;
            session.epochStart = uint64(block.timestamp);
        }

        if (session.actionsPerEpoch > 0) {
            if (session.actionsUsed >= session.actionsPerEpoch) revert SessionBudgetExceeded(agentId);
            session.actionsUsed++;
        }
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721Enumerable)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}
