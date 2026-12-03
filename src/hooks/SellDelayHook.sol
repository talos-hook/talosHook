// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title SellDelayHook
/// @notice A wallet that buys the launch token cannot sell it until a delay has passed.
/// @dev The clock starts at that wallet's latest buy, so a second buy pushes the unlock later.
/// A wallet that has never bought through this pool can still sell. The tokens stay in the
/// wallet. This is not an escrow.
contract SellDelayHook is LaunchHook {
    error SellDelayed(uint256 unlockBlock);

    struct DelayParams {
        address trustedRouter;
        address launchToken;
        uint32 delay;
    }

    mapping(PoolId id => uint32 delay) public delays;
    /// @notice Block when this wallet may sell. Zero means the wallet has not bought here.
    mapping(PoolId id => mapping(address trader => uint64 unlockBlock)) public unlocks;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.sellDelay();
    }

    function createLaunch(PoolKey calldata key, DelayParams calldata params) external returns (PoolId id) {
        if (params.delay == 0) revert InvalidConfig();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        delays[id] = params.delay;
    }

    function _beforeSwap(address sender, PoolKey calldata key, SwapParams calldata params, bytes calldata hookData)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            uint64 unlockAt = unlocks[key.toId()][_trader(config, sender, hookData)];
            if (unlockAt != 0 && block.number < unlockAt) revert SellDelayed(unlockAt);
        }
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    function _afterSwap(
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta,
        bytes calldata hookData
    ) internal override returns (bytes4, int128) {
        LaunchConfig storage config = _load(key);
        if (_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            unlocks[key.toId()][_trader(config, sender, hookData)] = uint64(block.number + delays[key.toId()]);
        }
        return (AFTER_SWAP_SELECTOR, 0);
    }
}
