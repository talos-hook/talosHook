// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {ERC20} from "solmate/src/tokens/ERC20.sol";
import {SafeTransferLib} from "solmate/src/utils/SafeTransferLib.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";

/// @notice Pay and receive ERC-20 deltas while the PoolManager is unlocked.
/// @dev Negative `amount` means the unlocked caller owes the pool. Positive means the pool owes the caller.
/// Native currency is rejected: launchpads should pair with WETH.
library PoolSettle {
    error NativeUnsupported();
    error FeeOnTransfer(uint256 expected, uint256 paid);

    function settle(IPoolManager manager, Currency currency, int128 amount, address counterparty) internal {
        if (amount < 0) {
            pay(manager, currency, counterparty, uint256(uint128(-amount)));
        } else if (amount > 0) {
            take(manager, currency, counterparty, uint256(uint128(amount)));
        }
    }

    function pay(IPoolManager manager, Currency currency, address payer, uint256 amount) internal {
        if (amount == 0) return;
        if (currency.isAddressZero()) revert NativeUnsupported();

        manager.sync(currency);
        SafeTransferLib.safeTransferFrom(ERC20(Currency.unwrap(currency)), payer, address(manager), amount);
        uint256 paid = manager.settle();
        if (paid != amount) revert FeeOnTransfer(amount, paid);
    }

    function take(IPoolManager manager, Currency currency, address recipient, uint256 amount) internal {
        if (amount == 0) return;
        if (currency.isAddressZero()) revert NativeUnsupported();
        manager.take(currency, recipient, amount);
    }
}
