// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {BuybackHook} from "../src/hooks/BuybackHook.sol";
import {CalmFeeHook} from "../src/hooks/CalmFeeHook.sol";
import {PioneerSeatHook} from "../src/hooks/PioneerSeatHook.sol";
import {DumpWeightHook} from "../src/hooks/DumpWeightHook.sol";
import {MatchChestHook} from "../src/hooks/MatchChestHook.sol";
import {BlockQuotaHook} from "../src/hooks/BlockQuotaHook.sol";
import {DrawdownFeeHook} from "../src/hooks/DrawdownFeeHook.sol";
import {DecayFeeHook} from "../src/hooks/DecayFeeHook.sol";
import {TalosHook} from "../src/hooks/TalosHook.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract BuybackHookTest is LaunchFixture {
    BuybackHook internal hook;
    address internal sink = makeAddr("sink");

    function test_anyCallerCanBuyIntoTheSink() public {
        hook = BuybackHook(_etchHook("hooks/BuybackHook.sol:BuybackHook", HookFlags.buyback(), 0xB1));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            BuybackHook.BuybackParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                sink: sink
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
        MockERC20(Currency.unwrap(currency0)).approve(address(hook), type(uint256).max);

        uint256 before = currency1.balanceOf(sink);
        uint256 out = hook.buyback(poolKey, 0.5 ether, 0);
        assertGt(out, 0);
        assertEq(currency1.balanceOf(sink), before + out);

        vm.expectRevert();
        hook.buyback(poolKey, 0.1 ether, type(uint128).max);
    }
}

contract CalmFeeHookTest is LaunchFixture {
    function test_theFeeCoolsThenABuyReheatsIt() public {
        CalmFeeHook hook = CalmFeeHook(_etchHook("hooks/CalmFeeHook.sol:CalmFeeHook", HookFlags.calmFee(), 0xB2));
        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hook)), fee);
        hook.createLaunch(
            key,
            CalmFeeHook.CalmParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                calmBlocks: 10,
                hotFee: 100_000,
                calmFee: 10_000
            })
        );
        _initPool(IHooks(address(hook)), fee);
        _addLiquidity();

        assertEq(hook.quoteFee(poolId), 100_000);
        vm.roll(block.number + 10);
        assertEq(hook.quoteFee(poolId), 10_000);
        _buy(0.2 ether, "");
        assertEq(hook.quoteFee(poolId), 100_000);
    }
}

contract PioneerSeatHookTest is LaunchFixture {
    function test_theFirstWalletKeepsThePioneerFee() public {
        PioneerSeatHook hook =
            PioneerSeatHook(_etchHook("hooks/PioneerSeatHook.sol:PioneerSeatHook", HookFlags.pioneerSeat(), 0xB3));
        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hook)), fee);
        hook.createLaunch(
            key,
            PioneerSeatHook.SeatParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                seats: 1,
                pioneerFee: 1_000,
                publicFee: 50_000
            })
        );
        _initPool(IHooks(address(hook)), fee);
        _addLiquidity();

        address alice = makeAddr("alice");
        assertEq(hook.feeFor(poolId, address(this)), 1_000);
        assertEq(hook.feeFor(poolId, alice), 1_000);
        _buy(0.2 ether, "");
        assertTrue(hook.holdsSeat(poolId, address(this)));
        assertEq(hook.feeFor(poolId, address(this)), 1_000);
        assertEq(hook.feeFor(poolId, alice), 50_000);

        _fund(alice, 5 ether);
        vm.prank(alice);
        router.swapExactInput(poolKey, true, 0.2 ether, 0, "", block.timestamp + 1);
        assertFalse(hook.holdsSeat(poolId, alice));
    }
}

