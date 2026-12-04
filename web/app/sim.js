const CHAINS = [
  { id: "elysium", name: "Elysium", kind: "First launch · 99901", quote: "HYPE", rate: 40 },
  { id: "elysium-test", name: "Elysium testnet", kind: "Rehearsal · 99801", quote: "HYPE", rate: 40 },
  { id: "ethereum", name: "Ethereum", kind: "Compatible · 1", quote: "ETH", rate: 1900 },
  { id: "base", name: "Base", kind: "Compatible · 8453", quote: "ETH", rate: 1900 },
  { id: "arbitrum", name: "Arbitrum", kind: "Compatible · 42161", quote: "ETH", rate: 1900 },
  { id: "optimism", name: "Optimism", kind: "Compatible · 10", quote: "ETH", rate: 1900 },
  { id: "unichain", name: "Unichain", kind: "Compatible · 130", quote: "ETH", rate: 1900 },
  { id: "bnb", name: "BNB Chain", kind: "Compatible · 56", quote: "BNB", rate: 600 },
  { id: "polygon", name: "Polygon", kind: "Compatible · 137", quote: "POL", rate: 0.5 }
];

const HOOK_LIST = [
  ["wave", "Wave"],
  ["milestone", "Milestones"],
  ["twap", "Twap guard"],
  ["floor", "Floor"],
  ["cohort", "Cohort cap"],
  ["split", "Split"],
  ["band", "Band fee"],
  ["refill", "Refill"],
  ["conviction", "Lock"],
  ["stabilizer", "Stabilizer"],
  ["delay", "Sell delay"],
  ["decay", "Decay fee"],
  ["clip", "Clip size"],
  ["share", "Buyer share"],
  ["leash", "Circulation"]
];

const DEFAULTS = {
  quote: 100,
  token: 1e9,
  poolFee: 0.003,
  scenario: "meme",
  hooks: { wave: true, milestone: true, twap: true, floor: true, cohort: false, split: true, band: true, refill: false, conviction: false, stabilizer: false, delay: false, decay: false, clip: false, share: false, leash: false },
  openDays: 4,
  openAt: 25,
  matureAt: 80,
  launchFee: 0.06,
  openFee: 0.012,
  matureFee: 0.003,
  maxMove: 0.12,
  stride: 7,
  bandBase: 0.003,
  bandMax: 0.08,
  bandWidth: 5000,
  floorPrice: 2,
  graduateAt: 50,
  floorFee: 0.02,
  floorMature: 0.003,
  dailyCap: 8e6,
  endCap: 8e7,
  cohortWindow: 90,
  wallets: 10,
  dailyBudget: 1,
  refillFee: 0.01,
  splitFee: 0.03,
  lockDays: 30,
  lockFee: 0.01,
  lockMin: 0.002,
  surcharge: 0.02,
  rebateFee: 0.02,
  stabWindow: 3,
  delayDays: 30,
  decayDays: 80,
  decayStart: 0.08,
  decayEnd: 0.003,
  clipBuy: 8,
  clipSell: 5e7,
  shareFee: 0.05,
  leashMultiple: 1,
  leashSeed: 5e7
};

let state = structuredClone(DEFAULTS);
let chain = CHAINS[0];
let result = null;

const $ = (id) => document.getElementById(id);

