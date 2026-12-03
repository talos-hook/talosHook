// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {ConvictionLockHook} from "../src/hooks/ConvictionLockHook.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract ConvictionLockHookTest is LaunchFixture {
    ConvictionLockHook internal hook;
    address internal creator = makeAddr("creator");

    function _open() internal {
        hook = ConvictionLockHook(
            _etchHook("hooks/ConvictionLockHook.sol:ConvictionLockHook", HookFlags.convictionLock(), 0xD0)
        );
        PoolKey memory key = _key(IHooks(address(hook)), STATIC_FEE);
        hook.createLaunch(
            key,
            ConvictionLockHook.LockParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                creator: creator,
                maxFee: 10_000,
                minFee: 1_000,
                maxLockBlocks: 100
            })
        );
        _initPool(IHooks(address(hook)), STATIC_FEE);
        _addLiquidity();
    }

    function test_feeFallsWithLockLength() public {
        _open();
        assertEq(hook.quoteLockFee(poolId, 0), 10_000);
        assertEq(hook.quoteLockFee(poolId, 50), 5_500);
        assertEq(hook.quoteLockFee(poolId, 100), 1_000);

        vm.expectRevert(abi.encodeWithSelector(ConvictionLockHook.LockTooLong.selector, 100));
        hook.quoteLockFee(poolId, 101);
    }

    function test_unlockedBuyPaysMaxFeeToCreator() public {
        _open();
        uint256 buyerBefore = currency1.balanceOf(address(this));
        uint256 creatorBefore = currency1.balanceOf(creator);

        _buy(1 ether, "");

        uint256 buyerGot = currency1.balanceOf(address(this)) - buyerBefore;
        uint256 creatorGot = currency1.balanceOf(creator) - creatorBefore;
        uint256 gross = buyerGot + creatorGot;
        assertGt(gross, 0);
        assertEq(creatorGot, gross * 10_000 / 1_000_000);
        assertEq(buyerGot, gross - creatorGot);
        assertEq(hook.receiptCount(poolId, address(this)), 0);
    }

    function test_lockedBuyEscrowsTokensUntilClaim() public {
        _open();
        uint256 buyerBefore = currency1.balanceOf(address(this));
        uint256 creatorBefore = currency1.balanceOf(creator);
        uint256 hookBefore = currency1.balanceOf(address(hook));

        _buy(1 ether, abi.encode(uint256(100)));

        uint256 creatorGot = currency1.balanceOf(creator) - creatorBefore;
        uint256 hookGot = currency1.balanceOf(address(hook)) - hookBefore;
        assertEq(currency1.balanceOf(address(this)), buyerBefore);
        assertEq(creatorGot, (hookGot + creatorGot) * 1_000 / 1_000_000);
        assertEq(hook.receiptCount(poolId, address(this)), 1);

        (uint128 escrow, uint64 unlockBlock) = hook.receipt(poolId, address(this), 0);
        assertEq(escrow, hookGot);
        assertEq(unlockBlock, block.number + 100);

        vm.expectRevert(abi.encodeWithSelector(ConvictionLockHook.Locked.selector, unlockBlock));
        hook.claim(poolKey, 0);

        vm.roll(unlockBlock);
        hook.claim(poolKey, 0);
        assertEq(currency1.balanceOf(address(this)) - buyerBefore, escrow);

        vm.expectRevert(ConvictionLockHook.NothingToClaim.selector);
        hook.claim(poolKey, 0);
    }

    function test_sellDoesNotEscrow() public {
        _open();
        _sell(1 ether, abi.encode(uint256(100)));
        assertEq(hook.receiptCount(poolId, address(this)), 0);
        assertEq(currency1.balanceOf(address(hook)), 0);
    }
}
