// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {TalosHook} from "../hooks/TalosHook.sol";

/// @title TalosLaunch
/// @notice Opens a stacked pool in one transaction.
/// @dev The module deployer still calls `attachHub` once, when the module is deployed.
/// This contract then becomes the launch controller: it calls `createLaunch` on each
/// module, `createMarket` on the hub, and `initialize` on the PoolManager.
/// After that there is no owner and nothing left to configure.
contract TalosLaunch {
    error InvalidLength();
    error WrongHook();
    error CallFailed();

    /// @param launchCalls ABI-encoded `createLaunch` calls, one per module, in the same order.
    /// The pool key inside those calls must use `hub` as its hook.
    function open(
        IPoolManager manager,
        TalosHook hub,
        PoolKey calldata key,
        address[] calldata modules,
        bytes[] calldata launchCalls,
        uint160 sqrtPriceX96
    ) external returns (PoolId id) {
        if (modules.length == 0 || modules.length != launchCalls.length) revert InvalidLength();
        if (address(key.hooks) != address(hub)) revert WrongHook();

        for (uint256 i; i < modules.length; ++i) {
            (bool ok, bytes memory err) = modules[i].call(launchCalls[i]);
            if (!ok) _bubble(err);
        }

        id = hub.createMarket(key, modules);
        manager.initialize(key, sqrtPriceX96);
    }

    function _bubble(bytes memory err) private pure {
        if (err.length == 0) revert CallFailed();
        assembly ("memory-safe") {
            revert(add(err, 32), mload(err))
        }
    }
}