function money(quote) {
  const sign = quote < 0 ? "−" : "";
  const n = Math.abs(quote) * chain.rate;
  if (n >= 1e6) return `${sign}$${(n / 1e6).toFixed(2)}M`;
  if (n >= 1e3) return `${sign}$${(n / 1e3).toFixed(1)}k`;
  return `${sign}$${n.toFixed(0)}`;
}
function qty(n) {
  if (!Number.isFinite(n) || Math.abs(n) < 1e-8) return "0";
  if (n >= 1e9) return `${(n / 1e9).toFixed(2)}B`;
  if (n >= 1e6) return `${(n / 1e6).toFixed(2)}M`;
  if (n >= 1e3) return `${(n / 1e3).toFixed(2)}k`;
  if (n >= 100) return n.toFixed(0);
  if (n >= 1) return n.toFixed(2);
  return n.toPrecision(2);
}
function multiple(price, start) {
  const x = price / start;
  return `${x.toFixed(2)}×`;
}
function priceText(n) {
  if (!Number.isFinite(n) || Math.abs(n) < 1e-8) return "0";
  if (n >= 1) return n.toLocaleString(undefined, { maximumFractionDigits: 4 });
  if (n >= 0.0001) return n.toPrecision(4);
  const [mantissa, exponent] = n.toExponential(2).split("e");
  const zeros = Math.abs(Number(exponent)) - 1;
  const digits = mantissa.replace(".", "").replace(/0+$/, "");
  const sub = String(zeros).replace(/\d/g, (digit) => "₀₁₂₃₄₅₆₇₈₉"[digit]);
  return `0.0${sub}${digits}`;
}

function read() {
  state.quote = Math.max(0.01, Number($("quote").value) || 0);
  state.token = Math.max(1, Number($("token").value) || 0);
  document.querySelectorAll("#rules input").forEach((el) => {
    const value = Number(el.value);
    if (el.id && Number.isFinite(value)) state[el.id] = value;
  });
}

function input() {
  return { ...state, hooks: { ...state.hooks } };
}

function pct(value) {
  return `${(value * 100).toFixed(2)}%`;
}

function formatRule(id, value) {
  if (["launchFee", "openFee", "matureFee", "bandBase", "bandMax", "floorFee", "floorMature", "splitFee", "refillFee", "lockFee", "lockMin", "surcharge", "rebateFee", "decayStart", "decayEnd", "shareFee"].includes(id)) {
    return pct(value);
  }
  if (id === "maxMove") return `${(value * 100).toFixed(0)}% of sqrt price`;
  if (id === "floorPrice" || id === "leashMultiple") return `${Number(value).toFixed(2)}×`;
  if (id === "bandWidth") return `${Number(value).toLocaleString()} bps`;
  return Number(value).toLocaleString();
}

