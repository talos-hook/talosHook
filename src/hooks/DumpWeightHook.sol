// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title DumpWeightHook
/// @notice A sell costs more as it becomes a larger share of what that wallet still holds from its buys.
/// @dev Selling everything you bought pays `maxFee`. Selling a sliver pays close to `minFee`.
/// A wallet that never bought here, including a liquidity position, pays `minFee`. The pool must use a dynamic fee.
contract DumpWeightHook is LaunchHook {
    using LPFeeLibrary for uint24;

    struct DumpParams {
        address trustedRouter;
        address launchToken;
        uint24 minFee;
        uint24 maxFee;
    }

    struct Dump {
        uint24 minFee;
        uint24 maxFee;
    }

    mapping(PoolId id => Dump dump) public dumps;
    mapping(PoolId id => mapping(address trader => uint256 amount)) public boughtOf;
    mapping(PoolId id => mapping(address trader => uint256 amount)) public soldOf;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.dumpWeight();
    }

    function createLaunch(PoolKey calldata key, DumpParams calldata params) external returns (PoolId id) {
        if (!key.fee.isDynamicFee() || params.maxFee <= params.minFee) revert InvalidConfig();
        _checkFee(params.minFee);
        _checkFee(params.maxFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        dumps[id] = Dump({minFee: params.minFee, maxFee: params.maxFee});
    }

    function quoteSellFee(PoolId id, address trader, uint256 launchIn) external view returns (uint24) {
        return _sellFee(id, trader, launchIn);
    }

    function _beforeSwap(address sender, PoolKey calldata key, SwapParams calldata params, bytes calldata hookData)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        Dump memory dump = dumps[key.toId()];
        uint24 fee = dump.minFee;
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            fee = _sellFee(key.toId(), _trader(config, sender, hookData), uint256(-params.amountSpecified));
        }
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, fee | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _afterSwap(
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta delta,
        bytes calldata hookData
    ) internal override returns (bytes4, int128) {
        LaunchConfig storage config = _load(key);
        address trader = _trader(config, sender, hookData);
        PoolId id = key.toId();
        if (_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            boughtOf[id][trader] += _amountOut(delta, params.zeroForOne);
        } else {
            soldOf[id][trader] += _amountIn(delta, params.zeroForOne);
        }
        return (AFTER_SWAP_SELECTOR, 0);
    }

    function _sellFee(PoolId id, address trader, uint256 launchIn) internal view returns (uint24) {
        Dump memory dump = dumps[id];
        uint256 bought = boughtOf[id][trader];
        uint256 sold = soldOf[id][trader];
        uint256 left = bought > sold ? bought - sold : 0;
        if (left == 0 || launchIn == 0) return dump.minFee;
        uint256 dumping = launchIn > left ? left : launchIn;
        return uint24(uint256(dump.minFee) + (uint256(dump.maxFee - dump.minFee) * dumping) / left);
    }
}
