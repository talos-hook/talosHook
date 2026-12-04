// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {FloorGraduationHook} from "../src/hooks/FloorGraduationHook.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract FloorGraduationHookTest is LaunchFixture {
    using StateLibrary for IPoolManager;

    FloorGraduationHook internal hook;

    function _open(uint256 graduationVolume) internal {
        hook = FloorGraduationHook(
            _etchHook("hooks/FloorGraduationHook.sol:FloorGraduationHook", HookFlags.floorGraduation(), 0xF0)
        );
        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hook)), fee);
        hook.createLaunch(
            key,
            FloorGraduationHook.FloorParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                launchFee: 10_000,
                matureFee: 3_000,
                graduationQuoteVolume: graduationVolume,
                limitSqrtPriceX96: Constants.SQRT_PRICE_1_1,
                sponsor: address(0)
            })
        );
        _initPool(IHooks(address(hook)), fee);
        _approve(address(this), address(hook));
        hook.seed(poolKey, TickMath.minUsableTick(SPACING), TickMath.maxUsableTick(SPACING), SEED_LIQUIDITY, bytes32(0));
    }

    function _lpFee() internal view returns (uint24 lpFee) {
        (,,, lpFee) = poolManager.getSlot0(poolId);
    }

    function test_sellsCannotCrossTheLaunchLimit() public {
        _open(1000 ether);
        assertEq(_lpFee(), 10_000);
        assertFalse(hook.isGraduated(poolId));

        vm.expectRevert();
        this.sellLaunch();

        _buy(0.25 ether, "");
        assertEq(hook.quoteVolume(poolId), 0.25 ether);
        assertFalse(hook.isGraduated(poolId));
        assertEq(_lpFee(), 10_000);
    }

    function sellLaunch() external {
        _sell(1 ether, "");
    }

    function mintMore() external {
        _addLiquidity();
    }

    function test_graduationLiftsTheLimitAndLowersTheFee() public {
        _open(1 ether);
        _buy(1 ether, "");

        assertTrue(hook.isGraduated(poolId));
        assertEq(hook.quoteVolume(poolId), 1 ether);
        assertEq(_lpFee(), 3_000);

        _sell(1 ether, "");
    }

    function test_outsideLiquidityIsLockedUntilGraduation() public {
        _open(1000 ether);

        vm.expectRevert();
        this.mintMore();
    }

    function test_outsideLiquidityOpensAfterGraduation() public {
        _open(1 ether);
        _buy(1 ether, "");
        this.mintMore();
    }

    function test_controllerReclaimsSeedAfterGraduation() public {
        _open(1 ether);
        _buy(1 ether, "");

        uint256 quoteBefore = currency0.balanceOf(address(this));
        uint256 launchBefore = currency1.balanceOf(address(this));
        hook.reclaimSeed(poolKey);
        assertGt(currency0.balanceOf(address(this)), quoteBefore);
        assertGt(currency1.balanceOf(address(this)), launchBefore);
    }

    function test_reclaimBeforeGraduationReverts() public {
        _open(1000 ether);
        vm.expectRevert(FloorGraduationHook.StillLaunching.selector);
        hook.reclaimSeed(poolKey);
    }
}
