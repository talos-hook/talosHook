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

/// @title PioneerSeatHook
/// @notice The first wallets to buy keep the pioneer fee forever. Everyone else pays the public fee.
/// @dev A seat is taken only after the buy succeeds. Sells pay the public fee. The pool must use a dynamic fee.
contract PioneerSeatHook is LaunchHook {
    using LPFeeLibrary for uint24;

    struct SeatParams {
        address trustedRouter;
        address launchToken;
        uint32 seats;
        uint24 pioneerFee;
        uint24 publicFee;
    }

    struct Seat {
        uint32 seats;
        uint32 filled;
        uint24 pioneerFee;
        uint24 publicFee;
    }

    mapping(PoolId id => Seat seat) public seats;
    mapping(PoolId id => mapping(address trader => bool held)) public holdsSeat;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.pioneerSeat();
    }

    function createLaunch(PoolKey calldata key, SeatParams calldata params) external returns (PoolId id) {
        if (!key.fee.isDynamicFee() || params.seats == 0 || params.pioneerFee > params.publicFee) revert InvalidConfig();
        _checkFee(params.pioneerFee);
        _checkFee(params.publicFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        seats[id] = Seat({seats: params.seats, filled: 0, pioneerFee: params.pioneerFee, publicFee: params.publicFee});
    }

    function feeFor(PoolId id, address trader) external view returns (uint24) {
        return _feeFor(id, trader);
    }

    function _beforeSwap(address sender, PoolKey calldata key, SwapParams calldata params, bytes calldata hookData)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        uint24 fee = _isBuy(config.launchIsCurrency0, params.zeroForOne)
            ? _feeFor(key.toId(), _trader(config, sender, hookData))
            : seats[key.toId()].publicFee;
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, fee | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _afterSwap(
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta,
        bytes calldata hookData
    ) internal override returns (bytes4, int128) {
        LaunchConfig storage config = _load(key);
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) return (AFTER_SWAP_SELECTOR, 0);

        PoolId id = key.toId();
        address trader = _trader(config, sender, hookData);
        Seat storage seat = seats[id];
        if (!holdsSeat[id][trader] && seat.filled < seat.seats) {
            holdsSeat[id][trader] = true;
            seat.filled += 1;
        }
        return (AFTER_SWAP_SELECTOR, 0);
    }

    function _feeFor(PoolId id, address trader) internal view returns (uint24) {
        Seat memory seat = seats[id];
        if (holdsSeat[id][trader] || seat.filled < seat.seats) return seat.pioneerFee;
        return seat.publicFee;
    }
}
