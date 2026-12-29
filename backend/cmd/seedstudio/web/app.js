const SESSION_TOKEN_KEY = "seedstudio_session_token";
const SESSION_TOKEN_HEADER = "X-SeedStudio-Token";

function initSessionToken() {
  const hash = window.location.hash || "";
  const m = hash.match(/(?:^#|&)token=([^&]+)/);
  if (m && m[1]) {
    const tok = decodeURIComponent(m[1]);
    sessionStorage.setItem(SESSION_TOKEN_KEY, tok);
    window.history.replaceState(null, "", window.location.pathname + window.location.search);
    return tok;
  }
  return sessionStorage.getItem(SESSION_TOKEN_KEY) || "";
}

const sessionToken = initSessionToken();

function newClientId() {
  if (window.crypto && typeof window.crypto.randomUUID === "function") {
    return window.crypto.randomUUID();
  }
  return `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 12)}`;
}

const state = {
  data: null,
  accounts: [],
  attachedMedia: [], // [{mediaId, filename}]
  coverMedia: null,  // {mediaId, filename}
  postClientId: newClientId(),
  articleClientId: newClientId(),
  postClientIdAttempted: false,
  articleClientIdAttempted: false,
  postMayHaveCommitted: false,
  articleMayHaveCommitted: false,
  postInFlight: false,
  articleInFlight: false,
  pendingProdSync: null, // {opts, planToken}
};

function setComposeWarning(elId, msg) {
  const el = $(elId);
  if (!el) return;
  if (!msg) {
    el.textContent = "";
    el.classList.add("hidden");
    return;
  }
  el.textContent = msg;
  el.classList.remove("hidden");
}

function rotatePostClientIdIfAttempted() {
  if (state.postClientIdAttempted) {
    state.postClientId = newClientId();
    state.postClientIdAttempted = false;
    if (state.postMayHaveCommitted) {
      setComposeWarning("postAmbiguousWarning",
        "The earlier unconfirmed post may have already gone through. Because you edited the form, publishing now will use a new ID — check the account's feed first so you don't post twice.");
    }
  }
}

function rotateArticleClientIdIfAttempted() {
  if (state.articleClientIdAttempted) {
    state.articleClientId = newClientId();
    state.articleClientIdAttempted = false;
    if (state.articleMayHaveCommitted) {
      setComposeWarning("artAmbiguousWarning",
        "The earlier unconfirmed article may have already gone through. Because you edited the form, publishing now will use a new ID — check the account's feed first so you don't publish twice.");
    }
  }
}

const DEFAULT_MAX_ROWS = 50;

const $ = (id) => document.getElementById(id);

// Escape text before it goes into innerHTML: handles, post text, file names and server error messages
// can all hold markup, and this page can change prod data.
const esc = (v) => String(v ?? "").replace(/[&<>"']/g, (c) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
}[c]));

function showToast(msg, isErr = false) {
  const t = $("toast");
  t.textContent = msg;
  t.style.borderColor = isErr ? "#ef4444" : "#38bdf8";
  t.classList.remove("hidden");
  clearTimeout(showToast._timer);
  showToast._timer = setTimeout(() => t.classList.add("hidden"), 4500);
}

function authHeaders(extra = {}) {
  const h = new Headers(extra);
  if (sessionToken) {
    h.set(SESSION_TOKEN_HEADER, sessionToken);
  }
  return h;
}

async function api(path, opts = {}) {
  const res = await fetch(path, { ...opts, headers: authHeaders(opts.headers) });
  const text = await res.text();
  let json = {};
  try { json = JSON.parse(text); } catch { json = { error: text }; }
  if (!res.ok) {
    const err = new Error(json.error || `HTTP ${res.status}`);
    err.httpStatus = res.status;
    err.validationError = Boolean(json.validationError);
    err.mayHaveCommitted = Boolean(json.mayHaveCommitted) || res.status >= 500;
    throw err;
  }
  return json;
}

async function downloadFile(path, fallbackFilename) {
  const res = await fetch(path, { headers: authHeaders() });
  if (!res.ok) {
    const text = await res.text();
    let msg = `HTTP ${res.status}`;
    try { msg = JSON.parse(text).error || msg; } catch { if (text) msg = text; }
    throw new Error(msg);
  }
  let filename = fallbackFilename;
  const cd = res.headers.get("Content-Disposition") || "";
  const m = cd.match(/filename="([^"]+)"/);
  if (m && m[1]) filename = m[1];
  const blob = await res.blob();
  const url = URL.createObjectURL(blob);
  try {
    const a = document.createElement("a");
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
  } finally {
    URL.revokeObjectURL(url);
  }
}

// Tabs
document.querySelectorAll(".tab").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".tab").forEach((b) => b.classList.remove("active"));
    document.querySelectorAll(".panel").forEach((p) => p.classList.add("hidden"));
    btn.classList.add("active");
    $("tab-" + btn.dataset.tab).classList.remove("hidden");
    if (btn.dataset.tab === "accounts") loadAccountsAndAllowlist();
    if (btn.dataset.tab === "queue") loadQueue();
  });
});

