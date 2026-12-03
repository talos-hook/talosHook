// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title DecayFeeHook
/// @notice The buy fee starts high and falls in a straight line to a floor, on a block clock.
/// @dev Time is the only input. Volume and price do not move it. Sells pay the floor fee, not the
/// opening fee. The pool must use the dynamic fee flag.
contract DecayFeeHook is LaunchHook {
    using LPFeeLibrary for uint24;

    struct DecayParams {
        address trustedRouter;
        address launchToken;
        uint32 span;
        uint24 startFee;
        uint24 endFee;
    }

    struct Decay {
        uint64 startBlock;
        uint32 span;
        uint24 startFee;
        uint24 endFee;
    }

    mapping(PoolId id => Decay decay) public decays;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.decayFee();
    }

    function createLaunch(PoolKey calldata key, DecayParams calldata params) external returns (PoolId id) {
        if (!key.fee.isDynamicFee() || params.span == 0 || params.startFee <= params.endFee) revert InvalidConfig();
        _checkFee(params.startFee);
        _checkFee(params.endFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        decays[id] = Decay({startBlock: 0, span: params.span, startFee: params.startFee, endFee: params.endFee});
    }

    /// @notice Buy fee in force at the current block. Before initialization this is the opening fee.
    function quoteFee(PoolId id) external view returns (uint24) {
        return _feeAt(decays[id], block.number);
    }

    function _onInitialize(PoolKey calldata key) internal override {
        decays[key.toId()].startBlock = uint64(block.number);
    }

    function _afterInitialize(address, PoolKey calldata key, uint160, int24) internal override returns (bytes4) {
        _relayFee(key, decays[key.toId()].startFee);
        return AFTER_INITIALIZE_SELECTOR;
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        Decay memory decay = decays[key.toId()];
        uint24 fee = _isBuy(config.launchIsCurrency0, params.zeroForOne) ? _feeAt(decay, block.number) : decay.endFee;
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, fee | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _feeAt(Decay memory decay, uint256 nowBlock) internal pure returns (uint24) {
        if (decay.startBlock == 0 || nowBlock <= decay.startBlock) return decay.startFee;
        uint256 elapsed = nowBlock - decay.startBlock;
        if (elapsed >= decay.span) return decay.endFee;
        uint256 drop = uint256(decay.startFee - decay.endFee) * elapsed / decay.span;
        return uint24(decay.startFee - drop);
    }
}
