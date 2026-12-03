// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title DrawdownFeeHook
/// @notice Sells are cheap near the price of the last buy, and expensive once the launch token has fallen.
/// @dev The anchor moves only when someone buys. A sell does not pull it down, so a run of sells keeps
/// paying the stress fee. The pool must use a dynamic fee. `bandBps` is on sqrtPriceX96.
contract DrawdownFeeHook is LaunchHook {
    using LPFeeLibrary for uint24;
    using StateLibrary for IPoolManager;

    struct DrawParams {
        address trustedRouter;
        address launchToken;
        uint32 bandBps;
        uint24 calmFee;
        uint24 stressFee;
    }

    struct Draw {
        uint160 anchor;
        uint32 bandBps;
        uint24 calmFee;
        uint24 stressFee;
    }

    mapping(PoolId id => Draw draw) public draws;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.drawdownFee();
    }

    function createLaunch(PoolKey calldata key, DrawParams calldata params) external returns (PoolId id) {
        if (!key.fee.isDynamicFee() || params.bandBps == 0 || params.bandBps >= 10_000 || params.stressFee <= params.calmFee)
        {
            revert InvalidConfig();
        }
        _checkFee(params.calmFee);
        _checkFee(params.stressFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        draws[id] = Draw({anchor: 0, bandBps: params.bandBps, calmFee: params.calmFee, stressFee: params.stressFee});
    }

    function quoteFee(PoolKey calldata key) external view returns (uint24) {
        LaunchConfig storage config = launches[key.toId()];
        (uint160 price,,,) = poolManager.getSlot0(key.toId());
        Draw memory draw = draws[key.toId()];
        return _stressed(config.launchIsCurrency0, price, draw) ? draw.stressFee : draw.calmFee;
    }

    function _afterInitialize(address, PoolKey calldata key, uint160 sqrtPriceX96, int24)
        internal
        override
        returns (bytes4)
    {
        Draw storage draw = draws[key.toId()];
        draw.anchor = sqrtPriceX96;
        _relayFee(key, draw.calmFee);
        return AFTER_INITIALIZE_SELECTOR;
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        Draw memory draw = draws[key.toId()];
        uint24 fee = draw.calmFee;
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            (uint160 price,,,) = poolManager.getSlot0(key.toId());
            if (_stressed(config.launchIsCurrency0, price, draw)) fee = draw.stressFee;
        }
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, fee | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        LaunchConfig storage config = _load(key);
        if (_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            (uint160 price,,,) = poolManager.getSlot0(key.toId());
            draws[key.toId()].anchor = price;
        }
        return (AFTER_SWAP_SELECTOR, 0);
    }

    function _stressed(bool launchIsCurrency0, uint160 price, Draw memory draw) internal pure returns (bool) {
        if (draw.anchor == 0) return false;
        if (launchIsCurrency0) {
            uint256 floorLine = uint256(draw.anchor) * 10_000 / (10_000 + uint256(draw.bandBps));
            return uint256(price) < floorLine;
        }
        uint256 ceilingLine = uint256(draw.anchor) * (10_000 + uint256(draw.bandBps)) / 10_000;
        return uint256(price) > ceilingLine;
    }
}
