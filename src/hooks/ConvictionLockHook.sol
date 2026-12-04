// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LaunchHook} from "../base/LaunchHook.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title ConvictionLockHook
/// @notice Buyers can escrow the launch token at the pool for a fee that falls as the lock gets longer.
/// @dev An unlocked buy (`lockBlocks == 0`) pays `maxFee` and receives the tokens immediately.
/// A locked buy pays the interpolated fee, and the remainder stays in this contract until
/// `claim`. Sells of tokens the wallet already holds are untouched, so the lock is not a honeypot.
///
/// Extra hookData word (after the router-pinned trader): `uint256 lockBlocks`.
/// Fee unit is the Uniswap pip: 10_000 = 1%.
contract ConvictionLockHook is LaunchHook {
    error Locked(uint256 unlockBlock);
    error NothingToClaim();
    error LockTooLong(uint256 maxLockBlocks);

    event LockedBuy(
        PoolId indexed id, address indexed trader, uint256 escrowed, uint256 feePaid, uint64 unlockBlock
    );
    event Claimed(PoolId indexed id, address indexed trader, uint256 amount);

    struct LockParams {
        address trustedRouter;
        address launchToken;
        address creator;
        uint24 maxFee;
        uint24 minFee;
        uint32 maxLockBlocks;
    }

    struct LockConfig {
        address creator;
        uint24 maxFee;
        uint24 minFee;
        uint32 maxLockBlocks;
    }

    struct Receipt {
        uint128 amount;
        uint64 unlockBlock;
    }

    mapping(PoolId id => LockConfig config) public lockConfigs;
    mapping(PoolId id => mapping(address trader => Receipt[] receipts)) private _receipts;

    constructor(IPoolManager manager) LaunchHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.convictionLock();
    }

    function createLaunch(PoolKey calldata key, LockParams calldata params) external returns (PoolId id) {
        if (params.creator == address(0) || params.maxLockBlocks == 0 || params.maxFee < params.minFee) {
            revert InvalidConfig();
        }
        _checkFee(params.maxFee);
        LaunchConfig storage config;
        (id, config) = _register(key, params.trustedRouter);
        _setLaunchToken(config, key, params.launchToken);
        lockConfigs[id] = LockConfig({
            creator: params.creator,
            maxFee: params.maxFee,
            minFee: params.minFee,
            maxLockBlocks: params.maxLockBlocks
        });
    }

    function quoteLockFee(PoolId id, uint256 lockBlocks) external view returns (uint24) {
        return _feeFor(lockConfigs[id], lockBlocks);
    }

    function receiptCount(PoolId id, address trader) external view returns (uint256) {
        return _receipts[id][trader].length;
    }

    function receipt(PoolId id, address trader, uint256 index) external view returns (uint128 amount, uint64 unlockBlock) {
        Receipt storage stored = _receipts[id][trader][index];
        return (stored.amount, stored.unlockBlock);
    }

    function claim(PoolKey calldata key, uint256 index) external {
        LaunchConfig storage config = launches[key.toId()];
        if (!_attachedTo(key) || !config.initialized) revert NotRegistered();

        Receipt storage stored = _receipts[key.toId()][msg.sender][index];
        uint256 amount = stored.amount;
        if (amount == 0) revert NothingToClaim();
        if (block.number < stored.unlockBlock) revert Locked(stored.unlockBlock);
        stored.amount = 0;

        Currency token = config.launchIsCurrency0 ? key.currency0 : key.currency1;
        token.transfer(msg.sender, amount);
        emit Claimed(key.toId(), msg.sender, amount);
    }

    function _afterSwap(
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta delta,
        bytes calldata hookData
    ) internal override returns (bytes4, int128) {
        _onlyExactInput(params);
        LaunchConfig storage config = _load(key);
        if (!_isBuy(config.launchIsCurrency0, params.zeroForOne)) {
            return (AFTER_SWAP_SELECTOR, 0);
        }

        return (AFTER_SWAP_SELECTOR, _collectLock(config, sender, key, params, delta, hookData));
    }

    /// @dev Separate frame so the fee, escrow, and receipt do not share the hook entry stack.
    function _collectLock(
        LaunchConfig storage config,
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta delta,
        bytes calldata hookData
    ) private returns (int128) {
        PoolId id = key.toId();
        LockConfig storage lockConfig = lockConfigs[id];
        uint256 lockBlocks = _payloadWord(config, sender, hookData);
        uint256 output = _amountOut(delta, params.zeroForOne);
        uint256 feeAmount = output * _feeFor(lockConfig, lockBlocks) / FEE_DENOMINATOR;
        uint256 escrow = lockBlocks == 0 ? 0 : output - feeAmount;
        if (escrow > type(uint128).max) revert DeltaTooLarge();
        address trader = _trader(config, sender, hookData);

        // Take before the receipt exists so a token callback cannot claim this buy.
        _take(_output(key, params.zeroForOne), lockConfig.creator, feeAmount);
        _take(_output(key, params.zeroForOne), address(this), escrow);

        if (escrow != 0) {
            uint64 unlockBlock = uint64(block.number + lockBlocks);
            _receipts[id][trader].push(Receipt({amount: uint128(escrow), unlockBlock: unlockBlock}));
            emit LockedBuy(id, trader, escrow, feeAmount, unlockBlock);
        }

        // Positive unspecified delta credits this hook for exactly what `take` withdrew.
        return _asHookDelta(feeAmount + escrow);
    }

    function _feeFor(LockConfig memory lockConfig, uint256 lockBlocks) internal pure returns (uint24) {
        if (lockBlocks == 0) return lockConfig.maxFee;
        if (lockBlocks > lockConfig.maxLockBlocks) revert LockTooLong(lockConfig.maxLockBlocks);
        uint256 span = uint256(lockConfig.maxFee) - uint256(lockConfig.minFee);
        return uint24(uint256(lockConfig.maxFee) - span * lockBlocks / lockConfig.maxLockBlocks);
    }
}
