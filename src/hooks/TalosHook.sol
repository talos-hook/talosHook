// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {BaseHook} from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {IMarketModule} from "../interfaces/IMarketModule.sol";
import {HookFlags} from "../libraries/HookFlags.sol";

/// @title TalosHook
/// @notice The one hook address a pool needs. It runs an ordered list of Talos modules.
/// @dev Uniswap stores a single hook on a pool. This contract is that hook. Each module is a
/// normal contract (the existing launch hooks, or a later one that implements `IMarketModule`).
/// The pool calls the hub, and the hub calls only the callbacks that module opted into.
///
/// Token pulls during a swap must go through `pull`, so the debt sits on this contract and
/// matches the delta returned to the PoolManager. If several modules override the LP fee,
/// the highest override is the one that lands on the swap.
contract TalosHook is BaseHook {
    using LPFeeLibrary for uint24;
    using BeforeSwapDeltaLibrary for BeforeSwapDelta;

    uint256 internal constant MAX_MODULES = 8;

    error NotRegistered();
    error AlreadyRegistered();
    error NotController();
    error WrongHook();
    error ZeroAddress();
    error InvalidConfig();
    error NotModule();
    error NotAttached();
    error DuplicateModule();
    error UnsupportedDelta();
    error ExactOutputUnsupported();
    error DeltaTooLarge();
    error WrongCurrency();
    error TakesExceedOutput();

    event MarketCreated(PoolId indexed id, address indexed controller, uint8 modules);

    struct Market {
        address controller;
        uint8 count;
        bool initialized;
        address[8] modules;
        uint16[8] flags;
    }

    mapping(PoolId id => Market market) internal _markets;
    mapping(address module => bool ok) public installed;

    /// @dev Lives only for the transaction. A stacked swap should not pay a storage write
    /// just to remember that a module is allowed to pull.
    bool transient pulling;
    uint256 transient pulled;
    /// @dev Set only while this hub is inside a call to that module, for that pool.
    address transient activeModule;
    bytes32 transient activePool;
    /// @dev The swap's output currency. A pull of the input would not match the delta this hub returns.
    Currency transient activeOutput;

    constructor(IPoolManager manager) BaseHook(manager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return HookFlags.marketHub();
    }

    function moduleAt(PoolId id, uint256 index) external view returns (address module, uint16 flags) {
        Market storage market = _markets[id];
        return (market.modules[index], market.flags[index]);
    }

    function marketCount(PoolId id) external view returns (uint8) {
        return _markets[id].count;
    }

    /// @notice Register modules for a pool whose hook is this hub. Call before initialize.
    function createMarket(PoolKey calldata key, address[] calldata modules) external returns (PoolId id) {
        if (address(key.hooks) != address(this)) revert WrongHook();
        if (modules.length == 0 || modules.length > MAX_MODULES) revert InvalidConfig();
        id = key.toId();
        Market storage market = _markets[id];
        if (market.controller != address(0)) revert AlreadyRegistered();
        market.controller = msg.sender;
        market.count = uint8(modules.length);

        for (uint256 i; i < modules.length; ++i) {
            address module = modules[i];
            if (module == address(0)) revert ZeroAddress();
            if (IMarketModule(module).hub() != address(this)) revert NotAttached();
            for (uint256 j; j < i; ++j) {
                if (market.modules[j] == module) revert DuplicateModule();
            }
            market.modules[i] = module;
            market.flags[i] = uint16(HookFlags.toUint(IMarketModule(module).getHookPermissions()));
            installed[module] = true;
        }
        emit MarketCreated(id, msg.sender, market.count);
    }

    /// @notice Withdraw the swap's output currency while this hub is inside that module's afterSwap.
    function pull(Currency currency, address to, uint256 amount) external {
        if (!pulling || msg.sender != activeModule || amount == 0) revert NotModule();
        if (Currency.unwrap(currency) != Currency.unwrap(activeOutput)) revert WrongCurrency();
        poolManager.take(currency, to, amount);
        pulled += amount;
    }

    /// @notice Set the dynamic LP fee. Only the module this hub is currently calling, and only for that pool.
    function relayFee(PoolKey calldata key, uint24 fee) external {
        if (msg.sender != activeModule || PoolId.unwrap(key.toId()) != activePool) revert NotModule();
        if (address(key.hooks) != address(this)) revert WrongHook();
        poolManager.updateDynamicLPFee(key, fee);
    }

    function _arm(address module, PoolId id) private {
        activeModule = module;
        activePool = PoolId.unwrap(id);
    }

    function _disarm() private {
        activeModule = address(0);
        activePool = bytes32(0);
    }

    function _beforeInitialize(address sender, PoolKey calldata key, uint160 sqrtPriceX96)
        internal
        override
        returns (bytes4)
    {
        Market storage market = _markets[key.toId()];
        if (market.controller == address(0)) revert NotRegistered();
        if (sender != market.controller) revert NotController();
        _forwardInitialize(market, sender, key, sqrtPriceX96, true);
        market.initialized = true;
        return BaseHook.beforeInitialize.selector;
    }

    function _afterInitialize(address sender, PoolKey calldata key, uint160 sqrtPriceX96, int24 tick)
        internal
        override
        returns (bytes4)
    {
        _forwardAfterInitialize(_markets[key.toId()], sender, key, sqrtPriceX96, tick);
        return BaseHook.afterInitialize.selector;
    }

    function _beforeAddLiquidity(
        address sender,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        bytes calldata hookData
    ) internal override returns (bytes4) {
        _forwardLiquidity(_markets[key.toId()], sender, key, params, hookData, true);
        return BaseHook.beforeAddLiquidity.selector;
    }

    function _beforeRemoveLiquidity(
        address sender,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        bytes calldata hookData
    ) internal override returns (bytes4) {
        _forwardLiquidity(_markets[key.toId()], sender, key, params, hookData, false);
        return BaseHook.beforeRemoveLiquidity.selector;
    }

    function _beforeSwap(address sender, PoolKey calldata key, SwapParams calldata params, bytes calldata hookData)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        if (params.amountSpecified >= 0) revert ExactOutputUnsupported();
        (bool overrode, uint24 best) = _forwardBeforeSwap(_markets[key.toId()], sender, key, params, hookData);
        uint24 fee = overrode ? best | LPFeeLibrary.OVERRIDE_FEE_FLAG : 0;
        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, fee);
    }

    function _afterSwap(
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta delta,
        bytes calldata hookData
    ) internal override returns (bytes4, int128) {
        activeOutput = params.zeroForOne ? key.currency1 : key.currency0;
        pulling = true;
        pulled = 0;
        _forwardAfterSwap(_markets[key.toId()], sender, key, params, delta, hookData);
        uint256 took = pulled;
        pulling = false;
        pulled = 0;
        if (took > uint256(uint128(type(int128).max))) revert DeltaTooLarge();
        int128 raw = params.zeroForOne ? delta.amount1() : delta.amount0();
        uint256 output = raw > 0 ? uint256(uint128(raw)) : 0;
        if (took > output) revert TakesExceedOutput();
        return (BaseHook.afterSwap.selector, int128(uint128(took)));
    }

    function _forwardInitialize(
        Market storage market,
        address sender,
        PoolKey calldata key,
        uint160 sqrtPriceX96,
        bool beforeInit
    ) private {
        uint16 flag = uint16(beforeInit ? Hooks.BEFORE_INITIALIZE_FLAG : Hooks.AFTER_INITIALIZE_FLAG);
        for (uint256 i; i < market.count; ++i) {
            if ((market.flags[i] & flag) == 0) continue;
            if (beforeInit) {
                _arm(market.modules[i], key.toId());
                IMarketModule(market.modules[i]).moduleBeforeInitialize(sender, key, sqrtPriceX96);
                _disarm();
            }
        }
    }

    function _forwardAfterInitialize(
        Market storage market,
        address sender,
        PoolKey calldata key,
        uint160 sqrtPriceX96,
        int24 tick
    ) private {
        uint16 flag = uint16(Hooks.AFTER_INITIALIZE_FLAG);
        for (uint256 i; i < market.count; ++i) {
            if ((market.flags[i] & flag) == 0) continue;
            _arm(market.modules[i], key.toId());
            IMarketModule(market.modules[i]).moduleAfterInitialize(sender, key, sqrtPriceX96, tick);
            _disarm();
        }
    }

    function _forwardLiquidity(
        Market storage market,
        address sender,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        bytes calldata hookData,
        bool adding
    ) private {
        uint16 flag = uint16(adding ? Hooks.BEFORE_ADD_LIQUIDITY_FLAG : Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG);
        for (uint256 i; i < market.count; ++i) {
            if ((market.flags[i] & flag) == 0) continue;
            _arm(market.modules[i], key.toId());
            if (adding) {
                IMarketModule(market.modules[i]).moduleBeforeAddLiquidity(sender, key, params, hookData);
            } else {
                IMarketModule(market.modules[i]).moduleBeforeRemoveLiquidity(sender, key, params, hookData);
            }
            _disarm();
        }
    }

    function _forwardBeforeSwap(
        Market storage market,
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        bytes calldata hookData
    ) private returns (bool overrode, uint24 best) {
        uint16 flag = uint16(Hooks.BEFORE_SWAP_FLAG);
        for (uint256 i; i < market.count; ++i) {
            if ((market.flags[i] & flag) == 0) continue;
            _arm(market.modules[i], key.toId());
            (BeforeSwapDelta delta, uint24 fee) =
                IMarketModule(market.modules[i]).moduleBeforeSwap(sender, key, params, hookData);
            _disarm();
            if (delta.getSpecifiedDelta() != 0 || delta.getUnspecifiedDelta() != 0) revert UnsupportedDelta();
            if (fee.isOverride()) {
                uint24 clean = fee.removeOverrideFlag();
                if (!overrode || clean > best) {
                    best = clean;
                    overrode = true;
                }
            }
        }
    }

    function _forwardAfterSwap(
        Market storage market,
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta delta,
        bytes calldata hookData
    ) private {
        uint16 flag = uint16(Hooks.AFTER_SWAP_FLAG);
        for (uint256 i; i < market.count; ++i) {
            if ((market.flags[i] & flag) == 0) continue;
            _arm(market.modules[i], key.toId());
            IMarketModule(market.modules[i]).moduleAfterSwap(sender, key, params, delta, hookData);
            _disarm();
        }
    }
}