async function refreshState() {
  try {
    const s = await api("/api/state");
    state.data = s;
    $("envSelect").value = s.activeEnv;
    $("syncEnvLabel").textContent = s.activeEnv.toUpperCase();
    const badge = $("envBadge");
    badge.textContent = s.activeEnv.toUpperCase();
    badge.className = "badge " + (s.activeEnv === "prod" ? "badge-prod" : s.activeEnv === "dev" ? "badge-dev" : "badge-emu");

    const prodBanner = $("prodBanner");
    const prodUnlockedBanner = $("prodUnlockedBanner");
    const prodId = s.profiles.prod?.projectId || "dzeroth-prod";
    if (s.activeEnv === "prod" && !s.prodUnlocked) {
      $("prodExpectedId").textContent = prodId;
      prodBanner.classList.remove("hidden");
    } else {
      prodBanner.classList.add("hidden");
    }
    if (s.prodUnlocked) {
      $("prodUnlockedId").textContent = prodId;
      prodUnlockedBanner.classList.remove("hidden");
    } else {
      prodUnlockedBanner.classList.add("hidden");
    }

    renderQueueAlertBanner(s);

    $("statAccounts").textContent = s.stats.accounts || 0;
    $("statCommunities").textContent = s.stats.communities || 0;
    $("statLists").textContent = s.stats.lists || 0;
    $("statPosts").textContent = s.stats.posts || 0;
    $("statArticles").textContent = s.stats.articles || 0;
    $("statQueue").textContent = s.queuePending || 0;
    $("queueBadge").textContent = s.queuePending || 0;
    $("btnToggleQueue").textContent = s.queuePaused ? "Resume Worker" : "Pause Worker";
    $("btnTestAppCheckSync").classList.toggle("hidden", s.activeEnv === "emulator");
    if (s.mediaRootDir && !$("excelMediaRoot").value) {
      $("excelMediaRoot").value = s.mediaRootDir;
    }

    // Populate community dropdown in Quick Composer.
    const commSel = $("postCommunitySelect");
    const curComm = commSel.value;
    commSel.innerHTML = `<option value="">Public Timeline (no community)</option>`;
    Object.entries(s.communities || {}).forEach(([k, id]) => {
      const opt = document.createElement("option");
      opt.value = k;
      opt.textContent = `${k} (${id})`;
      commSel.appendChild(opt);
    });
    commSel.value = curComm;

    await loadAccountsDropdowns();
  } catch (e) {
    showToast(e.message, true);
  }
}

async function loadAccountsDropdowns() {
  const res = await api("/api/accounts");
  state.accounts = res.accounts || [];
  const fill = (selId) => {
    const sel = $(selId);
    const prev = sel.value;
    sel.innerHTML = "";
    if (state.accounts.length === 0) {
      sel.innerHTML = `<option value="">No provisioned accounts yet (Sync Excel first)</option>`;
      return;
    }
    state.accounts.forEach((a) => {
      const opt = document.createElement("option");
      opt.value = a.accountKey;
      opt.textContent = `${a.accountKey} — @${a.handle || "?"} (${a.niche || "General"})${a.paused ? " [PAUSED]" : ""}`;
      sel.appendChild(opt);
    });
    if (prev) sel.value = prev;
  };
  fill("postAccountSelect");
  fill("artAccountSelect");
}

async function loadAccountsAndAllowlist() {
  await loadAccountsDropdowns();
  const tbody = $("accountsTbody");
  tbody.innerHTML = "";
  state.accounts.forEach((a) => {
    const tr = document.createElement("tr");
    tr.innerHTML = `
      <td><code>${esc(a.accountKey)}</code></td>
      <td>@${esc(a.handle)}</td>
      <td>${esc(a.displayName)}</td>
      <td>${esc(a.niche)}</td>
      <td><code>${esc(a.uid || "—")}</code></td>
      <td>${a.paused ? "Paused" : a.uid ? "Active" : "Pending"}</td>
      <td>
        <button class="btn btn-sm btn-secondary" data-act="pause" data-key="${esc(a.accountKey)}" data-paused="${a.paused ? "1" : "0"}">${a.paused ? "Resume" : "Pause"}</button>
        ${a.uid ? `<button class="btn btn-sm btn-ghost" data-act="signin">Sign-in details</button>
        <button class="btn btn-sm btn-ghost" data-act="password">Set password</button>` : ""}
      </td>
    `;
    const signin = tr.querySelector('[data-act="signin"]');
    if (signin) signin.addEventListener("click", () => showSignIn(a.accountKey));
    const setPw = tr.querySelector('[data-act="password"]');
    if (setPw) setPw.addEventListener("click", () => setPassword(a.accountKey));
    tr.querySelector('[data-act="pause"]').addEventListener("click", async (ev) => {
      const key = ev.target.dataset.key;
      const paused = ev.target.dataset.paused === "0";
      await api("/api/accounts/pause", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ accountKey: key, paused }),
      });
      showToast(`${key} ${paused ? "paused" : "resumed"}`);
      loadAccountsAndAllowlist();
    });
    tbody.appendChild(tr);
  });

  const allow = await api("/api/dev/allowlist");
  $("allowlistSnippet").textContent = allow.snippet;
}

// Sign-in details: the account's email and password, to sign in to the app with it (the accounts are the
// founder's real accounts, used daily). Shown in a dialog, never logged.
async function showSignIn(accountKey) {
  try {
    const res = await api("/api/accounts/signin", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ accountKey }),
    });
    $("signinAccount").textContent = res.accountKey;
    $("signinEmail").value = res.email;
    $("signinPassword").value = res.password;
    $("signinDialog").showModal();
  } catch (e) {
    showToast(e.message, true);
  }
}

// Set password: Firebase and the vault change together, so the app and Seed Studio keep agreeing. The password is typed
// into hidden fields of a dialog (never a prompt box, which shows it in plain text) and cleared when the dialog closes.
function setPassword(accountKey) {
  $("passwordAccount").textContent = accountKey;
  $("passwordNew").value = "";
  $("passwordRepeat").value = "";
  $("passwordDialog").dataset.account = accountKey;
  $("passwordDialog").showModal();
  $("passwordNew").focus();
}

