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

/// @title MilestoneUnlockHook
/// @notice Quote buy-volume opens the market in steps: sells unlock, then the fee falls twice.
/// @dev Stage 0 blocks sells and charges `launchFee`. Crossing `openAt` allows sells and charges
/// `openFee`. Crossing `matureAt` charges `matureFee`. The pool must use the dynamic fee flag.
contract MilestoneUnlockHook is LaunchHook {
    using LPFeeLibrary for uint24;

    error SellsLocked();

    event StageAdvanced(PoolId indexed id, uint8 stage, uint256 quoteVolume);

    struct MilestoneParams {
        address trustedRouter;
        address launchToken;
        uint256 openAt;
        uint256 matureAt;
        uint24 launchFee;
        uint24 openFee;
        uint24 matureFee;
    }

    struct Milestone {
        uint256 openAt;
        uint256 matureAt;
        uint256 quoteVolume;
        uint24 launchFee;
        uint24 openFee;
        uint24 matureFee;
        uint8 stage;
    }

    mapping(PoolId id => Milestone milestone) public milestones;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.milestoneUnlock();
    }

    function createLaunch(PoolKey calldata key, MilestoneParams calldata params) external returns (PoolId id) {
        if (!key.fee.isDynamicFee() || params.openAt == 0 || params.matureAt <= params.openAt) revert InvalidConfig();
        _checkFee(params.launchFee);
        _checkFee(params.openFee);
        _checkFee(params.matureFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        milestones[id] = Milestone({
            openAt: params.openAt,
            matureAt: params.matureAt,
            quoteVolume: 0,
            launchFee: params.launchFee,
            openFee: params.openFee,
            matureFee: params.matureFee,
            stage: 0
        });
    }

    function _afterInitialize(address, PoolKey calldata key, uint160, int24) internal override returns (bytes4) {
        _relayFee(key, milestones[key.toId()].launchFee);
        return AFTER_INITIALIZE_SELECTOR;
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        Milestone storage milestone = milestones[key.toId()];
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne) && milestone.stage == 0) revert SellsLocked();
        uint24 fee = milestone.stage == 0 ? milestone.launchFee : milestone.stage == 1 ? milestone.openFee : milestone.matureFee;
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, fee | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta delta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        LaunchConfig storage config = _load(key);
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) return (AFTER_SWAP_SELECTOR, 0);

        PoolId id = key.toId();
        Milestone storage milestone = milestones[id];
        milestone.quoteVolume += _paid(delta, !config.launchIsCurrency0);
        uint8 next = milestone.quoteVolume >= milestone.matureAt ? 2 : milestone.quoteVolume >= milestone.openAt ? 1 : 0;
        if (next != milestone.stage) {
            milestone.stage = next;
            uint24 fee = next == 1 ? milestone.openFee : milestone.matureFee;
            _relayFee(key, fee);
            emit StageAdvanced(id, next, milestone.quoteVolume);
        }
        return (AFTER_SWAP_SELECTOR, 0);
    }
}
