// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title TwapGuardHook
/// @notice Rejects a swap whose end price leaves a band around a slow on-chain anchor.
/// @dev The anchor is the pool's own sqrt price. It stays fixed for `stride` blocks, so every
/// trade in that window shares one band. When the stride elapses, the anchor becomes the last
/// price a trade reached inside the old band. The new window can walk one more band from there.
/// A second trade in the new window does not get a second band.
/// `maxMoveBps` is in basis points of sqrtPriceX96. 0 rejects any move. 10_000 lets the sqrt
/// price double, which is about a 4× move in the token price. It does not turn the guard off.
contract TwapGuardHook is LaunchHook {
    using StateLibrary for IPoolManager;

    error PriceBand(uint160 price, uint160 anchor);

    struct GuardParams {
        address trustedRouter;
        address launchToken;
        uint32 stride;
        uint32 maxMoveBps;
    }

    struct Guard {
        uint160 anchor;
        uint64 anchorBlock;
        uint32 stride;
        uint32 maxMoveBps;
        /// @dev Last price reached inside the current window. It becomes the anchor when the stride elapses.
        uint160 pending;
    }

    mapping(PoolId id => Guard guard) public guards;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.twapGuard();
    }

    function createLaunch(PoolKey calldata key, GuardParams calldata params) external returns (PoolId id) {
        if (params.stride == 0 || params.maxMoveBps > 10_000) revert InvalidConfig();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        guards[id] = Guard({anchor: 0, anchorBlock: 0, stride: params.stride, maxMoveBps: params.maxMoveBps, pending: 0});
    }

    function _afterInitialize(address, PoolKey calldata key, uint160 sqrtPriceX96, int24)
        internal
        override
        returns (bytes4)
    {
        Guard storage guard = guards[key.toId()];
        guard.anchor = sqrtPriceX96;
        guard.anchorBlock = uint64(block.number);
        return AFTER_INITIALIZE_SELECTOR;
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        _onlyExactInput(params);
        PoolId id = key.toId();
        Guard storage guard = guards[id];
        (uint160 price,,,) = poolManager.getSlot0(id);
        if (block.number >= uint256(guard.anchorBlock) + guard.stride) {
            if (guard.pending != 0) guard.anchor = guard.pending;
            guard.anchorBlock = uint64(block.number);
            guard.pending = 0;
        }
        if (_outside(price, guard.anchor, guard.maxMoveBps)) revert PriceBand(price, guard.anchor);
        guard.pending = price;
        return (AFTER_SWAP_SELECTOR, 0);
    }

    function _outside(uint160 price, uint160 anchor, uint32 bps) internal pure returns (bool) {
        if (anchor == 0) return false;
        uint256 upper = uint256(anchor) * (10_000 + uint256(bps)) / 10_000;
        uint256 lower = uint256(anchor) * 10_000 / (10_000 + uint256(bps));
        return uint256(price) > upper || uint256(price) < lower;
    }
}