$("passwordForm").addEventListener("submit", async (ev) => {
  ev.preventDefault();
  const accountKey = $("passwordDialog").dataset.account;
  const pw = $("passwordNew").value;
  if (Array.from(pw).length < 15) {
    showToast("Use at least 15 characters (the app's rule).", true);
    return;
  }
  if (pw !== $("passwordRepeat").value) {
    showToast("The two passwords don't match.", true);
    return;
  }
  try {
    await api("/api/accounts/password", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ accountKey, password: pw }),
    });
    $("passwordDialog").close();
    showToast(`Password of ${accountKey} changed in Firebase and Seed Studio`);
  } catch (e) {
    showToast(e.message, true);
  }
});

$("btnPasswordCancel").addEventListener("click", () => $("passwordDialog").close());
$("passwordDialog").addEventListener("close", () => {
  $("passwordNew").value = "";
  $("passwordRepeat").value = "";
});

for (const [btn, field] of [["btnCopySigninEmail", "signinEmail"], ["btnCopySigninPassword", "signinPassword"]]) {
  $(btn).addEventListener("click", async () => {
    await navigator.clipboard.writeText($(field).value);
    showToast("Copied");
  });
}
$("btnCloseSignin").addEventListener("click", () => {
  $("signinPassword").value = "";
  $("signinDialog").close();
});

$("btnCopyAllowlist").addEventListener("click", async () => {
  await navigator.clipboard.writeText($("allowlistSnippet").textContent);
  showToast("Dev allowlist snippet copied to clipboard");
});

$("btnRefreshAccounts").addEventListener("click", loadAccountsAndAllowlist);

// Environment switching & settings modal
$("envSelect").addEventListener("change", async () => {
  try {
    await api("/api/env", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ activeEnv: $("envSelect").value }),
    });
    await refreshState();
    showToast("Switched environment to " + $("envSelect").value.toUpperCase());
  } catch (e) {
    await refreshState();
    showToast(e.message, true);
  }
});

$("btnConfirmProd").addEventListener("click", async () => {
  try {
    await api("/api/prod/confirm", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ projectId: $("prodConfirmInput").value }),
    });
    $("prodConfirmInput").value = "";
    await refreshState();
    showToast("Production writes unlocked for this session");
  } catch (e) {
    showToast(e.message, true);
  }
});

$("chkClearAppCheckDebug").addEventListener("change", () => {
  const clearing = $("chkClearAppCheckDebug").checked;
  $("cfgAppCheckDebug").disabled = clearing;
  if (clearing) $("cfgAppCheckDebug").value = "";
});

$("btnLockProd").addEventListener("click", async () => {
  try {
    await api("/api/prod/lock", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: "{}",
    });
    state.pendingProdSync = null;
    if ($("prodSyncDialog").open) $("prodSyncDialog").close();
    await refreshState();
    showToast("Production writes locked");
  } catch (e) {
    showToast(e.message, true);
  }
});

$("btnEnvSettings").addEventListener("click", () => {
  const env = state.data.activeEnv;
  const p = state.data.profiles[env];
  $("modalEnvName").textContent = env.toUpperCase();
  $("cfgApiUrl").value = p.apiUrl || "";
  $("cfgProjectId").value = p.projectId || "";
  $("cfgWebApiKey").value = "";
  $("cfgWebApiKey").placeholder = p.hasWebApiKey ? "Stored (leave blank to keep)" : "AIza...";
  $("cfgAppCheckId").value = p.appCheckAppId || "";
  $("cfgAppCheckDebug").value = "";
  $("cfgAppCheckDebug").disabled = false;
  $("cfgAppCheckDebug").placeholder = p.hasAppCheckDebugToken
    ? "Stored in OS keychain (leave blank to keep)"
    : "UUID debug token (stored in OS keychain)";
  $("chkClearAppCheckDebug").checked = false;
  $("clearAppCheckRow").classList.toggle("hidden", !p.hasAppCheckDebugToken);
  $("cfgAuthEmu").value = p.authEmulatorUrl || "";
  $("cfgClientHeader").value = p.clientHeader || "web/2";
  $("cfgPaceMs").value = p.paceMillis ?? 300;
  $("appCheckTestResult").classList.add("hidden");
  $("appCheckTestResult").textContent = "";
  $("btnTestAppCheck").classList.toggle("hidden", env === "emulator");
  $("envModal").classList.remove("hidden");
});

$("btnCloseModal").addEventListener("click", () => $("envModal").classList.add("hidden"));

async function runAppCheckTest(resultEl) {
  const env = state.data?.activeEnv;
  if (!env || env === "emulator") {
    showToast("App Check is only used in dev and prod environments", true);
    return;
  }
  if (resultEl) {
    resultEl.className = "issue-item";
    resultEl.style.borderLeft = "3px solid #38bdf8";
    resultEl.textContent = `Testing App Check debug token exchange for ${env.toUpperCase()}…`;
    resultEl.classList.remove("hidden");
  }
  try {
    const res = await api("/api/appcheck/test", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ env }),
    });
    const msg = `App Check OK for ${String(res.env || env).toUpperCase()} (TTL ${res.ttl}, expires ${res.expiresAt}).`;
    if (resultEl) {
      resultEl.className = "issue-item";
      resultEl.style.borderLeft = "3px solid #22c55e";
      resultEl.textContent = msg;
    }
    showToast(msg);
  } catch (e) {
    if (resultEl) {
      resultEl.className = "issue-item issue-error";
      resultEl.style.borderLeft = "";
      resultEl.textContent = e.message;
    }
    showToast(e.message, true);
  }
}

