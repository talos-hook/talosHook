// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title WaveScheduleHook
/// @notice Buys are only accepted during repeating open windows. Sells stay available.
/// @dev The schedule starts at pool initialization. A cycle is `openBlocks` followed by
/// `closedBlocks`. This is a market-wide clock, not a per-wallet cooldown.
contract WaveScheduleHook is LaunchHook {
    error MarketClosed(uint256 reopenBlock);

    struct WaveParams {
        address trustedRouter;
        address launchToken;
        uint32 openBlocks;
        uint32 closedBlocks;
    }

    struct Wave {
        uint64 startBlock;
        uint32 openBlocks;
        uint32 closedBlocks;
    }

    mapping(PoolId id => Wave wave) public waves;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.waveSchedule();
    }

    function createLaunch(PoolKey calldata key, WaveParams calldata params) external returns (PoolId id) {
        if (params.openBlocks == 0 || params.closedBlocks == 0) revert InvalidConfig();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        waves[id] = Wave({startBlock: 0, openBlocks: params.openBlocks, closedBlocks: params.closedBlocks});
    }

    function marketOpen(PoolId id) external view returns (bool open, uint256 reopenBlock) {
        Wave memory wave = waves[id];
        if (wave.startBlock == 0) return (false, 0);
        uint256 period = uint256(wave.openBlocks) + wave.closedBlocks;
        uint256 phase = (block.number - wave.startBlock) % period;
        open = phase < wave.openBlocks;
        reopenBlock = open ? 0 : block.number + (period - phase);
    }

    function _onInitialize(PoolKey calldata key) internal override {
        waves[key.toId()].startBlock = uint64(block.number);
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        if (_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            Wave memory wave = waves[key.toId()];
            uint256 period = uint256(wave.openBlocks) + wave.closedBlocks;
            uint256 phase = (block.number - wave.startBlock) % period;
            if (phase >= wave.openBlocks) revert MarketClosed(block.number + (period - phase));
        }
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }
}
