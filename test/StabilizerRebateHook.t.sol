// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {StabilizerRebateHook} from "../src/hooks/StabilizerRebateHook.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract StabilizerRebateHookTest is LaunchFixture {
    StabilizerRebateHook internal hook;

    function _open() internal {
        hook = StabilizerRebateHook(
            _etchHook("hooks/StabilizerRebateHook.sol:StabilizerRebateHook", HookFlags.stabilizerRebate(), 0xE0)
        );
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            StabilizerRebateHook.RebateParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                surchargeFee: 100_000,
                rebateFee: 1_000_000,
                window: 5
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
    }

    function _pot0() internal view returns (uint256 pot0) {
        (,,, pot0,) = hook.waves(poolId);
    }

    function test_openingSellDoesNotPay_secondSellDoes() public {
        _open();
        _sell(1 ether, "");
        assertEq(_pot0(), 0);

        _sell(1 ether, "");
        uint256 pot = _pot0();
        assertGt(pot, 0);
        assertEq(currency0.balanceOf(address(hook)), pot);
    }

    function test_burstExpiresAfterTheWindow() public {
        _open();
        _sell(1 ether, "");
        vm.roll(block.number + 6);
        _sell(1 ether, "");
        assertEq(_pot0(), 0);
    }

    function test_counterBuyCanClaimTheDumpPot() public {
        _open();
        _sell(1 ether, "");
        _sell(1 ether, "");
        uint256 pot = _pot0();

        _buy(1 ether, "");

        assertEq(_pot0(), 0);
        assertEq(hook.rebateOf(poolId, address(this), currency0), pot);

        uint256 before = currency0.balanceOf(address(this));
        hook.claimRebate(poolKey, true);
        assertEq(currency0.balanceOf(address(this)) - before, pot);
        assertEq(currency0.balanceOf(address(hook)), 0);
    }
}
