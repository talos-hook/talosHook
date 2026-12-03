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

/// @title StabilizerRebateHook
/// @notice A same-direction burst pays a surcharge. The next opposite trade can claim it back.
/// @dev "Burst" means the previous swap was the same direction and no more than `window` blocks ago.
/// The surcharge is taken in the output token and held here. A counter-trade accrues a rebate,
/// in the token it is spending, of up to `rebateFee` of that input and never more than the pot
/// the burst side filled. The trader calls `claimRebate` to pull it.
///
/// The first swap after a quiet window only records direction. It does not pay.
contract StabilizerRebateHook is LaunchHook {
    error NothingToClaim();

    event Surcharge(PoolId indexed id, bool zeroForOne, uint256 amount);
    event RebateAccrued(PoolId indexed id, address indexed trader, Currency currency, uint256 amount);
    event RebateClaimed(PoolId indexed id, address indexed trader, Currency currency, uint256 amount);

    struct RebateParams {
        address trustedRouter;
        address launchToken;
        uint24 surchargeFee;
        uint24 rebateFee;
        uint32 window;
    }

    struct Wave {
        uint64 lastBlock;
        bool lastZeroForOne;
        bool seen;
        uint256 pot0;
        uint256 pot1;
    }

    struct FeeSchedule {
        uint24 surchargeFee;
        uint24 rebateFee;
        uint32 window;
    }

    mapping(PoolId id => Wave wave) public waves;
    mapping(PoolId id => FeeSchedule schedule) public fees;
    mapping(PoolId id => mapping(address trader => mapping(Currency currency => uint256 amount))) public rebateOf;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.stabilizerRebate();
    }

    function createLaunch(PoolKey calldata key, RebateParams calldata params) external returns (PoolId id) {
        if (params.window == 0) revert InvalidConfig();
        _checkFee(params.surchargeFee);
        _checkFee(params.rebateFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        fees[id] = FeeSchedule({surchargeFee: params.surchargeFee, rebateFee: params.rebateFee, window: params.window});
    }

    function claimRebate(PoolKey calldata key, bool currency0) external {
        if (!_attachedTo(key) || !launches[key.toId()].initialized) revert WrongHook();
        Currency currency = currency0 ? key.currency0 : key.currency1;
        uint256 amount = rebateOf[key.toId()][msg.sender][currency];
        if (amount == 0) revert NothingToClaim();
        rebateOf[key.toId()][msg.sender][currency] = 0;
        currency.transfer(msg.sender, amount);
        emit RebateClaimed(key.toId(), msg.sender, currency, amount);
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
        Wave storage wave = waves[id];
        FeeSchedule memory schedule = fees[id];

        bool fresh = !wave.seen || block.number - wave.lastBlock > schedule.window;
        bool burst = !fresh && params.zeroForOne == wave.lastZeroForOne;
        bool counter = !fresh && params.zeroForOne != wave.lastZeroForOne;

        uint256 taken;
        if (burst && schedule.surchargeFee != 0) {
            uint256 output = _amountOut(delta, params.zeroForOne);
            taken = output * schedule.surchargeFee / FEE_DENOMINATOR;
            if (taken != 0) {
                _take(_output(key, params.zeroForOne), address(this), taken);
                if (params.zeroForOne) wave.pot1 += taken;
                else wave.pot0 += taken;
                emit Surcharge(id, params.zeroForOne, taken);
            }
        } else if (counter && schedule.rebateFee != 0) {
            uint256 pot = params.zeroForOne ? wave.pot0 : wave.pot1;
            uint256 rebate = _amountIn(delta, params.zeroForOne) * schedule.rebateFee / FEE_DENOMINATOR;
            if (rebate > pot) rebate = pot;
            if (rebate != 0) {
                if (params.zeroForOne) wave.pot0 = pot - rebate;
                else wave.pot1 = pot - rebate;
                Currency currency = params.zeroForOne ? key.currency0 : key.currency1;
                address trader = _trader(config, sender, hookData);
                rebateOf[id][trader][currency] += rebate;
                emit RebateAccrued(id, trader, currency, rebate);
            }
        }

        wave.seen = true;
        wave.lastBlock = uint64(block.number);
        wave.lastZeroForOne = params.zeroForOne;
        return (AFTER_SWAP_SELECTOR, _asHookDelta(taken));
    }
}
