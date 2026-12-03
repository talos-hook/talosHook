// One exact-input swap per day, for 364 days, on a constant-product pool.
// The same story is run twice: with the selected hooks, and as a plain pool.
// Fee hooks override the pool fee. The highest override is the one charged.
// A hook take comes out of that swap's output. It does not add a second move to the reserves.
// This is a model of the rules, not a quote from a chain.

const DAYS = 364;
const DAY_IMPACT = 0.12;

function clamp(n, lo, hi) {
  return Math.min(hi, Math.max(lo, n));
}

function scenarioTarget(kind, t) {
  if (kind === "meme") {
    const peak = 0.16;
    if (t < peak) return 1 + 9 * Math.sin((t / peak) * Math.PI / 2);
    const fall = (t - peak) / (1 - peak);
    return 0.45 + 9.5 * Math.pow(0.12, fall);
  }
  if (kind === "roller") {
    return Math.max(0.35, 1.15 + 1.7 * Math.sin(t * Math.PI * 2) + 0.85 * Math.sin(t * Math.PI * 5.5));
  }
  return 1 + 2.4 * t;
}

function turnoverFor(kind, t) {
  if (kind === "meme") return 0.045 + 0.42 * Math.exp(-Math.pow((t - 0.16) / 0.07, 2));
  if (kind === "roller") return 0.05 + 0.08 * Math.abs(Math.sin(t * Math.PI * 4));
  return 0.055;
}

function buy(q, t, dq, fee) {
  if (!(dq > 1e-12)) return { q, t, out: 0, feeQuote: 0 };
  const f = clamp(fee, 0, 0.99);
  const x = dq * (1 - f);
  const out = (t * x) / (q + x);
  return { q: q + dq, t: Math.max(t - out, 1e-18), out, feeQuote: dq * f };
}

function sell(q, t, dt, fee) {
  if (!(dt > 1e-12)) return { q, t, out: 0, feeTokens: 0 };
  const f = clamp(fee, 0, 0.99);
  const x = dt * (1 - f);
  const out = (q * x) / (t + x);
  return { q: Math.max(q - out, 1e-18), t: t + dt, out, feeTokens: dt * f };
}

function solveBuy(q, t, fee, priceTarget) {
  if (!(priceTarget > q / t)) return 0;
  let lo = 0;
  let hi = Math.max(q, 1);
  for (let i = 0; i < 24 && buy(q, t, hi, fee).q / buy(q, t, hi, fee).t < priceTarget; i += 1) hi *= 2;
  for (let i = 0; i < 46; i += 1) {
    const mid = (lo + hi) / 2;
    if (buy(q, t, mid, fee).q / buy(q, t, mid, fee).t < priceTarget) lo = mid;
    else hi = mid;
  }
  return lo;
}

function solveSell(q, t, fee, priceTarget) {
  if (!(priceTarget < q / t)) return 0;
  let lo = 0;
  let hi = t * 0.5;
  for (let i = 0; i < 24 && sell(q, t, hi, fee).q / sell(q, t, hi, fee).t > priceTarget; i += 1) hi = Math.min(t * 0.98, hi * 2);
  for (let i = 0; i < 46; i += 1) {
    const mid = (lo + hi) / 2;
    if (sell(q, t, mid, fee).q / sell(q, t, mid, fee).t > priceTarget) lo = mid;
    else hi = mid;
  }
  return lo;
}

function buyForOut(q, t, fee, outTarget) {
  if (!(outTarget > 1e-12)) return 0;
  if (outTarget >= t * 0.999999) return Infinity;
  const f = clamp(fee, 0, 0.99);
  const x = (outTarget * q) / (t - outTarget);
  return x / (1 - f);
}

function sqrtPrice(price) {
  return 1 / Math.sqrt(price);
}

function bandFeeAt(price, openPrice, base, max, widthBps) {
  const anchor = sqrtPrice(openPrice);
  const here = sqrtPrice(price);
  if (!(anchor > 0) || here === anchor) return base;
  const distance = Math.abs(here - anchor);
  const limit = (anchor * widthBps) / 10000;
  if (!(limit > 0) || distance >= limit) return max;
  return base + ((max - base) * distance) / limit;
}

function decayBuyFee(day, span, start, end) {
  if (!(span > 0) || day <= 0) return start;
  if (day >= span) return end;
  return start - ((start - end) * day) / span;
}

