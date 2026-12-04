// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IUnlockCallback} from "@uniswap/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {PoolSettle} from "../libraries/PoolSettle.sol";

/// @notice Exact-input router that pins hookData word 0 to the swapping wallet.
/// @dev Launch hooks count wallets from that word only when the caller is the router
/// configured on the pool. A stock v4 router forwards arbitrary hookData and must not
/// be set as the trusted router.
contract TraderRouter is IUnlockCallback {
    error NotPoolManager();
    error Reentrancy();
    error Expired();
    error AmountZero();
    error Slippage();

    IPoolManager public immutable poolManager;

    /// @dev 0 is idle. Transient, so the guard does not write permanent storage on every swap.
    uint256 transient lockStatus;

    constructor(IPoolManager manager) {
        poolManager = manager;
    }

    /// @param extra Packed after the trader word. One word is a lock duration or a referrer.
    /// Two words are the lock duration, then the referrer.
    function swapExactInput(
        PoolKey calldata key,
        bool zeroForOne,
        uint256 amountIn,
        uint256 amountOutMin,
        bytes calldata extra,
        uint256 deadline
    ) external returns (BalanceDelta delta) {
        if (lockStatus != 0) revert Reentrancy();
        if (block.timestamp > deadline) revert Expired();
        if (amountIn == 0 || amountIn > uint256(type(int256).max)) revert AmountZero();

        lockStatus = 1;
        delta = abi.decode(
            poolManager.unlock(abi.encode(msg.sender, key, zeroForOne, amountIn, extra)), (BalanceDelta)
        );
        lockStatus = 0;

        int128 outAmount = zeroForOne ? delta.amount1() : delta.amount0();
        if (outAmount < 0 || uint256(uint128(outAmount)) < amountOutMin) revert Slippage();
    }

    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        if (msg.sender != address(poolManager)) revert NotPoolManager();

        (address trader, PoolKey memory key, bool zeroForOne, uint256 amountIn, bytes memory extra) =
            abi.decode(data, (address, PoolKey, bool, uint256, bytes));

        BalanceDelta delta = poolManager.swap(
            key,
            SwapParams({
                zeroForOne: zeroForOne,
                amountSpecified: -int256(amountIn),
                sqrtPriceLimitX96: zeroForOne ? TickMath.MIN_SQRT_PRICE + 1 : TickMath.MAX_SQRT_PRICE - 1
            }),
            abi.encodePacked(bytes32(uint256(uint160(trader))), extra)
        );

        PoolSettle.settle(poolManager, key.currency0, delta.amount0(), trader);
        PoolSettle.settle(poolManager, key.currency1, delta.amount1(), trader);
        return abi.encode(delta);
    }
}
