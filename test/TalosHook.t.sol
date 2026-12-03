// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {CohortCapHook} from "../src/hooks/CohortCapHook.sol";
import {WaveScheduleHook} from "../src/hooks/WaveScheduleHook.sol";
import {SplitStreamHook} from "../src/hooks/SplitStreamHook.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {TalosHook} from "../src/hooks/TalosHook.sol";
import {TalosLaunch} from "../src/launch/TalosLaunch.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {LaunchFixture} from "./utils/LaunchFixture.sol";

contract TalosHookTest is LaunchFixture {
    TalosHook internal hub;
    CohortCapHook internal cohort;
    WaveScheduleHook internal wave;
    SplitStreamHook internal split;
    address internal treasury = makeAddr("treasury");

    function _market() internal {
        hub = TalosHook(_etchHook("hooks/TalosHook.sol:TalosHook", HookFlags.marketHub(), 0x71));
        cohort = CohortCapHook(_etchHook("hooks/CohortCapHook.sol:CohortCapHook", HookFlags.cohortCap(), 0x72));
        wave = WaveScheduleHook(_etchHook("hooks/WaveScheduleHook.sol:WaveScheduleHook", HookFlags.waveSchedule(), 0x73));
        split = SplitStreamHook(_etchHook("hooks/SplitStreamHook.sol:SplitStreamHook", HookFlags.splitStream(), 0x74));
        cohort.attachHub(address(hub));
        wave.attachHub(address(hub));
        split.attachHub(address(hub));

        PoolKey memory key = _key(IHooks(address(hub)), STATIC_FEE);
        cohort.createLaunch(
            key,
            CohortCapHook.CohortParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                startCap: 1000 ether,
                endCap: 1000 ether,
                window: 100,
                cooldown: 0
            })
        );
        wave.createLaunch(
            key,
            WaveScheduleHook.WaveParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                openBlocks: 4,
                closedBlocks: 4
            })
        );
        address[4] memory recipients;
        uint16[4] memory weights;
        recipients[0] = treasury;
        weights[0] = 10_000;
        split.createLaunch(
            key,
            SplitStreamHook.SplitParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                fee: 10_000,
                recipients: recipients,
                weights: weights
            })
        );

        address[] memory modules = new address[](3);
        modules[0] = address(wave);
        modules[1] = address(cohort);
        modules[2] = address(split);
        hub.createMarket(key, modules);
        _initPool(IHooks(address(hub)), STATIC_FEE);
        _addLiquidity();
    }

    function test_modulesRunTogetherOnOnePool() public {
        _market();
        _buy(0.5 ether, "");

        assertGt(cohort.bought(poolId, address(this)), 0);
        assertGt(currency1.balanceOf(treasury), 0);
        assertEq(hub.marketCount(poolId), 3);

        uint256 bought = cohort.bought(poolId, address(this));
        (uint64 start,,) = wave.waves(poolId);
        vm.roll(start + 4);
        vm.expectRevert();
        this.buy();
        assertEq(cohort.bought(poolId, address(this)), bought);
    }

    function test_moduleMustBeAttachedToThisHub() public {
        hub = TalosHook(_etchHook("hooks/TalosHook.sol:TalosHook", HookFlags.marketHub(), 0x81));
        cohort = CohortCapHook(_etchHook("hooks/CohortCapHook.sol:CohortCapHook", HookFlags.cohortCap(), 0x82));
        PoolKey memory key = _key(IHooks(address(hub)), STATIC_FEE);
        address[] memory modules = new address[](1);
        modules[0] = address(cohort);
        vm.expectRevert(TalosHook.NotAttached.selector);
        hub.createMarket(key, modules);
    }

    function test_moduleCannotRelayFeeOutsideACallback() public {
        _market();
        vm.prank(address(split));
        vm.expectRevert(TalosHook.NotModule.selector);
        hub.relayFee(poolKey, 5_000);
    }

    function test_moduleCannotPullOutsideAfterSwap() public {
        _market();
        vm.prank(address(split));
        vm.expectRevert(TalosHook.NotModule.selector);
        hub.pull(currency1, treasury, 1);
    }

    function test_oneCallOpensTheMarket() public {
        hub = TalosHook(_etchHook("hooks/TalosHook.sol:TalosHook", HookFlags.marketHub(), 0x91));
        wave = WaveScheduleHook(_etchHook("hooks/WaveScheduleHook.sol:WaveScheduleHook", HookFlags.waveSchedule(), 0x92));
        wave.attachHub(address(hub));

        PoolKey memory key = _key(IHooks(address(hub)), STATIC_FEE);
        address[] memory modules = new address[](1);
        modules[0] = address(wave);
        bytes[] memory calls = new bytes[](1);
        calls[0] = abi.encodeCall(
            WaveScheduleHook.createLaunch,
            (key, WaveScheduleHook.WaveParams({
                trustedRouter: address(router),
                launchToken: Currency.unwrap(currency1),
                openBlocks: 4,
                closedBlocks: 4
            }))
        );

        TalosLaunch launcher = new TalosLaunch();
        launcher.open(poolManager, hub, key, modules, calls, Constants.SQRT_PRICE_1_1);

        poolKey = key;
        poolId = key.toId();
        assertEq(hub.marketCount(poolId), 1);
        _addLiquidity();
        _buy(0.5 ether, "");
    }

    function buy() external {
        _buy(0.5 ether, "");
    }
}
