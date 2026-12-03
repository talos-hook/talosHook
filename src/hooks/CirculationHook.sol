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

/// @title CirculationHook
/// @notice Launch tokens taken out by buys cannot run ahead of what sellers have put back, plus a seed.
/// @dev `multiplierBps` of 10_000 means one bought token per sold token, on top of the seed.
/// 20_000 means two. Sells always count. The check is the whole market, not one wallet.
contract CirculationHook is LaunchHook {
    error LeashExceeded(uint256 cap, uint256 bought);

    struct CirculationParams {
        address trustedRouter;
        address launchToken;
        uint256 seed;
        uint32 multiplierBps;
    }

    struct Book {
        uint256 seed;
        uint256 bought;
        uint256 sold;
        uint32 multiplierBps;
    }

    mapping(PoolId id => Book book) public books;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.circulation();
    }

    function createLaunch(PoolKey calldata key, CirculationParams calldata params) external returns (PoolId id) {
        if (params.seed == 0 || params.multiplierBps < 10_000) revert InvalidConfig();
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        books[id] = Book({seed: params.seed, bought: 0, sold: 0, multiplierBps: params.multiplierBps});
    }

    /// @notice Launch tokens buys may have taken out so far.
    function cap(PoolId id) external view returns (uint256) {
        Book memory book = books[id];
        return book.sold * book.multiplierBps / 10_000 + book.seed;
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta delta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        Book storage book = books[key.toId()];
        if (_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            book.bought += _amountOut(delta, params.zeroForOne);
            uint256 room = book.sold * book.multiplierBps / 10_000 + book.seed;
            if (book.bought > room) revert LeashExceeded(room, book.bought);
        } else {
            book.sold += _amountIn(delta, params.zeroForOne);
        }
        return (AFTER_SWAP_SELECTOR, 0);
    }
}
