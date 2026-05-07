// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library EntityLib {
    function encode(bytes16 entityType, uint128 id) internal pure returns (uint256) {
        return (uint256(uint128(entityType)) << 128) | uint256(id);
    }

    function decode(uint256 entity) internal pure returns (bytes16 entityType, uint128 id) {
        entityType = bytes16(uint128(entity >> 128));
        id = uint128(entity);
    }

    function typeOf(uint256 entity) internal pure returns (bytes16) {
        return bytes16(uint128(entity >> 128));
    }

    function idOf(uint256 entity) internal pure returns (uint128) {
        return uint128(entity);
    }
}
