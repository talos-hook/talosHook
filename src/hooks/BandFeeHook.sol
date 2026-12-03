// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title BandFeeHook
/// @notice The LP fee starts at `baseFee` on the opening price and rises toward `maxFee` as price walks away.
/// @dev Distance is measured on sqrtPriceX96. `widthBps` is how far, in basis points of the anchor,
/// the price must move before the fee saturates. The pool must use the dynamic fee flag.
contract BandFeeHook is LaunchHook {
    using StateLibrary for IPoolManager;
    using LPFeeLibrary for uint24;

    struct BandParams {
        address trustedRouter;
        address launchToken;
        uint24 baseFee;
        uint24 maxFee;
        uint32 widthBps;
    }

    struct Band {
        uint160 anchor;
        uint24 baseFee;
        uint24 maxFee;
        uint32 widthBps;
    }

    mapping(PoolId id => Band band) public bands;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.bandFee();
    }

    function createLaunch(PoolKey calldata key, BandParams calldata params) external returns (PoolId id) {
        if (!key.fee.isDynamicFee() || params.widthBps == 0 || params.maxFee < params.baseFee) revert InvalidConfig();
        _checkFee(params.baseFee);
        _checkFee(params.maxFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        bands[id] = Band({anchor: 0, baseFee: params.baseFee, maxFee: params.maxFee, widthBps: params.widthBps});
    }

    function quoteFee(PoolKey calldata key) external view returns (uint24) {
        (uint160 price,,,) = poolManager.getSlot0(key.toId());
        return _feeAt(bands[key.toId()], price);
    }

    function _afterInitialize(address, PoolKey calldata key, uint160 sqrtPriceX96, int24)
        internal
        override
        returns (bytes4)
    {
        Band storage band = bands[key.toId()];
        band.anchor = sqrtPriceX96;
        _relayFee(key, band.baseFee);
        return AFTER_INITIALIZE_SELECTOR;
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        (uint160 price,,,) = poolManager.getSlot0(key.toId());
        uint24 fee = _feeAt(bands[key.toId()], price);
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, fee | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _feeAt(Band memory band, uint160 price) internal pure returns (uint24) {
        if (band.anchor == 0 || price == band.anchor) return band.baseFee;
        uint256 distance = price > band.anchor ? price - band.anchor : band.anchor - price;
        uint256 limit = uint256(band.anchor) * band.widthBps / 10_000;
        if (limit == 0 || distance >= limit) return band.maxFee;
        return uint24(uint256(band.baseFee) + (uint256(band.maxFee - band.baseFee) * distance) / limit);
    }
}
