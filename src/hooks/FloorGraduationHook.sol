// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IUnlockCallback} from "@uniswap/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";
import {PoolSettle} from "../libraries/PoolSettle.sol";

/// @title FloorGraduationHook
/// @notice A launch that cannot trade through a price limit until quote volume graduates it.
/// @dev The pool must use the dynamic fee flag. While the launch is open:
/// - sells that move past `limitSqrtPriceX96` revert
/// - the LP fee is `launchFee`
/// - nobody but this hook can add or remove liquidity
///
/// The sponsor funds the opening position with `seed`. An empty sponsor is the controller.
/// Buying the launch token accumulates quote spent. At `graduationQuoteVolume` the limit
/// lifts, the LP fee becomes `matureFee`, and outside LPs can join. The sponsor can then
/// `reclaimSeed`.
///
/// Price limit, as sqrtPriceX96 = sqrt(token1 / token0):
/// - launch token is currency1: sells cannot push sqrtPrice above the limit
/// - launch token is currency0: sells cannot push sqrtPrice below the limit
contract FloorGraduationHook is LaunchHook, IUnlockCallback {
    using StateLibrary for IPoolManager;
    using LPFeeLibrary for uint24;

    error PriceLimit(uint160 sqrtPriceX96, uint160 limitSqrtPriceX96);
    error LiquidityLocked();
    error AlreadySeeded();
    error NotSeeded();
    error StillLaunching();
    error NothingPending();
    error DynamicFeeRequired();

    event Graduated(PoolId indexed id, uint256 quoteVolume);
    event Seeded(PoolId indexed id, int24 tickLower, int24 tickUpper, uint128 liquidity);
    event SeedReclaimed(PoolId indexed id);

    struct FloorParams {
        address trustedRouter;
        address launchToken;
        uint24 launchFee;
        uint24 matureFee;
        uint256 graduationQuoteVolume;
        uint160 limitSqrtPriceX96;
        address sponsor;
    }

    struct FloorState {
        uint24 launchFee;
        uint24 matureFee;
        uint160 limitSqrtPriceX96;
        uint256 graduationQuoteVolume;
        uint256 quoteVolume;
        bool graduated;
        bool seeded;
        bool reclaimed;
        address sponsor;
        int24 tickLower;
        int24 tickUpper;
        bytes32 salt;
        uint128 liquidity;
        int256 pendingDelta;
    }

    mapping(PoolId id => FloorState state) public floors;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.floorGraduation();
    }

    function isGraduated(PoolId id) external view returns (bool) {
        return floors[id].graduated;
    }

    function quoteVolume(PoolId id) external view returns (uint256) {
        return floors[id].quoteVolume;
    }

    function createLaunch(PoolKey calldata key, FloorParams calldata params) external returns (PoolId id) {
        if (!key.fee.isDynamicFee()) revert DynamicFeeRequired();
        if (params.graduationQuoteVolume == 0) revert InvalidConfig();
        if (
            params.limitSqrtPriceX96 <= TickMath.MIN_SQRT_PRICE || params.limitSqrtPriceX96 >= TickMath.MAX_SQRT_PRICE
        ) {
            revert InvalidConfig();
        }
        _checkFee(params.launchFee);
        _checkFee(params.matureFee);

        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        floors[id] = FloorState({
            launchFee: params.launchFee,
            matureFee: params.matureFee,
            limitSqrtPriceX96: params.limitSqrtPriceX96,
            graduationQuoteVolume: params.graduationQuoteVolume,
            quoteVolume: 0,
            graduated: false,
            seeded: false,
            reclaimed: false,
            sponsor: params.sponsor == address(0) ? msg.sender : params.sponsor,
            tickLower: 0,
            tickUpper: 0,
            salt: bytes32(0),
            liquidity: 0,
            pendingDelta: 0
        });
    }

    /// @notice Add the opening position. Tokens are pulled from the sponsor, who must approve this hook.
    /// @dev The sponsor defaults to the controller. Name a wallet when `TalosLaunch` is the controller,
    /// because that contract cannot call `seed` or `reclaimSeed` after it returns.
    function seed(PoolKey calldata key, int24 tickLower, int24 tickUpper, uint128 liquidity, bytes32 salt) external {
        _load(key);
        FloorState storage state = floors[key.toId()];
        if (msg.sender != state.sponsor) revert NotController();
        if (state.seeded) revert AlreadySeeded();
        if (liquidity == 0 || liquidity > uint128(type(int128).max)) revert InvalidConfig();

        state.seeded = true;
        state.tickLower = tickLower;
        state.tickUpper = tickUpper;
        state.salt = salt;
        state.liquidity = liquidity;
        state.pendingDelta = int256(uint256(liquidity));
        poolManager.unlock(abi.encode(key));
        emit Seeded(key.toId(), tickLower, tickUpper, liquidity);
    }

    /// @notice Return the seeded position to the sponsor. Only after graduation.
    function reclaimSeed(PoolKey calldata key) external {
        _load(key);
        FloorState storage state = floors[key.toId()];
        if (msg.sender != state.sponsor) revert NotController();
        if (!state.graduated) revert StillLaunching();
        if (!state.seeded || state.reclaimed) revert NotSeeded();

        state.reclaimed = true;
        state.pendingDelta = -int256(uint256(state.liquidity));
        poolManager.unlock(abi.encode(key));
        emit SeedReclaimed(key.toId());
    }

    function unlockCallback(bytes calldata data) external onlyPoolManager returns (bytes memory) {
        PoolKey memory key = abi.decode(data, (PoolKey));
        FloorState storage state = floors[key.toId()];
        int256 liquidityDelta = state.pendingDelta;
        if (liquidityDelta == 0) revert NothingPending();
        state.pendingDelta = 0;

        (BalanceDelta delta,) = poolManager.modifyLiquidity(
            key,
            ModifyLiquidityParams({
                tickLower: state.tickLower,
                tickUpper: state.tickUpper,
                liquidityDelta: liquidityDelta,
                salt: state.salt
            }),
            ""
        );

        address sponsor = floors[key.toId()].sponsor;
        PoolSettle.settle(poolManager, key.currency0, delta.amount0(), sponsor);
        PoolSettle.settle(poolManager, key.currency1, delta.amount1(), sponsor);
        return "";
    }

    function _afterInitialize(address, PoolKey calldata key, uint160, int24) internal override returns (bytes4) {
        _relayFee(key, floors[key.toId()].launchFee);
        return AFTER_INITIALIZE_SELECTOR;
    }

    function _beforeAddLiquidity(address sender, PoolKey calldata key, ModifyLiquidityParams calldata, bytes calldata)
        internal
        override
        returns (bytes4)
    {
        if (sender != address(this) && !floors[key.toId()].graduated) revert LiquidityLocked();
        return BEFORE_ADD_LIQUIDITY_SELECTOR;
    }

    function _beforeRemoveLiquidity(address sender, PoolKey calldata key, ModifyLiquidityParams calldata, bytes calldata)
        internal
        override
        returns (bytes4)
    {
        if (sender != address(this) && !floors[key.toId()].graduated) revert LiquidityLocked();
        return BEFORE_REMOVE_LIQUIDITY_SELECTOR;
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _onlyExactInput(params);
        FloorState storage state = floors[key.toId()];
        uint24 fee = state.graduated ? state.matureFee : state.launchFee;
        return (BEFORE_SWAP_SELECTOR, BeforeSwapDeltaLibrary.ZERO_DELTA, fee | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta delta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        LaunchConfig storage config = _load(key);
        PoolId id = key.toId();
        FloorState storage state = floors[id];
        if (state.graduated) return (AFTER_SWAP_SELECTOR, 0);

        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(id);
            bool breached = config.launchIsCurrency0
                ? sqrtPriceX96 < state.limitSqrtPriceX96
                : sqrtPriceX96 > state.limitSqrtPriceX96;
            if (breached) revert PriceLimit(sqrtPriceX96, state.limitSqrtPriceX96);
            return (AFTER_SWAP_SELECTOR, 0);
        }

        state.quoteVolume += _paid(delta, !config.launchIsCurrency0);
        if (state.quoteVolume >= state.graduationQuoteVolume) {
            state.graduated = true;
            _relayFee(key, state.matureFee);
            emit Graduated(id, state.quoteVolume);
        }
        return (AFTER_SWAP_SELECTOR, 0);
    }
}