$("btnTestAppCheck").addEventListener("click", async () => {
  if ($("cfgAppCheckDebug").value.trim() || $("cfgWebApiKey").value.trim()) {
    showToast("Click Save Settings first so the newly entered key/token is saved before testing", true);
    return;
  }
  await runAppCheckTest($("appCheckTestResult"));
});

$("btnTestAppCheckSync").addEventListener("click", () => runAppCheckTest(null));

$("btnSaveEnvCfg").addEventListener("click", async () => {
  const env = state.data.activeEnv;
  const clearDebug = $("chkClearAppCheckDebug").checked;
  try {
    await api("/api/env", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        activeEnv: env,
        profile: {
          name: env,
          apiUrl: $("cfgApiUrl").value.trim(),
          projectId: $("cfgProjectId").value.trim(),
          webApiKey: $("cfgWebApiKey").value.trim(),
          appCheckAppId: $("cfgAppCheckId").value.trim(),
          appCheckDebugToken: clearDebug ? "" : $("cfgAppCheckDebug").value.trim(),
          clearAppCheckDebugToken: clearDebug,
          authEmulatorUrl: $("cfgAuthEmu").value.trim(),
          clientHeader: $("cfgClientHeader").value.trim() || "web/2",
          paceMillis: parseInt($("cfgPaceMs").value, 10) || 200,
        },
      }),
    });
    $("cfgWebApiKey").value = "";
    $("cfgAppCheckDebug").value = "";
    $("cfgAppCheckDebug").disabled = false;
    $("chkClearAppCheckDebug").checked = false;
    $("envModal").classList.add("hidden");
    await refreshState();
    showToast("Saved settings for " + env.toUpperCase());
  } catch (e) {
    showToast(e.message, true);
  }
});

// Authenticated workbook downloads (template & synced export)
$("btnDownloadTemplate").addEventListener("click", async () => {
  try {
    await downloadFile("/api/template", "dzeroth-seed-template.xlsx");
  } catch (e) {
    showToast(e.message, true);
  }
});

$("btnExportExcel").addEventListener("click", async () => {
  try {
    const env = state.data?.activeEnv || "seed";
    await downloadFile("/api/excel/export", `dzeroth-seed-${env}-synced.xlsx`);
  } catch (e) {
    showToast(e.message, true);
  }
});

// Excel upload & sync
$("excelFileInput").addEventListener("change", async (ev) => {
  const file = ev.target.files[0];
  if (!file) return;
  const fd = new FormData();
  fd.append("file", file);
  fd.append("mediaRootDir", $("excelMediaRoot").value.trim());
  try {
    const res = await api("/api/excel/upload", { method: "POST", body: fd });
    $("excelSummary").classList.remove("hidden");
    $("excelCounts").innerHTML = Object.entries(res.counts)
      .map(([k, v]) => `<span><strong>${esc(k)}:</strong> ${esc(v)}</span>`).join("");
    const issuesEl = $("excelIssues");
    if (!res.issues || res.issues.length === 0) {
      issuesEl.innerHTML = `<div class="issue-item" style="border-left:3px solid #22c55e;">Validation passed with 0 errors.</div>`;
    } else {
      issuesEl.innerHTML = res.issues.map((i) =>
        `<div class="issue-item issue-${esc(i.severity)}"><strong>[${esc(i.sheet)} row ${esc(i.rowNum)}]</strong> ${esc(i.field)}: ${esc(i.message)}</div>`
      ).join("");
    }
    showToast("Excel parsed & validated");
  } catch (e) {
    showToast(e.message, true);
  }
});

function formatEvents(events) {
  return (events || [])
    .map((e) => `[${e.timestamp}] [${(e.status || "").toUpperCase()}] ${e.sheet || ""}/${e.key || ""}: ${e.message}`)
    .join("\n");
}

// Polls the background sync until it finishes. The sync itself keeps running if the tab closes.
async function followSync(dryRun) {
  const log = $("syncLog");
  log.classList.remove("hidden");
  $("btnSyncCancel").classList.remove("hidden");
  let next = 0;
  try {
    for (;;) {
      const st = await api(`/api/excel/sync/status?since=${next}`);
      if (st.events && st.events.length) {
        log.textContent += (log.textContent.endsWith("\n") || !log.textContent ? "" : "\n") + formatEvents(st.events);
        log.scrollTop = log.scrollHeight;
      }
      next = st.next || next;
      if (!st.running) break;
      await new Promise((r) => setTimeout(r, 1500));
    }
    await refreshState();
    showToast(dryRun ? "Dry run complete" : "Sync complete — you can now Export Synced Excel");
  } catch (e) {
    log.textContent += "\nERROR: " + e.message;
    showToast(e.message, true);
  } finally {
    $("btnSyncCancel").classList.add("hidden");
  }
}

function updateCapConfirmVisibility() {
  const val = parseInt($("syncMaxRows").value, 10);
  const row = $("syncCapConfirmRow");
  if (!Number.isNaN(val) && val > DEFAULT_MAX_ROWS) {
    $("syncCapConfirmTarget").textContent = String(val);
    row.classList.remove("hidden");
  } else {
    row.classList.add("hidden");
    $("syncMaxRowsConfirm").value = "";
  }
}

$("syncMaxRows").addEventListener("input", updateCapConfirmVisibility);