function blankEffects() {
  return {
    wave: { refused: 0, closedDays: 0 },
    milestone: { refused: 0, stage: 0, volume: 0, unlockDay: -1 },
    twap: { refused: 0, clipped: 0, steps: 0 },
    floor: { refused: 0, graduated: false, gradDay: -1, volume: 0 },
    band: { last: 0, wins: 0 },
    split: { tokens: 0, quote: 0 },
    cohort: { refused: 0 },
    refill: { refused: 0, tokens: 0, quote: 0 },
    conviction: { refused: 0, taken: 0, stillLocked: 0 },
    stabilizer: { taken: 0, rebate: 0 },
    delay: { refused: 0 },
    decay: { last: 0, wins: 0 },
    clip: { refused: 0 },
    share: { pot: 0 },
    leash: { refused: 0, bought: 0, sold: 0, cap: 0 },
    feeWins: { pool: 0, band: 0, milestone: 0, floor: 0, decay: 0 },
    scaledDays: 0
  };
}

function runPool(input, hooksOn) {
  const hooks = hooksOn ? input.hooks : {};
  const on = (id) => Boolean(hooks[id]);
  let q = input.quote;
  let t = input.token;
  const openPrice = q / t;
  const effects = blankEffects();
  const monthlyLp = new Array(12).fill(0);
  const monthlyHook = new Array(12).fill(0);
  const prices = [];
  let peak = openPrice;
  let priceSum = 0;
  let lpFees = 0;
  let hookTake = 0;
  let refused = 0;
  let quoteBought = 0;
  let tokensBought = 0;
  let tokensSold = 0;
  let lastFee = clamp(input.poolFee, 0, 0.99);
  let lastSource = "pool";

  let milestoneVolume = 0;
  let milestoneStage = 0;
  let milestoneUnlock = -1;
  let floorVolume = 0;
  let graduated = false;
  let gradDay = -1;
  const wallets = Math.max(1, Math.round(input.wallets || 10));
  let walletBought = 0;
  let circBought = 0;
  let circSold = 0;
  let anchorPrice = openPrice;
  let anchorDay = 0;
  let twapSteps = 0;
  let held = 0;
  let unlockDay = 0;
  let boughtOnce = false;
  const escrow = [];
  let potToken = 0;
  let potQuote = 0;
  let lastSide = "";
  let lastSideDay = -1;
  const followBuyers = on("delay") || on("conviction");

  function month(day) {
    return Math.min(11, Math.floor(day / 30.333));
  }

  function release(day) {
    let i = 0;
    while (i < escrow.length) {
      if (day >= escrow[i].day) {
        held += escrow[i].amount;
        escrow.splice(i, 1);
      } else i += 1;
    }
  }

  function sellable(day) {
    release(day);
    if (!followBuyers) return Infinity;
    if (on("delay") && boughtOnce && day < unlockDay) return 0;
    return held;
  }

  for (let day = 0; day < DAYS; day += 1) {
    release(day);
    const progress = day / (DAYS - 1);
    const target = openPrice * scenarioTarget(input.scenario, progress);
    const price = q / t;
    const budget = input.quote * turnoverFor(input.scenario, progress);
    const up = target > price * 1.002;
    const down = target < price * 0.998;
    let catchUp = false;
    if (on("twap")) {
      const stride = Math.max(1, Math.round(input.stride || 1));
      const b = clamp(input.maxMove, 0, 4);
      if (day - anchorDay >= stride) {
        const upper = anchorPrice * (1 + b) * (1 + b);
        const lower = anchorPrice / ((1 + b) * (1 + b));
        if (price <= upper * 1.000001 && price >= lower * 0.999999) catchUp = true;
      }
    }

    const start = clamp(input.decayStart, 0, 0.99);
    const end = clamp(Math.min(input.decayEnd, start), 0, 0.99);
    const span = Math.max(1, input.decayDays || 1);
    const openAt = Math.max(0.0001, Number(input.openAt) || 0);
    const matureAt = Math.max(openAt + 0.0001, Number(input.matureAt) || 0);

    const offers = [];
    if (on("band")) {
      const base = clamp(input.bandBase, 0, 0.99);
      const max = Math.max(base, clamp(input.bandMax, 0, 0.99));
      offers.push(["band", bandFeeAt(price, openPrice, base, max, Math.max(1, input.bandWidth || 1))]);
    }
    if (on("milestone")) {
      const schedule = [input.launchFee, input.openFee, input.matureFee].map((fee) => clamp(fee, 0, 0.99));
      offers.push(["milestone", schedule[milestoneStage] || 0]);
    }
    if (on("floor")) offers.push(["floor", clamp(graduated ? input.floorMature : input.floorFee, 0, 0.99)]);
    if (on("decay")) offers.push(["decay", clamp(up ? decayBuyFee(day, span, start, end) : end, 0, 0.99)]);

    let fee = clamp(input.poolFee, 0, 0.99);
    let source = "pool";
    if (offers.length) {
      source = offers[0][0];
      fee = offers[0][1];
      for (const offer of offers) {
        if (offer[1] > fee) {
          fee = offer[1];
          source = offer[0];
        }
      }
    }

    let dq = 0;
    let dt = 0;
    if (up) {
      dq = Math.min(budget, q * DAY_IMPACT, solveBuy(q, t, fee, target));
      if (on("wave") && day % 8 >= clamp(input.openDays, 1, 7)) {
        effects.wave.closedDays += 1;
        effects.wave.refused += dq;
        refused += dq;
        dq = 0;
      }
      if (dq > 0 && on("clip")) {
        const cap = Math.max(0, input.clipBuy);
        if (dq > cap) {
          effects.clip.refused += dq - cap;
          refused += dq - cap;
          dq = cap;
        }
      }
      if (dq > 0 && on("refill")) {
        const cap = Math.max(0, input.dailyBudget) * wallets;
        if (dq > cap) {
          effects.refill.refused += dq - cap;
          refused += dq - cap;
          dq = cap;
        }
      }
      if (dq > 0 && on("cohort")) {
        const window = Math.max(1, input.cohortWindow || 1);
        const startCap = Math.max(0, input.dailyCap);
        const endCap = Math.max(startCap, input.endCap || startCap);
        const cap = day >= window ? Infinity : startCap + ((endCap - startCap) * day) / window;
        const room = cap === Infinity ? Infinity : Math.max(0, cap - walletBought) * wallets;
        const limited = Math.min(dq, buyForOut(q, t, fee, room));
        if (limited < dq) {
          effects.cohort.refused += dq - limited;
          refused += dq - limited;
          dq = limited;
        }
      }
      if (dq > 0 && on("leash")) {
        const mult = Math.max(1, input.leashMultiple || 1);
        const room = Math.max(0, circSold * mult + Math.max(0, input.leashSeed) - circBought);
        const limited = Math.min(dq, buyForOut(q, t, fee, room));
        if (limited < dq) {
          effects.leash.refused += dq - limited;
          refused += dq - limited;
          dq = limited;
        }
      }
      if (dq > 0 && on("twap")) {
        const b = clamp(input.maxMove, 0, 4);
        const edge = anchorPrice * (1 + b) * (1 + b);
        const limited = Math.min(dq, solveBuy(q, t, fee, edge));
        if (limited < dq - 1e-9) {
          effects.twap.refused += dq - limited;
          effects.twap.clipped += 1;
          refused += dq - limited;
          dq = limited;
        }
      }
    } else if (down) {
      dt = Math.min(budget / Math.max(price, 1e-18), t * DAY_IMPACT, solveSell(q, t, fee, target));
      if (on("milestone") && milestoneStage === 0) {
        effects.milestone.refused += dt * price;
        refused += dt * price;
        dt = 0;
      }
      if (dt > 0 && on("clip")) {
        const cap = Math.max(0, input.clipSell);
        if (dt > cap) {
          effects.clip.refused += (dt - cap) * price;
          refused += (dt - cap) * price;
          dt = cap;
        }
      }
      if (dt > 0 && on("floor") && !graduated) {
        const floor = openPrice * Math.max(0.01, input.floorPrice || 0.8);
        const limited = Math.min(dt, solveSell(q, t, fee, floor));
        if (limited < dt) {
          effects.floor.refused += (dt - limited) * price;
          refused += (dt - limited) * price;
          dt = limited;
        }
      }
      if (dt > 0 && on("twap")) {
        const b = clamp(input.maxMove, 0, 4);
        const edge = anchorPrice / ((1 + b) * (1 + b));
        const limited = Math.min(dt, solveSell(q, t, fee, edge));
        if (limited < dt - 1e-12) {
          effects.twap.refused += (dt - limited) * price;
          effects.twap.clipped += 1;
          refused += (dt - limited) * price;
          dt = limited;
        }
      }
      if (dt > 0 && followBuyers) {
        const free = sellable(day);
        if (dt > free) {
          const delayed = on("delay") && (!boughtOnce || day < unlockDay);
          const who = delayed || !on("conviction") ? "delay" : "conviction";
          effects[who].refused += (dt - free) * price;
          refused += (dt - free) * price;
          dt = Math.max(0, free);
        }
      }
    }

    const burstWindow = Math.max(1, input.stabWindow || 1);
    const fresh = lastSide === "" || day - lastSideDay > burstWindow;
    const side = dq > 0 ? "buy" : dt > 0 ? "sell" : "";
    const burst = side !== "" && !fresh && side === lastSide;
    const counter = side !== "" && !fresh && side !== lastSide;

    if (dq > 1e-12) {
      const traded = buy(q, t, dq, fee);
      q = traded.q;
      t = traded.t;
      const px = q / t;
      const m = month(day);
      lpFees += traded.feeQuote;
      monthlyLp[m] += traded.feeQuote;
      quoteBought += dq;
      tokensBought += traded.out;
      lastFee = fee;
      lastSource = source;
      effects.feeWins[source] += 1;

      const parts = [];
      if (on("split")) parts.push(["split", traded.out * clamp(input.splitFee, 0, 0.99)]);
      if (on("refill")) parts.push(["refill", traded.out * clamp(input.refillFee, 0, 0.99)]);
      if (on("conviction")) {
        const maxFee = clamp(input.lockFee, 0, 0.99);
        const minFee = clamp(Math.min(input.lockMin, maxFee), 0, 0.99);
        const lockDays = clamp(input.lockDays || 0, 0, 3650);
        const maxLock = 120;
        const rate = lockDays <= 0 ? maxFee : maxFee - ((maxFee - minFee) * Math.min(lockDays, maxLock)) / maxLock;
        const feeTokens = traded.out * rate;
        parts.push(["convictionFee", feeTokens]);
        if (lockDays > 0) parts.push(["convictionEscrow", Math.max(0, traded.out - feeTokens)]);
      }
      if (on("stabilizer") && burst) parts.push(["stabilizer", traded.out * clamp(input.surcharge, 0, 0.99)]);

      let sum = 0;
      for (const part of parts) sum += part[1];
      const scale = sum > traded.out && sum > 0 ? traded.out / sum : 1;
      if (scale < 0.999) effects.scaledDays += 1;
      let taken = 0;
      let escrowed = 0;
      for (const [name, amount] of parts) {
        const cut = amount * scale;
        taken += cut;
        if (name === "split") {
          effects.split.tokens += cut;
          effects.split.quote += cut * px;
        } else if (name === "refill") {
          effects.refill.tokens += cut;
          effects.refill.quote += cut * px;
        } else if (name === "convictionFee") {
          effects.conviction.taken += cut * px;
        } else if (name === "convictionEscrow") {
          escrowed += cut;
          const lockDays = clamp(input.lockDays || 0, 0, 3650);
          escrow.push({ day: day + lockDays, amount: cut });
        } else if (name === "stabilizer") {
          potToken += cut;
          effects.stabilizer.taken += cut * px;
        }
      }
      const kept = Math.max(0, traded.out - taken);
      if (followBuyers) {
        held += kept;
        boughtOnce = true;
        if (on("delay")) unlockDay = day + Math.max(1, input.delayDays || 1);
      }
      hookTake += taken * px;
      monthlyHook[m] += taken * px;

      if (on("stabilizer") && counter) {
        const rebate = Math.min(potQuote, dq * clamp(input.rebateFee, 0, 0.99));
        potQuote -= rebate;
        effects.stabilizer.rebate += rebate;
        hookTake -= rebate;
        monthlyHook[m] -= rebate;
      }

      if (on("milestone")) {
        milestoneVolume += dq;
        const next = milestoneVolume >= matureAt ? 2 : milestoneVolume >= openAt ? 1 : 0;
        if (milestoneStage === 0 && next > 0 && milestoneUnlock < 0) milestoneUnlock = day;
        milestoneStage = next;
      }
      if (on("floor")) {
        floorVolume += dq;
        if (!graduated && floorVolume >= input.graduateAt) {
          graduated = true;
          gradDay = day;
        }
      }
      if (on("cohort")) walletBought += traded.out / wallets;
      if (on("leash")) circBought += traded.out;
    } else if (dt > 1e-12) {
      const traded = sell(q, t, dt, fee);
      q = traded.q;
      t = traded.t;
      const px = q / t;
      const m = month(day);
      const feeQuote = traded.feeTokens * px;
      lpFees += feeQuote;
      monthlyLp[m] += feeQuote;
      tokensSold += dt;
      lastFee = fee;
      lastSource = source;
      effects.feeWins[source] += 1;
      if (followBuyers) held = Math.max(0, held - dt);

      let quoteCuts = 0;
      const cuts = [];
      if (on("share")) cuts.push(["share", traded.out * clamp(input.shareFee, 0, 0.99)]);
      if (on("stabilizer") && burst) cuts.push(["stabilizer", traded.out * clamp(input.surcharge, 0, 0.99)]);
      let sum = 0;
      for (const cut of cuts) sum += cut[1];
      const scale = sum > traded.out && sum > 0 ? traded.out / sum : 1;
      if (scale < 0.999) effects.scaledDays += 1;
      for (const [name, amount] of cuts) {
        const cut = amount * scale;
        quoteCuts += cut;
        if (name === "share") effects.share.pot += cut;
        else {
          potQuote += cut;
          effects.stabilizer.taken += cut;
        }
      }
      hookTake += quoteCuts;
      monthlyHook[m] += quoteCuts;

      if (on("stabilizer") && counter) {
        const rebateTokens = Math.min(potToken, dt * clamp(input.rebateFee, 0, 0.99));
        potToken -= rebateTokens;
        const rebateQuote = rebateTokens * px;
        effects.stabilizer.rebate += rebateQuote;
        hookTake -= rebateQuote;
        monthlyHook[m] -= rebateQuote;
      }
      if (on("leash")) circSold += dt;
    }

    if (side !== "") {
      lastSide = side;
      lastSideDay = day;
    }
    if (catchUp) {
      const caught = q / t;
      if (Math.abs(caught - anchorPrice) / Math.max(anchorPrice, 1e-18) > 1e-6) twapSteps += 1;
      anchorPrice = caught;
      anchorDay = day;
    }
    const close = q / t;
    if (close > peak) peak = close;
    priceSum += close;
    prices.push(close);
  }

  effects.milestone.stage = milestoneStage;
  effects.milestone.volume = milestoneVolume;
  effects.milestone.unlockDay = milestoneUnlock;
  effects.floor.graduated = graduated;
  effects.floor.gradDay = gradDay;
  effects.floor.volume = floorVolume;
  effects.twap.steps = twapSteps;
  effects.conviction.stillLocked = escrow.reduce((sum, lot) => sum + lot.amount, 0) + (on("delay") && boughtOnce && DAYS < unlockDay ? held : 0);
  effects.leash.bought = circBought;
  effects.leash.sold = circSold;
  effects.leash.cap = circSold * Math.max(1, input.leashMultiple || 1) + Math.max(0, input.leashSeed || 0);
  if (on("band")) {
    const base = clamp(input.bandBase, 0, 0.99);
    const max = Math.max(base, clamp(input.bandMax, 0, 0.99));
    effects.band.last = bandFeeAt(q / t, openPrice, base, max, Math.max(1, input.bandWidth || 1));
  }
  if (on("decay")) {
    const start = clamp(input.decayStart, 0, 0.99);
    const end = clamp(Math.min(input.decayEnd, start), 0, 0.99);
    effects.decay.last = decayBuyFee(DAYS, Math.max(1, input.decayDays || 1), start, end);
  }
  effects.feeWins.band = effects.feeWins.band || 0;

  return {
    q,
    t,
    price: q / t,
    peak,
    average: priceSum / DAYS,
    prices,
    lpFees,
    hookTake,
    refused,
    quoteBought,
    tokensBought,
    tokensSold,
    monthlyLp,
    monthlyHook,
    lastFee,
    lastSource,
    locked: effects.conviction.stillLocked,
    pot: effects.share.pot,
    effects
  };
}

function run(input) {
  const plain = runPool(input, false);
  const hooked = runPool(input, true);
  return {
    start: input.quote / input.token,
    startQuote: input.quote,
    startToken: input.token,
    plain,
    hooked,
    days: DAYS
  };
}

if (typeof module !== "undefined") module.exports = { run, scenarioTarget, buy, sell };
