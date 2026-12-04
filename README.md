# Talos

Talos is a Foundry library of Uniswap v4 hooks for EVM launchpads. The hub contract is `TalosHook`. The site is [taloshook.xyz](https://taloshook.xyz). Each module is a singleton: deploy it once, then register a pool before that pool is initialized.

A Uniswap pool stores one hook address. `TalosHook` is that address. It forwards each callback to an ordered list of modules, so current and later hooks share one pool. Any module can still be the only hook on its own pool.

These are original launch mechanics, not the stock v4 examples (limit orders, TWAMM, oracles, or the generic dynamic-fee hook). They are unaudited. Do not point real funds at them until a launchpad has reviewed and tested the exact parameters it ships.

Swaps are exact-input ERC-20 only. Use WETH rather than native ETH. Tokens must not charge a transfer fee.

## The hub

`TalosHook` is the pool's hook. Modules implement the same callback surface and run in registration order. One revert rolls the trade back.

1. The deployer of each module calls `attachHub` once.
2. The launch controller calls `createLaunch` on each module with a pool key whose `hooks` field is the hub.
3. The same controller calls `hub.createMarket(key, modules)` with one to eight module addresses, in the order they should run.
4. That controller calls `PoolManager.initialize`.

Do `createLaunch`, `createMarket`, and `initialize` in one transaction. Registration is first-come for a given pool key.

During a swap the hub calls only the callbacks a module opted into. If several modules override the LP fee, the highest override is the one that lands. Modules that need tokens call `hub.pull` for the swap's output currency, and the hub returns the sum as its `afterSwap` delta. A pull of the input currency reverts, because that amount would not match the delta. A non-zero `BeforeSwapDelta` reverts: the hub does not take custom-curve deltas.

A later hook joins a new pool the same way. Extend `LaunchHook`, or implement `IMarketModule` and pull tokens through the hub. Deploy the new module at its own flag address. A new pool keeps this hub on `key.hooks`. A pool that already exists keeps the module list it launched with.

## The hooks

| Hook | What it changes |
| --- | --- |
| `CohortCapHook` | Each wallet's cumulative launch-token buys must stay under a cap that widens every block, then disappears. A cooldown can separate buys. Sells are unrestricted. |
| `ConvictionLockHook` | A buy can escrow the launch token in the hook. The longer the lock, the lower the creator fee. A buy with no lock pays the full fee and receives tokens immediately. |
| `StabilizerRebateHook` | A second swap in the same direction, inside a block window, pays a surcharge into a pot. The next opposite swap accrues a rebate from that pot, which the trader claims. |
| `FloorGraduationHook` | Sells cannot move `sqrtPriceX96` through a launch limit until quote buy-volume graduates the pool. The LP fee then drops, outside liquidity is allowed, and the sponsor can reclaim the seed position. An empty sponsor is the controller. If the launch token is currency1, the limit is a ceiling. If it is currency0, the limit is a floor. |
| `RefillBudgetHook` | Each wallet has a quote-token buy budget that refills every block. Buys pay a fee. The first buy can share part of that fee with a referrer. |
| `WaveScheduleHook` | Buys are accepted only during a repeating open window. Sells stay open through the closed blocks. |
| `SplitStreamHook` | Buys pay a fee on the launch token. The fee is split across up to four recipients by weight. Sells are not charged. |
| `BandFeeHook` | The LP fee is `baseFee` at the opening price and rises toward `maxFee` as `sqrtPriceX96` walks away from that anchor. The pool must use the dynamic fee flag. |
| `MilestoneUnlockHook` | Quote buy-volume opens the market in steps. Sells are blocked until the first milestone, then the fee falls twice. The pool must use the dynamic fee flag. |
| `TwapGuardHook` | A swap reverts if the ending price leaves a band around a slow anchor. Trades in one window share that anchor. When `stride` blocks elapse, the anchor becomes the last price that stayed inside the old band, and the next window can take one more step. |
| `SellDelayHook` | A wallet that buys cannot sell until a delay after its latest buy. A later buy pushes that unlock later. A wallet that has never bought here can still sell. Tokens are not escrowed. |
| `DecayFeeHook` | The buy fee starts high and falls in a straight line to a floor over a span of blocks. Sells pay the floor. The pool must use the dynamic fee flag. |
| `ClipSizeHook` | One swap cannot spend more than a clip. Buys are capped in the quote token, sells in the launch token. The next swap can trade again. This is not a running total. |
| `BuyerShareHook` | Sells pay a quote-token fee into a pot. Buyers claim it in proportion to the quote they spent. Claiming burns those points. |
| `CirculationHook` | Launch tokens bought cannot exceed launch tokens sold, times a multiplier, plus a seed. Sells always count. The leash is the whole market. |
| `BuybackHook` | Any caller can spend quote tokens to buy the launch token and send it to a sink. The pool is the price. There is no oracle and no protocol fee. Other modules still apply. |
| `CalmFeeHook` | The fee is hottest right after a buy and cools while no one buys. A buy reheats it. The pool must use the dynamic fee flag. |
| `PioneerSeatHook` | The first `seats` buyers keep a lower fee. Later wallets pay the public fee. A seat is taken only after the buy succeeds. |
| `DumpWeightHook` | A sell's fee rises with the share of that wallet's remaining buys it is selling. A full exit pays `maxFee`. A wallet that never bought here pays `minFee`. |
| `MatchChestHook` | Sponsors deposit launch tokens. Each buy is matched from that chest until it is empty. The match is the hook's own tokens, not a pool debit. |
| `BlockQuotaHook` | The whole market shares one quote-token buy budget per block. The next block starts full. Sells do not spend it. |
| `DrawdownFeeHook` | Sells near the last buy's price pay a calm fee. After the launch token falls past a band, sells pay a stress fee until a buy moves the anchor. |

## Wire a launch

Standalone, the pool key's `hooks` field is the module itself. Through the hub, it is `TalosHook`, and each module is attached first.

1. Deploy `TraderRouter` against the v4 `PoolManager`.
2. Mine and deploy the hub and the modules so each address carries the permission flags from `HookFlags`. `script/00_DeployHooks.s.sol` does this.
3. For a stacked market, call `attachHub` on each module, then `createLaunch`, then `hub.createMarket`, then `initialize`. For a single module, call `createLaunch` with that module as `key.hooks`, then `initialize`.
4. Add liquidity. For `FloorGraduationHook`, call `seed` instead. The controller approves the hook for both tokens, and outside liquidity is rejected until graduation.
5. Send traders through `TraderRouter.swapExactInput`. The router writes `msg.sender` into the first 32 bytes of `hookData`. The hook ignores a trader address supplied by any other caller, so a public router cannot be used to spend someone else's cap or budget.

`TraderRouter` extra data, packed after the trader word:

- Conviction lock: `abi.encode(uint256 lockBlocks)`. `0` means no lock.
- Referral: `abi.encode(address referrer)`.
- The other hooks ignore it.

Fees use Uniswap's pip, where `1_000_000` is 100% and `3_000` is 0.30%. `FloorGraduationHook`, `BandFeeHook`, `MilestoneUnlockHook`, `DecayFeeHook`, `CalmFeeHook`, `PioneerSeatHook`, `DumpWeightHook`, and `DrawdownFeeHook` pools must be created with `LPFeeLibrary.DYNAMIC_FEE_FLAG`. `CirculationHook` counts a multiplier in basis points, where `10_000` is 1x. Talos takes no protocol fee. A live pool has no setter and no upgrade path. Nothing in this repository is a mainnet deployment.

## Develop

```shell
forge test
```

`forge script script/00_DeployHooks.s.sol` mines the flag addresses and deploys the hooks. On a local Anvil node the script also deploys the v4 stack. On a public network it uses the canonical PoolManager.

The project site lives in `web/`. The home page walks the hub and the hooks with live examples. `/app/` is a browser simulator for every hook. `/docs/` explains the project and each hook in plain English. Nothing on the site is a deployed mainnet address.

```shell
python3 -m http.server 4173 --directory web
```

## Assumptions a launchpad has to keep

- The pool points at one hook. That hook is either a single module or `TalosHook`.
- Module order is the order passed to `createMarket`. There is no per-swap reordering.
- Wallet limits apply to the address the trusted router pins. Contract wallets are supported. `tx.origin` is not used.
- Locked tokens, rebates, and buyer-share fees sit on the module even under the hub, because the pull pays that contract. `claim` and `claimRebate` work standalone and under the hub.
- Seed liquidity is owned by `FloorGraduationHook` until the controller reclaims it after graduation.
- Modules must pull swap fees through `LaunchHook._take` (or `ITalosHook.pull`) so the debt stays on the hub.
- Nothing here is a guarantee that a similar idea has never been deployed. Treat the contracts as a starting implementation and audit them before a launch.
