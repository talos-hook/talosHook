// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {IUnlockCallback} from "@uniswap/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";
import {PoolSettle} from "../libraries/PoolSettle.sol";

/// @title BuybackHook
/// @notice Any contract can spend quote tokens to buy the launch token and send it to a sink.
/// @dev There is no oracle and no protocol fee. The pool is the price. The caller pays the quote
/// token and the sink receives the launch token. A buyback is a normal exact-input buy, so other
/// modules on the hub still apply. This hook does not count the buy itself.
contract BuybackHook is LaunchHook, IUnlockCallback {
    error CallbackDenied();
    error InProgress();
    error Slippage();

    event Buyback(PoolId indexed id, address indexed payer, address indexed sink, uint256 quoteIn, uint256 launchOut);

    struct BuybackParams {
        address trustedRouter;
        address launchToken;
        address sink;
    }

    mapping(PoolId id => address sink) public sinks;

    /// @dev 0 is idle. Transient, so a buyback does not pay a storage write for its lock.
    uint256 transient lockStatus;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.buyback();
    }

    function createLaunch(PoolKey calldata key, BuybackParams calldata params) external returns (PoolId id) {
        if (params.sink == address(0)) revert ZeroAddress();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        sinks[id] = params.sink;
    }

    /// @notice Buy the launch token with `quoteIn` and send it to the sink. The caller must approve this hook.
    function buyback(PoolKey calldata key, uint256 quoteIn, uint256 minLaunchOut) external returns (uint256 launchOut) {
        if (lockStatus != 0) revert InProgress();
        if (quoteIn == 0 || quoteIn > uint256(type(int256).max)) revert InvalidConfig();
        if (!_attachedTo(key)) revert WrongHook();
        LaunchConfig storage config = _load(key);
        address sink = sinks[key.toId()];
        if (sink == address(0)) revert ZeroAddress();

        lockStatus = 1;
        launchOut = abi.decode(
            poolManager.unlock(abi.encode(msg.sender, key, quoteIn, minLaunchOut, sink, config.launchIsCurrency0)),
            (uint256)
        );
        lockStatus = 0;
    }

    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        if (msg.sender != address(poolManager) || lockStatus != 1) revert CallbackDenied();

        (address payer, PoolKey memory key, uint256 quoteIn, uint256 minLaunchOut, address sink, bool launchIsCurrency0)
            = abi.decode(data, (address, PoolKey, uint256, uint256, address, bool));

        bool zeroForOne = !launchIsCurrency0;
        Currency launchCurrency = launchIsCurrency0 ? key.currency0 : key.currency1;
        uint256 beforeBalance = launchCurrency.balanceOf(address(this));
        BalanceDelta delta = poolManager.swap(
            key,
            SwapParams({
                zeroForOne: zeroForOne,
                amountSpecified: -int256(quoteIn),
                sqrtPriceLimitX96: zeroForOne ? TickMath.MIN_SQRT_PRICE + 1 : TickMath.MAX_SQRT_PRICE - 1
            }),
            ""
        );

        int128 launchRaw = launchIsCurrency0 ? delta.amount0() : delta.amount1();
        if (launchRaw <= 0) revert Slippage();
        uint256 launchOut = uint256(uint128(launchRaw));
        if (launchOut < minLaunchOut) revert Slippage();

        address currency0To = launchIsCurrency0 ? sink : payer;
        address currency1To = launchIsCurrency0 ? payer : sink;
        PoolSettle.settle(poolManager, key.currency0, delta.amount0(), currency0To);
        PoolSettle.settle(poolManager, key.currency1, delta.amount1(), currency1To);

        // Match chest pays the swapping address. A buyback's swapper is this contract, so forward
        // those tokens to the sink instead of leaving them here.
        uint256 matched = launchCurrency.balanceOf(address(this)) - beforeBalance;
        if (matched != 0) launchCurrency.transfer(sink, matched);

        emit Buyback(key.toId(), payer, sink, quoteIn, launchOut);
        return abi.encode(launchOut);
    }
}