function paint() {
  read();
  document.querySelectorAll("#rules input").forEach((el) => {
    const read = document.getElementById(`${el.id}-read`);
    if (read) read.textContent = formatRule(el.id, Number(el.value));
  });
  result = run(input());
  const h = result.hooked;
  const p = result.plain;
  $("open-price").textContent = `Starting price 1 TOKEN = ${priceText(result.start)} ${chain.quote}. Depth ${qty(state.quote)} ${chain.quote}.`;
  $("stats").innerHTML = [
    [multiple(h.price, result.start), `${multiple(p.price, result.start)} on the plain pool`, "End price"],
    [multiple(h.peak, result.start), `${multiple(p.peak, result.start)} peak on the plain pool`, "Peak"],
    [multiple(h.average, result.start), `${multiple(p.average, result.start)} average on the plain pool`, "Average"],
    [`${qty(h.refused)} ${chain.quote}`, "the story tried to trade this, and a hook said no", "Refused"]
  ].map(([big, sub, label]) => `<div class="stat"><b>${big}</b><em>${sub}</em><span>${label}</span></div>`).join("");
  $("pips").innerHTML = `<span>LP fees <strong>${qty(h.lpFees)} ${chain.quote}</strong> · plain ${qty(p.lpFees)}</span><span>hook takes <strong>${qty(Math.max(0, h.hookTake))} ${chain.quote}</strong></span><span>quote bought <strong>${qty(h.quoteBought)} ${chain.quote}</strong></span><span>last fee <strong>${pct(h.lastFee)}</strong></span>`;
  $("effects").innerHTML = effects(h, p);
  $("curve").innerHTML = `
    <div><h3>Day 0</h3>
      <div class="pair"><span>${chain.quote} reserve</span><b>${qty(state.quote)}</b></div>
      <div class="pair"><span>TOKEN reserve</span><b>${qty(state.token)}</b></div>
      <div class="pair"><span>price</span><b>${priceText(result.start)} ${chain.quote}</b></div>
    </div>
    <div><h3>Day 364 · with the hooks</h3>
      <div class="pair"><span>${chain.quote} reserve</span><b>${qty(h.q)} <span style="color:#8b93a8">/ ${qty(p.q)} plain</span></b></div>
      <div class="pair"><span>TOKEN reserve</span><b>${qty(h.t)} <span style="color:#8b93a8">/ ${qty(p.t)} plain</span></b></div>
      <div class="pair"><span>price</span><b>${priceText(h.price)} ${chain.quote}</b></div>
    </div>`;
  drawChart(result);
  drawBars(h.monthlyLp, h.monthlyHook);
  $("fine").textContent = `364 days, one exact-input swap each day. On chain, a rule that says no reverts the whole swap. This model shrinks that day's trade so the year can continue, and the refused amount is the part that would not have traded. Both lines chase the same story from their own price. The day's spend is a fraction of the opening depth, and no day moves more than 12% of a reserve unless you set a tighter clip. Fee hooks replace the pool fee: an override wins even when it is lower than the pool fee, and the highest override is the one charged. A hook take comes out of that swap's output, so split, the lock, the stabilizer, refill, and buyer share do not push the price by themselves. Sell delay leaves the tokens in the wallet and refuses the sell. The lock escrows the bought tokens on the hook. Dollars use a display rate of 1 ${chain.quote} = $${chain.rate}. That rate is not a market price. Buyback, calm fee, pioneer seats, dump weight, match chest, block quota, and drawdown fee are not in this model. This is not a quote from a chain.`;
}

