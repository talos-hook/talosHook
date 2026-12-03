const HOOKS = [
  {
    id: "hub",
    name: "The hub",
    when: "The pool's only hook",
    summary: "The pool stores one address. That address runs the other hooks in the order you choose."
  },
  {
    id: "cohort",
    name: "Cohort cap",
    when: "After a buy",
    summary: "Each wallet can only buy so many launch tokens. The cap grows every block, then goes away. Selling is always allowed."
  },
  {
    id: "conviction",
    name: "Conviction lock",
    when: "After a buy",
    summary: "Lock the tokens you just bought and the creator fee gets smaller. Skip the lock and you pay the full fee, but the tokens arrive immediately."
  },
  {
    id: "stabilizer",
    name: "Stabilizer rebate",
    when: "After a swap",
    summary: "A second trade in the same direction pays extra into a pot. A trade the other way accrues a rebate in the token it spends, taken from that pot, and claims it later."
  },
  {
    id: "floor",
    name: "Floor graduation",
    when: "Before a sell",
    summary: "Sells cannot push the price through a line you set until people have bought enough. Then the line lifts, the fee drops, and outside liquidity can join."
  },
  {
    id: "refill",
    name: "Refill budget",
    when: "After a buy",
    summary: "Each wallet has a budget of quote token it can spend on buys. The budget refills every block. The first buy can share part of the fee with the person who invited them."
  },
  {
    id: "wave",
    name: "Wave schedule",
    when: "Before a buy",
    summary: "Buys only go through during open blocks. Sells keep working while the market is closed."
  },
  {
    id: "split",
    name: "Split stream",
    when: "After a buy",
    summary: "Buys pay a fee in the launch token. You split that fee across up to four wallets by weight. Sells pay nothing."
  },
  {
    id: "band",
    name: "Band fee",
    when: "Before a swap",
    summary: "The pool fee starts at the opening sqrt price and climbs as sqrt price walks away in either direction, up to a ceiling you set. The anchor does not move."
  },
  {
    id: "milestone",
    name: "Milestone unlock",
    when: "Before a sell",
    summary: "Sells are locked at the start. After enough buying, sells turn on and the fee drops. After a second target, the fee drops again."
  },
  {
    id: "twap",
    name: "Twap guard",
    when: "After a swap",
    summary: "A trade fails if the price would end too far from a slow anchor. The anchor only steps forward every few blocks, so a burst of trades shares one reference."
  },
  {
    id: "delay",
    name: "Sell delay",
    when: "Before a sell",
    summary: "After a wallet buys, it cannot sell until a delay has passed. A later buy starts that wait over. A wallet that never bought can still sell."
  },
  {
    id: "decay",
    name: "Decay fee",
    when: "Before a swap",
    summary: "The buy fee starts high and falls in a straight line to a floor, on a block clock. Sells pay the floor from the first block."
  },
  {
    id: "clip",
    name: "Clip size",
    when: "Before a swap",
    summary: "One swap larger than the clip reverts. It is not shrunk. Buys are capped in quote token, sells in launch token. The next swap can try again."
  },
  {
    id: "share",
    name: "Buyer share",
    when: "After a sell",
    summary: "Sells pay a quote fee into a pot. Buyers claim it in proportion to what they spent. Claiming burns those points."
  },
  {
    id: "leash",
    name: "Circulation leash",
    when: "After a buy",
    summary: "Launch tokens bought cannot run ahead of launch tokens sold, times a multiplier, plus a seed. The leash is the whole market."
  },
  {
    id: "buyback",
    name: "Buyback",
    when: "Any call",
    summary: "Anyone can call it. The caller spends their own quote. The launch tokens go to the sink, and the other hooks still see the buy."
  },
  {
    id: "calm",
    name: "Calm fee",
    when: "Before a swap",
    summary: "The fee cools while nobody buys. A buy pays whatever the clock already says, then the next swap is hot again."
  },
  {
    id: "pioneer",
    name: "Pioneer seats",
    when: "Before a buy",
    summary: "The first wallets to buy keep a lower fee on later buys. Every sell pays the public fee, including a sell from a seat holder."
  },
  {
    id: "dump",
    name: "Dump weight",
    when: "Before a sell",
    summary: "A sell pays more as it is a larger share of what that wallet still holds from this pool. Buys, and a wallet that never bought here, pay the minimum."
  },
  {
    id: "match",
    name: "Match chest",
    when: "After a buy",
    summary: "Anyone can deposit launch tokens. Each buy is matched from that chest, up to the rate you set, until it is empty. An empty chest does not block the buy."
  },
  {
    id: "quota",
    name: "Block quota",
    when: "Before a buy",
    summary: "Every buyer in a block shares one quote budget. The next block starts full."
  },
  {
    id: "drawdown",
    name: "Drawdown fee",
    when: "Before a sell",
    summary: "Sells are cheap near the last buy. After the launch token falls past the band, sells pay the stress fee. The anchor moves only when someone buys."
  }
];

