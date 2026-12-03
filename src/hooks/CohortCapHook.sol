// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title CohortCapHook
/// @notice Fair-launch buy cap that widens every block, with a per-wallet cooldown.
/// @dev Sells are never blocked. During `[startBlock, startBlock + window)` a wallet's
/// cumulative launch-token buys cannot pass the linearly interpolated cap. After the
/// window the cap is gone. `cooldown` is the minimum block gap between two buys.
///
/// The measured amount is launch tokens received, so a wallet cannot bypass the cap
/// by waiting for a cheaper price. Exact-output swaps revert.
contract CohortCapHook is LaunchHook {
    error CapExceeded(uint256 attempted, uint256 cap);
    error CooldownActive(uint256 nextBlock);

    event CohortBuy(PoolId indexed id, address indexed trader, uint256 amount, uint256 cumulative);

    struct CohortParams {
        address trustedRouter;
        address launchToken;
        uint256 startCap;
        uint256 endCap;
        uint32 window;
        uint32 cooldown;
    }

    struct CohortState {
        uint64 startBlock;
        uint32 window;
        uint32 cooldown;
        uint256 startCap;
        uint256 endCap;
    }

    mapping(PoolId id => CohortState state) public cohorts;
    mapping(PoolId id => mapping(address trader => uint256 bought)) public bought;
    mapping(PoolId id => mapping(address trader => uint64 lastBuyBlock)) public lastBuyBlock;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.cohortCap();
    }

    function createLaunch(PoolKey calldata key, CohortParams calldata params) external returns (PoolId id) {
        if (params.window == 0 || params.endCap < params.startCap) revert InvalidConfig();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        cohorts[id] = CohortState({
            startBlock: 0,
            window: params.window,
            cooldown: params.cooldown,
            startCap: params.startCap,
            endCap: params.endCap
        });
    }

    /// @notice Cap in force for a new buy in the current block. `type(uint256).max` once the window has passed.
    function currentCap(PoolId id) public view returns (uint256) {
        CohortState memory state = cohorts[id];
        if (state.startBlock == 0 || block.number <= state.startBlock) return state.startCap;
        if (block.number >= uint256(state.startBlock) + state.window) return type(uint256).max;
        uint256 elapsed = block.number - state.startBlock;
        uint256 span = state.endCap - state.startCap;
        if (span != 0 && elapsed > type(uint256).max / span) return state.endCap;
        return state.startCap + span * elapsed / state.window;
    }

    function _onInitialize(PoolKey calldata key) internal override {
        cohorts[key.toId()].startBlock = uint64(block.number);
    }

    function _afterSwap(
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta delta,
        bytes calldata hookData
    ) internal override returns (bytes4, int128) {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            return (AFTER_SWAP_SELECTOR, 0);
        }

        PoolId id = key.toId();
        address trader = _trader(config, sender, hookData);
        CohortState storage state = cohorts[id];

        uint64 previous = lastBuyBlock[id][trader];
        if (state.cooldown != 0 && previous != 0 && block.number < uint256(previous) + state.cooldown) {
            revert CooldownActive(uint256(previous) + state.cooldown);
        }

        uint256 amount = _received(delta, config.launchIsCurrency0);
        uint256 cap = currentCap(id);
        uint256 cumulative = bought[id][trader] + amount;
        if (cumulative > cap) revert CapExceeded(cumulative, cap);

        bought[id][trader] = cumulative;
        lastBuyBlock[id][trader] = uint64(block.number);
        emit CohortBuy(id, trader, amount, cumulative);
        return (AFTER_SWAP_SELECTOR, 0);
    }
}
