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

/// @title ClipSizeHook
/// @notice One swap cannot be larger than the clip. The next swap can try again.
/// @dev The clip is the exact input of that swap, not a running total and not a per-wallet budget.
/// Buys are capped in the quote token. Sells are capped in the launch token.
contract ClipSizeHook is LaunchHook {
    error ClipExceeded(uint256 maxIn, uint256 attempted);

    struct ClipParams {
        address trustedRouter;
        address launchToken;
        uint256 maxBuyIn;
        uint256 maxSellIn;
    }

    struct Clip {
        uint256 maxBuyIn;
        uint256 maxSellIn;
    }

    mapping(PoolId id => Clip clip) public clips;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.clipSize();
    }

    function createLaunch(PoolKey calldata key, ClipParams calldata params) external returns (PoolId id) {
        if (params.maxBuyIn == 0 || params.maxSellIn == 0) revert InvalidConfig();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        clips[id] = Clip({maxBuyIn: params.maxBuyIn, maxSellIn: params.maxSellIn});
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        Clip memory clip = clips[key.toId()];
        uint256 input = uint256(-params.amountSpecified);
        uint256 maxIn = _isBuy(config.launchIsCurrency0, params.zeroForOne) ? clip.maxBuyIn : clip.maxSellIn;
        if (input > maxIn) revert ClipExceeded(maxIn, input);
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }
}
