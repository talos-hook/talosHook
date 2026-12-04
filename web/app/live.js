/* Live tab: Elysium addresses, pool reads, swaps, and TalosLaunch.open. */
(function () {
  const $ = (id) => document.getElementById(id);
  const CHAIN = "0x1863d";
  const POOL = "(address,address,uint24,int24,address)";
  const OPEN = `open(address,address,${POOL},address[],bytes[],uint160)`;
  const SWAP = `swapExactInput(${POOL},bool,uint256,uint256,bytes,uint256)`;
  const MIN_SQRT = 4295128739n;
  const MAX_SQRT = 1461446703485210103287273052203988822378723970342n;
  const ZERO = "0x0000000000000000000000000000000000000000";

  const RULES = [
    { name: "Cohort cap", dynamic: false, params: "(address,address,uint256,uint256,uint32,uint32)", fields: [
      ["start", "Starting cap, launch tokens", "1000", "tokens"],
      ["end", "Ending cap, launch tokens", "10000", "tokens"],
      ["window", "Window, blocks", "100", "int"],
      ["cooldown", "Cooldown, blocks", "0", "int"]
    ], pack: (c) => [c.router, c.launch, units("cohort-cap-start", c.launchDecimals), units("cohort-cap-end", c.launchDecimals), integer("cohort-cap-window"), integer("cohort-cap-cooldown")] },
    { name: "Conviction lock", dynamic: false, params: "(address,address,address,uint24,uint24,uint32)", fields: [
      ["creator", "Creator", "", "address"],
      ["max", "Fee with no lock, percent", "1", "percent"],
      ["min", "Fee at the longest lock, percent", "0.2", "percent"],
      ["blocks", "Longest lock, blocks", "100", "int"]
    ], pack: (c) => [c.router, c.launch, addressOf("conviction-lock-creator", c.account), percent("conviction-lock-max"), percent("conviction-lock-min"), integer("conviction-lock-blocks")] },
    { name: "Stabilizer rebate", dynamic: false, params: "(address,address,uint24,uint24,uint32)", fields: [
      ["surcharge", "Surcharge, percent of output", "2", "percent"],
      ["rebate", "Rebate, percent of input", "2", "percent"],
      ["window", "Quiet window, blocks", "10", "int"]
    ], pack: (c) => [c.router, c.launch, percent("stabilizer-rebate-surcharge"), percent("stabilizer-rebate-rebate"), integer("stabilizer-rebate-window")] },
    { name: "Floor graduation", dynamic: true, params: "(address,address,uint24,uint24,uint256,uint160,address)", fields: [
      ["launch", "Fee before graduation, percent", "2", "percent"],
      ["mature", "Fee after graduation, percent", "0.3", "percent"],
      ["volume", "Graduation volume, quote tokens", "1000", "quote"],
      ["price", "Limit price, currency1 per currency0", "2", "price"],
      ["sponsor", "Sponsor, the wallet that seeds", "", "address"]
    ], pack: (c) => [c.router, c.launch, percent("floor-graduation-launch"), percent("floor-graduation-mature"), units("floor-graduation-volume", c.quoteDecimals), priceOf("floor-graduation-price"), addressOf("floor-graduation-sponsor", c.account)] },
    { name: "Refill budget", dynamic: false, params: "(address,address,address,uint256,uint256,uint24,uint24)", fields: [
      ["treasury", "Treasury", "", "address"],
      ["capacity", "Capacity, quote tokens", "10", "quote"],
      ["refill", "Refill per block, quote tokens", "1", "quote"],
      ["fee", "Buy fee, percent", "1", "percent"],
      ["cut", "Referrer share of that fee, percent", "0", "percent"]
    ], pack: (c) => [c.router, c.launch, addressOf("refill-budget-treasury", c.account), units("refill-budget-capacity", c.quoteDecimals), units("refill-budget-refill", c.quoteDecimals), percent("refill-budget-fee"), percent("refill-budget-cut")] },
    { name: "Wave schedule", dynamic: false, params: "(address,address,uint32,uint32)", fields: [
      ["open", "Open blocks", "20", "int"],
      ["closed", "Closed blocks", "20", "int"]
    ], pack: (c) => [c.router, c.launch, integer("wave-schedule-open"), integer("wave-schedule-closed")] },
    { name: "Split stream", dynamic: false, params: "(address,address,uint24,address[4],uint16[4])", fields: [
      ["fee", "Buy fee, percent", "3", "percent"],
      ["who", "Recipient", "", "address"],
      ["weight", "Weight out of 10000", "10000", "int"]
    ], pack: (c) => {
      const who = addressOf("split-stream-who", c.account);
      const weight = Number(integer("split-stream-weight"));
      if (weight !== 10000) throw new Error("This form sends the whole split to one recipient, so the weight is 10000.");
      return [c.router, c.launch, percent("split-stream-fee"), [who, ZERO, ZERO, ZERO], [weight, 0, 0, 0]];
    } },
    { name: "Band fee", dynamic: true, params: "(address,address,uint24,uint24,uint32)", fields: [
      ["base", "Fee at the opening price, percent", "0.3", "percent"],
      ["max", "Fee at the edge of the band, percent", "8", "percent"],
      ["width", "Band width, bps of the opening sqrt price", "5000", "int"]
    ], pack: (c) => [c.router, c.launch, percent("band-fee-base"), percent("band-fee-max"), integer("band-fee-width")] },
    { name: "Milestone unlock", dynamic: true, params: "(address,address,uint256,uint256,uint24,uint24,uint24)", fields: [
      ["open", "Quote volume that allows sells", "1000", "quote"],
      ["mature", "Quote volume for the last fee", "5000", "quote"],
      ["launch", "Fee while sells are closed, percent", "6", "percent"],
      ["mid", "Fee after sells open, percent", "1.2", "percent"],
      ["last", "Fee after the last milestone, percent", "0.3", "percent"]
    ], pack: (c) => [c.router, c.launch, units("milestone-unlock-open", c.quoteDecimals), units("milestone-unlock-mature", c.quoteDecimals), percent("milestone-unlock-launch"), percent("milestone-unlock-mid"), percent("milestone-unlock-last")] },
    { name: "Twap guard", dynamic: false, params: "(address,address,uint32,uint32)", fields: [
      ["stride", "Blocks between anchors", "10", "int"],
      ["move", "Max sqrt-price move, bps", "1200", "int"]
    ], pack: (c) => [c.router, c.launch, integer("twap-guard-stride"), integer("twap-guard-move")] },
    { name: "Sell delay", dynamic: false, params: "(address,address,uint32)", fields: [
      ["delay", "Blocks a later buy adds before a sell", "10", "int"]
    ], pack: (c) => [c.router, c.launch, integer("sell-delay-delay")] },
    { name: "Decay fee", dynamic: true, params: "(address,address,uint32,uint24,uint24)", fields: [
      ["span", "Blocks from the opening fee to the end fee", "100", "int"],
      ["start", "Opening buy fee, percent", "8", "percent"],
      ["end", "End fee, percent", "0.3", "percent"]
    ], pack: (c) => [c.router, c.launch, integer("decay-fee-span"), percent("decay-fee-start"), percent("decay-fee-end")] },
    { name: "Clip size", dynamic: false, params: "(address,address,uint256,uint256)", fields: [
      ["buy", "Max quote in on a buy", "10", "quote"],
      ["sell", "Max launch tokens in on a sell", "1000", "tokens"]
    ], pack: (c) => [c.router, c.launch, units("clip-size-buy", c.quoteDecimals), units("clip-size-sell", c.launchDecimals)] },
    { name: "Buyer share", dynamic: false, params: "(address,address,uint24)", fields: [
      ["fee", "Sell fee into the pot, percent", "5", "percent"]
    ], pack: (c) => [c.router, c.launch, percent("buyer-share-fee")] },
    { name: "Circulation leash", dynamic: false, params: "(address,address,uint256,uint32)", fields: [
      ["seed", "Launch tokens of headroom before any sell", "1000", "tokens"],
      ["multiple", "Bought cap as a multiple of sold. 1 means 1×", "1", "multiple"]
    ], pack: (c) => [c.router, c.launch, units("circulation-leash-seed", c.launchDecimals), multiple("circulation-leash-multiple")] },
    { name: "Buyback", dynamic: false, params: "(address,address,address)", fields: [
      ["sink", "Sink that receives the launch tokens", "", "address"]
    ], pack: (c) => [c.router, c.launch, addressOf("buyback-sink", c.account)] },
    { name: "Calm fee", dynamic: true, params: "(address,address,uint32,uint24,uint24)", fields: [
      ["blocks", "Blocks to cool from the hot fee", "20", "int"],
      ["hot", "Fee on the block of a buy, percent", "5", "percent"],
      ["calm", "Fee after it cools, percent", "0.3", "percent"]
    ], pack: (c) => [c.router, c.launch, integer("calm-fee-blocks"), percent("calm-fee-hot"), percent("calm-fee-calm")] },
    { name: "Pioneer seats", dynamic: true, params: "(address,address,uint32,uint24,uint24)", fields: [
      ["seats", "Number of seats", "10", "int"],
      ["pioneer", "Buy fee while seats remain, percent", "0.3", "percent"],
      ["public", "Buy fee after the seats fill, percent", "1", "percent"]
    ], pack: (c) => [c.router, c.launch, integer("pioneer-seats-seats"), percent("pioneer-seats-pioneer"), percent("pioneer-seats-public")] },
    { name: "Dump weight", dynamic: true, params: "(address,address,uint24,uint24)", fields: [
      ["min", "Fee on a buy, or a sliver of a bag, percent", "0.3", "percent"],
      ["max", "Fee on selling the whole remainder, percent", "5", "percent"]
    ], pack: (c) => [c.router, c.launch, percent("dump-weight-min"), percent("dump-weight-max")] },
    { name: "Match chest", dynamic: false, params: "(address,address,uint32)", fields: [
      ["match", "Match, bps. 10000 matches one token per token bought", "10000", "int"]
    ], pack: (c) => [c.router, c.launch, integer("match-chest-match")] },
    { name: "Block quota", dynamic: false, params: "(address,address,uint256)", fields: [
      ["per", "Quote the whole market can spend on buys each block", "100", "quote"]
    ], pack: (c) => [c.router, c.launch, units("block-quota-per", c.quoteDecimals)] },
    { name: "Drawdown fee", dynamic: true, params: "(address,address,uint32,uint24,uint24)", fields: [
      ["band", "Drop from the last buy, bps of sqrt price", "2000", "int"],
      ["calm", "Fee before that drop, percent", "0.3", "percent"],
      ["stress", "Fee after that drop, percent", "5", "percent"]
    ], pack: (c) => [c.router, c.launch, integer("drawdown-fee-band"), percent("drawdown-fee-calm"), percent("drawdown-fee-stress")] }
  ];

  let deployment = null;
  let account = "";
  let looked = null;
  let busy = false;

  function slug(name) {
    return name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/(^-|-$)/g, "");
  }
  function fieldId(rule, key) {
    return `${slug(rule.name)}-${key}`;
  }
  function integer(id) {
    const text = $(id).value.trim();
    if (!/^\d+$/.test(text)) throw new Error("Enter a whole number");
    return BigInt(text);
  }
  function percent(id) {
    return TalosAbi.percentToPips($(id).value.trim());
  }
  function units(id, decimals) {
    return TalosAbi.parseUnits($(id).value.trim(), decimals);
  }
  function priceOf(id) {
    const price = TalosAbi.sqrtPriceX96($(id).value.trim());
    if (price <= MIN_SQRT || price >= MAX_SQRT) throw new Error("That price is outside the range Uniswap can store");
    return price;
  }
  function multiple(id) {
    const bps = TalosAbi.parseUnits($(id).value.trim(), 4);
    if (bps < 10000n || bps > 4294967295n) throw new Error("The circulation multiple cannot be below 1");
    return bps;
  }
  function isAddress(value) {
    return /^0x[0-9a-fA-F]{40}$/.test(value);
  }
  function addressOf(id, fallback) {
    const text = $(id).value.trim();
    const value = text || fallback;
    if (!isAddress(value || "")) throw new Error("Connect a wallet, or fill in the address");
    return value;
  }
  function short(value) {
    return `${value.slice(0, 6)}…${value.slice(-4)}`;
  }
  function explain(error) {
    if (error && (error.code === 4001 || /rejected/i.test(error.message || ""))) return "The wallet closed the request.";
    return (error && error.message) || "The request failed.";
  }
  function setNote(id, text) {
    $(id).textContent = text;
  }
  function selectedRules() {
    return RULES.filter((rule) => $(`pick-${slug(rule.name)}`).checked);
  }

  async function loadDeployment() {
    const response = await fetch("/data/elysium.json", { cache: "no-store" });
    deployment = await response.json();
    const byName = new Map(deployment.modules.map(([name, address]) => [name, address]));
    RULES.forEach((rule) => { rule.address = byName.get(rule.name); });
    paintContracts();
    paintHooks();
    paintRules();
  }

  function paintContracts() {
    const rows = [
      ["TalosHook", deployment.hub],
      ["TraderRouter", deployment.router],
      ["TalosLaunch", deployment.launch],
      ["PoolManager", deployment.poolManager],
      ...deployment.modules
    ];
    const list = $("contract-list");
    list.replaceChildren();
    rows.forEach(([name, address]) => {
      const row = document.createElement("div");
      row.className = "addr-row";
      const label = document.createElement("b");
      label.textContent = name;
      const link = document.createElement("a");
      link.href = `${deployment.explorer}/address/${address}`;
      link.target = "_blank";
      link.rel = "noreferrer";
      link.textContent = short(address);
      const copy = document.createElement("button");
      copy.type = "button";
      copy.className = "btn tiny";
      copy.textContent = "Copy";
      copy.addEventListener("click", async () => {
        await navigator.clipboard.writeText(address);
        copy.textContent = "Copied";
        setTimeout(() => { copy.textContent = "Copy"; }, 1000);
      });
      row.append(label, link, copy);
      list.append(row);
    });
  }

  function paintHooks() {
    const select = $("look-hook");
    const options = [["TalosHook", deployment.hub], ...deployment.modules];
    select.replaceChildren();
    options.forEach(([name, address]) => {
      const option = document.createElement("option");
      option.value = address;
      option.textContent = name;
      select.append(option);
    });
  }

  function paintRules() {
    const pick = $("mod-pick");
    const fields = $("mod-fields");
    pick.replaceChildren();
    RULES.forEach((rule) => {
      const id = `pick-${slug(rule.name)}`;
      const label = document.createElement("label");
      label.className = "pick";
      const box = document.createElement("input");
      box.type = "checkbox";
      box.id = id;
      box.addEventListener("change", () => {
        const chosen = selectedRules();
        if (chosen.length > 8) {
          box.checked = false;
          setNote("open-note", "A pool can list eight rules.");
        }
        renderFields();
      });
      label.append(box, document.createTextNode(rule.name));
      pick.append(label);
    });
    fields.replaceChildren();
    renderFields();
  }

  function renderFields() {
    const chosen = selectedRules();
    const host = $("mod-fields");
    host.replaceChildren();
    const dynamic = chosen.some((rule) => rule.dynamic);
    if (dynamic) $("open-fee").value = "8388608";
    else if ($("open-fee").value === "8388608") $("open-fee").value = "3000";
    $("open-fee").disabled = dynamic;
    chosen.forEach((rule) => {
      const block = document.createElement("div");
      block.className = "group";
      const title = document.createElement("h3");
      title.textContent = rule.name;
      block.append(title);
      rule.fields.forEach(([key, label, value, kind]) => {
        const wrap = document.createElement("label");
        wrap.className = "live-label";
        wrap.append(document.createTextNode(label));
        const input = document.createElement("input");
        input.id = fieldId(rule, key);
        input.value = value;
        input.autocomplete = "off";
        input.spellcheck = false;
        if (kind === "address") input.placeholder = "Connected wallet";
        wrap.append(input);
        block.append(wrap);
      });
      host.append(block);
    });
    const names = chosen.map((rule) => rule.name);
    setNote("open-order", names.length ? `Runs in this order: ${names.join(", ")}.` : "Tick one to eight rules. A fee rule forces the dynamic fee flag.");
  }

  function chainIsElysium() {
    return window.chain && window.chain.id === "elysium";
  }

  function showChain() {
    const here = chainIsElysium();
    $("live-absent").classList.toggle("hidden", here);
    $("live-side").classList.toggle("hidden", !here);
    $("live-main").classList.toggle("hidden", !here);
  }

  async function connect() {
    if (!window.ethereum) {
      $("wallet").textContent = "No wallet";
      setNote("look-note", "This browser has no wallet. Install one, then connect.");
      return;
    }
    const accounts = await window.ethereum.request({ method: "eth_requestAccounts" });
    account = accounts[0] || "";
    $("wallet").textContent = account ? short(account) : "Connect wallet";
    await ensureChain();
  }

  async function ensureChain() {
    if (!window.ethereum || !account) return;
    const current = await window.ethereum.request({ method: "eth_chainId" });
    if (Number(current) === 99901) return;
    try {
      await window.ethereum.request({ method: "wallet_switchEthereumChain", params: [{ chainId: CHAIN }] });
    } catch (error) {
      if (error.code !== 4902) throw error;
      await window.ethereum.request({
        method: "wallet_addEthereumChain",
        params: [{
          chainId: CHAIN,
          chainName: "Elysium",
          nativeCurrency: { name: "HYPE", symbol: "HYPE", decimals: 18 },
          rpcUrls: [deployment.rpc],
          blockExplorerUrls: [deployment.explorer]
        }]
      });
    }
  }

  async function elysiumCall(to, data) {
    const body = { jsonrpc: "2.0", id: 1, method: "eth_call", params: [{ to, data }, "latest"] };
    try {
      const response = await fetch(deployment.rpc, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(body)
      });
      const json = await response.json();
      if (json.error) throw new Error(json.error.message || "The call reverted");
      return json.result;
    } catch (error) {
      if (!window.ethereum) throw error;
      const current = await window.ethereum.request({ method: "eth_chainId" });
      if (Number(current) !== 99901) throw new Error("The Elysium node did not answer the page. Switch the wallet to Elysium and try again.");
      return window.ethereum.request({ method: "eth_call", params: [{ to, data }, "latest"] });
    }
  }

  function keyFrom(tokenA, tokenB, fee, tick, hook) {
    if (!isAddress(tokenA) || !isAddress(tokenB)) throw new Error("Enter both token addresses");
    if (tokenA.toLowerCase() === tokenB.toLowerCase()) throw new Error("The two tokens have to be different");
    const [currency0, currency1] = BigInt(tokenA) < BigInt(tokenB) ? [tokenA, tokenB] : [tokenB, tokenA];
    const spacing = Number(tick);
    if (!Number.isInteger(spacing) || spacing <= 0 || spacing > 8388607) throw new Error("Tick spacing has to be a positive whole number");
    return { currency0, currency1, fee: Number(fee), tick: spacing, hook, tuple: [currency0, currency1, Number(fee), spacing, hook] };
  }

  function poolId(key) {
    return TalosAbi.keccak256Hex(TalosAbi.encodeTuple(`f${POOL}`, key.tuple));
  }

  async function readPool() {
    const key = keyFrom($("look-a").value.trim(), $("look-b").value.trim(), $("look-fee").value, $("look-tick").value.trim(), $("look-hook").value);
    const data = TalosAbi.encodeCall("getSlot0(bytes32)", [poolId(key)]);
    let raw;
    try {
      raw = await elysiumCall(deployment.stateView, data);
    } catch (error) {
      looked = null;
      $("swap-box").classList.add("hidden");
      throw error;
    }
    const sqrt = raw && raw !== "0x" ? BigInt(raw.slice(0, 66)) : 0n;
    if (sqrt === 0n) {
      looked = null;
      $("swap-box").classList.add("hidden");
      setNote("look-note", "No pool is open at that key. Currency order follows the token addresses.");
      return;
    }
    looked = { ...key, tokenA: $("look-a").value.trim(), tokenB: $("look-b").value.trim() };
    $("swap-box").classList.remove("hidden");
    setNote("look-note", `Open. Currency0 is ${short(key.currency0)}. Currency1 is ${short(key.currency1)}. A swap pays the token you choose and goes through TraderRouter.`);
  }

  async function decimalsOf(token) {
    const raw = await elysiumCall(token, TalosAbi.selector("decimals()"));
    if (!raw || raw === "0x") throw new Error("That token did not report decimals");
    return Number(BigInt(raw));
  }

  async function send(to, data) {
    await ensureChain();
    const hash = await window.ethereum.request({
      method: "eth_sendTransaction",
      params: [{ from: account, to, data }]
    });
    for (let attempt = 0; attempt < 40; attempt++) {
      const receipt = await fetch(deployment.rpc, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "eth_getTransactionReceipt", params: [hash] })
      }).then((response) => response.json());
      if (receipt.result) return { hash, status: receipt.result.status };
      await new Promise((resolve) => setTimeout(resolve, 1500));
    }
    return { hash, status: "pending" };
  }

  function txText(result, done) {
    const url = `${deployment.explorer}/tx/${result.hash}`;
    if (result.status === "0x1") return `${done} ${url}`;
    if (result.status === "pending") return `Submitted, still waiting. ${url}`;
    return `The transaction reverted. ${url}`;
  }

  async function swap() {
    if (!looked) throw new Error("Read the pool first");
    if (!account) throw new Error("Connect a wallet");
    const payA = $("swap-side").querySelector("[aria-pressed='true']").dataset.side === "a";
    const input = payA ? looked.tokenA : looked.tokenB;
    const decimals = await decimalsOf(input);
    const amount = TalosAbi.parseUnits($("swap-amount").value.trim(), decimals);
    const outDecimals = await decimalsOf(payA ? looked.tokenB : looked.tokenA);
    const minimum = TalosAbi.parseUnits($("swap-min").value.trim() || "0", outDecimals);
    if (amount === 0n) throw new Error("Enter an amount above zero");
    const allowanceData = TalosAbi.encodeCall("allowance(address,address)", [account, deployment.router]);
    const allowance = BigInt(await elysiumCall(input, allowanceData));
    if (allowance < amount) {
      setNote("look-note", "The wallet needs to approve TraderRouter for the token you are paying.");
      const approval = await send(input, TalosAbi.encodeCall("approve(address,uint256)", [deployment.router, amount]));
      if (approval.status !== "0x1") {
        setNote("look-note", txText(approval, "Approval confirmed."));
        return;
      }
    }
    const zeroForOne = input.toLowerCase() === looked.currency0.toLowerCase();
    const deadline = BigInt(Math.floor(Date.now() / 1000) + 1200);
    const data = TalosAbi.encodeCall(SWAP, [looked.tuple, zeroForOne, amount, minimum, "0x", deadline]);
    const result = await send(deployment.router, data);
    setNote("look-note", txText(result, "Swap confirmed."));
  }

  async function openPool() {
    if (!account) throw new Error("Connect a wallet");
    const chosen = selectedRules();
    if (chosen.length === 0 || chosen.length > 8) throw new Error("Pick one to eight rules");
    const tokenA = $("open-a").value.trim();
    const tokenB = $("open-b").value.trim();
    const key = keyFrom(tokenA, tokenB, $("open-fee").value, $("open-tick").value.trim(), deployment.hub);
    const launch = $("open-which").value === "a" ? tokenA : tokenB;
    const sqrt = TalosAbi.sqrtPriceX96($("open-price").value.trim());
    if (sqrt <= MIN_SQRT || sqrt >= MAX_SQRT) throw new Error("That price is outside the range Uniswap can store");
    const ctx = {
      router: deployment.router,
      launch,
      account,
      launchDecimals: Number($("open-dec-launch").value),
      quoteDecimals: Number($("open-dec-quote").value)
    };
    if (!Number.isInteger(ctx.launchDecimals) || !Number.isInteger(ctx.quoteDecimals)) throw new Error("Decimals have to be whole numbers");
    const calls = chosen.map((rule) => TalosAbi.encodeCall(`createLaunch(${POOL},${rule.params})`, [key.tuple, rule.pack(ctx)]));
    const data = TalosAbi.encodeCall(OPEN, [
      deployment.poolManager,
      deployment.hub,
      key.tuple,
      chosen.map((rule) => rule.address),
      calls,
      sqrt
    ]);
    setNote("open-note", `Currency0 is ${short(key.currency0)}. Currency1 is ${short(key.currency1)}. The wallet is about to open this pool. It does not add liquidity.`);
    const result = await send(deployment.launch, data);
    const extra = result.status === "0x1" ? " Add liquidity before a swap can fill. If floor graduation is on, the sponsor calls seed." : "";
    setNote("open-note", txText(result, "Pool opened.") + extra);
  }

  function guard(note, action) {
    return async () => {
      if (busy) return;
      busy = true;
      try {
        await action();
      } catch (error) {
        setNote(note, explain(error));
      } finally {
        busy = false;
      }
    };
  }

  $("wallet").addEventListener("click", guard("look-note", connect));
  $("look-go").addEventListener("click", guard("look-note", readPool));
  $("swap-go").addEventListener("click", guard("look-note", swap));
  $("open-go").addEventListener("click", guard("open-note", openPool));
  $("swap-side").addEventListener("click", (event) => {
    const button = event.target.closest("button");
    if (!button) return;
    $("swap-side").querySelectorAll("button").forEach((item) => item.setAttribute("aria-pressed", String(item === button)));
  });
  $("look-fee").addEventListener("change", () => {
    const ticks = { 500: "10", 3000: "60", 10000: "200" };
    if (ticks[$("look-fee").value]) $("look-tick").value = ticks[$("look-fee").value];
  });
  $("open-fee").addEventListener("change", () => {
    const ticks = { 500: "10", 3000: "60", 10000: "200" };
    if (ticks[$("open-fee").value]) $("open-tick").value = ticks[$("open-fee").value];
  });
  document.addEventListener("talos-chain", showChain);
  document.addEventListener("talos-tab", showChain);
  if (window.ethereum) {
    window.ethereum.on?.("accountsChanged", (accounts) => {
      account = accounts[0] || "";
      $("wallet").textContent = account ? short(account) : "Connect wallet";
    });
  }

  loadDeployment().then(showChain).catch((error) => setNote("open-note", explain(error)));
})();