const STAGES = {
  hub: `<svg viewBox="0 0 320 92"><path class="dash" d="M20 46h80M140 46h40M220 46h80" fill="none" stroke="#fe0087" stroke-width="2"/><circle class="float" cx="28" cy="46" r="8" fill="#fe0087"/><rect x="108" y="28" width="48" height="36" rx="10" fill="#1c2447"/><rect class="pulse" x="232" y="30" width="64" height="32" rx="10" fill="#fe0087" opacity=".85"/></svg>`,
  cohort: `<div class="blocks">${[0,1,2,3,4,5].map((i) => `<i class="${i < 4 ? "on" : ""}" style="--i:${i}"></i>`).join("")}</div>`,
  conviction: `<svg viewBox="0 0 320 92"><rect x="20" y="36" width="200" height="10" rx="5" fill="#f3ecdf"/><rect class="pulse" x="20" y="36" width="120" height="10" rx="5" fill="#fe0087"/><circle class="float" cx="250" cy="41" r="16" fill="none" stroke="#1c2447" stroke-width="3"/><path d="M250 34v10" stroke="#1c2447" stroke-width="3" stroke-linecap="round"/></svg>`,
  stabilizer: `<svg viewBox="0 0 320 92"><path class="dash" d="M16 60c40-40 70-40 100 0s60 40 100 0 50-30 80 0" fill="none" stroke="#2b46e8" stroke-width="3"/><circle class="float" cx="70" cy="28" r="6" fill="#fe0087"/></svg>`,
  floor: `<svg viewBox="0 0 320 92"><path d="M16 70h288" stroke="#fe0087" stroke-width="2" stroke-dasharray="4 4"/><path class="dash" d="M16 58c40 8 70-30 120-8s80 20 150-24" fill="none" stroke="#1c2447" stroke-width="3"/></svg>`,
  refill: `<div class="blocks">${[0,1,2,3,4].map((i) => `<i class="on" style="--i:${i}"></i>`).join("")}</div>`,
  wave: `<div class="blocks">${[0,1,2,3,4,5,6,7].map((i) => `<i class="${i < 4 ? "on" : ""}" style="--i:${i}"></i>`).join("")}</div>`,
  split: `<svg viewBox="0 0 320 92"><circle class="pulse" cx="46" cy="46" r="16" fill="#fe0087"/><path class="dash" d="M70 46c40-20 60-20 100 0" fill="none" stroke="#fe0087" stroke-width="3"/><path class="dash" d="M70 46c40 20 60 20 100 0" fill="none" stroke="#2b46e8" stroke-width="3"/><circle cx="200" cy="30" r="8" fill="#fe0087"/><circle cx="210" cy="64" r="8" fill="#2b46e8"/></svg>`,
  band: `<svg viewBox="0 0 320 92"><path d="M16 70c60-6 90-10 140-28s90-24 148-36" fill="none" stroke="#fe0087" stroke-width="3"/><circle class="float" cx="180" cy="36" r="6" fill="#1c2447"/></svg>`,
  milestone: `<svg viewBox="0 0 320 92"><rect x="30" y="40" width="70" height="22" rx="11" fill="#fe0087"/><rect class="pulse" x="125" y="40" width="70" height="22" rx="11" fill="#1c2447"/><rect x="220" y="40" width="70" height="22" rx="11" fill="#b9e8b8"/></svg>`,
  twap: `<svg viewBox="0 0 320 92"><path d="M16 30h288M16 62h288" stroke="#fe0087" stroke-width="1.5" opacity=".5"/><path class="dash" d="M16 46c30 16 50-20 90-8s50 22 80 4 40-18 90 6" fill="none" stroke="#1c2447" stroke-width="3"/></svg>`,
  delay: `<svg viewBox="0 0 320 92"><rect x="24" y="34" width="180" height="14" rx="7" fill="#f3ecdf"/><rect class="pulse" x="24" y="34" width="90" height="14" rx="7" fill="#fe0087"/><circle class="float" cx="250" cy="41" r="16" fill="none" stroke="#1c2447" stroke-width="3"/></svg>`,
  decay: `<svg viewBox="0 0 320 92"><path class="dash" d="M20 24c70 8 110 20 280 44" fill="none" stroke="#fe0087" stroke-width="3"/></svg>`,
  clip: `<div class="blocks">${[0,1,2].map((i) => `<i class="on" style="--i:${i}"></i>`).join("")}</div>`,
  share: `<svg viewBox="0 0 320 92"><circle cx="70" cy="46" r="14" fill="#1c2447"/><path class="dash" d="M90 46h50" stroke="#fe0087" stroke-width="3"/><circle class="pulse" cx="170" cy="32" r="8" fill="#fe0087"/><circle class="pulse" cx="190" cy="58" r="8" fill="#2b46e8"/></svg>`,
  leash: `<svg viewBox="0 0 320 92"><path d="M20 64h280" stroke="#fe0087" stroke-width="2"/><circle class="float" cx="90" cy="40" r="8" fill="#1c2447"/><circle class="float" cx="200" cy="28" r="8" fill="#fe0087"/></svg>`,
  stack: `<svg viewBox="0 0 320 92"><rect class="pulse" x="16" y="28" width="64" height="36" rx="10" fill="#fe0087"/><rect x="96" y="28" width="64" height="36" rx="10" fill="#1c2447"/><rect x="176" y="28" width="64" height="36" rx="10" fill="#2b46e8"/><rect x="256" y="28" width="48" height="36" rx="10" fill="#b9e8b8"/></svg>`
};

