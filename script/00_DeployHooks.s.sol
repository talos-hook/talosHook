// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {console2} from "forge-std/console2.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";
import {BaseScript} from "./base/BaseScript.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {CohortCapHook} from "../src/hooks/CohortCapHook.sol";
import {ConvictionLockHook} from "../src/hooks/ConvictionLockHook.sol";
import {StabilizerRebateHook} from "../src/hooks/StabilizerRebateHook.sol";
import {FloorGraduationHook} from "../src/hooks/FloorGraduationHook.sol";
import {RefillBudgetHook} from "../src/hooks/RefillBudgetHook.sol";
import {WaveScheduleHook} from "../src/hooks/WaveScheduleHook.sol";
import {SplitStreamHook} from "../src/hooks/SplitStreamHook.sol";
import {BandFeeHook} from "../src/hooks/BandFeeHook.sol";
import {MilestoneUnlockHook} from "../src/hooks/MilestoneUnlockHook.sol";
import {TwapGuardHook} from "../src/hooks/TwapGuardHook.sol";
import {SellDelayHook} from "../src/hooks/SellDelayHook.sol";
import {DecayFeeHook} from "../src/hooks/DecayFeeHook.sol";
import {ClipSizeHook} from "../src/hooks/ClipSizeHook.sol";
import {BuyerShareHook} from "../src/hooks/BuyerShareHook.sol";
import {CirculationHook} from "../src/hooks/CirculationHook.sol";
import {BuybackHook} from "../src/hooks/BuybackHook.sol";
import {CalmFeeHook} from "../src/hooks/CalmFeeHook.sol";
import {PioneerSeatHook} from "../src/hooks/PioneerSeatHook.sol";
import {DumpWeightHook} from "../src/hooks/DumpWeightHook.sol";
import {MatchChestHook} from "../src/hooks/MatchChestHook.sol";
import {BlockQuotaHook} from "../src/hooks/BlockQuotaHook.sol";
import {DrawdownFeeHook} from "../src/hooks/DrawdownFeeHook.sol";
import {TalosHook} from "../src/hooks/TalosHook.sol";

