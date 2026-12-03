// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {ERC20} from "solmate/src/tokens/ERC20.sol";
import {SafeTransferLib} from "solmate/src/utils/SafeTransferLib.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title MatchChestHook
/// @notice A sponsor deposits launch tokens. Each buy is matched from that chest, until it is empty.
/// @dev The match is this contract's own tokens, not a debit against the pool. An empty chest does not
/// block the buy. `matchBps` is the fraction of the launch tokens just bought. 10_000 matches them 1:1.
contract MatchChestHook is LaunchHook {
    error ShortTransfer();

    event Deposited(PoolId indexed id, address indexed sponsor, uint256 amount);
    event Matched(PoolId indexed id, address indexed trader, uint256 amount);

    struct MatchParams {
        address trustedRouter;
        address launchToken;
        uint32 matchBps;
    }

    mapping(PoolId id => uint32 matchBps) public matchBpsOf;
    mapping(PoolId id => uint256 inventory) public inventoryOf;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.matchChest();
    }

    function createLaunch(PoolKey calldata key, MatchParams calldata params) external returns (PoolId id) {
        if (params.matchBps == 0 || params.matchBps > 10_000) revert InvalidConfig();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        matchBpsOf[id] = params.matchBps;
    }

    /// @notice Add launch tokens to the chest. The caller must approve this hook.
    function deposit(PoolKey calldata key, uint256 amount) external {
        if (amount == 0 || !_attachedTo(key)) revert InvalidConfig();
        LaunchConfig storage config = _load(key);
        Currency launch = config.launchIsCurrency0 ? key.currency0 : key.currency1;
        uint256 beforeBalance = launch.balanceOf(address(this));
        SafeTransferLib.safeTransferFrom(ERC20(Currency.unwrap(launch)), msg.sender, address(this), amount);
        if (launch.balanceOf(address(this)) - beforeBalance != amount) revert ShortTransfer();
        inventoryOf[key.toId()] += amount;
        emit Deposited(key.toId(), msg.sender, amount);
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
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) return (AFTER_SWAP_SELECTOR, 0);

        PoolId id = key.toId();
        uint256 inventory = inventoryOf[id];
        if (inventory == 0) return (AFTER_SWAP_SELECTOR, 0);

        uint256 matchAmount = _amountOut(delta, params.zeroForOne) * matchBpsOf[id] / 10_000;
        if (matchAmount > inventory) matchAmount = inventory;
        if (matchAmount == 0) return (AFTER_SWAP_SELECTOR, 0);

        inventoryOf[id] = inventory - matchAmount;
        Currency launch = config.launchIsCurrency0 ? key.currency0 : key.currency1;
        address trader = _trader(config, sender, hookData);
        launch.transfer(trader, matchAmount);
        emit Matched(id, trader, matchAmount);
        return (AFTER_SWAP_SELECTOR, 0);
    }
}
