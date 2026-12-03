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

/// @title CalmFeeHook
/// @notice The fee is hottest right after a buy and cools in a straight line while the market is quiet.
/// @dev A buy reheats it. Time since the last buy is the only input. The pool must use a dynamic fee.
contract CalmFeeHook is LaunchHook {
    using LPFeeLibrary for uint24;

    struct CalmParams {
        address trustedRouter;
        address launchToken;
        uint32 calmBlocks;
        uint24 hotFee;
        uint24 calmFee;
    }

    struct Calm {
        uint64 lastBuyBlock;
        uint32 calmBlocks;
        uint24 hotFee;
        uint24 calmFee;
    }

    mapping(PoolId id => Calm calm) public calms;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.calmFee();
    }

    function createLaunch(PoolKey calldata key, CalmParams calldata params) external returns (PoolId id) {
        if (!key.fee.isDynamicFee() || params.calmBlocks == 0 || params.hotFee <= params.calmFee) revert InvalidConfig();
        _checkFee(params.hotFee);
        _checkFee(params.calmFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        calms[id] = Calm({lastBuyBlock: 0, calmBlocks: params.calmBlocks, hotFee: params.hotFee, calmFee: params.calmFee});
    }

    function quoteFee(PoolId id) external view returns (uint24) {
        return _feeAt(calms[id], block.number);
    }

    function _onInitialize(PoolKey calldata key) internal override {
        calms[key.toId()].lastBuyBlock = uint64(block.number);
    }

    function _afterInitialize(address, PoolKey calldata key, uint160, int24) internal override returns (bytes4) {
        _relayFee(key, calms[key.toId()].hotFee);
        return AFTER_INITIALIZE_SELECTOR;
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        _load(key);
        uint24 fee = _feeAt(calms[key.toId()], block.number);
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, fee | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        LaunchConfig storage config = _load(key);
        if (_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            calms[key.toId()].lastBuyBlock = uint64(block.number);
        }
        return (AFTER_SWAP_SELECTOR, 0);
    }

    function _feeAt(Calm memory calm, uint256 nowBlock) internal pure returns (uint24) {
        if (calm.lastBuyBlock == 0 || nowBlock <= calm.lastBuyBlock) return calm.hotFee;
        uint256 elapsed = nowBlock - calm.lastBuyBlock;
        if (elapsed >= calm.calmBlocks) return calm.calmFee;
        uint256 drop = uint256(calm.hotFee - calm.calmFee) * elapsed / calm.calmBlocks;
        return uint24(calm.hotFee - drop);
    }
}
