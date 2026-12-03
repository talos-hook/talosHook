// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SellDelayHook} from "../src/hooks/SellDelayHook.sol";
import {DecayFeeHook} from "../src/hooks/DecayFeeHook.sol";
import {ClipSizeHook} from "../src/hooks/ClipSizeHook.sol";
import {BuyerShareHook} from "../src/hooks/BuyerShareHook.sol";
import {CirculationHook} from "../src/hooks/CirculationHook.sol";
import {TalosHook} from "../src/hooks/TalosHook.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract SellDelayHookTest is LaunchFixture {
    SellDelayHook internal hook;
    address internal alice = makeAddr("alice");

    function _open(uint32 delay) internal {
        hook = SellDelayHook(_etchHook("hooks/SellDelayHook.sol:SellDelayHook", HookFlags.sellDelay(), 0x91));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            SellDelayHook.DelayParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                delay: delay
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
    }

    function test_aBuyStartsASellClock_aFreshWalletCanStillSell() public {
        _open(5);
        _buy(0.4 ether, "");
        assertEq(hook.unlocks(poolId, address(this)), block.number + 5);

        vm.expectRevert();
        this.sellSome();

        _fund(alice, 5 ether);
        vm.prank(alice);
        router.swapExactInput(poolKey, false, 0.2 ether, 0, "", block.timestamp + 1);

        vm.roll(block.number + 5);
        _sell(0.2 ether, "");
    }

    function test_aLaterBuyPushesTheUnlock() public {
        _open(5);
        _buy(0.2 ether, "");
        vm.roll(block.number + 3);
        _buy(0.2 ether, "");
        vm.roll(block.number + 3);
        vm.expectRevert();
        this.sellSome();
        vm.roll(block.number + 2);
        _sell(0.1 ether, "");
    }

    function sellSome() external {
        _sell(0.2 ether, "");
    }
}

contract DecayFeeHookTest is LaunchFixture {
    DecayFeeHook internal hook;

    function test_buyFeeFallsOnAClock_sellsPayTheFloor() public {
        hook = DecayFeeHook(_etchHook("hooks/DecayFeeHook.sol:DecayFeeHook", HookFlags.decayFee(), 0x92));
        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hook)), fee);
        hook.createLaunch(
            key,
            DecayFeeHook.DecayParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                span: 10,
                startFee: 100_000,
                endFee: 10_000
            })
        );
        _initPool(IHooks(address(hook)), fee);
        _addLiquidity();

        assertEq(hook.quoteFee(poolId), 100_000);
        vm.roll(block.number + 5);
        assertEq(hook.quoteFee(poolId), 55_000);
        vm.roll(block.number + 5);
        assertEq(hook.quoteFee(poolId), 10_000);
        vm.roll(block.number + 10);
        assertEq(hook.quoteFee(poolId), 10_000);
        _buy(0.2 ether, "");
    }
}

contract ClipSizeHookTest is LaunchFixture {
    ClipSizeHook internal hook;

    function _open() internal {
        hook = ClipSizeHook(_etchHook("hooks/ClipSizeHook.sol:ClipSizeHook", HookFlags.clipSize(), 0x93));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            ClipSizeHook.ClipParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                maxBuyIn: 1 ether,
                maxSellIn: 1 ether
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
    }

    function test_aSwapInsideTheClipClears_aLargerOneReverts() public {
        _open();
        _buy(0.5 ether, "");
        vm.expectRevert();
        this.buyLarge();
        _sell(0.4 ether, "");
        vm.expectRevert();
        this.sellLarge();
    }

    function buyLarge() external {
        _buy(2 ether, "");
    }

    function sellLarge() external {
        _sell(2 ether, "");
    }
}

contract BuyerShareHookTest is LaunchFixture {
    BuyerShareHook internal hook;
    address internal bob = makeAddr("bob");

    function test_sellersFundAPot_buyersClaimInProportion() public {
        hook = BuyerShareHook(_etchHook("hooks/BuyerShareHook.sol:BuyerShareHook", HookFlags.buyerShare(), 0x94));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            BuyerShareHook.ShareParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                fee: 100_000
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();

        _buy(1 ether, "");
        assertGt(hook.pointsOf(poolId, address(this)), 0);
        _sell(0.5 ether, "");
        assertGt(hook.claimable(poolId, address(this)), 0);
        assertEq(hook.claimable(poolId, bob), 0);

        uint256 before = currency0.balanceOf(address(this));
        hook.claim(poolKey);
        assertGt(currency0.balanceOf(address(this)), before);
        assertEq(hook.pointsOf(poolId, address(this)), 0);

        vm.expectRevert(BuyerShareHook.NothingToClaim.selector);
        hook.claim(poolKey);
    }
}

contract CirculationHookTest is LaunchFixture {
    CirculationHook internal hook;

    function test_buysCannotOutrunSellsPlusTheSeed() public {
        hook = CirculationHook(_etchHook("hooks/CirculationHook.sol:CirculationHook", HookFlags.circulation(), 0x95));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            CirculationHook.CirculationParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                seed: 1 ether,
                multiplierBps: 10_000
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();

        _buy(0.3 ether, "");
        (, uint256 bought, uint256 sold,) = hook.books(poolId);
        assertGt(bought, 0);
        assertEq(sold, 0);
        assertLe(bought, hook.cap(poolId));

        vm.expectRevert();
        this.buyLarge();
        (, uint256 boughtAfter,,) = hook.books(poolId);
        assertEq(boughtAfter, bought);

        _sell(2 ether, "");
        assertGt(hook.cap(poolId), boughtAfter + 1 ether);
        _buy(1 ether, "");
        (, uint256 boughtLater,,) = hook.books(poolId);
        assertGt(boughtLater, boughtAfter);
    }

    function buyLarge() external {
        _buy(3 ether, "");
    }
}

contract SellDelayUnderHubTest is LaunchFixture {
    function test_theDelayStillRunsWhenThePoolHookIsTheHub() public {
        TalosHook hub =
            TalosHook(_etchHook("hooks/TalosHook.sol:TalosHook", HookFlags.marketHub(), 0xA1));
        SellDelayHook delay =
            SellDelayHook(_etchHook("hooks/SellDelayHook.sol:SellDelayHook", HookFlags.sellDelay(), 0xA2));
        delay.attachHub(address(hub));

        PoolKey memory key = _key(IHooks(address(hub)), STATIC_FEE);
        delay.createLaunch(
            key,
            SellDelayHook.DelayParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                delay: 4
            })
        );
        address[] memory modules = new address[](1);
        modules[0] = address(delay);
        hub.createMarket(key, modules);
        _initPool(IHooks(address(hub)), STATIC_FEE);
        _addLiquidity();

        _buy(0.3 ether, "");
        vm.expectRevert();
        this.sellSome();
        vm.roll(block.number + 4);
        _sell(0.1 ether, "");
    }

    function sellSome() external {
        _sell(0.2 ether, "");
    }
}