function effects(h) {
  const hooks = state.hooks;
  const e = h.effects;
  const lines = [];
  const quote = chain.quote;
  if (!Object.values(hooks).some(Boolean)) {
    return `<p><strong>No hooks are on.</strong> Both lines are the plain pool, so they match. The LP fee is the pool fee on every swap.</p>`;
  }
  if (hooks.wave) {
    lines.push(`<p><strong>Wave.</strong> Buys are open the first ${state.openDays} days of every 8. ${e.wave.closedDays} buy days fell in a closed window and ${qty(e.wave.refused)} ${quote} of those buys were turned away. Sells are never closed by the wave.</p>`);
  }
  if (hooks.milestone) {
    const stage = ["launch", "open", "mature"][e.milestone.stage] || "launch";
    const unlocked = e.milestone.unlockDay >= 0
      ? `Sells unlocked on day ${e.milestone.unlockDay}, once ${qty(state.openAt)} ${quote} had been bought.`
      : `Sells are still locked. Bought volume finished at ${qty(e.milestone.volume)} ${quote}, under the ${qty(state.openAt)} ${quote} unlock.`;
    lines.push(`<p><strong>Milestones.</strong> ${unlocked} The year ended on the ${stage} fee. This hook overrode the fee on ${e.feeWins.milestone} swaps. A higher override from another fee hook wins on the other days.</p>`);
  }
  if (hooks.twap) {
    const move = ((1 + state.maxMove) ** 2 - 1) * 100;
    lines.push(`<p><strong>Twap guard.</strong> On chain, a swap whose end price leaves the band reverts. This model shrinks the day so the end price stays inside the band. The anchor starts at the open and stays fixed for ${state.stride} days, so every trade in that window shares it. When the stride elapses, the anchor becomes the last price that stayed inside the band, and the next window can walk one more band (${e.twap.steps} catch-ups). Inside one step the sqrt price can move ${(state.maxMove * 100).toFixed(0)}%, about ${move.toFixed(0)}% in the token price. ${e.twap.clipped} swaps were shrunk, refusing ${qty(e.twap.refused)} ${quote}.</p>`);
  }
  if (hooks.floor) {
    const fate = e.floor.graduated
      ? `The floor graduated on day ${e.floor.gradDay} after ${qty(e.floor.volume)} ${quote} of buys. The price limit lifted, and the fee became the mature fee.`
      : `The floor never graduated. Buys finished at ${qty(e.floor.volume)} ${quote}, under ${qty(state.graduateAt)} ${quote}. In this model the price is quote per token, so sells could not push it under ${Number(state.floorPrice).toFixed(2)}× the open.`;
    const floorWon = e.feeWins.floor;
    const floorFee = floorWon > 0
      ? `The floor fee was the one charged on ${floorWon} swaps.`
      : "The floor fee never won, because another fee hook was higher on those swaps.";
    lines.push(`<p><strong>Floor.</strong> ${fate} On chain a sell that would cross the line reverts. This model stopped those days at the line, which accounts for ${qty(e.floor.refused)} ${quote}. ${floorFee}</p>`);
  }
  if (hooks.band) {
    const ceiling = Math.max(state.bandBase, state.bandMax);
    lines.push(`<p><strong>Band fee.</strong> Distance is measured on sqrt price from the open, and the fee saturates at ${Number(state.bandWidth).toLocaleString()} bps. It charged ${pct(state.bandBase)} at the open and ${pct(ceiling)} at the ceiling. At the close the schedule says ${pct(e.band.last)}. It was the winning override on ${e.feeWins.band} swaps.</p>`);
  }
  if (hooks.split) {
    lines.push(`<p><strong>Split.</strong> ${pct(state.splitFee)} of each buy's tokens was paid to the recipients: ${qty(e.split.tokens)} TOKEN, worth about ${qty(e.split.quote)} ${quote} at the price after each buy. The pool price is unchanged by this cut. The buyer simply receives fewer tokens.</p>`);
  }
  if (hooks.cohort) {
    lines.push(`<p><strong>Cohort cap.</strong> ${state.wallets} wallets split each buy. Each wallet starts at ${qty(state.dailyCap)} TOKEN received and the cap widens to ${qty(Math.max(state.dailyCap, state.endCap))} over ${state.cohortWindow} days, then drops away. Selling does not lower the count. On chain a buy past the cap reverts. This model refused ${qty(e.cohort.refused)} ${quote} of those buys. A wallet can buy once a day in this model. On chain, a cooldown is a separate block gap you set at launch.</p>`);
  }
  if (hooks.refill) {
    lines.push(`<p><strong>Refill.</strong> Each of ${state.wallets} wallets can spend ${qty(state.dailyBudget)} ${quote} in a day, and the budget is full again the next day. On chain a buy over the remaining budget reverts. This model refused ${qty(e.refill.refused)} ${quote}. The treasury also took ${qty(e.refill.tokens)} TOKEN (${pct(state.refillFee)} of each buy). Sells do not spend the budget.</p>`);
  }
  if (hooks.conviction) {
    lines.push(`<p><strong>Lock.</strong> Buyers lock for ${state.lockDays} days. The fee falls from ${pct(state.lockFee)} with no lock toward ${pct(state.lockMin)} at 120 days, and the locked tokens stay in the hook until then. ${qty(e.conviction.stillLocked)} TOKEN still cannot be sold. The dump in this model comes from these buyers, so a locked balance cannot be the sell. Creator fees were about ${qty(e.conviction.taken)} ${quote}.</p>`);
  }
  if (hooks.stabilizer) {
    lines.push(`<p><strong>Stabilizer.</strong> A second swap the same way, within ${state.stabWindow} days, pays ${pct(state.surcharge)} of the tokens it receives into the pot (about ${qty(e.stabilizer.taken)} ${quote} at that swap's price). The next trade the other way accrues a rebate in the token it spends, up to ${pct(state.rebateFee)} of that input and never more than the pot (about ${qty(e.stabilizer.rebate)} ${quote}). The trader claims it in a separate call. The first swap after a quiet stretch only records the direction.</p>`);
  }
  if (hooks.delay) {
    lines.push(`<p><strong>Sell delay.</strong> A wallet that buys cannot sell for ${state.delayDays} days, and a later buy starts that clock over. A wallet that never bought is free to sell. This model follows the buyers, so ${qty(e.delay.refused)} ${quote} of selling waited on that clock.</p>`);
  }
  if (hooks.decay) {
    lines.push(`<p><strong>Decay fee.</strong> Buys start at ${pct(state.decayStart)} and fall in a straight line to ${pct(Math.min(state.decayEnd, state.decayStart))} over ${state.decayDays} days. Sells pay that floor from the first day. It was the winning override on ${e.feeWins.decay} swaps. An override replaces the pool fee even when the override is lower, and the highest override is the one charged.</p>`);
  }
  if (hooks.clip) {
    const clipNote = e.clip.refused > 0.001
      ? `${qty(e.clip.refused)} ${quote} was over the clip and did not trade.`
      : "Every swap this story attempted already fit under the clip, so the price path matches a pool without it. A faster story, or a lower clip, is what makes this rule bind.";
    lines.push(`<p><strong>Clip.</strong> On chain, one swap that spends more than ${qty(state.clipBuy)} ${quote} on a buy or ${qty(state.clipSell)} TOKEN on a sell reverts. It does not shrink. This model drops the overflow so the next day can trade again. ${clipNote}</p>`);
  }
  if (hooks.share) {
    lines.push(`<p><strong>Buyer share.</strong> ${pct(state.shareFee)} of the quote a seller receives goes into the pot. The pot finished at ${qty(e.share.pot)} ${quote}. Buyers claim in proportion to what they spent, and a claim burns their points. The cut does not move the pool price.</p>`);
  }
  if (hooks.leash) {
    lines.push(`<p><strong>Circulation.</strong> Buys can take ${qty(state.leashSeed)} TOKEN plus ${Number(state.leashMultiple).toFixed(2)} token for every token sellers put back. Bought ${qty(e.leash.bought)} against a closing room of ${qty(e.leash.cap)}. On chain a buy past that room reverts. This model refused ${qty(e.leash.refused)} ${quote}. Sells are never blocked by this rule.</p>`);
  }
  if (e.scaledDays > 0) {
    lines.push(`<p><strong>Stacked takes.</strong> On ${e.scaledDays} days the hook takes added up to more than the swap's output, so each take was scaled to fit. On chain that swap reverts. The lock escrows almost the whole buy, which crowds a split or a refill fee on that same output.</p>`);
  }
  return lines.join("");
}

