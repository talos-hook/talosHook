// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {WaveScheduleHook} from "../src/hooks/WaveScheduleHook.sol";
import {SplitStreamHook} from "../src/hooks/SplitStreamHook.sol";
import {BandFeeHook} from "../src/hooks/BandFeeHook.sol";
import {MilestoneUnlockHook} from "../src/hooks/MilestoneUnlockHook.sol";
import {TwapGuardHook} from "../src/hooks/TwapGuardHook.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract WaveScheduleHookTest is LaunchFixture {
    WaveScheduleHook internal hook;

    function _open() internal {
        hook = WaveScheduleHook(_etchHook("hooks/WaveScheduleHook.sol:WaveScheduleHook", HookFlags.waveSchedule(), 0x51));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            WaveScheduleHook.WaveParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                openBlocks: 4,
                closedBlocks: 4
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
    }

    function test_buysFollowTheClock_sellsDoNot() public {
        _open();
        (bool open,) = hook.marketOpen(poolId);
        assertTrue(open);
        _buy(0.2 ether, "");

        (uint64 start,,) = hook.waves(poolId);
        vm.roll(start + 4);
        (open,) = hook.marketOpen(poolId);
        assertFalse(open);

        vm.expectRevert();
        this.buy();
        _sell(0.2 ether, "");

        vm.roll(start + 8);
        (open,) = hook.marketOpen(poolId);
        assertTrue(open);
        _buy(0.2 ether, "");
    }

    function buy() external {
        _buy(0.2 ether, "");
    }
}

contract SplitStreamHookTest is LaunchFixture {
    SplitStreamHook internal hook;
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    function test_buyFeeSplitsAcrossRecipients() public {
        hook = SplitStreamHook(_etchHook("hooks/SplitStreamHook.sol:SplitStreamHook", HookFlags.splitStream(), 0x52));
        address[4] memory recipients;
        uint16[4] memory weights;
        recipients[0] = alice;
        recipients[1] = bob;
        weights[0] = 2_500;
        weights[1] = 7_500;
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            SplitStreamHook.SplitParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                fee: 10_000,
                recipients: recipients,
                weights: weights
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();

        _buy(1 ether, "");
        uint256 toAlice = currency1.balanceOf(alice);
        uint256 toBob = currency1.balanceOf(bob);
        assertGt(toAlice, 0);
        assertGt(toBob, toAlice);
        assertApproxEqAbs(toBob, toAlice * 3, 4);

        uint256 aliceBefore = toAlice;
        _sell(0.2 ether, "");
        assertEq(currency1.balanceOf(alice), aliceBefore);
    }
}

contract BandFeeHookTest is LaunchFixture {
    using StateLibrary for IPoolManager;

    BandFeeHook internal hook;

    function test_feeRisesAsPriceLeavesTheAnchor() public {
        hook = BandFeeHook(_etchHook("hooks/BandFeeHook.sol:BandFeeHook", HookFlags.bandFee(), 0x53));
        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hook)), fee);
        hook.createLaunch(
            key,
            BandFeeHook.BandParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                baseFee: 3_000,
                maxFee: 100_000,
                widthBps: 100
            })
        );
        _initPool(IHooks(address(hook)), fee);
        _addLiquidity();

        assertEq(hook.quoteFee(poolKey), 3_000);
        _sell(30 ether, "");
        assertGt(hook.quoteFee(poolKey), 3_000);
    }
}

contract MilestoneUnlockHookTest is LaunchFixture {
    using StateLibrary for IPoolManager;

    MilestoneUnlockHook internal hook;

    function test_volumeOpensSellsThenLowersTheFee() public {
        hook = MilestoneUnlockHook(
            _etchHook("hooks/MilestoneUnlockHook.sol:MilestoneUnlockHook", HookFlags.milestoneUnlock(), 0x54)
        );
        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hook)), fee);
        hook.createLaunch(
            key,
            MilestoneUnlockHook.MilestoneParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                openAt: 1 ether,
                matureAt: 3 ether,
                launchFee: 100_000,
                openFee: 10_000,
                matureFee: 3_000
            })
        );
        _initPool(IHooks(address(hook)), fee);
        _addLiquidity();

        (,,, uint24 lpFee) = poolManager.getSlot0(poolId);
        assertEq(lpFee, 100_000);
        vm.expectRevert();
        this.sell();

        _buy(1 ether, "");
        (,,,,,, uint8 stage) = hook.milestones(poolId);
        assertEq(stage, 1);
        (,,, lpFee) = poolManager.getSlot0(poolId);
        assertEq(lpFee, 10_000);
        _sell(0.2 ether, "");

        _buy(2 ether, "");
        (,,,,,, stage) = hook.milestones(poolId);
        assertEq(stage, 2);
        (,,, lpFee) = poolManager.getSlot0(poolId);
        assertEq(lpFee, 3_000);
    }

    function sell() external {
        _sell(0.2 ether, "");
    }
}

contract TwapGuardHookTest is LaunchFixture {
    TwapGuardHook internal hook;

    function _open(uint32 bps) internal {
        hook = TwapGuardHook(_etchHook("hooks/TwapGuardHook.sol:TwapGuardHook", HookFlags.twapGuard(), uint256(bps) + 0x60));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            TwapGuardHook.GuardParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                stride: 20,
                maxMoveBps: bps
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
    }

    function test_aMovePastTheAnchorReverts() public {
        _open(0);
        vm.expectRevert();
        this.buy();
    }

    function test_aWideBandLetsTheSwapThrough() public {
        _open(10_000);
        (uint160 anchor,,,,) = hook.guards(poolId);
        _buy(1 ether, "");
        (uint160 next,,,,) = hook.guards(poolId);
        assertEq(next, anchor);
    }

    function test_theAnchorDoesNotStepTwiceInOneWindow() public {
        _open(10_000);
        (uint160 anchor, uint64 anchorBlock,,,) = hook.guards(poolId);
        vm.roll(anchorBlock + 20);
        _buy(1 ether, "");
        (uint160 stepped,,,, uint160 pending) = hook.guards(poolId);
        assertEq(stepped, anchor);
        assertGt(pending, 0);
        _buy(1 ether, "");
        (uint160 still,,,,) = hook.guards(poolId);
        assertEq(still, anchor);
    }

    function buy() external {
        _buy(1 ether, "");
    }
}