contract DumpWeightHookTest is LaunchFixture {
    function test_sellingYourWholeBuyCostsMoreThanASliver() public {
        DumpWeightHook hook =
            DumpWeightHook(_etchHook("hooks/DumpWeightHook.sol:DumpWeightHook", HookFlags.dumpWeight(), 0xB4));
        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hook)), fee);
        hook.createLaunch(
            key,
            DumpWeightHook.DumpParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                minFee: 3_000,
                maxFee: 100_000
            })
        );
        _initPool(IHooks(address(hook)), fee);
        _addLiquidity();
        _buy(1 ether, "");

        uint256 bought = hook.boughtOf(poolId, address(this));
        assertGt(bought, 0);
        uint24 sliver = hook.quoteSellFee(poolId, address(this), bought / 100);
        uint24 all = hook.quoteSellFee(poolId, address(this), bought);
        assertEq(hook.quoteSellFee(poolId, address(this), 0), 3_000);
        assertGt(all, sliver);
        assertEq(all, 100_000);
    }
}

contract MatchChestHookTest is LaunchFixture {
    function test_aDepositMatchesTheBuyUntilTheChestIsEmpty() public {
        MatchChestHook hook =
            MatchChestHook(_etchHook("hooks/MatchChestHook.sol:MatchChestHook", HookFlags.matchChest(), 0xB5));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            MatchChestHook.MatchParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                matchBps: 10_000
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
        MockERC20(Currency.unwrap(currency1)).approve(address(hook), type(uint256).max);
        hook.deposit(poolKey, 10 ether);

        uint256 before = currency1.balanceOf(address(this));
        BalanceDelta delta = _buy(0.5 ether, "");
        uint256 fromPool = uint256(uint128(delta.amount1()));
        assertEq(currency1.balanceOf(address(this)) - before, fromPool * 2);
        assertEq(hook.inventoryOf(poolId), 10 ether - fromPool);
    }
}

contract BlockQuotaHookTest is LaunchFixture {
    BlockQuotaHook internal hook;

    function test_oneBlockSharesOneBudget() public {
        hook = BlockQuotaHook(_etchHook("hooks/BlockQuotaHook.sol:BlockQuotaHook", HookFlags.blockQuota(), 0xB6));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            BlockQuotaHook.QuotaParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                perBlock: 1 ether
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();

        _buy(0.4 ether, "");
        vm.expectRevert();
        this.buyMore();
        vm.roll(block.number + 1);
        _buy(0.4 ether, "");
    }

    function buyMore() external {
        _buy(0.7 ether, "");
    }
}

contract DrawdownFeeHookTest is LaunchFixture {
    function test_aFallenPriceMakesTheNextSellExpensive() public {
        DrawdownFeeHook hook =
            DrawdownFeeHook(_etchHook("hooks/DrawdownFeeHook.sol:DrawdownFeeHook", HookFlags.drawdownFee(), 0xB7));
        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hook)), fee);
        hook.createLaunch(
            key,
            DrawdownFeeHook.DrawParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                bandBps: 50,
                calmFee: 3_000,
                stressFee: 100_000
            })
        );
        _initPool(IHooks(address(hook)), fee);
        _addLiquidity();

        assertEq(hook.quoteFee(poolKey), 3_000);
        _sell(30 ether, "");
        assertEq(hook.quoteFee(poolKey), 100_000);
        _buy(1 ether, "");
        assertEq(hook.quoteFee(poolKey), 3_000);
    }
}

contract HubZeroFeeOverrideTest is LaunchFixture {
    function test_aZeroFeeOverrideIsKept() public {
        TalosHook hub =
            TalosHook(_etchHook("hooks/TalosHook.sol:TalosHook", HookFlags.marketHub(), 0xB8));
        DecayFeeHook decay = DecayFeeHook(_etchHook("hooks/DecayFeeHook.sol:DecayFeeHook", HookFlags.decayFee(), 0xB9));
        decay.attachHub(address(hub));

        uint24 fee = _dynamicFee();
        PoolKey memory key = _key(IHooks(address(hub)), fee);
        decay.createLaunch(
            key,
            DecayFeeHook.DecayParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                span: 1,
                startFee: 100_000,
                endFee: 0
            })
        );
        address[] memory modules = new address[](1);
        modules[0] = address(decay);
        hub.createMarket(key, modules);
        _initPool(IHooks(address(hub)), fee);
        _addLiquidity();

        vm.roll(block.number + 1);
        assertEq(decay.quoteFee(poolId), 0);
        BalanceDelta delta = _buy(1 ether, "");
        assertGt(uint256(uint128(delta.amount1())), 0.97 ether);
    }
}
