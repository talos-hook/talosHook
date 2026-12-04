// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {RefillBudgetHook} from "../src/hooks/RefillBudgetHook.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract RefillBudgetHookTest is LaunchFixture {
    RefillBudgetHook internal hook;
    address internal treasury = makeAddr("treasury");
    address internal referrer = makeAddr("referrer");

    function _open() internal {
        hook = RefillBudgetHook(_etchHook("hooks/RefillBudgetHook.sol:RefillBudgetHook", HookFlags.refillBudget(), 0xB0));
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            RefillBudgetHook.BudgetParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                treasury: treasury,
                capacity: 1 ether,
                refillPerBlock: 1 ether,
                fee: 10_000,
                referralCut: 500_000
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
    }

    function test_budgetDebitsCapsAndRefills() public {
        _open();
        assertEq(hook.available(poolId, address(this)), 1 ether);

        _buy(0.4 ether, "");
        assertEq(hook.available(poolId, address(this)), 0.6 ether);

        _expectHook(
            address(hook),
            IHooks.afterSwap.selector,
            abi.encodeWithSelector(RefillBudgetHook.BudgetExceeded.selector, 0.7 ether, 0.6 ether)
        );
        _buy(0.7 ether, "");
        assertEq(hook.available(poolId, address(this)), 0.6 ether);

        vm.roll(block.number + 1);
        assertEq(hook.available(poolId, address(this)), 1 ether);
        _buy(0.4 ether, "");
        assertEq(hook.available(poolId, address(this)), 0.6 ether);
    }

    function test_referralIsPaidOnceFromTheBuyFee() public {
        _open();
        uint256 referrerBefore = currency1.balanceOf(referrer);
        uint256 treasuryBefore = currency1.balanceOf(treasury);

        _buy(0.4 ether, abi.encode(referrer));

        uint256 toReferrer = currency1.balanceOf(referrer) - referrerBefore;
        uint256 toTreasury = currency1.balanceOf(treasury) - treasuryBefore;
        assertGt(toReferrer, 0);
        assertApproxEqAbs(toReferrer, toTreasury, 1);

        vm.roll(block.number + 1);
        uint256 referrerMid = currency1.balanceOf(referrer);
        uint256 treasuryMid = currency1.balanceOf(treasury);
        _buy(0.4 ether, abi.encode(referrer));

        assertEq(currency1.balanceOf(referrer), referrerMid);
        assertGt(currency1.balanceOf(treasury), treasuryMid);
    }

    function test_aLockSizedWordIsNotPaidAsAReferral() public {
        _open();
        uint256 treasuryBefore = currency1.balanceOf(treasury);
        _buy(0.4 ether, abi.encode(uint256(100)));
        assertGt(currency1.balanceOf(treasury), treasuryBefore);
        assertEq(currency1.balanceOf(address(uint160(100))), 0);
    }

    function test_twoWordsUseTheSecondAsTheReferrer() public {
        _open();
        uint256 referrerBefore = currency1.balanceOf(referrer);
        _buy(0.4 ether, abi.encode(uint256(0), referrer));
        assertGt(currency1.balanceOf(referrer), referrerBefore);
    }

    function test_sellsDoNotSpendBudget() public {
        _open();
        _sell(1 ether, "");
        assertEq(hook.available(poolId, address(this)), 1 ether);
        assertFalse(hook.hasBought(poolId, address(this)));
    }
}