function drawChart(data) {
  const w = 640;
  const h = 280;
  const pad = 28;
  const series = [data.hooked.prices, data.plain.prices];
  const all = series.flat();
  const min = Math.min(...all) * 0.92;
  const max = Math.max(...all) * 1.06;
  const x = (i) => pad + (i / (all.length / 2 - 1)) * (w - pad * 2);
  const y = (v) => h - pad - ((v - min) / Math.max(max - min, 1e-18)) * (h - pad * 2);
  const path = (prices) => prices.map((v, i) => `${i ? "L" : "M"}${x(i).toFixed(1)},${y(v).toFixed(1)}`).join(" ");
  const grid = [0, 1, 2, 3].map((i) => {
    const gy = pad + ((h - pad * 2) * i) / 3;
    const value = max - ((max - min) * i) / 3;
    return `<line x1="${pad}" y1="${gy}" x2="${w - pad}" y2="${gy}" stroke="rgba(28,36,71,.08)" /><text x="4" y="${gy + 4}" fill="#8b93a8" font-size="11">${multiple(value, data.start)}</text>`;
  }).join("");
  $("chart").innerHTML = `${grid}
    <path d="${path(data.plain.prices)}" fill="none" stroke="#1c2447" stroke-width="2" opacity=".55"/>
    <path class="hook-line" d="${path(data.hooked.prices)}" fill="none" stroke="#fe0087" stroke-width="2.5"/>
    <rect id="hit" x="0" y="0" width="${w}" height="${h}" fill="transparent"></rect>`;
  const hit = $("chart").querySelector("#hit");
  hit.addEventListener("mousemove", (event) => {
    const box = $("chart").getBoundingClientRect();
    const rel = (event.clientX - box.left) / box.width;
    const i = Math.max(0, Math.min(data.days - 1, Math.round(rel * (data.days - 1))));
    $("tip").classList.remove("hidden");
    $("tip").style.left = `${event.clientX - $("chart").parentElement.getBoundingClientRect().left}px`;
    $("tip").style.top = `${event.clientY - $("chart").parentElement.getBoundingClientRect().top}px`;
    $("tip").textContent = `Day ${i} · hooks ${multiple(data.hooked.prices[i], data.start)} · plain ${multiple(data.plain.prices[i], data.start)}`;
  });
  hit.addEventListener("mouseleave", () => $("tip").classList.add("hidden"));
}