function collectSyncOptions(dryRun) {
  const maxRows = parseInt($("syncMaxRows").value, 10) || DEFAULT_MAX_ROWS;
  return {
    accounts: $("chkAccounts").checked,
    communities: $("chkCommunities").checked,
    lists: $("chkLists").checked,
    posts: $("chkPosts").checked,
    articles: $("chkArticles").checked,
    interactions: $("chkInteractions").checked,
    overwriteProfiles: $("chkOverwriteProfiles").checked,
    mediaRootDir: $("excelMediaRoot").value.trim(),
    dryRun,
    maxRows,
    maxRowsConfirm: $("syncMaxRowsConfirm").value.trim(),
  };
}

async function executeSync(payload) {
  const log = $("syncLog");
  log.classList.remove("hidden");
  log.textContent = payload.dryRun ? "Running dry-run preview...\n" : "Syncing selected tabs...\n";
  try {
    await api("/api/excel/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    });
  } catch (e) {
    log.textContent += "\nERROR: " + e.message;
    showToast(e.message, true);
    return;
  }
  await followSync(payload.dryRun);
}

function showProdSyncDialog(plan, opts) {
  const c = plan.counts || {};
  $("prodSyncProjectId").textContent = plan.projectId || "dzeroth-prod";
  const rows = [
    ["Accounts", c.accounts || 0],
    ["Communities", c.communities || 0],
    ["Lists", c.lists || 0],
    ["Posts", c.posts || 0],
    ["Articles", c.articles || 0],
    ["Interactions", c.interactions || 0],
    ["Skipped (unchanged / already synced / disabled)", c.skipped || 0],
    ["Total rows to sync", c.totalRows || 0],
    ["Estimated API calls", plan.estimatedApiCalls || 0],
  ];
  $("prodSyncSummary").innerHTML = rows
    .map(([label, val]) => `<div class="plan-cell"><span>${esc(label)}</span><strong>${esc(val)}</strong></div>`)
    .join("");
  const note = $("prodSyncCapNote");
  if (plan.willHitCap) {
    note.textContent = `Per-run row cap (${plan.maxRows}) will stop cleanly after ${plan.plannedRows} of ${c.totalRows} rows (~${plan.estimatedApiCalls || 0} API calls). Re-run or raise the cap for the remaining rows.`;
    note.classList.remove("hidden");
  } else {
    note.classList.add("hidden");
  }
  state.pendingProdSync = { opts, planToken: plan.token };
  $("prodSyncDialog").showModal();
}

async function runSync(dryRun) {
  const opts = collectSyncOptions(dryRun);
  if (!dryRun && state.data?.activeEnv === "prod") {
    try {
      const plan = await api("/api/excel/sync/plan", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(opts),
      });
      showProdSyncDialog(plan, opts);
    } catch (e) {
      showToast(e.message, true);
    }
    return;
  }
  await executeSync(opts);
}

$("btnConfirmProdSync").addEventListener("click", async () => {
  const pending = state.pendingProdSync;
  state.pendingProdSync = null;
  if ($("prodSyncDialog").open) $("prodSyncDialog").close();
  if (!pending) return;
  await executeSync({ ...pending.opts, planToken: pending.planToken });
});

$("btnCancelProdSync").addEventListener("click", () => {
  state.pendingProdSync = null;
  if ($("prodSyncDialog").open) $("prodSyncDialog").close();
});

$("prodSyncDialog").addEventListener("cancel", () => {
  state.pendingProdSync = null;
});

$("btnSyncCancel").addEventListener("click", async () => {
  try {
    await api("/api/excel/sync/cancel", { method: "POST", headers: { "Content-Type": "application/json" }, body: "{}" });
    showToast("Cancelling sync after the current row…");
  } catch (e) {
    showToast(e.message, true);
  }
});

// A sync or reset started before this tab was opened (or before a reload) is picked up again.
(async () => {
  try {
    const st = await api("/api/excel/sync/status");
    if (st.running && st.kind === "reset") {
      $("resetLog").textContent = "Reset in progress...\n";
      await followReset();
    } else if (st.running) {
      $("syncLog").textContent = "Sync in progress...\n";
      await followSync(st.dryRun);
    }
  } catch (_) { /* no job yet */ }
})();

// Polls the background reset until it finishes. The reset itself keeps running if the tab closes.
async function followReset() {
  const log = $("resetLog");
  log.classList.remove("hidden");
  let next = 0;
  let failed = 0;
  try {
    for (;;) {
      const st = await api(`/api/excel/sync/status?since=${next}`);
      if (st.events && st.events.length) {
        failed += st.events.filter((e) => e.status === "error").length;
        log.textContent += (log.textContent.endsWith("\n") || !log.textContent ? "" : "\n") + formatEvents(st.events);
        log.scrollTop = log.scrollHeight;
      }
      next = st.next || next;
      if (!st.running) break;
      await new Promise((r) => setTimeout(r, 1500));
    }
    await refreshState();
    loadAccountsAndAllowlist();
    showToast(failed ? "Reset finished with errors; see the log" : "Environment reset");
  } catch (e) {
    log.textContent += "\nERROR: " + e.message;
    showToast(e.message, true);
  }
}

$("btnReset").addEventListener("click", async () => {
  const log = $("resetLog");
  try {
    const pv = await api("/api/reset/preview");
    if (!pv.allowed) {
      showToast(pv.reason || "This environment cannot be reset from Seed Studio.", true);
      return;
    }
    const s = pv.stats || {};
    const typed = prompt(
      `This deletes ${s.accounts || 0} account(s) in ${pv.env} with all their posts, articles, lists and communities, ` +
      `and cancels ${pv.queuePending || 0} pending queue item(s). It cannot be undone.\n\nType "${pv.env}" to confirm.`);
    if (typed === null) return;
    log.classList.remove("hidden");
    log.textContent = "Resetting...\n";
    await api("/api/reset", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ confirm: typed.trim() }),
    });
    await followReset();
  } catch (e) {
    log.classList.remove("hidden");
    log.textContent += "\nERROR: " + e.message;
    showToast(e.message, true);
  }
});