const Widgets = {
  mount(el) {
    const kind = el.dataset.widget;
    const fn = this[kind];
    el.classList.add("panel");
    if (fn) fn(el);
    if (STAGES[kind]) {
      const stage = document.createElement("div");
      stage.className = "stage";
      stage.setAttribute("aria-hidden", "true");
      stage.innerHTML = STAGES[kind];
      el.prepend(stage);
    }
  },

  hub(el) {
    const names = ["Wave", "Cohort", "Split", "Band"];
    el.innerHTML = panel(`
      <div class="label">Pool hook</div>
      <div class="big" id="hub-count">4 modules</div>
      <p class="note">The pool key keeps pointing at the hub. These modules run in the order you leave them on.</p>
      <div class="choices" id="hub-choices"></div>
    `);
    const chosen = new Set(names);
    const box = el.querySelector("#hub-choices");
    const paint = () => {
      box.innerHTML = names.map((name) => `<button type="button" data-name="${name}" class="${chosen.has(name) ? "on" : ""}">${name}</button>`).join("");
      const count = chosen.size;
      el.querySelector("#hub-count").textContent = count === 0 ? "Add a module" : `${count} module${count === 1 ? "" : "s"}`;
    };
    box.addEventListener("click", (event) => {
      const button = event.target.closest("button");
      if (!button) return;
      const name = button.dataset.name;
      if (chosen.has(name)) chosen.delete(name);
      else chosen.add(name);
      paint();
    });
    paint();
  },

  cohort(el) {
    el.innerHTML = panel(`
      <div class="label">Wallet buys so far</div>
      <div class="big" id="cohort-big">1.0</div>
      <p class="note" id="cohort-note"></p>
      <label class="slide"><span>Launch tokens this wallet has bought <strong id="cohort-read">1.0</strong></span>
        <input id="cohort-range" type="range" min="0" max="8" step="0.1" value="1">
      </label>
      <div class="meter"><span id="cohort-meter"></span></div>
    `);
    const range = el.querySelector("#cohort-range");
    const paint = () => {
      const bought = Number(range.value);
      const cap = 4;
      el.querySelector("#cohort-read").textContent = bought.toFixed(1);
      el.querySelector("#cohort-big").textContent = bought.toFixed(1);
      el.querySelector("#cohort-meter").style.width = `${Math.min(100, (bought / cap) * 100)}%`;
      el.querySelector("#cohort-note").textContent = bought > cap
        ? "The next buy would pass the cap of 4, so it reverts. Selling still works."
        : `Still under the cap of 4. Room left: ${(cap - bought).toFixed(1)}.`;
    };
    range.addEventListener("input", paint);
    paint();
  },

  conviction(el) {
    el.innerHTML = panel(`
      <div class="label">Creator fee on this buy</div>
      <div class="big" id="lock-big">1.00%</div>
      <p class="note" id="lock-note"></p>
      <label class="slide"><span>Blocks you lock <strong id="lock-read">0</strong></span>
        <input id="lock-range" type="range" min="0" max="100" step="1" value="0">
      </label>
    `);
    const range = el.querySelector("#lock-range");
    const paint = () => {
      const blocks = Number(range.value);
      const fee = 10000 - ((10000 - 1000) * blocks) / 100;
      el.querySelector("#lock-read").textContent = String(blocks);
      el.querySelector("#lock-big").textContent = formatFee(fee);
      el.querySelector("#lock-note").textContent = blocks === 0
        ? "No lock. You pay the full fee and receive the tokens now."
        : `You lock for ${blocks} blocks. The fee falls in a straight line toward 0.10%. You claim after the wait.`;
    };
    range.addEventListener("input", paint);
    paint();
  },

  stabilizer(el) {
    let repeat = false;
    el.innerHTML = panel(`
      <div class="label">This trade</div>
      <div class="big" id="stab-big">Opening trade</div>
      <p class="note" id="stab-note"></p>
      <div class="seg" id="stab-seg">
        <button type="button" data-repeat="false" aria-pressed="true">Other direction</button>
        <button type="button" data-repeat="true" aria-pressed="false">Same direction</button>
      </div>
    `);
    const paint = () => {
      el.querySelector("#stab-big").textContent = repeat ? "10% surcharge" : "Rebate from the pot";
      el.querySelector("#stab-note").textContent = repeat
        ? "The second trade in the same direction, inside the window, pays part of the tokens it receives into the pot."
        : "A trade the other way accrues a rebate in the token it is spending, up to the rebate rate and never more than the pot. The trader claims it in a separate call.";
    };
    el.querySelector("#stab-seg").addEventListener("click", (event) => {
      const button = event.target.closest("button");
      if (!button) return;
      repeat = button.dataset.repeat === "true";
      el.querySelectorAll("#stab-seg button").forEach((item) => item.setAttribute("aria-pressed", String(item === button)));
      paint();
    });
    paint();
  },

  floor(el) {
    el.innerHTML = panel(`
      <div class="label">Quote bought so far</div>
      <div class="big" id="floor-big">Launching</div>
      <p class="note" id="floor-note"></p>
      <label class="slide"><span>Volume toward graduation <strong id="floor-read">0.5</strong></span>
        <input id="floor-range" type="range" min="0" max="5" step="0.1" value="0.5">
      </label>
    `);
    const range = el.querySelector("#floor-range");
    const paint = () => {
      const volume = Number(range.value);
      const open = volume >= 4;
      el.querySelector("#floor-read").textContent = volume.toFixed(1);
      el.querySelector("#floor-big").textContent = open ? "Graduated" : "Launching";
      el.querySelector("#floor-note").textContent = open
        ? "The price line is gone, the fee drops, and other people can add liquidity."
        : "A sell that would cross the line reverts. Outside liquidity stays locked.";
    };
    range.addEventListener("input", paint);
    paint();
  },

  refill(el) {
    el.innerHTML = panel(`
      <div class="label">Quote this buy wants to spend</div>
      <div class="big" id="refill-big">1.0</div>
      <p class="note" id="refill-note"></p>
      <label class="slide"><span>Spend <strong id="refill-read">1.0</strong> of a budget of 2</span>
        <input id="refill-range" type="range" min="0.2" max="4" step="0.1" value="1">
      </label>
    `);
    const range = el.querySelector("#refill-range");
    const paint = () => {
      const spend = Number(range.value);
      el.querySelector("#refill-read").textContent = spend.toFixed(1);
      el.querySelector("#refill-big").textContent = spend.toFixed(1);
      el.querySelector("#refill-note").textContent = spend > 2
        ? "Over the budget. The buy reverts. The budget refills a little every block, up to 2."
        : "Inside the budget. The buy pays a fee, and the first buy can share part of it with a referrer.";
    };
    range.addEventListener("input", paint);
    paint();
  },

  wave(el) {
    el.innerHTML = panel(`
      <div class="label">Where we are in the cycle</div>
      <div class="big" id="wave-big">Open</div>
      <p class="note" id="wave-note"></p>
      <label class="slide"><span>Block inside an 8-block cycle <strong id="wave-read">1</strong></span>
        <input id="wave-range" type="range" min="0" max="7" step="1" value="1">
      </label>
    `);
    const range = el.querySelector("#wave-range");
    const paint = () => {
      const block = Number(range.value);
      const open = block < 4;
      el.querySelector("#wave-read").textContent = String(block);
      el.querySelector("#wave-big").textContent = open ? "Open" : "Closed";
      el.querySelector("#wave-note").textContent = open
        ? "A buy goes through. A sell goes through."
        : "A buy reverts until the next open window. A sell still goes through.";
    };
    range.addEventListener("input", paint);
    paint();
  },

  split(el) {
    el.innerHTML = panel(`
      <div class="label">Where a 1.00 fee goes</div>
      <div class="big" id="split-big">70 / 30</div>
      <div class="bar"><b id="split-a"></b><b id="split-b"></b></div>
      <p class="note" id="split-note"></p>
      <label class="slide"><span>Treasury share <strong id="split-read">70%</strong></span>
        <input id="split-range" type="range" min="5" max="95" step="1" value="70">
      </label>
    `);
    const range = el.querySelector("#split-range");
    const paint = () => {
      const treasury = Number(range.value);
      const builder = 100 - treasury;
      el.querySelector("#split-read").textContent = `${treasury}%`;
      el.querySelector("#split-big").textContent = `${treasury} / ${builder}`;
      el.querySelector("#split-a").style.width = `${treasury}%`;
      el.querySelector("#split-b").style.width = `${builder}%`;
      el.querySelector("#split-note").textContent = `Treasury receives ${(treasury / 100).toFixed(2)}. Builder receives ${(builder / 100).toFixed(2)}. Sells are not charged.`;
    };
    range.addEventListener("input", paint);
    paint();
  },

  band(el) {
    el.innerHTML = panel(`
      <div class="label">Pool fee at this distance</div>
      <div class="big" id="band-big">0.30%</div>
      <p class="note" id="band-note"></p>
      <label class="slide"><span>Sqrt-price distance from the open <strong id="band-read">0 bps</strong></span>
        <input id="band-range" type="range" min="0" max="150" step="1" value="0">
      </label>
    `);
    const range = el.querySelector("#band-range");
    const paint = () => {
      const distance = Number(range.value);
      const fee = distance <= 0 ? 3000 : distance >= 100 ? 100000 : Math.round(3000 + ((100000 - 3000) * distance) / 100);
      el.querySelector("#band-read").textContent = `${distance} bps`;
      el.querySelector("#band-big").textContent = formatFee(fee);
      el.querySelector("#band-note").textContent = distance >= 100
        ? "The fee is at its ceiling of 10.00%. Moving farther does not raise it."
        : "The fee climbs in a straight line from 0.30% and saturates once sqrt price is 100 bps from the open. These two fees are this picture's example.";
    };
    range.addEventListener("input", paint);
    paint();
  },

  milestone(el) {
    el.innerHTML = panel(`
      <div class="label">Stage</div>
      <div class="big" id="mile-big">Stage 0</div>
      <p class="note" id="mile-note"></p>
      <label class="slide"><span>Quote volume already bought <strong id="mile-read">0.0</strong></span>
        <input id="mile-range" type="range" min="0" max="5" step="0.1" value="0">
      </label>
    `);
    const range = el.querySelector("#mile-range");
    const paint = () => {
      const volume = Number(range.value);
      const stage = volume >= 3 ? 2 : volume >= 1 ? 1 : 0;
      const fee = [100000, 10000, 3000][stage];
      el.querySelector("#mile-read").textContent = volume.toFixed(1);
      el.querySelector("#mile-big").textContent = `Stage ${stage}`;
      el.querySelector("#mile-note").textContent = stage === 0
        ? `Sells are locked. The fee is ${formatFee(fee)} until quote volume reaches 1.`
        : `Sells are open. The fee is ${formatFee(fee)}.`;
    };
    range.addEventListener("input", paint);
    paint();
  },

  twap(el) {
    el.innerHTML = panel(`
      <div class="label">Move away from the anchor</div>
      <div class="big" id="twap-big">Clears</div>
      <p class="note" id="twap-note"></p>
      <label class="slide"><span>Ending distance <strong id="twap-read">20 bps</strong></span>
        <input id="twap-range" type="range" min="0" max="140" step="1" value="20">
      </label>
    `);
    const range = el.querySelector("#twap-range");
    const paint = () => {
      const move = Number(range.value);
      const ok = move <= 80;
      el.querySelector("#twap-read").textContent = `${move} bps`;
      el.querySelector("#twap-big").innerHTML = ok ? `<span class="stamp go">Clears</span>` : `<span class="stamp stop">Reverts</span>`;
      el.querySelector("#twap-note").textContent = ok
        ? "Still inside the 80 bps band. The anchor does not move until its stride of blocks has passed."
        : "The ending price leaves the band, so this trade reverts. The anchor stays where it was.";
    };
    range.addEventListener("input", paint);
    paint();
  },

  stack(el) {
    const state = { order: ["wave", "cohort"], side: "buy", open: true };
    el.innerHTML = panel(`
      <div class="label">One swap through the hub</div>
      <div class="big" id="stack-big">Clears</div>
      <p class="note" id="stack-note"></p>
      <div class="choices" id="stack-choices"></div>
      <div class="seg">
        <button type="button" data-side="buy" aria-pressed="true">Buy</button>
        <button type="button" data-side="sell" aria-pressed="false">Sell</button>
      </div>
      <div class="seg">
        <button type="button" data-open="true" aria-pressed="true">Window open</button>
        <button type="button" data-open="false" aria-pressed="false">Window closed</button>
      </div>
      <pre class="snippet" id="stack-code"></pre>
    `);
    const choices = el.querySelector("#stack-choices");
    const paint = () => {
      choices.innerHTML = HOOKS.filter((hook) => hook.id !== "hub").map((hook) => {
        const on = state.order.includes(hook.id);
        return `<button type="button" data-id="${hook.id}" class="${on ? "on" : ""}">${hook.name}</button>`;
      }).join("");
      const result = runStack(state);
      const stampClass = result.stamp === "Depends" ? "wait" : "stop";
      el.querySelector("#stack-big").innerHTML = `<span class="stamp ${stampClass}">${result.stamp}</span>`;
      el.querySelector("#stack-note").textContent = result.note;
      el.querySelector("#stack-code").textContent = snippetFor(state.order);
    };
    choices.addEventListener("click", (event) => {
      const button = event.target.closest("button");
      if (!button) return;
      const id = button.dataset.id;
      const index = state.order.indexOf(id);
      if (index >= 0) state.order.splice(index, 1);
      else if (state.order.length < 8) state.order.push(id);
      paint();
    });
    el.addEventListener("click", (event) => {
      const side = event.target.closest("button[data-side]");
      const open = event.target.closest("button[data-open]");
      if (side) {
        state.side = side.dataset.side;
        el.querySelectorAll("button[data-side]").forEach((button) => button.setAttribute("aria-pressed", String(button === side)));
      }
      if (open) {
        state.open = open.dataset.open === "true";
        el.querySelectorAll("button[data-open]").forEach((button) => button.setAttribute("aria-pressed", String(button === open)));
      }
      if (side || open) paint();
    });
    paint();
  }
};

