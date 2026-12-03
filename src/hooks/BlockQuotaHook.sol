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

/// @title BlockQuotaHook
/// @notice The whole market shares one quote-token buy budget, and it refills every block.
/// @dev This is not a per-wallet cap and not a per-swap clip. Two buyers in the same block
/// spend the same budget. Sells do not.
contract BlockQuotaHook is LaunchHook {
    error QuotaExceeded(uint256 attempted, uint256 remaining);

    struct QuotaParams {
        address trustedRouter;
        address launchToken;
        uint256 perBlock;
    }

    struct Quota {
        uint256 perBlock;
        uint256 spent;
        uint64 blockNumber;
    }

    mapping(PoolId id => Quota quota) public quotas;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.blockQuota();
    }

    function createLaunch(PoolKey calldata key, QuotaParams calldata params) external returns (PoolId id) {
        if (params.perBlock == 0) revert InvalidConfig();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        quotas[id].perBlock = params.perBlock;
    }

    function remaining(PoolId id) external view returns (uint256) {
        Quota memory quota = quotas[id];
        if (quota.blockNumber != block.number) return quota.perBlock;
        if (quota.spent >= quota.perBlock) return 0;
        return quota.perBlock - quota.spent;
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        if (_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            uint256 input = uint256(-params.amountSpecified);
            uint256 left = _remaining(key.toId());
            if (input > left) revert QuotaExceeded(input, left);
        }
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta delta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        LaunchConfig storage config = _load(key);
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) return (AFTER_SWAP_SELECTOR, 0);

        Quota storage quota = quotas[key.toId()];
        if (quota.blockNumber != block.number) {
            quota.blockNumber = uint64(block.number);
            quota.spent = 0;
        }
        quota.spent += _paid(delta, !config.launchIsCurrency0);
        return (AFTER_SWAP_SELECTOR, 0);
    }

    function _remaining(PoolId id) internal view returns (uint256) {
        Quota memory quota = quotas[id];
        if (quota.blockNumber != block.number) return quota.perBlock;
        if (quota.spent >= quota.perBlock) return 0;
        return quota.perBlock - quota.spent;
    }
}