function drawBars(lp, hook) {
  const lpBars = lp.map((value) => Math.max(0, value));
  const hookBars = hook.map((value) => Math.max(0, value));
  const max = Math.max(...lpBars, ...hookBars, 1e-9);
  const bars = lpBars.map((value, i) => {
    const hookValue = hookBars[i];
    const x = 28 + i * 50;
    const lpHeight = (value / max) * 120;
    const hookHeight = (hookValue / max) * 120;
    return `<rect x="${x}" y="${150 - lpHeight}" width="14" height="${lpHeight}" rx="4" fill="#2b46e8"><title>LP fees ${money(value)}</title></rect>
      <rect x="${x + 16}" y="${150 - hookHeight}" width="14" height="${hookHeight}" rx="4" fill="#fe0087"><title>Hook takes ${money(hookValue)}</title></rect>`;
  }).join("");
  $("bars").innerHTML = bars;
}

function rules() {
  const rows = [];
  const quote = chain.quote;
  if (state.hooks.wave) rows.push(slider("openDays", "Open days in each 8-day cycle", state.openDays, 1, 7, 1));
  if (state.hooks.milestone) {
    rows.push(slider("openAt", `Quote bought before sells unlock (${quote})`, state.openAt, 5, 400, 1));
    rows.push(slider("matureAt", `Quote bought before the mature fee (${quote})`, state.matureAt, 10, 800, 1));
    rows.push(slider("launchFee", "Fee while sells are locked", state.launchFee, 0, 0.2, 0.001));
    rows.push(slider("openFee", "Fee after sells unlock", state.openFee, 0, 0.1, 0.001));
    rows.push(slider("matureFee", "Fee after the mature volume", state.matureFee, 0, 0.05, 0.001));
  }
  if (state.hooks.twap) {
    rows.push(slider("maxMove", "Sqrt-price band around the anchor", state.maxMove, 0.02, 1, 0.01));
    rows.push(slider("stride", "Days before the anchor steps forward", state.stride, 1, 30, 1));
  }
  if (state.hooks.floor) {
    rows.push(slider("floorPrice", "Sell floor, as a multiple of the open price", state.floorPrice, 0.4, 6, 0.1));
    rows.push(slider("graduateAt", `Quote bought before the floor lifts (${quote})`, state.graduateAt, 10, 2000, 10));
    rows.push(slider("floorFee", "Fee before graduation", state.floorFee, 0, 0.2, 0.001));
    rows.push(slider("floorMature", "Fee after graduation", state.floorMature, 0, 0.05, 0.001));
  }
  if (state.hooks.band) {
    rows.push(slider("bandBase", "Fee at the opening price", state.bandBase, 0, 0.1, 0.001));
    rows.push(slider("bandMax", "Fee once sqrt price leaves the band", state.bandMax, 0, 0.2, 0.001));
    rows.push(slider("bandWidth", "Sqrt distance where the fee hits the ceiling", state.bandWidth, 500, 15000, 100));
  }
  if (state.hooks.split) rows.push(slider("splitFee", "Share of bought tokens paid to recipients", state.splitFee, 0, 0.2, 0.001));
  if (state.hooks.cohort || state.hooks.refill) rows.push(slider("wallets", "Wallets sharing each day's buy", state.wallets, 1, 40, 1));
  if (state.hooks.cohort) {
    rows.push(slider("dailyCap", "Tokens one wallet can have bought at the start", state.dailyCap, 1e6, 2e8, 1e6));
    rows.push(slider("endCap", "Tokens one wallet can have bought at the end of the window", state.endCap, 1e6, 5e8, 1e6));
    rows.push(slider("cohortWindow", "Days until the cap drops away", state.cohortWindow, 7, 364, 1));
  }
  if (state.hooks.refill) {
    rows.push(slider("dailyBudget", `Quote one wallet can spend in a day (${quote})`, state.dailyBudget, 0.1, 20, 0.1));
    rows.push(slider("refillFee", "Share of bought tokens paid to the treasury", state.refillFee, 0, 0.1, 0.005));
  }
  if (state.hooks.conviction) {
    rows.push(slider("lockDays", "Days buyers lock the tokens they just bought", state.lockDays, 0, 180, 1));
    rows.push(slider("lockFee", "Fee on a buy that does not lock", state.lockFee, 0, 0.1, 0.001));
    rows.push(slider("lockMin", "Fee on a buy locked for 120 days", state.lockMin, 0, 0.05, 0.001));
  }
  if (state.hooks.stabilizer) {
    rows.push(slider("surcharge", "Surcharge when the next swap goes the same way", state.surcharge, 0, 0.2, 0.005));
    rows.push(slider("rebateFee", "Rebate the other direction can claim back", state.rebateFee, 0, 0.2, 0.005));
    rows.push(slider("stabWindow", "Days that still count as the same burst", state.stabWindow, 1, 14, 1));
  }
  if (state.hooks.delay) rows.push(slider("delayDays", "Days after a buy before that wallet can sell", state.delayDays, 1, 180, 1));
  if (state.hooks.decay) {
    rows.push(slider("decayStart", "Buy fee on day 0", state.decayStart, 0.005, 0.25, 0.005));
    rows.push(slider("decayEnd", "Fee that buys fall toward, and that sells pay", state.decayEnd, 0, 0.05, 0.001));
    rows.push(slider("decayDays", "Days for the buy fee to reach that floor", state.decayDays, 5, 364, 1));
  }
  if (state.hooks.clip) {
    rows.push(slider("clipBuy", `Most quote one buy can spend (${quote})`, state.clipBuy, 0.5, 80, 0.5));
    rows.push(slider("clipSell", "Most launch tokens one sell can spend", state.clipSell, 1e6, 5e8, 1e6));
  }
  if (state.hooks.share) rows.push(slider("shareFee", "Share of sell proceeds that go to buyers", state.shareFee, 0.005, 0.25, 0.005));
  if (state.hooks.leash) {
    rows.push(slider("leashSeed", "Tokens buys may take before any sell", state.leashSeed, 1e6, 5e8, 1e6));
    rows.push(slider("leashMultiple", "Tokens buys may take per token sold", state.leashMultiple, 1, 4, 0.1));
  }
  $("rules").innerHTML = rows.length ? `<h3>The rules</h3>${rows.join("")}` : "";
  $("rules").querySelectorAll("input").forEach((el) => el.addEventListener("input", paint));
}

