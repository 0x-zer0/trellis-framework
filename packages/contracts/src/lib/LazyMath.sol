// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library LazyMath {
    function accrued(uint256 rate, uint256 lastUpdate) internal view returns (uint256) {
        if (block.timestamp <= lastUpdate) return 0;
        return rate * (block.timestamp - lastUpdate);
    }

    function accruedBetween(uint256 rate, uint256 start, uint256 end) internal pure returns (uint256) {
        if (end <= start) return 0;
        return rate * (end - start);
    }

    function accruedScaled(uint256 rate, uint256 lastUpdate, uint256 scale) internal view returns (uint256) {
        if (block.timestamp <= lastUpdate) return 0;
        return (rate * (block.timestamp - lastUpdate)) / scale;
    }

    function snapshot(uint256 accumulated, uint256 rate, uint256 lastUpdate)
        internal
        view
        returns (uint256 newAccumulated, uint256 newLastUpdate)
    {
        newAccumulated = accumulated + accrued(rate, lastUpdate);
        newLastUpdate = block.timestamp;
    }
}