$("btnDryRun").addEventListener("click", () => runSync(true));
$("btnSyncRun").addEventListener("click", () => runSync(false));

// Quick Composer: Post + Media/Video
$("postText").addEventListener("input", () => {
  $("postCharCount").textContent = `(${[...$("postText").value].length} / 280)`;
});

$("postTypeSelect").addEventListener("change", () => {
  const t = $("postTypeSelect").value;
  $("pollFields").classList.toggle("hidden", t !== "poll");
  $("parentField").classList.toggle("hidden", t !== "reply" && t !== "quote");
});

function renderAttachedMedia() {
  const el = $("attachedMediaList");
  el.innerHTML = "";
  state.attachedMedia.forEach((m, idx) => {
    const chip = document.createElement("span");
    chip.className = "chip";
    chip.innerHTML = `${esc(m.filename)} (<code>${esc(m.mediaId.slice(0, 8))}…</code>) <button type="button">&times;</button>`;
    chip.querySelector("button").addEventListener("click", () => {
      state.attachedMedia.splice(idx, 1);
      rotatePostClientIdIfAttempted();
      renderAttachedMedia();
    });
    el.appendChild(chip);
  });
}

$("btnUploadPostMedia").addEventListener("click", async () => {
  const accountKey = $("postAccountSelect").value;
  const files = $("postMediaInput").files;
  if (!accountKey) return showToast("Select a persona first", true);
  if (!files || files.length === 0) return showToast("Choose at least one photo, GIF, or MP4 video", true);
  for (const file of files) {
    const fd = new FormData();
    fd.append("accountKey", accountKey);
    fd.append("purpose", "POST");
    fd.append("file", file);
    try {
      showToast(`Uploading ${file.name}...`);
      const res = await api("/api/media/upload", { method: "POST", body: fd });
      state.attachedMedia.push(res);
      rotatePostClientIdIfAttempted();
      renderAttachedMedia();
      showToast(`Uploaded ${file.name} (READY)`);
    } catch (e) {
      showToast(`Upload ${file.name} failed: ${e.message}`, true);
    }
  }
  $("postMediaInput").value = "";
});

for (const id of ["postAccountSelect", "postCommunitySelect", "postTypeSelect", "postText", "pollChoices", "pollDuration", "parentPostId", "postScheduleAt"]) {
  $(id).addEventListener("input", rotatePostClientIdIfAttempted);
  $(id).addEventListener("change", rotatePostClientIdIfAttempted);
}

$("btnPublishPost").addEventListener("click", async () => {
  if (state.postInFlight) return;
  const accountKey = $("postAccountSelect").value;
  if (!accountKey) return showToast("Select a persona first", true);
  const postType = $("postTypeSelect").value;
  const sched = $("postScheduleAt").value;
  const btn = $("btnPublishPost");
  const origLabel = btn.textContent;
  state.postInFlight = true;
  state.postClientIdAttempted = true;
  btn.disabled = true;
  btn.textContent = "Publishing…";
  try {
    const uploadedTimes = state.attachedMedia.map((m) => m.uploadedAt).filter(Boolean).sort();
    const res = await api("/api/compose/post", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        clientId: state.postClientId,
        accountKey,
        communityKey: $("postCommunitySelect").value,
        postType,
        text: $("postText").value,
        mediaIds: state.attachedMedia.map((m) => m.mediaId),
        hasGif: state.attachedMedia.some((m) => Boolean(m.isGif)),
        mediaUploadedAt: uploadedTimes[0] || "",
        pollChoices: $("pollChoices").value.split("|").map((s) => s.trim()).filter(Boolean),
        pollDurationMins: parseInt($("pollDuration").value, 10) || 1440,
        parentPostId: $("parentPostId").value.trim(),
        scheduledAt: sched ? new Date(sched).toISOString() : "",
        mode: sched ? "auto_schedule" : "now",
      }),
    });
    // Rotate clientId after success; unchanged retries after a network/5xx/in-progress failure reuse the same ID.
    state.postClientId = newClientId();
    state.postClientIdAttempted = false;
    state.postMayHaveCommitted = false;
    setComposeWarning("postAmbiguousWarning", "");
    $("postText").value = "";
    $("postCharCount").textContent = "(0 / 280)";
    state.attachedMedia = [];
    renderAttachedMedia();
    await refreshState();
    showToast(`Post ${res.status}: ${res.postId || res.scheduledId || res.message}`);
  } catch (e) {
    // Rotate clientId only on explicit validation errors; upstream 5xx/timeout/dropped-reply/precondition errors
    // keep the same clientId so an unchanged retry reuses the same idempotency key.
    const mayHaveCommitted = !e || e.mayHaveCommitted === true || !e.httpStatus || e.httpStatus >= 500;
    if (e && e.validationError === true) {
      state.postClientId = newClientId();
      state.postClientIdAttempted = false;
      state.postMayHaveCommitted = false;
      setComposeWarning("postAmbiguousWarning", "");
      showToast(e.message, true);
    } else if (mayHaveCommitted) {
      state.postMayHaveCommitted = true;
      setComposeWarning("postAmbiguousWarning",
        "This post may have already gone through (reply was lost or upstream returned an error). Click Publish Post again without editing to retry safely with the same ID, or check the account's feed before editing.");
      showToast(`${e.message} — This post may have already gone through; check the feed before editing, or retry without editing.`, true);
    } else {
      state.postMayHaveCommitted = false;
      setComposeWarning("postAmbiguousWarning", "");
      showToast(e.message, true);
    }
  } finally {
    state.postInFlight = false;
    btn.disabled = false;
    btn.textContent = origLabel;
  }
});

