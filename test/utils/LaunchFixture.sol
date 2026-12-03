// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {CustomRevert} from "@uniswap/v4-core/src/libraries/CustomRevert.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {EasyPosm} from "./libraries/EasyPosm.sol";
import {BaseTest} from "./BaseTest.sol";
import {HookFlags} from "../../src/libraries/HookFlags.sol";
import {TraderRouter} from "../../src/router/TraderRouter.sol";

/// @notice Deploys a local v4 stack and a trader-pinning router for hook tests.
abstract contract LaunchFixture is BaseTest {
    using EasyPosm for IPositionManager;
    using StateLibrary for IPoolManager;

    uint24 internal constant STATIC_FEE = 3000;
    int24 internal constant SPACING = 60;
    uint128 internal constant SEED_LIQUIDITY = 100e18;

    Currency internal currency0;
    Currency internal currency1;
    PoolKey internal poolKey;
    PoolId internal poolId;
    TraderRouter internal router;

    function setUp() public virtual {
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();
        router = new TraderRouter(poolManager);
        _approve(address(this), address(router));
    }

    function _key(IHooks hook, uint24 fee) internal view returns (PoolKey memory) {
        return PoolKey({currency0: currency0, currency1: currency1, fee: fee, tickSpacing: SPACING, hooks: hook});
    }

    function _initPool(IHooks hook, uint24 fee) internal {
        poolKey = _key(hook, fee);
        poolId = poolKey.toId();
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
    }

    function _etchHook(string memory path, Hooks.Permissions memory permissions, uint256 ns) internal returns (address dest) {
        dest = address(uint160(HookFlags.toUint(permissions)) ^ (uint160(ns) << 144));
        deployCodeTo(path, abi.encode(poolManager), dest);
    }

    function _addLiquidity() internal returns (uint256 tokenId) {
        int24 lower = TickMath.minUsableTick(SPACING);
        int24 upper = TickMath.maxUsableTick(SPACING);
        (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(poolKey.toId());
        (uint256 amount0, uint256 amount1) = LiquidityAmounts.getAmountsForLiquidity(
            sqrtPriceX96,
            TickMath.getSqrtPriceAtTick(lower),
            TickMath.getSqrtPriceAtTick(upper),
            SEED_LIQUIDITY
        );
        (tokenId,) = positionManager.mint(
            poolKey,
            lower,
            upper,
            SEED_LIQUIDITY,
            amount0 + 1 ether,
            amount1 + 1 ether,
            address(this),
            block.timestamp,
            Constants.ZERO_BYTES
        );
    }

    function _approve(address owner, address spender) internal {
        if (owner != address(this)) vm.startPrank(owner);
        MockERC20(Currency.unwrap(currency0)).approve(spender, type(uint256).max);
        MockERC20(Currency.unwrap(currency1)).approve(spender, type(uint256).max);
        if (owner != address(this)) vm.stopPrank();
    }

    function _fund(address user, uint256 amount) internal {
        MockERC20(Currency.unwrap(currency0)).mint(user, amount);
        MockERC20(Currency.unwrap(currency1)).mint(user, amount);
        _approve(user, address(router));
    }

    /// @dev Buys the launch token when it is currency1.
    function _buy(uint256 amountIn, bytes memory extra) internal returns (BalanceDelta) {
        return router.swapExactInput(poolKey, true, amountIn, 0, extra, block.timestamp + 1);
    }

    /// @dev Sells the launch token when it is currency1.
    function _sell(uint256 amountIn, bytes memory extra) internal returns (BalanceDelta) {
        return router.swapExactInput(poolKey, false, amountIn, 0, extra, block.timestamp + 1);
    }

    function _expectHook(address hook, bytes4 entrypoint, bytes memory reason) internal {
        vm.expectRevert(
            abi.encodeWithSelector(
                CustomRevert.WrappedError.selector,
                hook,
                entrypoint,
                reason,
                abi.encodeWithSelector(Hooks.HookCallFailed.selector)
            )
        );
    }

    function _dynamicFee() internal pure returns (uint24) {
        return LPFeeLibrary.DYNAMIC_FEE_FLAG;
    }
}
