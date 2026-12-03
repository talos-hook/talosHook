// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title SplitStreamHook
/// @notice A buy fee on the launch token, paid out to a fixed waterfall of recipients.
/// @dev Weights are out of 10_000 and must sum to 10_000. Empty slots use address(0) and weight 0.
/// The last funded recipient receives the rounding remainder. Sells are not charged.
contract SplitStreamHook is LaunchHook {
    struct SplitParams {
        address trustedRouter;
        address launchToken;
        uint24 fee;
        address[4] recipients;
        uint16[4] weights;
    }

    struct Split {
        uint24 fee;
        address[4] recipients;
        uint16[4] weights;
    }

    mapping(PoolId id => Split split) internal splits;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.splitStream();
    }

    function createLaunch(PoolKey calldata key, SplitParams calldata params) external returns (PoolId id) {
        _checkFee(params.fee);
        uint256 total;
        for (uint256 i; i < 4; ++i) {
            if (params.weights[i] == 0) continue;
            if (params.recipients[i] == address(0)) revert ZeroAddress();
            total += params.weights[i];
        }
        if (total != 10_000 || params.fee == 0) revert InvalidConfig();

        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        Split storage split = splits[id];
        split.fee = params.fee;
        for (uint256 i; i < 4; ++i) {
            split.recipients[i] = params.recipients[i];
            split.weights[i] = params.weights[i];
        }
    }

    function _afterSwap(
        address,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta delta,
        bytes calldata
    ) internal override returns (bytes4, int128) {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) return (AFTER_SWAP_SELECTOR, 0);

        uint256 feeAmount = _amountOut(delta, params.zeroForOne) * splits[key.toId()].fee / FEE_DENOMINATOR;
        if (feeAmount == 0) return (AFTER_SWAP_SELECTOR, 0);
        _stream(key, params.zeroForOne, feeAmount);
        return (AFTER_SWAP_SELECTOR, _asHookDelta(feeAmount));
    }

    function _stream(PoolKey calldata key, bool zeroForOne, uint256 feeAmount) private {
        Split storage split = splits[key.toId()];
        Currency token = _output(key, zeroForOne);
        uint256 last;
        for (uint256 i; i < 4; ++i) {
            if (split.weights[i] != 0) last = i;
        }
        uint256 remaining = feeAmount;
        for (uint256 i; i < 4; ++i) {
            if (split.weights[i] == 0) continue;
            uint256 share = i == last ? remaining : feeAmount * split.weights[i] / 10_000;
            remaining -= share;
            _take(token, split.recipients[i], share);
        }
    }
}