// Quick Composer: Articles
$("btnUploadCover").addEventListener("click", async () => {
  const accountKey = $("artAccountSelect").value;
  const file = $("artCoverInput").files[0];
  if (!accountKey || !file) return showToast("Select persona and cover image first", true);
  const fd = new FormData();
  fd.append("accountKey", accountKey);
  fd.append("purpose", "POST");
  fd.append("file", file);
  try {
    showToast("Uploading cover image...");
    const res = await api("/api/media/upload", { method: "POST", body: fd });
    state.coverMedia = res;
    rotateArticleClientIdIfAttempted();
    $("artCoverChip").innerHTML = `<span class="chip">${esc(res.filename)} (<code>${esc(res.mediaId.slice(0, 8))}…</code>)</span>`;
    showToast("Cover uploaded (READY)");
  } catch (e) {
    showToast(e.message, true);
  }
});

$("artInlineImgInput").addEventListener("change", async (ev) => {
  const accountKey = $("artAccountSelect").value;
  const file = ev.target.files[0];
  if (!accountKey || !file) return showToast("Select author persona first", true);
  const fd = new FormData();
  fd.append("accountKey", accountKey);
  fd.append("purpose", "POST");
  fd.append("file", file);
  try {
    showToast(`Uploading inline image ${file.name}...`);
    const res = await api("/api/media/upload", { method: "POST", body: fd });
    const ta = $("artBody");
    ta.value += `\n\n![${file.name}](${res.mediaId})\n`;
    rotateArticleClientIdIfAttempted();
    showToast("Inline image uploaded & inserted into Markdown");
  } catch (e) {
    showToast(e.message, true);
  }
  ev.target.value = "";
});

for (const id of ["artAccountSelect", "artTitle", "artBody", "artCaption", "artScheduleAt"]) {
  $(id).addEventListener("input", rotateArticleClientIdIfAttempted);
  $(id).addEventListener("change", rotateArticleClientIdIfAttempted);
}

$("btnPublishArticle").addEventListener("click", async () => {
  if (state.articleInFlight) return;
  const accountKey = $("artAccountSelect").value;
  if (!accountKey) return showToast("Select author persona first", true);
  const sched = $("artScheduleAt").value;
  const btn = $("btnPublishArticle");
  const origLabel = btn.textContent;
  state.articleInFlight = true;
  state.articleClientIdAttempted = true;
  btn.disabled = true;
  btn.textContent = "Publishing…";
  try {
    const res = await api("/api/compose/article", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        clientId: state.articleClientId,
        accountKey,
        title: $("artTitle").value.trim(),
        coverMediaId: state.coverMedia?.mediaId || "",
        coverUploadedAt: state.coverMedia?.uploadedAt || "",
        bodyMarkdown: $("artBody").value,
        caption: $("artCaption").value.trim(),
        scheduledAt: sched ? new Date(sched).toISOString() : "",
      }),
    });
    // Rotate clientId after success; unchanged retries after a network/5xx/in-progress failure reuse the same ID.
    state.articleClientId = newClientId();
    state.articleClientIdAttempted = false;
    state.articleMayHaveCommitted = false;
    setComposeWarning("artAmbiguousWarning", "");
    $("artTitle").value = "";
    $("artBody").value = "";
    $("artCaption").value = "";
    state.coverMedia = null;
    $("artCoverChip").innerHTML = "";
    await refreshState();
    showToast(`Article ${res.status}: ${res.articleId || res.message}`);
  } catch (e) {
    // Rotate clientId only on explicit validation errors; upstream 5xx/timeout/dropped-reply/precondition errors
    // keep the same clientId so an unchanged retry reuses the same idempotency key.
    const mayHaveCommitted = !e || e.mayHaveCommitted === true || !e.httpStatus || e.httpStatus >= 500;
    if (e && e.validationError === true) {
      state.articleClientId = newClientId();
      state.articleClientIdAttempted = false;
      state.articleMayHaveCommitted = false;
      setComposeWarning("artAmbiguousWarning", "");
      showToast(e.message, true);
    } else if (mayHaveCommitted) {
      state.articleMayHaveCommitted = true;
      setComposeWarning("artAmbiguousWarning",
        "This article may have already gone through (or publication is still in progress). Click Publish Article again without editing to retry safely with the same ID, or check the account's feed before editing.");
      showToast(`${e.message} — This article may have already gone through; check the feed before editing, or retry without editing.`, true);
    } else {
      state.articleMayHaveCommitted = false;
      setComposeWarning("artAmbiguousWarning", "");
      showToast(e.message, true);
    }
  } finally {
    state.articleInFlight = false;
    btn.disabled = false;
    btn.textContent = origLabel;
  }
});

