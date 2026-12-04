#!/usr/bin/env python3
"""Write the plain-English docs pages into web/docs."""

import html as html_lib
from pathlib import Path

SITE_DESCRIPTION = (
    "TalosHook is one Uniswap v4 hook that runs up to eight launch rules on a single pool. "
    "No protocol fee, no owner, and no key that can change a live pool."
)
OG_IMAGE = "https://taloshook.xyz/assets/plates/hero.jpg"

ROOT = Path(__file__).resolve().parent / "docs"

PAGES = [
    {
        "group": "Getting started",
        "slug": "",
        "nav": "What is Talos",
        "kicker": "01 · Getting started",
        "title": "What is Talos",
        "dek": "Twenty-two launch rules. One hook address on the pool.",
        "body": """
<p class="lead"><b>Talos</b> is a set of Uniswap v4 hooks for token launches. The hub contract is <b>TalosHook</b>. The site is <a href="https://taloshook.xyz">taloshook.xyz</a>.</p>
<div class="stats">
  <div class="stat"><strong>22</strong><span>Launch hooks</span></div>
  <div class="stat"><strong>1</strong><span>Hook address on the pool</span></div>
  <div class="stat"><strong>8</strong><span>Hooks in one stack</span></div>
  <div class="stat"><strong>99901</strong><span>Elysium, first launch</span></div>
</div>
<h2>What each hook is for</h2>
<div class="cards">
  <article><h3>Caps</h3><p>Cohort cap limits a wallet. Clip size limits one swap. Block quota limits the whole market for one block. Refill budget refills a wallet's buy allowance over time. Circulation stops buys from running too far ahead of sells.</p></article>
  <article><h3>Fees</h3><p>Split stream divides a buy fee. Conviction lock discounts a fee if the buyer waits. Buyer share pays sellers' fees to buyers. Decay, band, calm, pioneer seats, dump weight, drawdown, milestones, and floor each set the pool fee from one signal. Only the highest override is charged.</p></article>
  <article><h3>Clocks and price</h3><p>Wave opens and closes buys. Sell delay refuses a sell from a wallet that just bought, and leaves the tokens in the wallet. Stabilizer charges a second same-way trade. Floor blocks a sell through a price line until volume graduates. Twap guard reverts a swap whose end price leaves a slow anchor. It does not shrink the trade.</p></article>
  <article><h3>Money in and out</h3><p>Match chest adds bonus launch tokens on a buy, from a balance you deposited. Buyback spends quote tokens in one call and sends the launch tokens to a sink. Neither one skips the other hooks on the pool.</p></article>
</div>
<p>A short map of which rules belong together, and which ones fight, is on <a href="/docs/choosing/">Choosing hooks</a>.</p>
<h2>One pool, one hook</h2>
<p>Uniswap stores a single hook on a pool. If you want more than one rule, you do not get more hook slots. You put TalosHook in that slot. The hub calls your hooks in the order you listed, on every trade.</p>
<div class="call"><strong>A picture of one buy</strong><p>Someone buys the launch token. The hub asks the wave hook whether the market is open. It asks the band hook what the fee should be. Then the cohort hook counts the tokens toward that wallet's cap, and the split hook sends the fee to the wallets you named. If any of them says no, the buy never happens.</p></div>
""",
    },
    {
        "group": "Getting started",
        "slug": "why",
        "nav": "Why a hub",
        "kicker": "01 · Getting started",
        "title": "Why a hub",
        "dek": "A pool has one hook slot. A launch usually wants more than one rule.",
        "body": """
<p class="lead"><b>The hub</b> exists because a launchpad should not have to merge five ideas into one giant contract every time the rules change.</p>
<h2>The problem</h2>
<p>A fair launch might want a buy cap, a fee that falls after volume, and a clock that still lets people sell. Those are three different jobs. Uniswap will only call one contract. Without a hub, you either pick one rule or you rewrite a custom hook that hard-codes all three.</p>
<h2>What the hub changes</h2>
<p>Each rule stays in its own contract. You deploy it once. You can use it alone on a pool, or you can attach it to the hub and list it with others. A new rule you write later uses the same door. The pool address does not have to change hooks.</p>
<div class="call"><strong>What the hub will not do</strong><p>It will not let a hook invent its own curve. If a module tries to return a custom before-swap delta, the hub reverts that trade. It also will not silently skip a failing module. One revert rolls the whole swap back.</p></div>
""",
    },
    {
        "group": "Getting started",
        "slug": "quick-start",
        "nav": "Quick start",
        "kicker": "01 · Getting started",
        "title": "Quick start",
        "dek": "Deploy, attach, register, then initialize. Do the last three in one transaction.",
        "body": """
<p class="lead"><b>Five steps</b> stand between you and a pool. The last three should happen together, so nobody else can register your pool key first.</p>
<ol>
  <li>On Elysium mainnet the hub, the modules, TraderRouter, and TalosLaunch are already deployed. The addresses are on the <a href="/docs/networks/">Networks</a> page. On any other chain, deploy them. Each hook address has to carry the permission flags for that contract. <code>script/00_DeployHooks.s.sol</code> mines those addresses.</li>
  <li>Deploy TraderRouter against the same PoolManager. Traders should swap through it. It writes the real wallet into the swap data, so a cap or a budget sticks to the right person.</li>
  <li>On each hook, the deployer calls <code>attachHub</code> once, with the hub's address.</li>
  <li>The launch controller calls <code>createLaunch</code> on each hook. The pool key's hook field is the hub, not the individual hook. Then the same wallet calls <code>hub.createMarket</code> with the hooks in the order they should run.</li>
  <li>That same wallet calls <code>initialize</code> on the PoolManager, then adds liquidity.</li>
</ol>
<h2>Using one hook by itself</h2>
<p>Skip the hub. Put that hook in the pool key, call <code>createLaunch</code>, then initialize. You do not call <code>attachHub</code>.</p>
<p>Once each module has called <code>attachHub</code>, <a href="/docs/integrate/"><code>TalosLaunch.open</code></a> runs create, register, and initialize in one transaction.</p>
<div class="call"><strong>Who has to be the same wallet</strong><p>The account that calls <code>createLaunch</code> has to be the account that initializes the pool. For a stacked market, that same account calls <code>createMarket</code>. <code>TalosLaunch</code> is that account for the pools it opens. Registration is first-come for a given pool key. The full call order, hook data layout, and gas notes are in the <a href="/docs/developers/">developer guide</a>.</p></div>
""",
    },
    {
        "group": "Getting started",
        "slug": "networks",
        "nav": "Networks",
        "kicker": "01 · Getting started",
        "title": "Networks",
        "dek": "The hooks fit any EVM chain with Uniswap v4. The first launch is Elysium.",
        "body": """
<p class="lead"><b>Elysium mainnet comes first.</b> Chain ID 99901. Gas is HYPE. It is the Kinetiq network that settles to HyperEVM, not the older chain that used IDs 1338 and 1339.</p>
<p>The hook contracts are plain Solidity. The same code runs on any EVM chain that has a Uniswap v4 PoolManager. Ethereum, Base, Arbitrum, Optimism, Unichain, BNB Chain, and Polygon are compatible homes. Elysium is simply where this project launches.</p>
<p>Elysium mainnet is the deployment. Chain ID 99901. Gas is HYPE. The explorer is <a href="https://elysium.kinetiq.xyz">elysium.kinetiq.xyz</a>. Elysium testnet (99801) has no Talos deployment, and neither does any other chain. The constructor argument on every hook and on TraderRouter is the Uniswap v4 PoolManager, <code>0xE2e105d3F7209A9DA11f83cCf3E7398a753823F1</code>.</p>
<ul>
  <li><a href="https://elysium.kinetiq.xyz/address/0x146Ff64157eDF0a766fBE6BEea97119332dFBAC4">TalosHook</a> <code>0x146Ff64157eDF0a766fBE6BEea97119332dFBAC4</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xc1f1b567Feb8d1476E196D82dE26A11d3ab4B0b1">TraderRouter</a> <code>0xc1f1b567Feb8d1476E196D82dE26A11d3ab4B0b1</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x76EAaD27d5b262cf2Efe15E6975dE38624d7bD65">TalosLaunch</a> <code>0x76EAaD27d5b262cf2Efe15E6975dE38624d7bD65</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x5d9626AcC119C40fde6174F25674BBb3C402A040">Cohort cap</a> <code>0x5d9626AcC119C40fde6174F25674BBb3C402A040</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xc8317E92EEbdf86485b4D49b9e9ECa3a807bE044">Conviction lock</a> <code>0xc8317E92EEbdf86485b4D49b9e9ECa3a807bE044</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xFc1B94014A8124380426f58B02355d928db42044">Stabilizer rebate</a> <code>0xFc1B94014A8124380426f58B02355d928db42044</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x16bBC2c59A1E0970ef3038248d6Db1bC38A17ac0">Floor graduation</a> <code>0x16bBC2c59A1E0970ef3038248d6Db1bC38A17ac0</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x6Acc177973c41ac2aF14EDaBFd98E6b69210e044">Refill budget</a> <code>0x6Acc177973c41ac2aF14EDaBFd98E6b69210e044</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x871401FE887c1D6aB46E0db19109c2C4344Aa080">Wave schedule</a> <code>0x871401FE887c1D6aB46E0db19109c2C4344Aa080</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x3624C6b9d96f7a78D94b5276FfdA8e0d7145A044">Split stream</a> <code>0x3624C6b9d96f7a78D94b5276FfdA8e0d7145A044</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x1c30dC8dB42cc4dae9776D0C9fa30a767f7cF080">Band fee</a> <code>0x1c30dC8dB42cc4dae9776D0C9fa30a767f7cF080</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xddf078B182eF4a31e97d410c63bD4261F16730c0">Milestone unlock</a> <code>0xddf078B182eF4a31e97d410c63bD4261F16730c0</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x4054982cEE0f5f87a48df6eD775C6f391f4Ff040">Twap guard</a> <code>0x4054982cEE0f5f87a48df6eD775C6f391f4Ff040</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x7f1e820E29bf2B38c67826d8DA0af1329C90e0C0">Sell delay</a> <code>0x7f1e820E29bf2B38c67826d8DA0af1329C90e0C0</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x210510F2cDdc92E090a622ba61d4b3672e5E3080">Decay fee</a> <code>0x210510F2cDdc92E090a622ba61d4b3672e5E3080</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xD875Ff7277bA1bCA34AAA2F11bb85CEBD6926080">Clip size</a> <code>0xD875Ff7277bA1bCA34AAA2F11bb85CEBD6926080</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xa5943A8cceBAD85BeD7195ea310BB4B489812044">Buyer share</a> <code>0xa5943A8cceBAD85BeD7195ea310BB4B489812044</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x44504f585AFF4d1950BB98f5ec26bb592D26e040">Circulation leash</a> <code>0x44504f585AFF4d1950BB98f5ec26bb592D26e040</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xA8B715847F659e7Ae12d09Ac015040B4ab3f2000">Buyback</a> <code>0xA8B715847F659e7Ae12d09Ac015040B4ab3f2000</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x65582904259a3CAfcb81Ab23ff4b03d960C2b0C0">Calm fee</a> <code>0x65582904259a3CAfcb81Ab23ff4b03d960C2b0C0</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xEC2C2dcf90521697F5A5e594a043ADB0faABe0C0">Pioneer seats</a> <code>0xEC2C2dcf90521697F5A5e594a043ADB0faABe0C0</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xe90E1Fd983e36743A93D490d5B5f546a7512a0C0">Dump weight</a> <code>0xe90E1Fd983e36743A93D490d5B5f546a7512a0C0</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x8dAf5d03B2F6e02217dC4E25a0DD5cd9e412A040">Match chest</a> <code>0x8dAf5d03B2F6e02217dC4E25a0DD5cd9e412A040</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0x081B3451f31EF74e0a37D23E3a53a6F28E7920c0">Block quota</a> <code>0x081B3451f31EF74e0a37D23E3a53a6F28E7920c0</code></li>
  <li><a href="https://elysium.kinetiq.xyz/address/0xfA8498b71d570025118Bde82A2cD993A145570c0">Drawdown fee</a> <code>0xfA8498b71d570025118Bde82A2cD993A145570c0</code></li>
</ul>
<p>Each module is already attached to that hub. A stacked pool names TalosHook in the pool key and lists the modules in <code>TalosLaunch.open</code>. Traders swap through TraderRouter. The <a href="/app/?tab=live">live tab</a> reads a pool, sends that swap, and can open a new pool.</p>
<div class="call"><strong>An earlier address is not this deployment</strong><p>A hook address is not interchangeable. The low bits are permission flags. A previous mining of these contracts is not the set above. Do not point a pool at an address from this list unless it is the one you mean.</p></div>
""",
    },
    {
        "group": "The hooks",
        "slug": "cohort-cap",
        "nav": "Cohort cap",
        "kicker": "02 · The hooks",
        "title": "Cohort cap",
        "dek": "Each wallet's buys stay under a cap that grows every block, then disappears.",
        "body": """
<p class="lead"><b>Cohort cap</b> stops one wallet from buying the whole launch in the first blocks, without banning sells.</p>
<h2>What a trader sees</h2>
<p>On a buy, the hook adds the launch tokens they received to a running total for that wallet. If the total would pass the cap that is in force this block, the buy reverts. A sell does not add to the total and does not get blocked.</p>
<div class="call"><strong>Example</strong><p>The cap starts at 1 token and ends at 5 tokens over 100 blocks. In block 0 a wallet can buy until it has received 1 token from this pool. Selling does not lower that count. Halfway through the window the cap is 3. After the window the cap is gone and the wallet can buy freely. A second buy inside a cooldown, if you set one, reverts even when the cap still has room.</p></div>
<h2>What you set</h2>
<ul>
  <li>The starting cap and the ending cap, in launch tokens.</li>
  <li>How many blocks the cap takes to grow from the start to the end.</li>
  <li>How many blocks a wallet must wait between buys. Zero means no wait.</li>
  <li>The launch token, and the router you trust to name the real trader.</li>
</ul>
<h2>Good to know</h2>
<p>The cap measures tokens received, not quote spent. A wallet cannot dodge it by waiting for a cheaper price. Two wallets have two totals. The router pins the wallet. A public router that is not the trusted one is treated as a single trader, so do not point this at the stock v4 router.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "conviction-lock",
        "nav": "Conviction lock",
        "kicker": "02 · The hooks",
        "title": "Conviction lock",
        "dek": "Lock the tokens you bought and the creator fee gets smaller.",
        "body": """
<p class="lead"><b>Conviction lock</b> lets a buyer choose a wait. A longer wait means a smaller fee. No wait means the full fee, and the tokens show up immediately.</p>
<h2>What a trader sees</h2>
<p>On a buy, the swap can carry a lock length in blocks. The fee is a straight line from the maximum, at zero blocks, down to the minimum, at the longest lock you allowed. The fee goes to the creator. If the buyer locked, the rest of the launch tokens sit in the hook until that buyer claims them. A sell is never locked and pays no fee here.</p>
<div class="call"><strong>Example</strong><p>Max fee 1%, min fee 0.10%, longest lock 100 blocks. A buy with no lock pays 1% and the buyer keeps the tokens. A buy locked for 50 blocks pays 0.55%, and the buyer claims the rest after 50 blocks. A lock of 101 blocks reverts.</p></div>
<h2>What you set</h2>
<ul>
  <li>The creator who receives the fee.</li>
  <li>The highest fee, the lowest fee, and the longest lock, in blocks.</li>
</ul>
<h2>Good to know</h2>
<p>The locked tokens sit on this contract, including when the pool's hook is the hub. The buyer claims them here after the lock. A public router that is not the trusted one is treated as a single trader.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "stabilizer",
        "nav": "Stabilizer rebate",
        "kicker": "02 · The hooks",
        "title": "Stabilizer rebate",
        "dek": "A repeated direction pays into a pot. The opposite trade can claim it back.",
        "body": """
<p class="lead"><b>The stabilizer</b> notices when trades keep pushing the same way. The second push, inside a short window, pays extra. A trade the other way can take from that pot.</p>
<h2>What a trader sees</h2>
<p>The first trade in a direction, or the first trade after the window has gone quiet, pays nothing extra. Another trade the same way before the window closes pays a surcharge on the tokens it receives. That surcharge sits in a pot for that direction. A trade the other way accrues a rebate in the token it is spending, up to the rebate rate on that input, and never more than the pot. The trader claims the rebate in a separate call. The claim pays the token that was spent, not an extra bag of the output.</p>
<div class="call"><strong>Example</strong><p>The window is 5 blocks and the surcharge is 10%. Two sells close together: the first is free, the second pays 10% of its output into the pot. A buy inside that window can then accrue a rebate from the pot, up to the rebate rate you set and never more than the pot.</p></div>
<h2>What you set</h2>
<ul>
  <li>The surcharge rate and the rebate rate.</li>
  <li>How many blocks count as "still the same burst."</li>
</ul>
<h2>Good to know</h2>
<p>The rebate is not paid inside the swap. It is written to the trader and claimed later. The tokens sit on this contract, including when the pool's hook is the hub.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "floor",
        "nav": "Floor graduation",
        "kicker": "02 · The hooks",
        "title": "Floor graduation",
        "dek": "Sells cannot cross a price line until people have bought enough.",
        "body": """
<p class="lead"><b>Floor graduation</b> holds a launch on one side of a price line. Buying with the quote token fills a meter. When the meter hits your target, the line lifts.</p>
<h2>What a trader sees</h2>
<p>While the launch is open, a sell that would move the pool's price through the line reverts. Buys are allowed, and each buy adds the quote token it spent to the meter. The pool fee is the higher launch fee. When the meter reaches the target, the line goes away, the fee drops to the mature fee, and other people can add or remove liquidity. Before that, only the hook's own seed position can provide liquidity.</p>
<div class="call"><strong>Which way is "through the line"</strong><p>If the launch token is currency1, sells push the price up, so the line is a ceiling. If the launch token is currency0, sells push the price down, so the line is a floor. You set the line as the pool's sqrt price.</p></div>
<h2>What you set</h2>
<ul>
  <li>The launch fee, the mature fee, and the quote volume that graduates the pool.</li>
  <li>The price line.</li>
  <li>A seed position. The sponsor funds it and can take it back after graduation. Leave the sponsor empty and it is the controller. When TalosLaunch opens the pool, name a wallet, because that launcher cannot call seed after it returns.</li>
</ul>
<p>This pool has to be created with a dynamic fee. The hook sets the fee itself.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "refill",
        "nav": "Refill budget",
        "kicker": "02 · The hooks",
        "title": "Refill budget",
        "dek": "Each wallet has a buy budget that fills back up every block.",
        "body": """
<p class="lead"><b>Refill budget</b> limits how much quote token a wallet can spend on buys, then gives that budget back over time.</p>
<h2>What a trader sees</h2>
<p>A buy spends the quote token it paid against the wallet's remaining budget. If the buy is larger than the budget, it reverts. The budget starts at the capacity you set. After a buy, it refills by a fixed amount every block, and it never refills past the capacity. Sells do not spend the budget.</p>
<p>Buys also pay a fee in the launch token. On a wallet's first buy, part of that fee can go to a referrer carried in the swap. A number small enough to be a lock length is not treated as an address. Later buys send the whole fee to the treasury.</p>
<div class="call"><strong>Example</strong><p>Capacity is 1 token of quote, and the refill is a little every block. A wallet can buy until it has spent 1. The next buy reverts until the refill has caught up. The first of those buys can share the fee with the address that referred them.</p></div>
<h2>What you set</h2>
<ul>
  <li>The treasury, the capacity, and how much refills each block.</li>
  <li>The buy fee, and the referrer's share of that first fee. Both use fee pips. The referrer share is a fraction of the fee, not a second fee on the whole buy.</li>
</ul>
""",
    },
    {
        "group": "The hooks",
        "slug": "wave",
        "nav": "Wave schedule",
        "kicker": "02 · The hooks",
        "title": "Wave schedule",
        "dek": "Buys only land in the open blocks. Sells keep working.",
        "body": """
<p class="lead"><b>Wave schedule</b> is a market clock. It opens, it closes, and it repeats. It is not a cooldown on one wallet.</p>
<h2>What a trader sees</h2>
<p>The cycle starts when the pool is initialized. For the open blocks you chose, buys work. For the closed blocks that follow, buys revert and the error tells you the block when they open again. Sells work in both parts of the cycle.</p>
<div class="call"><strong>Example</strong><p>Open for 4 blocks, closed for 4. Blocks 0 through 3 of each cycle accept buys. Blocks 4 through 7 do not. Block 8 is open again. A sell in block 5 still goes through.</p></div>
<h2>What you set</h2>
<ul>
  <li>How many blocks are open.</li>
  <li>How many blocks are closed. Both have to be at least one.</li>
</ul>
<p>Anyone can read <code>marketOpen</code> to see whether buys are currently accepted and, if not, when they resume.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "split",
        "nav": "Split stream",
        "kicker": "02 · The hooks",
        "title": "Split stream",
        "dek": "A buy fee in the launch token, divided across up to four wallets.",
        "body": """
<p class="lead"><b>Split stream</b> takes a fee from buys and pays it out immediately, by weight, to the recipients you named.</p>
<h2>What a trader sees</h2>
<p>On a buy, a slice of the launch tokens they would have received is taken and sent to the recipients. The trader receives the rest. A sell pays this fee nothing.</p>
<div class="call"><strong>Example</strong><p>The fee is 1%, and the weights are 70% treasury and 30% builder. On a buy that produces 100 launch tokens before the fee, 1 token is taken. Treasury gets 0.70 and the builder gets 0.30. If the math leaves a wei, the last recipient with a weight gets it.</p></div>
<h2>What you set</h2>
<ul>
  <li>The fee, in Uniswap pips. 10,000 is 1%. 1,000,000 is 100%.</li>
  <li>Up to four recipient addresses and a weight for each. Weights of zero are skipped. The weights you use must add up to 10,000.</li>
</ul>
""",
    },
    {
        "group": "The hooks",
        "slug": "band",
        "nav": "Band fee",
        "kicker": "02 · The hooks",
        "title": "Band fee",
        "dek": "The pool fee starts at the opening sqrt price and rises as sqrt price moves away.",
        "body": """
<p class="lead"><b>Band fee</b> makes the pool more expensive to trade as the price leaves the price it opened at.</p>
<h2>What a trader sees</h2>
<p>At the anchor, the fee is the base fee. The anchor is the price at initialization. As the pool's sqrt price moves away, in either direction, the fee climbs in a straight line toward the max fee. Once the distance reaches the width you set, the fee stays at the max. The width is in basis points of the anchor. 100 means the fee saturates when the sqrt price has moved 1%.</p>
<div class="call"><strong>Example</strong><p>Base 0.30%, max 10%, width 100 bps. At the open, traders pay 0.30%. Halfway to the width they pay about 5.15%. At the width, and beyond it, they pay 10%.</p></div>
<h2>What you set</h2>
<ul>
  <li>The base fee, the max fee, and the width.</li>
</ul>
<p>The pool must use a dynamic fee. This hook overrides the fee on each swap. If another hook in the hub also overrides the fee, the higher number is the one the swap uses.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "milestone",
        "nav": "Milestone unlock",
        "kicker": "02 · The hooks",
        "title": "Milestone unlock",
        "dek": "Sells turn on after the first volume target. The fee drops twice.",
        "body": """
<p class="lead"><b>Milestone unlock</b> opens the market in three stages, driven by how much quote token people have spent buying.</p>
<h2>The stages</h2>
<p>Stage 0 is the start. Sells revert. The fee is the launch fee. Stage 1 begins when quote volume reaches the first target. Sells work, and the fee becomes the open fee. Stage 2 begins at the second target, and the fee becomes the mature fee. A sell does not add to the volume. A buy adds the quote token it spent, then the stage is checked.</p>
<div class="call"><strong>Example</strong><p>First target 1 quote token, second target 3. Fees 10%, then 1%, then 0.30%. Before any buy, a sell fails. After 1 token of quote has been spent on buys, sells work and the fee is 1%. After 3, the fee is 0.30%.</p></div>
<h2>What you set</h2>
<ul>
  <li>The two volume targets. The second has to be higher than the first.</li>
  <li>The three fees.</li>
</ul>
<p>The pool must use a dynamic fee. The hook writes the new fee when the stage changes, and it also overrides the fee on each swap so a trade cannot sneak in on the old one.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "twap",
        "nav": "Twap guard",
        "kicker": "02 · The hooks",
        "title": "Twap guard",
        "dek": "A trade fails if the price ends too far from a slow anchor.",
        "body": """
<p class="lead"><b>Twap guard</b> is a speed limit on price. It is not a moving cap that resets on every swap.</p>
<h2>What a trader sees</h2>
<p>The anchor starts as the price at initialization. After a swap, the hook looks at the new price. If it is outside a band around the anchor, the swap reverts. Every trade in the window is checked against that same anchor, so a series of small trades cannot walk the price further than one move. When the stride elapses, the anchor becomes the last price that stayed inside the old band. The next window can walk one more band from there. A second trade in that window does not get a second band.</p>
<div class="call"><strong>Example</strong><p>The stride is 20 blocks and the band is tight. One large sell moves the price past the band and reverts. Twenty small sells in those same blocks also fail once they would leave the band, because they share one anchor. After the stride, the anchor moves to the last price that was allowed, and the next window can take one more step.</p></div>
<h2>What you set</h2>
<ul>
  <li>The stride, in blocks. It has to be at least 1.</li>
  <li>The band, in basis points of the anchor sqrt price. 0 means any price change reverts. 10,000 lets the sqrt price double, which is about a four-times move in the token price. It does not switch the guard off.</li>
</ul>
""",
    },
    {
        "group": "The hooks",
        "slug": "buyback",
        "nav": "Buyback",
        "kicker": "02 · The hooks",
        "title": "Buyback",
        "dek": "Anyone can buy the launch token with their own quote and send it to a sink.",
        "body": """
<p class="lead"><b>Buyback</b> is one call. There is no stored budget, no oracle, no keeper, and no protocol fee.</p>
<h2>What a caller sees</h2>
<p>A wallet or a contract approves this hook for the quote token and calls <code>buyback</code> with an amount and a minimum number of launch tokens. The hook swaps through the pool. The caller pays their own quote token. The sink receives the launch tokens. If a match chest is on the same pool, the bonus that chest sends to the swapping address is forwarded to the sink as well. If the swap would return less than the minimum, it reverts and the quote stays with the caller. The minimum is the pool output, before that bonus.</p>
<div class="call"><strong>The sink is chosen once</strong><p>The launch names the sink at registration. Nobody can change it later. A buyback is a real buy, so the other hooks on the hub still apply. If wave schedule is on the same pool and the window is closed, the buyback reverts with every other buy.</p></div>
<h2>What you set</h2>
<ul>
  <li>The sink address. It cannot be the zero address.</li>
  <li>The launch token, and the router you trust for ordinary trades.</li>
</ul>
""",
    },
    {
        "group": "The hooks",
        "slug": "calm-fee",
        "nav": "Calm fee",
        "kicker": "02 · The hooks",
        "title": "Calm fee",
        "dek": "A buy pays the fee already on the clock. The next swap is hot, and the fee cools until another buy.",
        "body": """
<p class="lead"><b>Calm fee</b> makes piling into a fresh buy expensive, and makes the first trade after a quiet stretch cheap.</p>
<h2>What a trader sees</h2>
<p>Right after a buy, the fee is the hot fee. It falls in a straight line. After the calm window with no buys, it sits at the calm fee. The next buy pays whatever the clock says, and then the fee is hot again for everyone who follows.</p>
<div class="call"><strong>Example</strong><p>Hot fee 10%, calm fee 1%, window 10 blocks. Ten quiet blocks bring the fee to 1%. A buy reheats it to 10% for the next swap.</p></div>
<p>The pool must use a dynamic fee. If another hook also overrides the fee, the higher number wins.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "pioneer",
        "nav": "Pioneer seats",
        "kicker": "02 · The hooks",
        "title": "Pioneer seats",
        "dek": "The first buyers keep a lower fee on later buys. Every sell pays the public fee.",
        "body": """
<p class="lead"><b>Pioneer seats</b> are a fixed number of discounted spots. They are not a race you can reset.</p>
<h2>What a trader sees</h2>
<p>Until the seats are full, a new buyer pays the pioneer fee and takes a seat when the buy succeeds. That wallet keeps the pioneer fee on its later buys. A wallet that arrives after the seats are full pays the public fee on buys. Every sell pays the public fee, including a sell from a wallet that holds a seat. A reverted buy does not take a seat.</p>
<div class="call"><strong>Example</strong><p>One seat, pioneer fee 0.10%, public fee 5%. The first buyer pays 0.10% on that buy and on later buys. The second buyer pays 5% on buys. A sell from either wallet pays 5%.</p></div>
<p>The pool must use a dynamic fee.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "dump-weight",
        "nav": "Dump weight",
        "kicker": "02 · The hooks",
        "title": "Dump weight",
        "dek": "Selling a sliver of what you bought is cheap. Selling all of it is not.",
        "body": """
<p class="lead"><b>Dump weight</b> prices a sell by how much of that wallet's own buys it is undoing.</p>
<h2>What a trader sees</h2>
<p>The hook remembers the launch tokens each wallet has bought and sold here. A sell that is a small share of what that wallet still holds pays close to the minimum fee. A sell of everything it still holds pays the maximum. A wallet that never bought here, including someone removing liquidity, pays the minimum.</p>
<div class="call"><strong>Example</strong><p>Minimum 0.30%, maximum 10%. You bought 100 tokens and still hold them. Selling 1 token is near 0.30%. Selling 100 pays 10%.</p></div>
<p>The pool must use a dynamic fee. The fee is the pool's LP fee for that swap. It is not pulled to a treasury.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "match-chest",
        "nav": "Match chest",
        "kicker": "02 · The hooks",
        "title": "Match chest",
        "dek": "Anyone can deposit launch tokens. Buys are matched from that chest until it is empty.",
        "body": """
<p class="lead"><b>Match chest</b> adds tokens on top of a buy. The extra tokens belong to the hook. They are not taken from the pool.</p>
<h2>What a trader sees</h2>
<p>Anyone can deposit launch tokens into the chest. On a buy, the trader receives an extra slice of those tokens, up to the match you set, and up to whatever is left. A buyback's trader is the buyback hook, and that hook forwards the slice to the sink. An empty chest does not block the buy. A sell is not matched.</p>
<div class="call"><strong>Example</strong><p>The match is 100% and the chest holds 10 tokens. A buy that receives 0.4 launch tokens from the pool also receives 0.4 from the chest. The chest then holds 9.6.</p></div>
<p>The depositor approves this contract. A fee-on-transfer token is rejected, because the chest counts what actually arrived.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "block-quota",
        "nav": "Block quota",
        "kicker": "02 · The hooks",
        "title": "Block quota",
        "dek": "Every buyer in a block shares one quote budget. The next block starts full.",
        "body": """
<p class="lead"><b>Block quota</b> is a speed limit for the whole market, not for one wallet and not for one swap.</p>
<h2>What a trader sees</h2>
<p>Buys spend a shared budget of quote token. When the budget for this block is gone, the next buy reverts. The budget is full again on the next block. Two wallets in the same block are spending the same pile. Sells do not spend it.</p>
<div class="call"><strong>Example</strong><p>The budget is 1 quote token per block. A buy of 0.4 clears. A later buy of 0.7 in that same block reverts. On the next block, a buy of 0.4 clears again.</p></div>
""",
    },
    {
        "group": "The hooks",
        "slug": "drawdown",
        "nav": "Drawdown fee",
        "kicker": "02 · The hooks",
        "title": "Drawdown fee",
        "dek": "Sells are cheap near the last buy. They get expensive once the launch token has fallen.",
        "body": """
<p class="lead"><b>Drawdown fee</b> watches the price buyers last paid. A sell does not get to drag that anchor down.</p>
<h2>What a trader sees</h2>
<p>The anchor starts at the opening price and moves only when someone buys. A sell near that anchor pays the calm fee. Once the launch token has fallen past the band, sells pay the stress fee, and they keep paying it until a buy sets a new anchor.</p>
<div class="call"><strong>Example</strong><p>Calm fee 0.30%, stress fee 10%, band 50 bps of the sqrt price. After a large sell moves the price through that band, the next sell pays 10%. A buy brings the fee back to 0.30%.</p></div>
<p>The pool must use a dynamic fee. If the launch token is currency1, a fall is a higher sqrt price. If it is currency0, a fall is a lower sqrt price.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "sell-delay",
        "nav": "Sell delay",
        "kicker": "02 · The hooks",
        "title": "Sell delay",
        "dek": "After you buy, you wait before you can sell. A later buy starts the wait over.",
        "body": """
<p class="lead"><b>Sell delay</b> stops a wallet from buying and dumping in the same breath. The tokens stay in the wallet. Nothing is locked in the contract.</p>
<h2>What a trader sees</h2>
<p>A buy records that wallet and a future block. Until that block, a sell from the same wallet reverts. Another buy moves the unlock later, because the wait is measured from the latest buy. A wallet that has never bought through this pool can sell. That covers liquidity providers and people who received tokens some other way.</p>
<div class="call"><strong>Example</strong><p>The delay is 5 blocks. You buy in block 10. A sell fails until block 15. If you buy again in block 12, a sell reverts until block 17. Someone who never bought can sell in block 10.</p></div>
<h2>What you set</h2>
<ul>
  <li>The delay, in blocks. It has to be at least 1.</li>
  <li>The launch token, and the router you trust to name the real trader.</li>
</ul>
<p>This is not the conviction lock. Conviction escrows the tokens and discounts a fee. Sell delay does not take the tokens and does not charge a fee. It only refuses the sell.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "decay-fee",
        "nav": "Decay fee",
        "kicker": "02 · The hooks",
        "title": "Decay fee",
        "dek": "The buy fee starts high and falls on a clock, whether or not anyone trades.",
        "body": """
<p class="lead"><b>Decay fee</b> is a launch tax that shrinks with time. Volume does not move it. Price does not move it.</p>
<h2>What a trader sees</h2>
<p>At initialization the buy fee is the opening fee. It falls in a straight line and reaches the floor after the span you set. After that it stays at the floor. A sell pays the floor the whole time, so leaving is not charged the opening tax.</p>
<div class="call"><strong>Example</strong><p>Opening fee 10%, floor 1%, span 10 blocks. A buy in the first block pays 10%. Halfway through, a buy pays 5.5%. After the span, a buy pays 1%. A sell pays 1% from the start.</p></div>
<h2>What you set</h2>
<ul>
  <li>The opening fee and the floor. The opening fee has to be higher.</li>
  <li>How many blocks the fall takes.</li>
</ul>
<p>The pool must use a dynamic fee. If another hook in the hub also overrides the fee, the higher number is the one the swap uses.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "clip-size",
        "nav": "Clip size",
        "kicker": "02 · The hooks",
        "title": "Clip size",
        "dek": "One swap larger than the maximum reverts. It is not shrunk. The next swap can try again.",
        "body": """
<p class="lead"><b>Clip size</b> reverts one swap that is larger than the maximum. It does not shrink the order, it does not remember the wallet, and it does not add trades together.</p>
<h2>What a trader sees</h2>
<p>A buy that spends more quote token than the buy clip reverts. A sell that spends more launch token than the sell clip reverts. A trade inside the clip goes through. The same wallet can trade again immediately, as long as each swap stays inside the clip.</p>
<div class="call"><strong>Example</strong><p>The buy clip is 1 quote token and the sell clip is 1 launch token. A buy of 0.5 clears. A buy of 2 reverts. Two buys of 0.5, even from the same wallet in the same block, both clear. That is the opposite of the cohort cap, which adds a wallet's buys together.</p></div>
<h2>What you set</h2>
<ul>
  <li>The largest quote-token input on a buy.</li>
  <li>The largest launch-token input on a sell.</li>
</ul>
<p>Both clips have to be greater than zero. The check uses the amount the trader asked to spend, before the pool takes its own fee.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "buyer-share",
        "nav": "Buyer share",
        "kicker": "02 · The hooks",
        "title": "Buyer share",
        "dek": "Sells pay a quote fee. The people who bought split that fee by what they spent.",
        "body": """
<p class="lead"><b>Buyer share</b> turns sell pressure into a pot for the buyers. A wallet's share matches the quote token it has spent and not yet claimed.</p>
<h2>What a trader sees</h2>
<p>A buy writes points equal to the quote token spent. A sell pays a fee, in the quote token the seller received, into the pot on this contract. Claiming pays that wallet's fraction of the pot and erases its points. Buying again starts a new claim on whatever the pot holds later. A wallet with no points has nothing to claim.</p>
<div class="call"><strong>Example</strong><p>The fee is 10% of the quote a seller receives. One wallet buys with 1 quote token and is the only buyer. A later sell adds 0.10 to the pot. That wallet's claim pays the pot, and a second claim pays nothing until it buys again.</p></div>
<h2>What you set</h2>
<ul>
  <li>The sell fee, in fee pips. 100,000 is 10%.</li>
</ul>
<p>The fee tokens are pulled to this contract, including when the pool's hook is the hub. Claiming works in both setups. It burns the caller's points, so it is a cash-out, not a balance that keeps earning on its own.</p>
""",
    },
    {
        "group": "The hooks",
        "slug": "circulation",
        "nav": "Circulation leash",
        "kicker": "02 · The hooks",
        "title": "Circulation leash",
        "dek": "Buys cannot run ahead of tokens sold, times a multiplier, plus a seed you set.",
        "body": """
<p class="lead"><b>Circulation leash</b> keeps a launch from being bought out before anyone has sold back into it. The limit is the whole market, not one wallet.</p>
<h2>What a trader sees</h2>
<p>Every buy adds the launch tokens received to a running total. That total cannot pass the launch tokens sellers have paid in, times your multiplier, plus a seed. A buy past the line reverts. A sell always counts, and a sell is never blocked by this hook. After people sell, the room for later buys grows.</p>
<div class="call"><strong>Example</strong><p>The seed is 1 launch token and the multiplier is 1x. Buys can take 1 token before anyone sells. A larger buy reverts and the total does not move. After sellers have put 2 tokens back, buys can have taken 3 in total.</p></div>
<h2>What you set</h2>
<ul>
  <li>The seed, in launch tokens. It has to be greater than zero, or the first buy could never happen.</li>
  <li>The multiplier, in basis points. 10,000 is 1x. 20,000 means buys may take two tokens for each token sold, still plus the seed.</li>
</ul>
<p>This is not a per-wallet cap and it is not a per-swap clip. A hundred small buys from a hundred wallets still share one leash.</p>
""",
    },
    {
        "group": "Build",
        "slug": "hub",
        "nav": "The hub",
        "kicker": "03 · Build",
        "title": "The hub",
        "dek": "The one contract a stacked pool calls. It forwards each callback to your hooks.",
        "body": """
<p class="lead"><b>TalosHook</b> is the hook address stored on the pool. The other contracts are modules. The pool never calls them directly.</p>
<h2>How a swap moves</h2>
<p>The PoolManager calls the hub. The hub looks at the list you registered and calls only the callbacks each module turned on. Before the swap, it collects fee overrides and keeps the highest one. After the swap, modules that need tokens call <code>pull</code> on the hub. The hub takes those tokens and returns the sum as its after-swap delta, so the pool's books balance against the hub, which is the address the pool actually called.</p>
<h2>The rules that always hold</h2>
<ul>
  <li>One to eight modules. No duplicates. Order is registration order.</li>
  <li>Each module must already point at this hub.</li>
  <li>The wallet that calls <code>createMarket</code> must be the wallet that initializes the pool.</li>
  <li>Exact output swaps revert. These hooks are exact-input only.</li>
  <li>A non-zero before-swap delta reverts. The hub does not take custom curves.</li>
  <li>If any module reverts, the trade reverts. Later modules in that callback do not get a turn.</li>
  <li>A module may <code>pull</code> or relay a fee only while the hub is inside that module's callback, and only for the pool in that callback.</li>
</ul>
<div class="call"><strong>Writing a new hook</strong><p>Extend <code>LaunchHook</code>, or implement <code>IMarketModule</code> and pull tokens through the hub instead of calling the PoolManager yourself. Deploy the new contract at its own flag address. Call <code>attachHub</code> once from the deployer, then <code>createLaunch</code> with the hub on the pool key, then add it in <code>createMarket</code>. A new pool keeps this hub on <code>key.hooks</code>. A pool that already exists keeps the module list it launched with.</p></div>
""",
    },
    {
        "group": "Build",
        "slug": "launch",
        "nav": "Launch a pool",
        "kicker": "03 · Build",
        "title": "Launch a pool",
        "dek": "The order of calls, and the mistakes that revert.",
        "body": """
<p class="lead"><b>Register before you initialize.</b> The hook will reject a pool that was initialized first.</p>
<h2>Stacked pool</h2>
<ol>
  <li><code>attachHub</code> on every module, from the wallet that deployed that module.</li>
  <li><code>createLaunch</code> on every module, from the launch controller. The pool key uses the hub as <code>hooks</code>.</li>
  <li><code>hub.createMarket(key, modules)</code> from that same controller. The array is the run order.</li>
  <li><code>PoolManager.initialize</code> from that same controller.</li>
  <li>Add liquidity. For the floor hook, the sponsor calls <code>seed</code> instead, and approves the hook for both tokens. An empty sponsor is the controller.</li>
</ol>
<h2>Single hook</h2>
<p>Leave the hub out. The pool key's hook is the module. Call <code>createLaunch</code>, then initialize, from the same wallet.</p>
<div class="call"><strong>Dynamic fee</strong><p>Band fee, milestone unlock, floor graduation, decay fee, calm fee, pioneer seats, dump weight, and drawdown fee set the pool fee themselves. Create those pools with the dynamic fee flag. A static fee is fine for a stack that does not include them.</p></div>
<h2>Traders</h2>
<p>Send swaps through TraderRouter. It puts the trader's address in the first word of the hook data. A lock length or a referrer goes in the next word. When a pool uses both, the lock is the first of those and the referrer is the second. The hooks ignore a trader address that comes from anyone other than the router you named.</p>
""",
    },
    {
        "group": "Build",
        "slug": "integrate",
        "nav": "Integrate",
        "kicker": "03 · Build",
        "title": "Integrate",
        "dek": "The calls a launchpad makes, in the order the contracts expect.",
        "body": """
<p class="lead"><b>Point the pool at the hub.</b> Point the modules at the hub. Then hand the hub the list.</p>
<div class="call"><strong>createMarket</strong><pre class="snippet" style="margin:0">wave.attachHub(address(hub));
cohort.attachHub(address(hub));

wave.createLaunch(key, waveParams);
cohort.createLaunch(key, cohortParams);

address[] memory modules = new address[](2);
modules[0] = address(wave);
modules[1] = address(cohort);
hub.createMarket(key, modules);
manager.initialize(key, sqrtPriceX96);</pre></div>
<p style="margin-top:14px"><code>key.hooks</code> is the hub in every one of those calls. <code>waveParams</code> and <code>cohortParams</code> still name your trusted router and your launch token. Do this before anyone else can initialize the same key, in one transaction.</p>
<h2>One transaction</h2>
<p><code>attachHub</code> is once per module, from the wallet that deployed it. Every pool after that can open in a single call. <code>TalosLaunch.open</code> runs <code>createLaunch</code> for each module, then <code>createMarket</code>, then <code>initialize</code>. The launcher becomes the controller for that pool. There is no owner after the call returns.</p>
<div class="call"><strong>TalosLaunch.open</strong><pre class="snippet" style="margin:0">bytes[] memory calls = new bytes[](2);
calls[0] = abi.encodeCall(WaveScheduleHook.createLaunch, (key, waveParams));
calls[1] = abi.encodeCall(CohortCapHook.createLaunch, (key, cohortParams));

new TalosLaunch().open(manager, hub, key, modules, calls, sqrtPriceX96);</pre></div>
<h2>What a module must not do</h2>
<p>Do not call <code>poolManager.take</code> yourself while the hub is in the middle of the swap. The debt would sit on your contract, and the credit would sit on the hub. Call the hub's <code>pull</code>, which <code>LaunchHook</code> already does for you when it is attached.</p>
<p>Do not call <code>updateDynamicLPFee</code> yourself either. The pool only accepts that call from its hook. <code>LaunchHook</code> relays it through the hub.</p>
""",
    },
    {
        "group": "Developers",
        "slug": "choosing",
        "nav": "Choosing hooks",
        "kicker": "04 · Developers",
        "title": "Choosing hooks",
        "dek": "Pick the rule that matches the job. Do not stack five versions of the same job.",
        "body": """
<p class="lead"><b>Each hook does one thing.</b> A launch that wants three things uses three hooks. A launch that stacks eight fee hooks still pays one fee: the highest one.</p>
<h2>Match the job</h2>
<ul>
  <li><b>Stop one wallet from buying the float.</b> Cohort cap. It grows, then disappears. Sells are free of it.</li>
  <li><b>Stop one giant swap.</b> Clip size. It is not a daily limit. The next swap can be the same size.</li>
  <li><b>Stop the whole market from buying too much this block.</b> Block quota. Two wallets share one budget.</li>
  <li><b>Give a wallet a buy allowance that refills.</b> Refill budget. This is the ongoing version of a cap.</li>
  <li><b>Keep buys from outrunning sells.</b> Circulation. Bought tokens cannot pass sold tokens times your multiplier, plus a seed.</li>
  <li><b>Open and close the buy side on a clock.</b> Wave. Sells stay open, so people can leave a closed window.</li>
  <li><b>Stop a fresh buyer from dumping.</b> Sell delay. A wallet that never bought can still sell. A later buy resets the timer.</li>
  <li><b>Charge someone who trades the same way twice quickly.</b> Stabilizer. The next opposite trade can claim the surcharge.</li>
  <li><b>Pay the team from buys, split by weight.</b> Split stream. Up to four recipients. Shares must add to 100%.</li>
  <li><b>Pay buyers for holding through sells.</b> Buyer share. Claiming cashes out points. It is not a balance that keeps growing after you claim.</li>
  <li><b>Reward a buyer who locks.</b> Conviction lock. Longer lock, smaller creator fee. Tokens sit on the hook until claim.</li>
  <li><b>Start expensive and get cheaper on a clock.</b> Decay fee. Sells pay the floor fee the whole time.</li>
  <li><b>Get more expensive as price walks away from the open.</b> Band fee.</li>
  <li><b>Get more expensive right after a buy, then cool.</b> Calm fee. The reheating buy pays the current fee. The next swap pays the hot one.</li>
  <li><b>Keep a cheap fee for the first buyers.</b> Pioneer seats. Later wallets, and every sell, pay the public fee.</li>
  <li><b>Charge more when a wallet sells a large share of what it bought.</b> Dump weight. A wallet that never bought pays the minimum.</li>
  <li><b>Charge more after the launch token has fallen.</b> Drawdown fee. Buys pay the calm fee and move the anchor.</li>
  <li><b>Lock sells, then cut the fee twice as volume arrives.</b> Milestones.</li>
  <li><b>Lock sells through a price, then open the pool.</b> Floor graduation. The sponsor seeds the liquidity. Outside LPs join after graduation.</li>
  <li><b>Stop a price from jumping away from a slow anchor.</b> Twap guard. The anchor does not follow every trade.</li>
  <li><b>Add bonus tokens on a buy.</b> Match chest. You deposit the bonus tokens first. An empty chest does not block the trade.</li>
  <li><b>Buy the launch token from the pool in one call.</b> Buyback. The sink is chosen once. Other hooks still see the swap.</li>
</ul>
<h2>Combinations that fight</h2>
<ul>
  <li><b>Several fee hooks.</b> Band, decay, calm, pioneer, dump weight, drawdown, milestones, and floor can all override the LP fee. The hub keeps the highest number. The others still run, so you pay their gas and only one fee lands. Pick one fee story.</li>
  <li><b>Cohort, clip, quota, refill, and circulation together.</b> Each one can reject the buy for a different reason. That is correct if you want every gate. It is accidental if you copied a template. A buyer will not know which rule stopped them unless your interface reads the revert.</li>
  <li><b>Wave plus buyback.</b> A buyback is a buy. A closed wave rejects it. Leave buyback off a pool whose wave is often closed, or accept that buybacks wait for the open window.</li>
  <li><b>Floor plus outside liquidity.</b> Until graduation, only the floor hook may add or remove liquidity. Do not tell LPs they can join on day one.</li>
  <li><b>Match chest plus a tight circulation leash.</b> The chest sends extra launch tokens to the buyer. The leash counts tokens that came out of the pool, not the bonus. They can coexist, but the bonus can make the circulating supply look larger than the leash.</li>
</ul>
<div class="call"><strong>A sensible first stack</strong><p>Wave, cohort cap, and one fee hook. That is a clock, a wallet cap, and a price for liquidity. Add sell delay if you care about instant dumps. Add buyback only if some contract will actually call it. Leave the rest off until you can explain the revert to a trader.</p></div>
""",
    },
    {
        "group": "Developers",
        "slug": "developers",
        "nav": "Developer guide",
        "kicker": "04 · Developers",
        "title": "Developer guide",
        "dek": "How the contracts fit together, and the order of calls that produces a live pool.",
        "body": """
<p class="lead"><b>A pool stores one hook address.</b> That address is either one launch hook, or TalosHook. The hub forwards each callback to an ordered list of modules. Modules are the launch hooks, or a later contract with the same interface.</p>
<h2>The pieces</h2>
<ul>
  <li><code>LaunchHook</code> is the base. It registers a pool, reads the trader, takes tokens, and relays a dynamic fee. Child hooks override the callbacks they care about.</li>
  <li><code>TalosHook</code> is the pool's hook when more than one rule should run. It does not store balances for the modules. It forwards calls and sums pulls.</li>
  <li><code>TraderRouter</code> is the swap entrypoint. Word 0 of <code>hookData</code> is the wallet. Hooks trust that word only when the caller is the router named in <code>createLaunch</code>.</li>
  <li><code>PoolSettle</code> pays and takes ERC-20 deltas inside an unlock. It rejects native ETH and a fee-on-transfer token.</li>
  <li><code>HookFlags</code> is the permission bitmap each contract must deploy with. The low 14 bits of the address are those flags. <code>script/00_DeployHooks.s.sol</code> mines them with CREATE2.</li>
</ul>
<h2>Lifecycle of a stacked pool</h2>
<ol>
  <li><b>Deploy</b> the hub, the modules, and TraderRouter against the same PoolManager. Mine each hook address so its flags match <code>getHookPermissions()</code>. The constructor argument is the PoolManager.</li>
  <li><b>attachHub</b>, once, from the wallet that deployed that module. After this, <code>module.hub()</code> equals the hub. <code>createMarket</code> reverts if it does not.</li>
  <li><b>createLaunch</b> on every module, from the launch controller. The pool key's <code>hooks</code> field is the hub, not the module. This stores the router, the launch token, and that hook's parameters. There is no setter later.</li>
  <li><b>createMarket</b> on the hub, from that same controller, with one to eight module addresses in run order. No duplicates.</li>
  <li><b>initialize</b> the pool from that same controller. <code>beforeInitialize</code> reverts if the sender is not the controller, or if the market was never registered.</li>
  <li><b>Add liquidity</b> through the position manager, or call <code>seed</code> on the floor hook if that module is in the stack. The floor hook is the only address allowed to change liquidity until graduation.</li>
</ol>
<p>Do steps 3 through 5 in one transaction. Registration is first-come for a pool id. Anyone who sees your key can register it if you leave a gap.</p>
<h2>A single hook, no hub</h2>
<p>Put the module address in <code>key.hooks</code>. Do not call <code>attachHub</code>. Call <code>createLaunch</code>, then <code>initialize</code>, from the same wallet. The module's own callbacks run, because it is the pool's hook. <code>_take</code> calls <code>poolManager.take</code> directly. <code>_relayFee</code> calls <code>updateDynamicLPFee</code> directly.</p>
<h2>What runs on a swap</h2>
<ol>
  <li>The PoolManager calls the pool's hook <code>beforeSwap</code>. Exact output reverts here. The amount specified must be negative.</li>
  <li>On the hub, each module whose flags include beforeSwap is called. A non-zero <code>BeforeSwapDelta</code> reverts. Fee overrides are compared and the highest clean fee is returned with the override flag.</li>
  <li>The pool executes the swap.</li>
  <li>The PoolManager calls <code>afterSwap</code>. The hub sets a transient pull lock, calls each afterSwap module, and returns the sum of pulls as its unspecified delta. Modules must not call <code>poolManager.take</code> themselves while the hub is the caller. <code>LaunchHook._take</code> routes that through <code>hub.pull</code>.</li>
</ol>
<h2>Parameters do not move</h2>
<p>Nothing in these contracts has an owner, a proxy, or a function that changes a live pool's numbers. <code>attachHub</code> can be called once, by the deployer, before the pool exists. After <code>createLaunch</code>, the cap, the fee, the sink, and the router are fixed. If you need different numbers, that is a new pool.</p>
<div class="call"><strong>Unaudited</strong><p>The tests cover the rules these contracts claim. They are not a formal audit, and nothing here is a mainnet deployment. Read <a href="/docs/limits/">Limits</a> and the parameters you actually pass before you point a launch at them.</p></div>
""",
    },
    {
        "group": "Developers",
        "slug": "hook-data",
        "nav": "Hook data",
        "kicker": "04 · Developers",
        "title": "Hook data and the router",
        "dek": "How a swap names the wallet, the lock, and the referrer, and why the stock router cannot.",
        "body": """
<p class="lead"><b>Per-wallet rules trust one router.</b> That router writes the real <code>msg.sender</code> into the swap. Anyone else is treated as one trader: themselves.</p>
<h2>The bytes</h2>
<p>TraderRouter packs <code>hookData</code> as <code>abi.encodePacked(bytes32 trader, extra)</code>.</p>
<ul>
  <li><b>Word 0, bytes 0–31.</b> The trader, as <code>bytes32(uint256(uint160(trader)))</code>. This is the wallet that called <code>swapExactInput</code>. Hooks read it only when <code>msg.sender</code> is the trusted router stored at registration.</li>
  <li><b>The extra bytes.</b> Whatever you passed as <code>extra</code>. With one 32-byte word, conviction lock reads a lock duration and refill budget reads a referrer. With two words, the first is the lock and the second is the referrer, so the two hooks can share a pool. A value that fits in 32 bits is a lock length, and refill will not pay it to <code>address(that number)</code>. Stabilizer does not read these words. A missing word is zero: no lock, no referrer.</li>
</ul>
<p>If the caller is not the trusted router, word 0 is ignored and the trader is <code>msg.sender</code>. The payload word, if any, is then the first 32 bytes instead of the second. A launchpad that swaps from its own contract, and names that contract as the trusted router, must pack the bytes the same way. If it does not, every user of that contract shares one cap.</p>
<h2>swapExactInput</h2>
<pre class="snippet">router.swapExactInput(
    key,
    zeroForOne,
    amountIn,
    amountOutMin,
    extra,      // empty, abi.encode(lockBlocks), abi.encode(referrer),
                // or abi.encode(lockBlocks, referrer) when both hooks are on the pool
    deadline
);</pre>
<p style="margin-top:14px"><code>zeroForOne</code> is true when the trader spends currency0. If the launch token is currency1, a buy is <code>zeroForOne = true</code>. If the launch token is currency0, a buy is <code>zeroForOne = false</code>. The router pulls the input from the caller and sends the output to the caller. The caller must approve the router for the input token. Native ETH is rejected.</p>
<h2>Buyback is a different door</h2>
<p><code>BuybackHook.buyback</code> does not go through TraderRouter. The caller approves the buyback hook, not the router. The swap's sender is the buyback hook, so wallet rules attribute the buy to the hook's address. A cohort cap on that address can block a later buyback. A closed wave can block it too. The sink receives the launch tokens. The caller receives nothing except the event.</p>
<h2>Do not use the stock v4 router as the trusted router</h2>
<p>The Universal Router and the v4 swap router forward whatever <code>hookData</code> the user signed. A user can put someone else's address in word 0 and spend that wallet's cap, or skip a sell delay. Set <code>trustedRouter</code> to TraderRouter, or to your own contract that pins <code>msg.sender</code> the same way and does not accept hook data from the caller.</p>
<div class="call"><strong>Slippage</strong><p><code>amountOutMin</code> is checked on the specified output after the hook deltas settle. A hook that takes part of the output, such as split stream or conviction lock, reduces what the trader receives. Set the minimum against that net amount, not against a quote that ignored the fee.</p></div>
""",
    },
    {
        "group": "Developers",
        "slug": "gas",
        "nav": "Gas",
        "kicker": "04 · Developers",
        "title": "Gas",
        "dek": "What a hook adds to a swap, and how to keep that smaller than the trade.",
        "body": """
<p class="lead"><b>The pool swap is the expensive part.</b> A hook should add a few storage reads and, only when the rule requires it, one storage write. It should not add a write that the trade did not need.</p>
<h2>What every swap already pays</h2>
<p>An exact-input ERC-20 swap pays for the pool math, two token transfers, and the router's unlock. That cost is there with or without Talos. Native ETH is not supported, so you do not also pay a WETH wrap inside these contracts. Wrap first, if you must.</p>
<h2>What the hub adds</h2>
<p>Each module that opted into a callback is one external call. A hook with only <code>beforeSwap</code> is one call. A hook with <code>beforeSwap</code> and <code>afterSwap</code> is two. Eight modules that all use both is sixteen calls. Calls are hundreds of gas each once the contract is warm, plus whatever the module itself writes.</p>
<p>The hub's pull counter and the router's reentrancy guard use transient storage. They last for the transaction and do not cost a permanent storage write on every trade. Clearing them at the end of the call still matters: transient data survives until the transaction ends, so a later call in the same transaction must not see a stale pull lock.</p>
<h2>What actually costs</h2>
<ul>
  <li><b>A new storage slot</b> is the costly write, on the order of 20,000 gas the first time and far less when the slot is already warm or is reset to zero. Cohort, sell delay, conviction, buyer share, refill, pioneer seats, and dump weight write a slot the first time a wallet trades. Stabilizer writes a claim balance only when a counter-trade accrues a rebate. That is the rule. Do not add a second write that records the same fact.</li>
  <li><b>Fee hooks that only return a number</b> are the cheap ones: decay, band, clip, and wave. They read configuration and revert or return. They do not pay a wallet slot.</li>
  <li><b>Calm, milestone, floor, drawdown, and circulation</b> write market-wide state, not a slot per wallet. One warm write per swap, not one per trader.</li>
  <li><b>Match chest</b> adds an ERC-20 transfer from the hook to the buyer when the chest has inventory. Budget for that transfer. An empty chest skips it.</li>
  <li><b>Buyback</b> is a full swap. Use it when the quote amount is large next to gas. On a cheap chain the bar is low. Do not buy back dust on an expensive chain.</li>
  <li><b>Several fee overrides</b> all execute. Only the highest number is charged. You pay every module's gas for one fee. Stack one fee hook.</li>
</ul>
<h2>A practical stack</h2>
<p>Wave, cohort, and one fee hook is three modules. A first-time buyer pays the cohort's new slot once. Later buys from that wallet update a warm slot. A sell that the cohort ignores does not write the cap. If a trade is so small that even one warm write dominates its value, the trade is dust. Do not design the hook around dust, and do not invite dust with a stack of eight writers.</p>
<div class="call"><strong>Measured against the tests</strong><p>The forge suite checks behavior, not a gas snapshot in these pages. Before a launch, run <code>forge test --gas-report</code> on the stack you will actually register and compare that overhead with the smallest swap you are willing to accept. A report from a different stack is not your number.</p></div>
""",
    },
    {
        "group": "Developers",
        "slug": "new-module",
        "nav": "Write a module",
        "kicker": "04 · Developers",
        "title": "Write a module",
        "dek": "The smallest contract that can join a stack, and the mistakes that unbalance the pool.",
        "body": """
<p class="lead"><b>Extend LaunchHook.</b> You get registration, the trader, exact-input checks, and the hub-aware take and fee relay. Implement <code>IMarketModule</code> only if you cannot extend the base. The function signatures have to match either way.</p>
<h2>Checklist</h2>
<ol>
  <li>Decide which callbacks you need. Return that set from <code>getHookPermissions</code> by adding a function on <code>HookFlags</code>. Do not turn on a callback you do not implement. The hub will call it.</li>
  <li>Deploy at an address whose low bits equal <code>HookFlags.toUint(permissions)</code>. <code>BaseHook</code>'s constructor checks this and reverts otherwise. The pool's hook is still the hub. The module's own flags exist because the module is also a valid standalone hook.</li>
  <li>In <code>createLaunch</code>, call <code>_register</code> and <code>_setLaunchToken</code>. Store your parameters in a struct packed so the hot path reads one slot when it can. Do not add a setter.</li>
  <li>In <code>beforeSwap</code>, call <code>_onlyExactInput</code> and <code>_load</code>. Return a zero <code>BeforeSwapDelta</code>. The hub reverts anything else. If you set a fee, return <code>fee | OVERRIDE_FEE_FLAG</code>. A fee of zero with the flag is a real override. The hub keeps it.</li>
  <li>In <code>afterSwap</code>, if you need tokens from the pool, call <code>_take</code> and return that amount as a positive unspecified delta when you are the pool's hook. Under the hub, <code>_take</code> calls <code>pull</code> and the hub ignores your returned delta and uses the sum of pulls instead. Still return the amount. Standalone mode needs it.</li>
  <li>Do not call <code>poolManager.take</code> or <code>updateDynamicLPFee</code> yourself. Those calls must come from the address stored on the pool. The base contract already branches on whether the hub called you.</li>
  <li>Call <code>attachHub</code> before <code>createLaunch</code> if this module will sit under a hub. <code>_attachedTo</code> allows <code>key.hooks == hub</code> only after the hub is set.</li>
</ol>
<h2>Accounting</h2>
<p>A positive after-swap delta means the hook took that much of the unspecified currency from the pool. Unspecified currency on an exact-input swap is the output. If you take 1 token and return a delta of 0, the PoolManager's books do not balance and the swap reverts. If you return 1 and take 0, the same thing happens. Take and return the same number.</p>
<p>Tokens you keep, such as a fee pot or a lock, should be transferred to <code>address(this)</code> inside <code>_take</code>. Under the hub, <code>pull</code> sends them to the module, not to the hub. Claims then transfer from the module to the user. Check <code>_attachedTo(key)</code> in the claim, not <code>address(key.hooks) == address(this)</code>, or the tokens are stuck whenever the pool points at the hub.</p>
<h2>Tests</h2>
<p><code>test/utils/LaunchFixture.sol</code> etches a hook at a flagged address, funds two mock ERC-20s, and swaps through TraderRouter. Copy a case from <code>test/ThirdWaveHooks.t.sol</code> for a standalone hook, and from <code>test/TalosHook.t.sol</code> for a module under the hub. Run <code>forge test --offline</code>. <code>via_ir</code> is on, so a cold compile takes about a minute.</p>
<div class="call"><strong>Permissions and the warning</strong><p>Some callbacks override a non-view base function and the compiler says the state mutability can be restricted to view. Leave that. The override has to match <code>BaseHook</code>. The unreachable return in <code>LaunchHook.moduleBeforeSwap</code>'s sibling path is the same kind of leftover. It is not a logic branch you should "clean up" by changing the signature.</p></div>
""",
    },
    {
        "group": "Reference",
        "slug": "glossary",
        "nav": "Glossary",
        "kicker": "04 · Reference",
        "title": "Glossary",
        "dek": "The words these pages use, in plain English.",
        "body": """
<h2>Pool</h2>
<p>The Uniswap v4 market for two tokens. It has one hook address.</p>
<h2>Hook</h2>
<p>A contract the pool calls before and after swaps and liquidity changes. Talos's launch hooks are these contracts.</p>
<h2>Hub</h2>
<p>TalosHook. The hook address you store on a pool when you want several launch hooks to run together.</p>
<h2>Module</h2>
<p>A launch hook that has been pointed at the hub and listed in <code>createMarket</code>. The pool does not call it. The hub does.</p>
<h2>Launch token</h2>
<p>The token being launched. You pass its address to <code>createLaunch</code>. It has to be one of the pool's two currencies.</p>
<h2>Quote token</h2>
<p>The other currency. Buys of the launch token spend the quote token.</p>
<h2>Exact input</h2>
<p>The trader names how much they will spend. The output is whatever the pool returns. These hooks reject the other kind of swap, where the trader names the output.</p>
<h2>Fee pip</h2>
<p>Uniswap's fee unit. 1,000,000 is 100%. 3,000 is 0.30%. 10,000 is 1%.</p>
<h2>Dynamic fee</h2>
<p>A pool setting that lets the hook change the fee. Band, milestones, floor, decay, calm, pioneer seats, dump weight, and drawdown need it.</p>
<h2>Trusted router</h2>
<p>The contract allowed to tell a hook which wallet is trading. TraderRouter is that contract. The stock Uniswap router is not, because anyone could put someone else's address in the data.</p>
<h2>Controller</h2>
<p>The wallet that calls <code>createLaunch</code>. The same wallet has to initialize the pool. With <code>TalosLaunch.open</code>, that contract is the controller. It cannot change the parameters afterward.</p>
<h2>attachHub</h2>
<p>A one-time call by the wallet that deployed a module. It points that module at one hub. It is not part of every pool, and it is not how you add a rule to a pool that already exists.</p>
<h2>Sqrt price</h2>
<p>Uniswap's way of storing a price: the square root of token1 per token0, in a fixed-point number. Band width, the twap band, the floor line, and the drawdown band are all measured on this number, not on a dollar price.</p>
""",
    },
    {
        "group": "Reference",
        "slug": "limits",
        "nav": "Limits",
        "kicker": "04 · Reference",
        "title": "Limits",
        "dek": "What these contracts do not promise.",
        "body": """
<p class="lead"><b>Read this before a launch.</b> The contracts are a starting implementation. They are unaudited.</p>
<ul>
  <li>Elysium mainnet, chain ID 99901, is the deployment. The addresses are on the Networks page. No other chain has these contracts. Do not treat any other address as Talos.</li>
  <li>Swaps are exact-input ERC-20 only. Use WETH, not native ETH. Tokens must not take a fee on transfer.</li>
  <li>A stack is at most eight modules. Order is fixed at registration.</li>
  <li>The highest fee override wins. There is no averaging.</li>
  <li>A module cannot return a custom before-swap delta through the hub.</li>
  <li>A module can pull tokens or relay a fee only while the hub is inside that module's callback for the pool being swapped. A pull has to be the swap's output token. A direct call reverts. A module you chose can still take what its own callback is allowed to take.</li>
  <li>Wallet caps and budgets follow the address the trusted router pins. They do not look at <code>tx.origin</code>.</li>
  <li>Conviction locks, stabilizer rebates, and buyer-share pots sit on the module, including when the pool's hook is the hub. <code>claim</code> and <code>claimRebate</code> work in both setups. Floor seed liquidity sits on the floor hook until the sponsor reclaims it. An empty sponsor is the controller.</li>
  <li>Nothing here is a promise that a similar idea has never been deployed. Audit the exact parameters you ship.</li>
</ul>
""",
    },
]


def href(slug: str) -> str:
    return "/docs/" if slug == "" else f"/docs/{slug}/"


def page_description(page: dict) -> str:
    dek = page["dek"]
    if "elysium" in dek.lower():
        return SITE_DESCRIPTION
    return dek


def social_meta(title: str, description: str, path: str) -> str:
    safe_title = html_lib.escape(title, quote=True)
    safe_description = html_lib.escape(description, quote=True)
    url = f"https://taloshook.xyz{path}"
    return f"""  <meta name="description" content="{safe_description}">
  <meta name="keywords" content="Talos, TalosHook, Uniswap v4, launch hook, Elysium, taloshook.xyz">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="Talos">
  <meta property="og:title" content="{safe_title}">
  <meta property="og:description" content="{safe_description}">
  <meta property="og:url" content="{url}">
  <meta property="og:image" content="{OG_IMAGE}">
  <meta property="og:image:secure_url" content="{OG_IMAGE}">
  <meta property="og:image:type" content="image/jpeg">
  <meta property="og:image:width" content="1280">
  <meta property="og:image:height" content="720">
  <meta property="og:image:alt" content="Bronze Talos on a colorful blueprint of a Roman forum">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="{safe_title}">
  <meta name="twitter:description" content="{safe_description}">
  <meta name="twitter:image" content="{OG_IMAGE}">
  <meta name="twitter:image:alt" content="Bronze Talos on a colorful blueprint of a Roman forum">
  <link rel="canonical" href="{url}">"""


def chrome(active: str) -> str:
    groups: list[tuple[str, list[dict]]] = []
    for page in PAGES:
        if not groups or groups[-1][0] != page["group"]:
            groups.append((page["group"], []))
        groups[-1][1].append(page)
    side = []
    options = []
    for name, pages in groups:
        side.append(f"<p>{name}</p>")
        for page in pages:
            on = " on" if page["slug"] == active else ""
            side.append(f'<a class="{on.strip()}" href="{href(page["slug"])}">{page["nav"]}</a>')
            selected = " selected" if page["slug"] == active else ""
            options.append(f'<option value="{href(page["slug"])}"{selected}>{page["nav"]}</option>')
    return f"""
<header class="top">
  <a class="brand" href="/">
    <img src="/assets/logo.jpg" alt="" width="32" height="32">
    Talos
  </a>
  <nav class="links">
    <a href="/">Home</a>
    <a href="/app/">App</a>
    <a class="on" href="/docs/">Docs</a>
  </nav>
  <a class="btn solid" href="/app/">Launch App</a>
</header>
<main class="doc-layout">
  <nav class="side">{''.join(side)}</nav>
  <article class="doc">
    <select class="doc-jump" aria-label="Docs pages" onchange="location.href=this.value">{''.join(options)}</select>
"""


def main() -> None:
    if ROOT.exists():
        for path in ROOT.rglob("*"):
            if path.is_file():
                path.unlink()
    for index, page in enumerate(PAGES):
        nxt = PAGES[index + 1] if index + 1 < len(PAGES) else None
        nxt_html = ""
        if nxt:
            nxt_html = f'<a class="next" href="{href(nxt["slug"])}"><span>Next</span><b>{nxt["title"]}</b><p>{nxt["dek"]}</p></a>'
        html = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{html_lib.escape(page["title"])} — Docs · Talos</title>
{social_meta(page["title"] + " — Docs · Talos", page_description(page), href(page["slug"]))}
  <link rel="stylesheet" href="/styles.css">
</head>
<body class="blueprint">
{chrome(page["slug"])}
    <p class="kicker">{page["kicker"]}</p>
    <h1>{page["title"]}</h1>
    <p class="dek">{page["dek"]}</p>
    {page["body"]}
    {nxt_html}
  </article>
</main>
<footer class="foot">
  <div><strong>Talos</strong><div><a href="https://taloshook.xyz">taloshook.xyz</a></div></div>
  <nav><a href="/">Home</a><a href="/app/">App</a><a href="/docs/quick-start/">Quick start</a><a href="/admin/">Admin</a></nav>
</footer>
</body>
</html>
"""
        dest = ROOT / "index.html" if page["slug"] == "" else ROOT / page["slug"] / "index.html"
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(html)
        print(dest)


if __name__ == "__main__":
    main()
