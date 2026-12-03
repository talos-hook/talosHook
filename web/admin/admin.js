const $ = (id) => document.getElementById(id);
let posts = [];
let done = new Set();
let tab = "active";

async function api(path, options = {}) {
  const response = await fetch(path, {
    credentials: "same-origin",
    headers: { "content-type": "application/json", ...(options.headers || {}) },
    ...options
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(data.error || "Request failed");
  return data;
}

function showApp(on) {
  $("gate").classList.toggle("hidden", on);
  $("app").classList.toggle("hidden", !on);
}

async function boot() {
  try {
    const me = await api("/api/me");
    if (!me.ok) {
      $("gate-note").textContent = "Use the wallet named in ADMIN_ADDRESS. The signature does not send a transaction.";
      return;
    }
    await loadDesk();
    showApp(true);
  } catch (error) {
    $("gate-note").textContent = error.message === "Failed to fetch"
      ? "This page cannot reach the Talos server. From the project folder run python3 web/server.py, then open the admin page on that server."
      : error.message;
  }
}

async function loadDesk() {
  const [site, library] = await Promise.all([
    fetch("/data/site.json", { cache: "no-store" }).then((r) => r.json()),
    api("/api/posts")
  ]);
  const form = $("site-form");
  form.symbol.value = site.symbol || "";
  form.token.value = site.token || "";
  form.x.value = site.links?.x || "";
  form.github.value = site.links?.github || "";
  form.discord.value = site.links?.discord || "";
  form.telegram.value = site.links?.telegram || "";
  posts = library.posts || [];
  done = new Set(library.done || []);
  renderPosts();
}

function renderPosts() {
  const query = $("post-search").value.trim().toLowerCase();
  const rows = posts.filter((post) => {
    const complete = done.has(post.id);
    if (tab === "active" && complete) return false;
    if (tab === "done" && !complete) return false;
    if (!query) return true;
    return post.text.toLowerCase().includes(query) || post.id.includes(query);
  });
  const activeCount = posts.filter((post) => !done.has(post.id)).length;
  const doneCount = posts.length - activeCount;
  $("post-tabs").querySelector('[data-tab="active"]').textContent = `Active (${activeCount})`;
  $("post-tabs").querySelector('[data-tab="done"]').textContent = `Completed (${doneCount})`;
  if (!rows.length) {
    $("post-list").innerHTML = `<p class="note">${tab === "active" ? "Nothing left in the active list." : "No completed posts yet."}</p>`;
    return;
  }
  $("post-list").innerHTML = rows.map((post) => `
    <article class="post">
      <header><span>${post.id}</span><span>${post.text.length} characters</span></header>
      <p>${escapeHtml(post.text)}</p>
      <div class="row">
        <button class="btn" type="button" data-copy="${post.id}">Copy</button>
        <button class="btn solid" type="button" data-mark="${post.id}">${done.has(post.id) ? "Move back" : "Mark complete"}</button>
      </div>
    </article>`).join("");
}

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (ch) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch]));
}

$("signin").addEventListener("click", async () => {
  const note = $("gate-note");
  if (!window.ethereum) {
    note.textContent = "No wallet was found in this browser.";
    return;
  }
  try {
    const [address] = await window.ethereum.request({ method: "eth_requestAccounts" });
    const nonce = await api("/api/nonce", { method: "POST", body: "{}" });
    const signature = await window.ethereum.request({
      method: "personal_sign",
      params: [nonce.message, address]
    });
    await api("/api/login", { method: "POST", body: JSON.stringify({ address, signature, message: nonce.message }) });
    await loadDesk();
    showApp(true);
  } catch (error) {
    note.textContent = error.message || "Sign-in failed.";
  }
});

$("signout").addEventListener("click", async () => {
  await api("/api/logout", { method: "POST", body: "{}" }).catch(() => {});
  showApp(false);
});

document.querySelector(".admin-nav").addEventListener("click", (event) => {
  const button = event.target.closest("button[data-view]");
  if (!button) return;
  document.querySelectorAll(".admin-nav button[data-view]").forEach((item) => item.classList.toggle("on", item === button));
  $("view-site").classList.toggle("hidden", button.dataset.view !== "site");
  $("view-posts").classList.toggle("hidden", button.dataset.view !== "posts");
});

$("post-tabs").addEventListener("click", (event) => {
  const button = event.target.closest("button[data-tab]");
  if (!button) return;
  tab = button.dataset.tab;
  $("post-tabs").querySelectorAll("button").forEach((item) => item.classList.toggle("on", item === button));
  renderPosts();
});

$("post-search").addEventListener("input", renderPosts);

$("post-list").addEventListener("click", async (event) => {
  const copy = event.target.closest("button[data-copy]");
  const mark = event.target.closest("button[data-mark]");
  if (copy) {
    const post = posts.find((item) => item.id === copy.dataset.copy);
    try {
      await navigator.clipboard.writeText(post.text);
      copy.textContent = "Copied";
    } catch {
      copy.textContent = "Copy failed";
    }
    setTimeout(() => { copy.textContent = "Copy"; }, 1200);
  }
  if (mark) {
    const id = mark.dataset.mark;
    const complete = !done.has(id);
    await api("/api/posts", { method: "POST", body: JSON.stringify({ id, complete }) });
    if (complete) done.add(id);
    else done.delete(id);
    renderPosts();
  }
});

$("site-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const form = event.currentTarget;
  const note = $("site-note");
  try {
    await api("/api/site", {
      method: "POST",
      body: JSON.stringify({
        symbol: form.symbol.value.trim(),
        token: form.token.value.trim(),
        links: {
          x: form.x.value.trim(),
          github: form.github.value.trim(),
          discord: form.discord.value.trim(),
          telegram: form.telegram.value.trim()
        }
      })
    });
    note.textContent = "Saved. The hero reads this on the next visit.";
  } catch (error) {
    note.textContent = error.message;
  }
});

boot();