/// @notice Mine flag-correct addresses and deploy every Talos hook, including the hub.
contract DeployHooksScript is BaseScript {
    function run() public {
        bytes memory args = abi.encode(poolManager);
        _deployFirstWave(args);
        _deploySecondWave(args);
        _deployThirdWave(args);
        _deployFourthWave(args);
    }

    function _deployFirstWave(bytes memory args) internal {
        (address cohortAt, bytes32 cohortSalt) = _mine(HookFlags.cohortCap(), type(CohortCapHook).creationCode, args);
        (address convictionAt, bytes32 convictionSalt) =
            _mine(HookFlags.convictionLock(), type(ConvictionLockHook).creationCode, args);
        (address stabilizerAt, bytes32 stabilizerSalt) =
            _mine(HookFlags.stabilizerRebate(), type(StabilizerRebateHook).creationCode, args);
        (address floorAt, bytes32 floorSalt) =
            _mine(HookFlags.floorGraduation(), type(FloorGraduationHook).creationCode, args);
        (address refillAt, bytes32 refillSalt) =
            _mine(HookFlags.refillBudget(), type(RefillBudgetHook).creationCode, args);

        vm.startBroadcast();
        CohortCapHook cohort = new CohortCapHook{salt: cohortSalt}(poolManager);
        ConvictionLockHook conviction = new ConvictionLockHook{salt: convictionSalt}(poolManager);
        StabilizerRebateHook stabilizer = new StabilizerRebateHook{salt: stabilizerSalt}(poolManager);
        FloorGraduationHook floorHook = new FloorGraduationHook{salt: floorSalt}(poolManager);
        RefillBudgetHook refill = new RefillBudgetHook{salt: refillSalt}(poolManager);
        vm.stopBroadcast();

        require(address(cohort) == cohortAt, "CohortCapHook address mismatch");
        require(address(conviction) == convictionAt, "ConvictionLockHook address mismatch");
        require(address(stabilizer) == stabilizerAt, "StabilizerRebateHook address mismatch");
        require(address(floorHook) == floorAt, "FloorGraduationHook address mismatch");
        require(address(refill) == refillAt, "RefillBudgetHook address mismatch");

        console2.log("CohortCapHook", address(cohort));
        console2.log("ConvictionLockHook", address(conviction));
        console2.log("StabilizerRebateHook", address(stabilizer));
        console2.log("FloorGraduationHook", address(floorHook));
        console2.log("RefillBudgetHook", address(refill));
    }

    function _deploySecondWave(bytes memory args) internal {
        (address waveAt, bytes32 waveSalt) = _mine(HookFlags.waveSchedule(), type(WaveScheduleHook).creationCode, args);
        (address splitAt, bytes32 splitSalt) = _mine(HookFlags.splitStream(), type(SplitStreamHook).creationCode, args);
        (address bandAt, bytes32 bandSalt) = _mine(HookFlags.bandFee(), type(BandFeeHook).creationCode, args);
        (address milestoneAt, bytes32 milestoneSalt) =
            _mine(HookFlags.milestoneUnlock(), type(MilestoneUnlockHook).creationCode, args);
        (address twapAt, bytes32 twapSalt) = _mine(HookFlags.twapGuard(), type(TwapGuardHook).creationCode, args);
        (address hubAt, bytes32 hubSalt) = _mine(HookFlags.marketHub(), type(TalosHook).creationCode, args);

        vm.startBroadcast();
        WaveScheduleHook wave = new WaveScheduleHook{salt: waveSalt}(poolManager);
        SplitStreamHook split = new SplitStreamHook{salt: splitSalt}(poolManager);
        BandFeeHook band = new BandFeeHook{salt: bandSalt}(poolManager);
        MilestoneUnlockHook milestone = new MilestoneUnlockHook{salt: milestoneSalt}(poolManager);
        TwapGuardHook twap = new TwapGuardHook{salt: twapSalt}(poolManager);
        TalosHook hub = TalosHook(hubAt);
        if (hubAt.code.length == 0) {
            hub = new TalosHook{salt: hubSalt}(poolManager);
        }
        vm.stopBroadcast();

        require(address(wave) == waveAt, "WaveScheduleHook address mismatch");
        require(address(split) == splitAt, "SplitStreamHook address mismatch");
        require(address(band) == bandAt, "BandFeeHook address mismatch");
        require(address(milestone) == milestoneAt, "MilestoneUnlockHook address mismatch");
        require(address(twap) == twapAt, "TwapGuardHook address mismatch");
        require(address(hub) == hubAt, "TalosHook address mismatch");

        console2.log("WaveScheduleHook", address(wave));
        console2.log("SplitStreamHook", address(split));
        console2.log("BandFeeHook", address(band));
        console2.log("MilestoneUnlockHook", address(milestone));
        console2.log("TwapGuardHook", address(twap));
        console2.log("TalosHook", address(hub));
    }

    function _deployThirdWave(bytes memory args) internal {
        (address delayAt, bytes32 delaySalt) = _mine(HookFlags.sellDelay(), type(SellDelayHook).creationCode, args);
        (address decayAt, bytes32 decaySalt) = _mine(HookFlags.decayFee(), type(DecayFeeHook).creationCode, args);
        (address clipAt, bytes32 clipSalt) = _mine(HookFlags.clipSize(), type(ClipSizeHook).creationCode, args);
        (address shareAt, bytes32 shareSalt) = _mine(HookFlags.buyerShare(), type(BuyerShareHook).creationCode, args);
        (address leashAt, bytes32 leashSalt) =
            _mine(HookFlags.circulation(), type(CirculationHook).creationCode, args);

        vm.startBroadcast();
        SellDelayHook delay = new SellDelayHook{salt: delaySalt}(poolManager);
        DecayFeeHook decay = new DecayFeeHook{salt: decaySalt}(poolManager);
        ClipSizeHook clip = new ClipSizeHook{salt: clipSalt}(poolManager);
        BuyerShareHook share = new BuyerShareHook{salt: shareSalt}(poolManager);
        CirculationHook leash = new CirculationHook{salt: leashSalt}(poolManager);
        vm.stopBroadcast();

        require(address(delay) == delayAt, "SellDelayHook address mismatch");
        require(address(decay) == decayAt, "DecayFeeHook address mismatch");
        require(address(clip) == clipAt, "ClipSizeHook address mismatch");
        require(address(share) == shareAt, "BuyerShareHook address mismatch");
        require(address(leash) == leashAt, "CirculationHook address mismatch");

        console2.log("SellDelayHook", address(delay));
        console2.log("DecayFeeHook", address(decay));
        console2.log("ClipSizeHook", address(clip));
        console2.log("BuyerShareHook", address(share));
        console2.log("CirculationHook", address(leash));
    }

    function _deployFourthWave(bytes memory args) internal {
        _deployFourthWaveA(args);
        _deployFourthWaveB(args);
    }

    function _deployFourthWaveA(bytes memory args) internal {
        (address buybackAt, bytes32 buybackSalt) = _mine(HookFlags.buyback(), type(BuybackHook).creationCode, args);
        (address calmAt, bytes32 calmSalt) = _mine(HookFlags.calmFee(), type(CalmFeeHook).creationCode, args);
        (address pioneerAt, bytes32 pioneerSalt) =
            _mine(HookFlags.pioneerSeat(), type(PioneerSeatHook).creationCode, args);
        (address dumpAt, bytes32 dumpSalt) = _mine(HookFlags.dumpWeight(), type(DumpWeightHook).creationCode, args);

        vm.startBroadcast();
        BuybackHook buyback = new BuybackHook{salt: buybackSalt}(poolManager);
        CalmFeeHook calm = new CalmFeeHook{salt: calmSalt}(poolManager);
        PioneerSeatHook pioneer = new PioneerSeatHook{salt: pioneerSalt}(poolManager);
        DumpWeightHook dump = new DumpWeightHook{salt: dumpSalt}(poolManager);
        vm.stopBroadcast();

        require(address(buyback) == buybackAt, "BuybackHook address mismatch");
        require(address(calm) == calmAt, "CalmFeeHook address mismatch");
        require(address(pioneer) == pioneerAt, "PioneerSeatHook address mismatch");
        require(address(dump) == dumpAt, "DumpWeightHook address mismatch");

        console2.log("BuybackHook", address(buyback));
        console2.log("CalmFeeHook", address(calm));
        console2.log("PioneerSeatHook", address(pioneer));
        console2.log("DumpWeightHook", address(dump));
    }

    function _deployFourthWaveB(bytes memory args) internal {
        (address matchAt, bytes32 matchSalt) = _mine(HookFlags.matchChest(), type(MatchChestHook).creationCode, args);
        (address quotaAt, bytes32 quotaSalt) = _mine(HookFlags.blockQuota(), type(BlockQuotaHook).creationCode, args);
        (address drawAt, bytes32 drawSalt) = _mine(HookFlags.drawdownFee(), type(DrawdownFeeHook).creationCode, args);

        vm.startBroadcast();
        MatchChestHook matchChest = new MatchChestHook{salt: matchSalt}(poolManager);
        BlockQuotaHook quota = new BlockQuotaHook{salt: quotaSalt}(poolManager);
        DrawdownFeeHook draw = new DrawdownFeeHook{salt: drawSalt}(poolManager);
        vm.stopBroadcast();

        require(address(matchChest) == matchAt, "MatchChestHook address mismatch");
        require(address(quota) == quotaAt, "BlockQuotaHook address mismatch");
        require(address(draw) == drawAt, "DrawdownFeeHook address mismatch");

        console2.log("MatchChestHook", address(matchChest));
        console2.log("BlockQuotaHook", address(quota));
        console2.log("DrawdownFeeHook", address(draw));
    }

    function _mine(Hooks.Permissions memory permissions, bytes memory creation, bytes memory args)
        internal
        view
        returns (address, bytes32)
    {
        return HookMiner.find(CREATE2_FACTORY, HookFlags.toUint(permissions), creation, args);
    }
}
