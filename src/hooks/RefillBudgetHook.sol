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

/// @title RefillBudgetHook
/// @notice Each wallet has a quote-token buy budget that refills every block, plus a one-time referral.
/// @dev The budget is denominated in the quote token spent, not the launch tokens received.
/// A wallet starts with `capacity`. Each block adds `refillPerBlock`, capped at `capacity`.
/// A zero refill rate is a one-shot allocation. Sells do not spend budget.
///
/// Buys pay `fee` on the launch-token output. The referrer is an address in the hook data.
/// One payload word is the referrer. Two payload words are a lock duration, then the referrer,
/// so this hook can sit next to conviction lock. A value that fits in `uint32` is a lock length,
/// not an address, and is not paid. On the wallet's first buy the referrer receives `referralCut`
/// of the fee and the treasury receives the rest. Later buys pay the treasury in full.
contract RefillBudgetHook is LaunchHook {
    error BudgetExceeded(uint256 spent, uint256 available);

    event BudgetSpend(PoolId indexed id, address indexed trader, uint256 spent, uint256 remaining);
    event ReferralPaid(PoolId indexed id, address indexed trader, address indexed referrer, uint256 amount);

    struct BudgetParams {
        address trustedRouter;
        address launchToken;
        address treasury;
        uint256 capacity;
        uint256 refillPerBlock;
        uint24 fee;
        uint24 referralCut;
    }

    struct BudgetConfig {
        address treasury;
        uint256 capacity;
        uint256 refillPerBlock;
        uint24 fee;
        uint24 referralCut;
    }

    struct Bucket {
        uint256 remaining;
        uint64 lastBlock;
        bool opened;
    }

    mapping(PoolId id => BudgetConfig config) public budgets;
    mapping(PoolId id => mapping(address trader => Bucket bucket)) public buckets;
    mapping(PoolId id => mapping(address trader => bool bought)) public hasBought;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.refillBudget();
    }

    function createLaunch(PoolKey calldata key, BudgetParams calldata params) external returns (PoolId id) {
        if (params.treasury == address(0) || params.capacity == 0) revert InvalidConfig();
        _checkFee(params.fee);
        _checkFee(params.referralCut);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        budgets[id] = BudgetConfig({
            treasury: params.treasury,
            capacity: params.capacity,
            refillPerBlock: params.refillPerBlock,
            fee: params.fee,
            referralCut: params.referralCut
        });
    }

    /// @notice Quote budget a wallet could spend in the current block.
    function available(PoolId id, address trader) external view returns (uint256) {
        return _available(id, trader);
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
        uint256 open = _available(id, trader);
        uint256 spent = _paid(delta, !config.launchIsCurrency0);
        if (spent > open) revert BudgetExceeded(spent, open);

        Bucket storage bucket = buckets[id][trader];
        bucket.remaining = open - spent;
        bucket.lastBlock = uint64(block.number);
        bucket.opened = true;
        emit BudgetSpend(id, trader, spent, bucket.remaining);

        BudgetConfig memory budget = budgets[id];
        uint256 output = _amountOut(delta, params.zeroForOne);
        uint256 feeAmount = output * budget.fee / FEE_DENOMINATOR;
        uint256 referralAmount;
        if (feeAmount != 0 && !hasBought[id][trader]) {
            uint256 wordIndex = _payloadWordCount(config, sender, hookData) >= 2 ? 1 : 0;
            address referrer = _asReferrer(_payloadWordAt(config, sender, hookData, wordIndex));
            if (referrer != address(0) && referrer != trader) {
                referralAmount = feeAmount * budget.referralCut / FEE_DENOMINATOR;
                _take(_output(key, params.zeroForOne), referrer, referralAmount);
                emit ReferralPaid(id, trader, referrer, referralAmount);
            }
        }
        hasBought[id][trader] = true;
        _take(_output(key, params.zeroForOne), budget.treasury, feeAmount - referralAmount);
        return (AFTER_SWAP_SELECTOR, _asHookDelta(feeAmount));
    }

    /// @dev Lock durations fit in uint32. Paying `address(lockBlocks)` would send the fee to a low address.
    function _asReferrer(uint256 word) internal pure returns (address) {
        if (word <= type(uint32).max || word > type(uint160).max) return address(0);
        return address(uint160(word));
    }

    function _available(PoolId id, address trader) internal view returns (uint256) {
        BudgetConfig memory budget = budgets[id];
        Bucket memory bucket = buckets[id][trader];
        if (!bucket.opened) return budget.capacity;
        uint256 steps = block.number - bucket.lastBlock;
        if (steps == 0 || budget.refillPerBlock == 0) return bucket.remaining;
        if (steps > type(uint256).max / budget.refillPerBlock) return budget.capacity;
        uint256 refilled = bucket.remaining + steps * budget.refillPerBlock;
        if (refilled < bucket.remaining || refilled > budget.capacity) return budget.capacity;
        return refilled;
    }
}