function renderQueueAlertBanner(s) {
  const banner = $("queueAlertBanner");
  const overdue = s.overdueQueue || [];
  const expiring = s.expiringMedia || [];
  if (overdue.length === 0 && expiring.length === 0) {
    banner.classList.add("hidden");
    banner.classList.remove("has-expired");
    banner.innerHTML = "";
    return;
  }
  const hasExpired = expiring.some((w) => w.expired);
  banner.classList.toggle("has-expired", hasExpired);
  banner.classList.remove("hidden");

  const lines = [];
  if (overdue.length > 0) {
    const preview = overdue.slice(0, 4).map((it) =>
      `<li><code>${esc(it.env)}</code> · <code>${esc(it.accountKey)}</code> (${esc(it.kind)}): "${esc(it.summary)}" due ${esc(new Date(it.dueAt).toISOString().slice(0, 16).replace("T", " "))} UTC — <strong>why:</strong> ${esc(it.overdueReason)}</li>`
    ).join("");
    const more = overdue.length > 4 ? `<li>…and ${overdue.length - 4} more overdue item(s)</li>` : "";
    lines.push(`<div><strong>DRIP QUEUE OVERDUE (${overdue.length} across all environments):</strong><ul class="queue-alert-list">${preview}${more}</ul></div>`);
  }
  if (expiring.length > 0) {
    const preview = expiring.slice(0, 4).map((w) =>
      `<li><code>${esc(w.env)}</code> · <code>${esc(w.accountKey)}</code>: "${esc(w.summary)}" — <strong>${w.expired ? "EXPIRED" : "EXPIRING"}:</strong> ${esc(w.message)}</li>`
    ).join("");
    const more = expiring.length > 4 ? `<li>…and ${expiring.length - 4} more expiring media warning(s)</li>` : "";
    lines.push(`<div style="margin-top:${overdue.length ? "8px" : "0"};"><strong>PRE-UPLOADED MEDIA ORPHAN EXPIRY (${expiring.length}):</strong><ul class="queue-alert-list">${preview}${more}</ul></div>`);
  }
  const hasOtherEnv = overdue.some((it) => it.env !== s.activeEnv) || expiring.some((w) => w.env !== s.activeEnv);
  banner.innerHTML = `
    <div>${lines.join("")}</div>
    <button id="btnOpenQueueAlerts" type="button" class="btn btn-secondary btn-sm">Open Drip Queue</button>
  `;
  $("btnOpenQueueAlerts").addEventListener("click", () => {
    if (hasOtherEnv) {
      $("chkQueueAllEnvs").checked = true;
    }
    const tabBtn = document.querySelector('.tab[data-tab="queue"]');
    if (tabBtn) tabBtn.click();
  });
}

// Drip Queue
async function loadQueue() {
  const showAll = $("chkQueueAllEnvs").checked;
  const res = await api(showAll ? "/api/queue?all=1" : "/api/queue");
  $("btnToggleQueue").textContent = res.paused ? "Resume Worker" : "Pause Worker";
  const tbody = $("queueTbody");
  tbody.innerHTML = "";
  (res.items || []).forEach((it) => {
    const tr = document.createElement("tr");
    const envClass = it.env === "prod" ? "badge-prod" : it.env === "dev" ? "badge-dev" : "badge-emu";
    const badges = [];
    if (it.overdue) {
      badges.push(`<span class="q-badge q-badge-overdue">OVERDUE</span>`);
      (it.overdueReasons || []).forEach((r) => {
        badges.push(`<span class="q-badge q-badge-reason">${esc(r)}</span>`);
      });
    }
    if (it.mediaExpired) {
      badges.push(`<span class="q-badge q-badge-media-expired" title="${esc(it.mediaExpiryNote || "")}">MEDIA EXPIRED</span>`);
    } else if (it.mediaExpiring) {
      badges.push(`<span class="q-badge q-badge-media-warn" title="${esc(it.mediaExpiryNote || "")}">MEDIA EXPIRING</span>`);
    }
    const statusCell = `<div>${esc(it.status)}</div>${badges.length ? `<div>${badges.join("")}</div>` : ""}${it.mediaExpiryNote ? `<div class="muted" style="font-size:11px;margin-top:2px;">${esc(it.mediaExpiryNote)}</div>` : ""}`;
    tr.innerHTML = `
      <td><span class="badge ${envClass}">${esc(String(it.env || "").toUpperCase())}</span></td>
      <td><code>${new Date(it.dueAt).toISOString().slice(0, 16).replace("T", " ")}</code></td>
      <td>${esc(it.kind)}</td>
      <td><code>${esc(it.accountKey)}</code></td>
      <td>${esc(it.summary)}</td>
      <td>${statusCell}</td>
      <td>${it.lastError ? `<span style="color:#fca5a5">${esc(it.lastError)}</span>` : esc(it.resultId || "—")}</td>
      <td>
        ${it.status === "pending" ? `<button class="btn btn-sm btn-primary" data-act="run" data-id="${esc(it.id)}">Run Now</button> <button class="btn btn-sm btn-ghost" data-act="cancel" data-id="${esc(it.id)}">Cancel</button>` : ""}
        ${it.status === "failed" ? `<button class="btn btn-sm btn-secondary" data-act="retry" data-id="${esc(it.id)}">Retry</button>` : ""}
      </td>
    `;
    tr.querySelectorAll("button").forEach((b) => {
      b.addEventListener("click", async () => {
        const act = b.dataset.act;
        try {
          await api(`/api/queue/${act}`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ id: b.dataset.id }),
          });
          showToast(`Queue item ${act} succeeded`);
          loadQueue();
          refreshState();
        } catch (e) {
          showToast(e.message, true);
          loadQueue();
        }
      });
    });
    tbody.appendChild(tr);
  });
}

$("chkQueueAllEnvs").addEventListener("change", loadQueue);

$("btnToggleQueue").addEventListener("click", async () => {
  const paused = !state.data.queuePaused;
  await api("/api/queue/toggle", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ paused }),
  });
  await refreshState();
  await loadQueue();
  showToast(paused ? "Drip worker paused" : "Drip worker resumed");
});

$("btnRefreshQueue").addEventListener("click", loadQueue);

refreshState();
