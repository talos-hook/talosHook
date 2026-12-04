// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {BaseHook} from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {ITalosHook} from "../interfaces/ITalosHook.sol";

/// @notice Shared registration and swap accounting for Talos launch hooks.
/// @dev A pool must be registered with `createLaunch` before `PoolManager.initialize`. The
/// initializer has to be the registering controller. Per-wallet rules trust only
/// `TraderRouter` (or another router the launchpad sets): that router writes the real
/// `msg.sender` into the first word of `hookData`. Any other swap caller is treated as
/// one trader, so a public router cannot be used to impersonate wallets.
abstract contract LaunchHook is BaseHook {
    /// @dev Uniswap LP fee denominator. 1_000_000 = 100%.
    uint256 internal constant FEE_DENOMINATOR = 1_000_000;

    bytes4 internal constant AFTER_INITIALIZE_SELECTOR = BaseHook.afterInitialize.selector;
    bytes4 internal constant BEFORE_ADD_LIQUIDITY_SELECTOR = BaseHook.beforeAddLiquidity.selector;
    bytes4 internal constant BEFORE_REMOVE_LIQUIDITY_SELECTOR = BaseHook.beforeRemoveLiquidity.selector;
    bytes4 internal constant BEFORE_SWAP_SELECTOR = BaseHook.beforeSwap.selector;
    bytes4 internal constant AFTER_SWAP_SELECTOR = BaseHook.afterSwap.selector;

    error NotController();
    error AlreadyRegistered();
    error NotRegistered();
    error LaunchTokenMismatch();
    error WrongHook();
    error ExactOutputUnsupported();
    error ZeroAddress();
    error InvalidConfig();
    error DeltaTooLarge();
    error NotHub();

    event LaunchRegistered(PoolId indexed id, address indexed controller, address indexed trustedRouter);

    struct LaunchConfig {
        address controller;
        address trustedRouter;
        bool launchIsCurrency0;
        bool initialized;
    }

    mapping(PoolId id => LaunchConfig config) public launches;

    /// @dev A salted deploy is created by this factory, so the factory is msg.sender.
    /// The wallet that sent the deployment transaction is the one that may call attachHub.
    address internal constant CREATE2_FACTORY = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    /// @notice Deployer may point this hook at one TalosHook. Zero keeps standalone behavior.
    address public hub;
    address public immutable deployer;

    constructor(IPoolManager manager) BaseHook(manager) {
        deployer = msg.sender == CREATE2_FACTORY ? tx.origin : msg.sender;
    }

    /// @notice One-time link so this hook can run as a module under a hub.
    function attachHub(address nextHub) external {
        if (msg.sender != deployer) revert NotController();
        if (nextHub == address(0) || hub != address(0)) revert InvalidConfig();
        hub = nextHub;
    }

    function _register(PoolKey calldata key, address trustedRouter)
        internal
        returns (PoolId id, LaunchConfig storage config)
    {
        if (!_attachedTo(key)) revert WrongHook();
        if (trustedRouter == address(0)) revert ZeroAddress();
        id = key.toId();
        config = launches[id];
        if (config.controller != address(0)) revert AlreadyRegistered();
        config.controller = msg.sender;
        config.trustedRouter = trustedRouter;
        emit LaunchRegistered(id, msg.sender, trustedRouter);
    }

    function _setLaunchToken(LaunchConfig storage config, PoolKey calldata key, address launchToken) internal {
        if (launchToken == address(0)) revert ZeroAddress();
        if (launchToken == Currency.unwrap(key.currency0)) {
            config.launchIsCurrency0 = true;
        } else if (launchToken == Currency.unwrap(key.currency1)) {
            config.launchIsCurrency0 = false;
        } else {
            revert LaunchTokenMismatch();
        }
    }

    function _checkFee(uint24 fee) internal pure {
        if (fee > FEE_DENOMINATOR) revert InvalidConfig();
    }

    function _beforeInitialize(address sender, PoolKey calldata key, uint160) internal virtual override returns (bytes4) {
        LaunchConfig storage config = launches[key.toId()];
        if (config.controller == address(0)) revert NotRegistered();
        if (sender != config.controller) revert NotController();
        config.initialized = true;
        _onInitialize(key);
        return BaseHook.beforeInitialize.selector;
    }

    /// @dev Optional work that runs once the controller initializes the pool.
    function _onInitialize(PoolKey calldata) internal virtual {}

    function _attachedTo(PoolKey calldata key) internal view returns (bool) {
        address hooks = address(key.hooks);
        return hooks == address(this) || (hub != address(0) && hooks == hub);
    }

    function _load(PoolKey calldata key) internal view returns (LaunchConfig storage config) {
        if (!_attachedTo(key)) revert WrongHook();
        config = launches[key.toId()];
        if (!config.initialized) revert NotRegistered();
    }

    function _onlyExactInput(SwapParams calldata params) internal pure {
        if (params.amountSpecified >= 0) revert ExactOutputUnsupported();
    }

    /// @dev Buying the launch token. Currency0 is bought by swapping currency1 for it, and the reverse for currency1.
    function _isBuy(bool launchIsCurrency0, bool zeroForOne) internal pure returns (bool) {
        return launchIsCurrency0 != zeroForOne;
    }

    /// @dev Trader identity. The trusted router packs `msg.sender` into word 0. Everyone else is their own trader.
    function _trader(LaunchConfig storage config, address sender, bytes calldata hookData) internal view returns (address trader) {
        if (sender == config.trustedRouter) {
            if (hookData.length < 32) revert ZeroAddress();
            trader = address(uint160(uint256(bytes32(hookData[:32]))));
            if (trader == address(0)) revert ZeroAddress();
            return trader;
        }
        return sender;
    }

    /// @dev Payload words sit after the router-pinned trader. Callers that are not the router start at byte 0.
    function _payloadWord(LaunchConfig storage config, address sender, bytes calldata hookData)
        internal
        view
        returns (uint256)
    {
        return _payloadWordAt(config, sender, hookData, 0);
    }

    function _payloadWordCount(LaunchConfig storage config, address sender, bytes calldata hookData)
        internal
        view
        returns (uint256)
    {
        uint256 offset = sender == config.trustedRouter ? 32 : 0;
        if (hookData.length <= offset) return 0;
        return (hookData.length - offset) / 32;
    }

    function _payloadWordAt(LaunchConfig storage config, address sender, bytes calldata hookData, uint256 index)
        internal
        view
        returns (uint256 word)
    {
        uint256 start = (sender == config.trustedRouter ? 32 : 0) + index * 32;
        if (hookData.length < start + 32) return 0;
        word = uint256(bytes32(hookData[start:start + 32]));
    }

    function _output(PoolKey calldata key, bool zeroForOne) internal pure returns (Currency) {
        return zeroForOne ? key.currency1 : key.currency0;
    }

    function _amountOut(BalanceDelta delta, bool zeroForOne) internal pure returns (uint256) {
        int128 raw = zeroForOne ? delta.amount1() : delta.amount0();
        if (raw <= 0) return 0;
        return uint256(uint128(raw));
    }

    function _amountIn(BalanceDelta delta, bool zeroForOne) internal pure returns (uint256) {
        int128 raw = zeroForOne ? delta.amount0() : delta.amount1();
        if (raw >= 0) return 0;
        return uint256(uint128(-raw));
    }

    function _paid(BalanceDelta delta, bool currencyIs0) internal pure returns (uint256) {
        int128 raw = currencyIs0 ? delta.amount0() : delta.amount1();
        if (raw >= 0) return 0;
        return uint256(uint128(-raw));
    }

    function _received(BalanceDelta delta, bool currencyIs0) internal pure returns (uint256) {
        int128 raw = currencyIs0 ? delta.amount0() : delta.amount1();
        if (raw <= 0) return 0;
        return uint256(uint128(raw));
    }

    /// @dev Pull `amount` of `currency` out of the pool for `to`.
    /// The caller must return the same amount as a positive afterSwap delta so the hook's debt nets to zero.
    function _take(Currency currency, address to, uint256 amount) internal {
        if (amount == 0) return;
        if (hub != address(0) && msg.sender == hub) {
            ITalosHook(hub).pull(currency, to, amount);
        } else {
            poolManager.take(currency, to, amount);
        }
    }

    /// @dev Dynamic LP fee updates must be sent by the hook address stored on the pool.
    function _relayFee(PoolKey calldata key, uint24 fee) internal {
        if (hub != address(0) && msg.sender == hub) {
            ITalosHook(hub).relayFee(key, fee);
        } else {
            poolManager.updateDynamicLPFee(key, fee);
        }
    }

    function moduleBeforeInitialize(address sender, PoolKey calldata key, uint160 sqrtPriceX96) external returns (bytes4) {
        if (msg.sender != hub) revert NotHub();
        return _beforeInitialize(sender, key, sqrtPriceX96);
    }

    function moduleAfterInitialize(address sender, PoolKey calldata key, uint160 sqrtPriceX96, int24 tick)
        external
        returns (bytes4)
    {
        if (msg.sender != hub) revert NotHub();
        return _afterInitialize(sender, key, sqrtPriceX96, tick);
    }

    function moduleBeforeAddLiquidity(
        address sender,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        bytes calldata hookData
    ) external returns (bytes4) {
        if (msg.sender != hub) revert NotHub();
        return _beforeAddLiquidity(sender, key, params, hookData);
    }

    function moduleBeforeRemoveLiquidity(
        address sender,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        bytes calldata hookData
    ) external returns (bytes4) {
        if (msg.sender != hub) revert NotHub();
        return _beforeRemoveLiquidity(sender, key, params, hookData);
    }

    function moduleBeforeSwap(address sender, PoolKey calldata key, SwapParams calldata params, bytes calldata hookData)
        external
        returns (BeforeSwapDelta, uint24)
    {
        if (msg.sender != hub) revert NotHub();
        (, BeforeSwapDelta delta, uint24 fee) = _beforeSwap(sender, key, params, hookData);
        return (delta, fee);
    }

    function moduleAfterSwap(
        address sender,
        PoolKey calldata key,
        SwapParams calldata params,
        BalanceDelta delta,
        bytes calldata hookData
    ) external returns (int128 unspecifiedDelta) {
        if (msg.sender != hub) revert NotHub();
        (, unspecifiedDelta) = _afterSwap(sender, key, params, delta, hookData);
    }

    function _asHookDelta(uint256 amount) internal pure returns (int128) {
        if (amount > uint256(uint128(type(int128).max))) revert DeltaTooLarge();
        return int128(uint128(amount));
    }
}
