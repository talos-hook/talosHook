// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {CohortCapHook} from "../src/hooks/CohortCapHook.sol";
import {LaunchHook} from "../src/base/LaunchHook.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract CohortCapHookTest is LaunchFixture {
    CohortCapHook internal hook;
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    function _open(uint256 startCap, uint256 endCap, uint32 window, uint32 cooldown) internal {
        hook = CohortCapHook(_etchHook("hooks/CohortCapHook.sol:CohortCapHook", HookFlags.cohortCap(), 0xC0));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            CohortCapHook.CohortParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                startCap: startCap,
                endCap: endCap,
                window: window,
                cooldown: cooldown
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
    }

    function test_buyWithinCap_andRouterIgnoresSpoofedTrader() public {
        _open(1000 ether, 1000 ether, 100, 0);

        _buy(1 ether, abi.encode(alice));

        assertGt(hook.bought(poolId, address(this)), 0.5 ether);
        assertLt(hook.bought(poolId, address(this)), 1 ether);
        assertEq(hook.bought(poolId, alice), 0);
    }

    function test_secondBuyRevertsOnceCumulativeCapIsPassed() public {
        _open(1 ether, 1 ether, 1000, 0);
        _buy(1 ether, "");

        vm.expectRevert();
        _buy(1 ether, "");
    }

    function test_cooldownBlocksSameWallet() public {
        _open(1000 ether, 1000 ether, 1000, 3);
        _buy(0.1 ether, "");

        _expectHook(
            address(hook),
            IHooks.afterSwap.selector,
            abi.encodeWithSelector(CohortCapHook.CooldownActive.selector, block.number + 3)
        );
        _buy(0.1 ether, "");

        vm.roll(block.number + 3);
        _buy(0.1 ether, "");
        assertGt(hook.bought(poolId, address(this)), 0);
    }

    function test_capIsFlatThenUnlimited() public {
        _open(0, 1000 ether, 10, 0);
        (uint64 startBlock,,,,) = hook.cohorts(poolId);

        assertEq(hook.currentCap(poolId), 0);
        vm.expectRevert();
        _buy(0.1 ether, "");

        vm.roll(startBlock + 5);
        assertEq(hook.currentCap(poolId), 500 ether);

        vm.roll(startBlock + 10);
        assertEq(hook.currentCap(poolId), type(uint256).max);
        _buy(1 ether, "");
        assertGt(hook.bought(poolId, address(this)), 0);
    }

    function test_sellsDoNotConsumeCap() public {
        _open(0, 0, 1000, 0);
        _sell(5 ether, "");
        assertEq(hook.bought(poolId, address(this)), 0);
    }

    function test_walletsHaveSeparateCaps() public {
        _open(1 ether, 1 ether, 1000, 0);
        _fund(alice, 100 ether);
        _fund(bob, 100 ether);

        vm.prank(alice);
        router.swapExactInput(poolKey, true, 1 ether, 0, "", block.timestamp + 1);
        vm.prank(bob);
        router.swapExactInput(poolKey, true, 1 ether, 0, "", block.timestamp + 1);

        assertGt(hook.bought(poolId, alice), 0);
        assertGt(hook.bought(poolId, bob), 0);
        assertEq(hook.bought(poolId, address(this)), 0);

        vm.expectRevert();
        vm.prank(alice);
        router.swapExactInput(poolKey, true, 1 ether, 0, "", block.timestamp + 1);
    }

    function test_onlyControllerCanInitialize() public {
        hook = CohortCapHook(_etchHook("hooks/CohortCapHook.sol:CohortCapHook", HookFlags.cohortCap(), 0xC1));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            CohortCapHook.CohortParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                startCap: 1,
                endCap: 1,
                window: 10,
                cooldown: 0
            })
        );

        _expectHook(
            address(hook), IHooks.beforeInitialize.selector, abi.encodeWithSelector(LaunchHook.NotController.selector)
        );
        vm.prank(alice);
        poolManager.initialize(key, Constants.SQRT_PRICE_1_1);
    }

    function test_rejectsPoolKeyForAnotherHook() public {
        hook = CohortCapHook(_etchHook("hooks/CohortCapHook.sol:CohortCapHook", HookFlags.cohortCap(), 0xC2));
        PoolKey memory key = _key(IHooks(address(0x1234)), STATIC_FEE);
        vm.expectRevert(LaunchHook.WrongHook.selector);
        hook.createLaunch(
            key,
            CohortCapHook.CohortParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                startCap: 1,
                endCap: 1,
                window: 10,
                cooldown: 0
            })
        );
    }
}