function slider(id, label, value, min, max, step) {
  return `<label class="rule"><span>${label}<b id="${id}-read">${Number(value).toLocaleString()}</b></span><input id="${id}" type="range" min="${min}" max="${max}" step="${step}" value="${value}"></label>`;
}

function renderStack() {
  $("stack").innerHTML = HOOK_LIST.map(([id, name]) => `<button type="button" data-hook="${id}" class="${state.hooks[id] ? "on" : ""}">${name}</button>`).join("");
}

function renderChains() {
  window.chain = chain;
  $("chain-menu").innerHTML = CHAINS.map((item) => `<button type="button" data-chain="${item.id}" class="${item.id === chain.id ? "on" : ""}">${item.name}<small>${item.kind}</small></button>`).join("");
  $("chain-btn").textContent = chain.name;
  $("quote-unit").textContent = chain.quote;
}

function boot() {
  renderChains();
  renderStack();
  rules();
  paint();
}

$("chain-btn").addEventListener("click", () => {
  $("chain-menu").classList.toggle("open");
  $("chain-btn").setAttribute("aria-expanded", String($("chain-menu").classList.contains("open")));
});
$("chain-menu").addEventListener("click", (event) => {
  const button = event.target.closest("button[data-chain]");
  if (!button) return;
  chain = CHAINS.find((item) => item.id === button.dataset.chain);
  $("chain-menu").classList.remove("open");
  $("chain-btn").setAttribute("aria-expanded", "false");
  renderChains();
  rules();
  paint();
  const url = new URL(location.href);
  url.searchParams.set("chain", chain.id);
  url.searchParams.set("tab", $("tab-live").getAttribute("aria-pressed") === "true" ? "live" : "simulate");
  history.replaceState(null, "", url);
  document.dispatchEvent(new CustomEvent("talos-chain"));
});
$("fees").addEventListener("click", (event) => {
  const button = event.target.closest("button[data-fee]");
  if (!button) return;
  state.poolFee = Number(button.dataset.fee);
  $("fees").querySelectorAll("button").forEach((item) => item.setAttribute("aria-pressed", String(item === button)));
  paint();
});
$("stories").addEventListener("click", (event) => {
  const button = event.target.closest("button[data-story]");
  if (!button) return;
  state.scenario = button.dataset.story;
  $("stories").querySelectorAll("button").forEach((item) => item.setAttribute("aria-pressed", String(item === button)));
  paint();
});
$("stack").addEventListener("click", (event) => {
  const button = event.target.closest("button[data-hook]");
  if (!button) return;
  const id = button.dataset.hook;
  state.hooks[id] = !state.hooks[id];
  button.classList.toggle("on", state.hooks[id]);
  rules();
  paint();
});
$("quote").addEventListener("input", paint);
$("token").addEventListener("input", paint);
$("reset").addEventListener("click", () => {
  state = structuredClone(DEFAULTS);
  chain = CHAINS[0];
  $("quote").value = state.quote;
  $("token").value = state.token;
  $("fees").querySelectorAll("button").forEach((item) => item.setAttribute("aria-pressed", item.dataset.fee === "0.003"));
  $("stories").querySelectorAll("button").forEach((item) => item.setAttribute("aria-pressed", item.dataset.story === "meme"));
  renderChains();
  renderStack();
  rules();
  paint();
});
function setTab(tab) {
  const live = tab === "live";
  $("live").classList.toggle("hidden", !live);
  $("simulate").classList.toggle("hidden", live);
  $("tab-live").setAttribute("aria-pressed", String(live));
  $("tab-sim").setAttribute("aria-pressed", String(!live));
  const url = new URL(location.href);
  url.searchParams.set("tab", tab);
  url.searchParams.set("chain", chain.id);
  history.replaceState(null, "", url);
  document.dispatchEvent(new CustomEvent("talos-tab"));
}
$("tab-live").addEventListener("click", () => setTab("live"));
$("tab-sim").addEventListener("click", () => setTab("simulate"));
const params = new URLSearchParams(location.search);
const asked = CHAINS.find((item) => item.id === params.get("chain"));
if (asked) chain = asked;
if (params.get("tab") === "live") $("tab-live").click();
boot();