function panel(inner) {
  return inner;
}

function formatFee(pip) {
  return `${(pip / 10000).toFixed(2)}%`;
}

function runStack(state) {
  if (state.order.length === 0) return { stamp: "Empty", note: "Add at least one hook. The hub rejects an empty list." };
  const gates = {
    wave: (side, open) => side === "buy" && !open
      ? "Wave rejects this buy because the window is closed. A sell would still pass."
      : "",
    milestone: (side) => side === "sell"
      ? "Milestone rejects this sell while quote volume is still under the first target. This picture is in that first stage. After the target, sells pass and the fee steps down."
      : "",
    floor: (side) => side === "sell"
      ? "Floor rejects a sell that would cross the price line. This picture treats the sell as one that would. Buys still pass and fill the graduation meter."
      : "",
    delay: (side) => side === "sell"
      ? "Sell delay rejects a sell from a wallet that bought too recently. The tokens stay in the wallet. A wallet that never bought here can sell."
      : "",
    leash: (side) => side === "buy"
      ? "Circulation rejects a buy past the seed plus what sellers have put back. This picture treats the buy as one that would pass that line. Sells are not blocked."
      : ""
  };
  for (const id of state.order) {
    const reason = gates[id]?.(state.side, state.open);
    if (reason) return { stamp: "Reverts", note: `${reason} Later hooks do not run, because one revert rolls the swap back.` };
  }
  const feeNames = { band: "band", milestone: "milestones", floor: "floor", decay: "decay", calm: "calm", pioneer: "pioneer seats", dump: "dump weight", drawdown: "drawdown" };
  const fees = state.order.filter((id) => feeNames[id]).map((id) => feeNames[id]);
  const feeNote = fees.length
    ? ` ${fees.join(", ")} can override the LP fee. The highest override is the one charged, and an override replaces the pool fee even when it is lower.`
    : " No fee hook in this list overrides the pool fee.";
  return {
    stamp: "Depends",
    note: `Nothing in this picture rejects the swap. It does not know the size, the price, or the wallet, so this is not a clearance.${feeNote}`
  };
}

function snippetFor(order) {
  if (order.length === 0) return "// Pick one to eight hooks.\n// key.hooks is the hub.";
  const list = order.map((id, index) => `modules[${index}] = address(${id});`);
  return `// attachHub is once per module, from the deployer.\n// It is not part of this call.\n// key.hooks is the hub.\n\naddress[] memory modules = new address[](${order.length});\n${list.join("\n")}\n// createLaunch on each module, then:\nhub.createMarket(key, modules);\nmanager.initialize(key, sqrtPriceX96);`;
}

window.HOOKS = HOOKS;
window.Widgets = Widgets;
