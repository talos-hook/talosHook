// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";

/// @notice Settlement surface a module uses while TalosHook is inside a callback.
interface ITalosHook {
    /// @dev Withdraw the swap's output currency from the pool. The hub adds `amount` to the delta it returns.
    function pull(Currency currency, address to, uint256 amount) external;

    /// @dev Set the pool LP fee. Only the hook stored on the pool may call PoolManager, so modules relay through the hub.
    function relayFee(PoolKey calldata key, uint24 fee) external;
}
