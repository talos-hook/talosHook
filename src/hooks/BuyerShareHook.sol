// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title BuyerShareHook
/// @notice Sell fees in the quote token are shared by the wallets that bought, in proportion to what they spent.
/// @dev A buy writes points. A sell adds to the pot. Claiming pays that wallet's current share and burns its
/// points, so a later pot requires a later buy. The fee tokens sit on this contract, including when the
/// pool's hook is the hub, because the pull is addressed here.
contract BuyerShareHook is LaunchHook {
    error NothingToClaim();

    event ShareClaimed(PoolId indexed id, address indexed trader, uint256 amount);

    struct ShareParams {
        address trustedRouter;
        address launchToken;
        uint24 fee;
    }

    struct Book {
        uint24 fee;
        uint256 pot;
        uint256 points;
    }

    mapping(PoolId id => Book book) public books;
    mapping(PoolId id => mapping(address trader => uint256 points)) public pointsOf;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.buyerShare();
    }

    function createLaunch(PoolKey calldata key, ShareParams calldata params) external returns (PoolId id) {
        if (params.fee == 0) revert InvalidConfig();
        _checkFee(params.fee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        books[id].fee = params.fee;
    }

    /// @notice Quote tokens this wallet would receive if it claimed now.
    function claimable(PoolId id, address trader) external view returns (uint256) {
        Book memory book = books[id];
        uint256 mine = pointsOf[id][trader];
        if (mine == 0 || book.points == 0 || book.pot == 0) return 0;
        return book.pot * mine / book.points;
    }

    function claim(PoolKey calldata key) external {
        if (!_attachedTo(key)) revert WrongHook();
        PoolId id = key.toId();
        LaunchConfig storage config = launches[id];
        if (!config.initialized) revert NotRegistered();

        Book storage book = books[id];
        uint256 mine = pointsOf[id][msg.sender];
        if (mine == 0 || book.points == 0 || book.pot == 0) revert NothingToClaim();
        uint256 payout = book.pot * mine / book.points;
        if (payout == 0) revert NothingToClaim();

        pointsOf[id][msg.sender] = 0;
        book.points -= mine;
        book.pot -= payout;

        Currency quote = config.launchIsCurrency0 ? key.currency1 : key.currency0;
        quote.transfer(msg.sender, payout);
        emit ShareClaimed(id, msg.sender, payout);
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
        PoolId id = key.toId();
        bool quoteIs0 = !config.launchIsCurrency0;
        Book storage book = books[id];

        if (_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            uint256 spent = _paid(delta, quoteIs0);
            if (spent == 0) return (AFTER_SWAP_SELECTOR, 0);
            pointsOf[id][_trader(config, sender, hookData)] += spent;
            book.points += spent;
            return (AFTER_SWAP_SELECTOR, 0);
        }

        uint256 feeAmount = _received(delta, quoteIs0) * book.fee / FEE_DENOMINATOR;
        if (feeAmount == 0) return (AFTER_SWAP_SELECTOR, 0);
        book.pot += feeAmount;
        _take(quoteIs0 ? key.currency0 : key.currency1, address(this), feeAmount);
        return (AFTER_SWAP_SELECTOR, _asHookDelta(feeAmount));
    }
}
