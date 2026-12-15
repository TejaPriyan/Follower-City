/* Follower City admin website
   ---------------------------------------------------------------
   What this file does:
     1. Signs you in with Supabase Auth (email + password).
     2. Loads every follower and shows them in a searchable list.
     3. Lets you add, bulk add, edit, hide/show and delete followers.
     4. Shows the live follower count and the next milestone.

   It only ever uses the PUBLISHABLE key. The database rules you installed
   (Row Level Security) decide what this login is allowed to do.
   --------------------------------------------------------------- */
(function () {
  "use strict";

  // ---------- Settings ----------

  // The numbers 1 to 9 are stored in the database. Styles 1 to 6 are standard
  // houses (picked by Random); styles 7 to 9 are luxury upgrade tiers.
  // The Roblox game and 3D city build the same nine houses, so do not change the numbers.
  const HOUSE_STYLES = [
    { id: 1, name: "Cozy cottage" },
    { id: 2, name: "Modern box" },
    { id: 3, name: "Townhouse" },
    { id: 4, name: "Farmhouse" },
    { id: 5, name: "Tall tower" },
    { id: 6, name: "Seaside villa" },
    { id: 7, name: "Luxury villa" },
    { id: 8, name: "Glass penthouse" },
    { id: 9, name: "Royal palace" }
  ];

  const LUXURY_TIERS = {
    7: { optionLabel: "Luxury villa ★ (Comment & Tag)", badge: "★ Luxury", title: "Luxury upgrade: Comment & Tag" },
    8: { optionLabel: "Glass penthouse ★★ (Share & Tag)", badge: "★★ Luxury", title: "Luxury upgrade: Share & Tag" },
    9: { optionLabel: "Royal palace ★★★ (VIP Estate)", badge: "★★★ VIP", title: "Luxury upgrade: VIP Estate" }
  };

  const MILESTONES = [
    { at: 100, name: "Beach district" },
    { at: 500, name: "Hill district" },
    { at: 1000, name: "Park district" }
  ];

  const IG_RE = /^[a-z0-9._]{1,30}$/;         // same rule as the database
  const ROBLOX_RE = /^[A-Za-z0-9_]{3,20}$/;   // same rule as the database
  const ROBLOX_ID_RE = /^[0-9]{1,15}$/;

  const API_PAGE = 1000;     // Supabase sends at most 1000 rows per request
  const SHOW_STEP = 50;      // rows shown at a time in the list
  const INSERT_CHUNK = 100;  // followers sent per request in "Add many at once"

  // ---------- Small helpers ----------

  const $ = (id) => document.getElementById(id);

  let db = null;          // the Supabase client
  let rows = [];          // every follower, loaded from the database
  let shown = SHOW_STEP;  // how many list rows are visible right now
  let editingId = null;   // which follower the edit window is open for
  let toastTimer = null;
  let sessionSeq = 0;     // invalidates in-flight loads when the user signs out

  // Builds an element without ever treating text as HTML (so names can't inject code).
  function el(tag, props, ...kids) {
    const node = document.createElement(tag);
    if (props) {
      for (const [key, value] of Object.entries(props)) {
        if (key === "class") node.className = value;
        else if (key === "text") node.textContent = value;
        else if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
        else if (value !== false && value != null) node.setAttribute(key, value === true ? "" : value);
      }
    }
    for (const kid of kids) if (kid != null) node.append(kid);
    return node;
  }

  function show(view) {
    $("setup-error").hidden = view !== "setup";
    $("login-view").hidden = view !== "login";
    $("app-view").hidden = view !== "app";
  }

  function showSetup(message) {
    $("setup-message").textContent = message;
    show("setup");
  }

  function showError(id, message) {
    const box = $(id);
    box.textContent = message || "";
    box.hidden = !message;
  }

  function setBusy(button, busy, label) {
    button.disabled = busy;
    button.textContent = label;
  }

  function toast(message, kind) {
    const box = $("toast");
    box.textContent = message;
    box.className = "toast" + (kind === "error" ? " error" : "");
    box.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { box.hidden = true; }, kind === "error" ? 8000 : 4500);
  }

  // Standard followers pick randomly from styles 1 to 6; luxury styles 7 to 9 are awarded intentionally.
  function randomStyle() {
    return 1 + Math.floor(Math.random() * 6);
  }

  // ---------- Cleaning and checking what you type ----------

  // "@Sunny.Days", " sunny.days ", or https://www.instagram.com/sunny.days/  ->  "sunny.days"
  function cleanInstagram(raw) {
    let text = String(raw || "").trim();
    const link = text.match(/(?:instagram\.com|instagr\.am)\/(?!(?:p|reel|reels|tv|stories|explore|accounts|direct)(?:[/?#]|$))@?([A-Za-z0-9._]+)/i);
    if (link) text = link[1];
    return text.replace(/^@+/, "").trim().toLowerCase();
  }

  function cleanRoblox(raw) {
    return String(raw || "").trim().replace(/^@+/, "");
  }

  function cleanRobloxId(raw) {
    const text = String(raw || "").trim();
    const link = text.match(/roblox\.com\/users\/([0-9]+)/i);
    return link ? link[1] : text;
  }

  function checkInstagram(name) {
    if (!name) return "Type the follower's Instagram name.";
    if (!IG_RE.test(name)) return "Instagram names use letters, numbers, dots and underscores, up to 30 characters, with no spaces.";
    return "";
  }

  function checkRoblox(name) {
    if (name && !ROBLOX_RE.test(name)) return "Roblox usernames are 3 to 20 letters, numbers or underscores.";
    return "";
  }

  // Turns a Supabase error into a sentence that says what to do next.
  function friendlyError(error) {
    if (!error) return "";
    const code = error.code || "";
    const msg = error.message || String(error);
    if (code === "23505") return "That Instagram name is already in the city.";
    if (code === "23514") return "One of the values isn't allowed. Check the Instagram name, Roblox username and Roblox user ID.";
    if (code === "PGRST205" || code === "42P01" || /schema cache|does not exist/i.test(msg)) {
      return "The database tables aren't set up yet. Run the three SQL files in Supabase first.";
    }
    if (code === "42501" || /row-level security|permission denied/i.test(msg)) {
      return "This login isn't allowed to change followers. Sign in with the admin account you created in Supabase.";
    }
    if (/jwt/i.test(msg) && /expired|invalid/i.test(msg)) return "Your session ended. Sign in again.";
    if (/failed to fetch|networkerror|load failed|network request failed/i.test(msg)) {
      return "Can't reach Supabase. Check your internet connection and the URL in config.js.";
    }
    return "Something went wrong: " + msg;
  }

  function friendlyAuthError(error) {
    const msg = (error && error.message) || "";
    if (/invalid login credentials/i.test(msg)) return "Wrong email or password.";
    if (/email not confirmed/i.test(msg)) {
      return "This login isn't confirmed. In Supabase open Authentication, then Users, delete it, and create it again with Auto Confirm User ticked.";
    }
    if (/failed to fetch|networkerror|load failed/i.test(msg)) {
      return "Can't reach Supabase. Check your internet connection and the URL in config.js.";
    }
    if (/api key|apikey/i.test(msg)) return "Supabase rejected the key in config.js. Copy the publishable key again.";
    return "Couldn't sign in: " + msg;
  }

  // ---------- Counter and milestones ----------

  function renderCounter() {
    const visible = rows.filter((r) => !r.hidden).length;
    const hidden = rows.length - visible;

    $("count-number").textContent = visible.toLocaleString();
    $("count-note").textContent = hidden ? hidden + " hidden, not counted" : "";

    const next = MILESTONES.find((m) => visible < m.at);
    let previousAt = 0;
    for (const m of MILESTONES) if (visible >= m.at) previousAt = m.at;

    let text = "All three districts are open.";
    let percent = 100;
    if (next) {
      text = next.name + " opens at " + next.at + " followers. " + (next.at - visible) + " to go.";
      percent = Math.round(((visible - previousAt) / (next.at - previousAt)) * 100);
    }
    $("milestone-text").textContent = text;
    $("milestone-bar").style.width = percent + "%";
    $("milestone-track").setAttribute("aria-valuenow", String(percent));
  }

  // ---------- The list ----------

  function filteredRows() {
    const query = $("search").value.trim().toLowerCase().replace(/^[@#]+/, "");
    const filter = $("filter").value;
    const order = $("sort").value;

    const list = rows.filter((r) => {
      if (filter === "visible" && r.hidden) return false;
      if (filter === "hidden" && !r.hidden) return false;
      if (!query) return true;
      return (
        r.display_name.includes(query) ||
        (r.roblox_username || "").toLowerCase().includes(query) ||
        String(r.plot_number) === query
      );
    });

    const byDate = (a, b) => (a.created_at < b.created_at ? -1 : a.created_at > b.created_at ? 1 : a.id - b.id);
    if (order === "name") list.sort((a, b) => a.display_name.localeCompare(b.display_name));
    else if (order === "oldest") list.sort(byDate);
    else list.sort((a, b) => byDate(b, a));
    return list;
  }

  function renderList() {
    const list = filteredRows();
    const slice = list.slice(0, shown);
    const body = $("registry-body");
    body.replaceChildren(...slice.map(buildRow));

    $("registry").hidden = list.length === 0;

    const empty = $("empty-note");
    if (rows.length === 0) {
      empty.textContent = "No followers yet. Add the first one with the form.";
      empty.hidden = false;
    } else if (list.length === 0) {
      empty.textContent = "No followers match your search.";
      empty.hidden = false;
    } else {
      empty.hidden = true;
    }

    let line = "";
    if (list.length > 0) {
      line = "Showing " + slice.length + " of " + list.length;
      if (list.length !== rows.length) line += " (" + rows.length + " in total)";
    }
    $("result-line").textContent = line;

    const left = list.length - slice.length;
    const more = $("more-btn");
    more.hidden = left <= 0;
    if (left > 0) more.textContent = "Show " + Math.min(SHOW_STEP, left) + " more";
  }

  function buildRow(r) {
    const style = HOUSE_STYLES.find((s) => s.id === r.house_style);
    const tier = LUXURY_TIERS[r.house_style];
    const dt = new Date(r.created_at);
    const joined = Number.isNaN(dt.getTime())
      ? "—"
      : dt.toLocaleDateString(undefined, { day: "numeric", month: "short", year: "numeric" });

    return el(
      "tr",
      { class: r.hidden ? "row-hidden" : "" },
      el("td", { class: "cell-plot", "data-label": "Plot" },
        el("span", { class: "plot", text: String(r.plot_number), title: "Plot " + r.plot_number })),
      el("td", { class: "cell-name", "data-label": "Instagram name" },
        el("span", { class: "name-main", text: r.display_name }),
        r.roblox_username ? el("span", { class: "name-sub", text: "Roblox: " + r.roblox_username }) : null),
      el("td", { class: "cell-house", "data-label": "House" },
        el("span", { class: "house-name", text: style ? style.name : "Style " + r.house_style }),
        tier ? el("span", { class: "luxury-badge", text: tier.badge, title: tier.title }) : null),
      el("td", { class: "cell-joined", "data-label": "Joined", text: joined }),
      el("td", { class: "cell-status", "data-label": "Status" },
        el("span", { class: "badge" + (r.hidden ? " badge-hidden" : ""), text: r.hidden ? "Hidden" : "In the city" })),
      el("td", { class: "cell-actions", "data-label": "Actions" }, buildActions(r))
    );
  }

  function buildActions(r) {
    return el(
      "div",
      { class: "row-actions" },
      el("button", {
        type: "button", class: "btn btn-secondary btn-small", text: "Edit",
        "aria-label": "Edit " + r.display_name,
        onclick: () => openEdit(r.id)
      }),
      el("button", {
        type: "button", class: "btn btn-secondary btn-small", text: r.hidden ? "Show" : "Hide",
        "aria-label": (r.hidden ? "Show " : "Hide ") + r.display_name,
        onclick: (event) => toggleHidden(r.id, event.currentTarget)
      }),
      el("button", {
        type: "button", class: "btn btn-secondary btn-small btn-danger", text: "Delete",
        "aria-label": "Delete " + r.display_name,
        onclick: (event) => deleteRow(r.id, event.currentTarget)
      })
    );
  }

  function render() {
    renderCounter();
    renderList();
    updateBulkPreview();
  }

  function replaceRow(updated) {
    const index = rows.findIndex((r) => r.id === updated.id);
    if (index >= 0) rows[index] = updated;
    else rows.push(updated);
    render();
  }

  // ---------- Loading ----------

  async function loadAll() {
    const seq = sessionSeq;
    $("result-line").textContent = "Loading…";
    const all = [];
    try {
      for (let from = 0; ; from += API_PAGE) {
        const { data, error } = await db
          .from("followers")
          .select("*")
          .order("plot_number", { ascending: true })
          .range(from, from + API_PAGE - 1);
        if (seq !== sessionSeq) return false;
        if (error) {
          $("result-line").textContent = "";
          toast(friendlyError(error), "error");
          return false;
        }
        all.push(...(data || []));
        if (!data || data.length < API_PAGE) break;
      }
    } catch (err) {
      if (seq === sessionSeq) {
        $("result-line").textContent = "";
        toast(friendlyError(err), "error");
      }
      return false;
    }
    if (seq !== sessionSeq) return false;
    rows = all;
    shown = SHOW_STEP;
    render();
    return true;
  }

  // ---------- Add one follower ----------

  async function addOne(event) {
    event.preventDefault();
    const name = cleanInstagram($("add-name").value);
    const roblox = cleanRoblox($("add-roblox").value);

    let problem = checkInstagram(name) || checkRoblox(roblox);
    const existing = rows.find((r) => r.display_name === name);
    if (!problem && existing) {
      problem = "@" + name + " is already in the city on plot " + existing.plot_number + (existing.hidden ? " (hidden)." : ".");
    }
    if (problem) { showError("add-error", problem); return; }
    showError("add-error", "");

    const choice = $("add-style").value;
    const style = choice === "random" ? randomStyle() : Number(choice);

    setBusy($("add-submit"), true, "Adding…");
    let data = null;
    let error = null;
    try {
      const res = await db
        .from("followers")
        .insert({ display_name: name, roblox_username: roblox || null, house_style: style })
        .select()
        .single();
      data = res.data;
      error = res.error;
    } catch (err) {
      error = err;
    } finally {
      setBusy($("add-submit"), false, "Add follower");
    }

    if (error || !data) { showError("add-error", friendlyError(error || "Nothing was saved.")); return; }

    rows.push(data);
    render();
    $("add-name").value = "";
    $("add-roblox").value = "";
    $("add-name").focus();
    toast("Added @" + data.display_name + " on plot " + data.plot_number + ". Their house appears in the game within a minute.");
  }

  // ---------- Add many followers ----------

  // One name per line. Commas and semicolons also separate names.
  function parseBulk(text) {
    const existing = new Set(rows.map((r) => r.display_name));
    const seen = new Set();
    const result = { good: [], already: 0, repeated: 0, bad: [] };

    for (const part of String(text || "").split(/[\r\n,;]+/)) {
      const raw = part.trim();
      if (!raw) continue;
      const name = cleanInstagram(raw);
      if (!IG_RE.test(name)) { result.bad.push(raw); continue; }
      if (existing.has(name)) { result.already++; continue; }
      if (seen.has(name)) { result.repeated++; continue; }
      seen.add(name);
      result.good.push(name);
    }
    return result;
  }

  function describeBulk(p) {
    const parts = [];
    if (p.good.length === 0) parts.push("Nothing new to add yet.");
    else parts.push(p.good.length + (p.good.length === 1 ? " new name is ready." : " new names are ready."));
    if (p.already) parts.push(p.already + " already in the city (skipped).");
    if (p.repeated) parts.push(p.repeated + " repeated in your list (skipped).");
    if (p.bad.length) {
      const sample = p.bad.slice(0, 3)
        .map((s) => "“" + (s.length > 24 ? s.slice(0, 24) + "…" : s) + "”")
        .join(", ");
      parts.push(p.bad.length + " can't be used: " + sample + (p.bad.length > 3 ? " and more" : "") + ". Put one Instagram name on each line, with no spaces.");
    }
    return parts.join(" ");
  }

  function updateBulkPreview() {
    const text = $("bulk-text").value;
    const button = $("bulk-submit");
    if (!text.trim()) {
      $("bulk-preview").textContent = "Paste your list above.";
      button.textContent = "Add followers";
      button.disabled = true;
      return;
    }
    const parsed = parseBulk(text);
    $("bulk-preview").textContent = describeBulk(parsed);
    button.textContent = parsed.good.length === 1 ? "Add 1 follower" : "Add " + parsed.good.length + " followers";
    button.disabled = parsed.good.length === 0;
  }

  async function addBulk(event) {
    event.preventDefault();
    const parsed = parseBulk($("bulk-text").value);
    if (parsed.good.length === 0) return;

    const reversed = $("bulk-reverse").checked;
    const names = parsed.good.slice();
    if (reversed) names.reverse(); // oldest first, so the oldest follower gets the lowest plot

    if (names.length > 50 && !window.confirm("Add " + names.length + " followers at once?")) return;

    const button = $("bulk-submit");
    button.disabled = true;

    let added = 0;
    let lowestPlot = Infinity;
    let highestPlot = 0;
    let failure = "";

    for (let i = 0; i < names.length; i += INSERT_CHUNK) {
      button.textContent = "Adding " + Math.min(i + INSERT_CHUNK, names.length) + " of " + names.length + "…";
      const chunk = names.slice(i, i + INSERT_CHUNK).map((n) => ({ display_name: n, house_style: randomStyle() }));
      let data = null;
      let error = null;
      try {
        const res = await db.from("followers").insert(chunk).select();
        data = res.data;
        error = res.error;
      } catch (err) {
        error = err;
      }
      if (error) { failure = friendlyError(error); break; }
      if (!data || data.length === 0) { failure = "Nothing was returned from the database."; break; }
      rows.push(...data);
      added += data.length;
      for (const r of data) {
        lowestPlot = Math.min(lowestPlot, r.plot_number);
        highestPlot = Math.max(highestPlot, r.plot_number);
      }
    }

    // Keep any names that were not added, in the order you pasted them.
    const remaining = names.slice(added);
    if (reversed) remaining.reverse();
    $("bulk-text").value = remaining.join("\n");
    render();

    if (failure) {
      toast("Added " + added + " of " + names.length + ". Stopped: " + failure + " The rest are still in the box.", "error");
    } else {
      toast("Added " + added + (added === 1 ? " follower" : " followers") + " on plots " + lowestPlot + " to " + highestPlot + ". Their houses appear in the game within a minute.");
    }
  }

  // ---------- Edit, hide/show, delete ----------

  function openEdit(id) {
    const r = rows.find((x) => x.id === id);
    if (!r) return;
    editingId = id;
    $("edit-plot").textContent = "Plot " + r.plot_number + ". The plot stays the same when you save.";
    $("edit-name").value = r.display_name;
    $("edit-roblox").value = r.roblox_username || "";
    $("edit-roblox-id").value = r.roblox_user_id == null ? "" : String(r.roblox_user_id);
    $("edit-style").value = String(r.house_style);
    showError("edit-error", "");
    $("edit-dialog").showModal();
  }

  async function saveEdit(event) {
    event.preventDefault();
    const r = rows.find((x) => x.id === editingId);
    if (!r) return;

    const name = cleanInstagram($("edit-name").value);
    const roblox = cleanRoblox($("edit-roblox").value);
    const robloxId = cleanRobloxId($("edit-roblox-id").value);

    let problem = checkInstagram(name) || checkRoblox(roblox);
    if (!problem && robloxId && (!ROBLOX_ID_RE.test(robloxId) || Number(robloxId) < 1)) {
      problem = "The Roblox user ID must be a positive number, like 12345.";
    }
    if (!problem && rows.some((x) => x.id !== r.id && x.display_name === name)) problem = "@" + name + " is already in the city.";
    if (problem) { showError("edit-error", problem); return; }
    showError("edit-error", "");

    const patch = {
      display_name: name,
      roblox_username: roblox || null,
      roblox_user_id: robloxId ? Number(robloxId) : null,
      house_style: Number($("edit-style").value)
    };

    setBusy($("edit-save"), true, "Saving…");
    let data = null;
    let error = null;
    try {
      const res = await db.from("followers").update(patch).eq("id", r.id).select().maybeSingle();
      data = res.data;
      error = res.error;
    } catch (err) {
      error = err;
    } finally {
      setBusy($("edit-save"), false, "Save changes");
    }

    if (error) { showError("edit-error", friendlyError(error)); return; }
    if (!data) { showError("edit-error", "Nothing was saved. Refresh the page and try again."); return; }

    replaceRow(data);
    $("edit-dialog").close();
    toast("Saved @" + data.display_name + ". The game picks up the change within a minute.");
  }

  async function toggleHidden(id, button) {
    const r = rows.find((x) => x.id === id);
    if (!r) return;
    button.disabled = true;
    let data = null;
    let error = null;
    try {
      const res = await db.from("followers").update({ hidden: !r.hidden }).eq("id", id).select().maybeSingle();
      data = res.data;
      error = res.error;
    } catch (err) {
      error = err;
    }
    if (error || !data) {
      button.disabled = false;
      toast(error ? friendlyError(error) : "Nothing changed. Refresh the page and try again.", "error");
      return;
    }
    replaceRow(data);
    toast(data.hidden
      ? "@" + data.display_name + " is hidden. Their house leaves the city within a minute."
      : "@" + data.display_name + " is back in the city.");
  }

  async function deleteRow(id, button) {
    const r = rows.find((x) => x.id === id);
    if (!r) return;
    const sure = window.confirm(
      "Delete @" + r.display_name + " for good?\n\n" +
      "Their house disappears from the city and plot " + r.plot_number + " becomes free for the next follower.\n\n" +
      "To keep the record, press Cancel and use Hide instead."
    );
    if (!sure) return;

    button.disabled = true;
    let data = null;
    let error = null;
    try {
      const res = await db.from("followers").delete().eq("id", id).select();
      data = res.data;
      error = res.error;
    } catch (err) {
      error = err;
    }
    if (error || !data || data.length === 0) {
      button.disabled = false;
      toast(error ? friendlyError(error) : "Nothing was deleted. Refresh the page and try again.", "error");
      return;
    }
    rows = rows.filter((x) => x.id !== id);
    render();
    toast("Deleted @" + r.display_name + ".");
  }

  // ---------- Signing in and out ----------

  function resetSignedOutState() {
    sessionSeq++;
    rows = [];
    editingId = null;
    if ($("edit-dialog").open) $("edit-dialog").close();
    showError("add-error", "");
    showError("edit-error", "");
    show("login");
  }

  async function enterApp() {
    sessionSeq++;
    // Only the admin account can see its own row in the admins table.
    const { data: adminRow, error } = await db.from("admins").select("user_id").maybeSingle();
    if (error) {
      await db.auth.signOut();
      resetSignedOutState();
      showError("login-error", friendlyError(error));
      return;
    }
    if (!adminRow) {
      await db.auth.signOut();
      resetSignedOutState();
      showError("login-error", "This login isn't the city admin. Use the account you created in Supabase. If it is that account, run 02-security.sql again.");
      return;
    }
    show("app");
    await loadAll();
  }

  async function onLogin(event) {
    event.preventDefault();
    const email = $("login-email").value.trim();
    const password = $("login-password").value;
    if (!email || !password) { showError("login-error", "Type your email and password."); return; }
    showError("login-error", "");

    setBusy($("login-submit"), true, "Signing in…");
    try {
      const { error } = await db.auth.signInWithPassword({ email, password });
      if (error) {
        showError("login-error", friendlyAuthError(error));
        return;
      }
      $("login-password").value = "";
      await enterApp();
    } catch (err) {
      showError("login-error", friendlyAuthError(err));
    } finally {
      setBusy($("login-submit"), false, "Sign in");
    }
  }

  async function onSignOut() {
    try { await db.auth.signOut(); } catch (e) { /* ignore sign-out transport errors */ }
    resetSignedOutState();
  }

  // ---------- Start ----------

  // A secret key in a website would let anyone who views the page change your database.
  function isSecretKey(key) {
    if (/^sb_secret_/i.test(key)) return true;
    const parts = key.split(".");
    if (parts.length === 3) {
      try {
        const payload = JSON.parse(atob(parts[1].replace(/-/g, "+").replace(/_/g, "/")));
        return Boolean(payload && payload.role === "service_role");
      } catch (e) {
        return false; // not a readable key; Supabase will decide
      }
    }
    return false;
  }

  function boot() {
    const config = window.FOLLOWER_CITY_CONFIG || {};
    const url = String(config.SUPABASE_URL || "").trim();
    const key = String(config.SUPABASE_PUBLISHABLE_KEY || "").trim();

    if (!url || !key || /PASTE-YOUR/i.test(url + key)) {
      showSetup("Open config.js in the 2-admin-website folder and replace the two lines of starter text with your Supabase project URL and publishable key. Both are in your 0-notes.txt file. Save the file, then reload this page.");
      return;
    }
    if (isSecretKey(key)) {
      showSetup("The key in config.js is a secret key. A secret key must never go in a website, because anyone who opens the page could read it. Replace it with the publishable key (it starts with sb_publishable_), save the file, then reload this page.");
      return;
    }
    let cleanUrl = "";
    try {
      const parsed = new URL(url);
      if (parsed.protocol !== "https:" || parsed.pathname.replace(/\/+$/, "") !== "" || parsed.search || parsed.hash) throw new Error("bad url");
      cleanUrl = parsed.origin;
    } catch (e) {
      showSetup("The URL in config.js should be only your project address, like https://abcdefghijkl.supabase.co with nothing after .supabase.co. Fix it, save the file, then reload this page.");
      return;
    }
    if (!window.supabase || typeof window.supabase.createClient !== "function") {
      showSetup("The Supabase library didn't load. Check your internet connection, then reload this page.");
      return;
    }

    db = window.supabase.createClient(cleanUrl, key);

    // Fill the house style menus from the one list at the top of this file.
    $("add-style").append(el("option", { value: "random", text: "Random" }));
    for (const s of HOUSE_STYLES) {
      const tier = LUXURY_TIERS[s.id];
      const label = tier ? tier.optionLabel : s.name;
      $("add-style").append(el("option", { value: String(s.id), text: label }));
      $("edit-style").append(el("option", { value: String(s.id), text: label }));
    }

    $("login-form").addEventListener("submit", onLogin);
    $("add-form").addEventListener("submit", addOne);
    $("bulk-form").addEventListener("submit", addBulk);
    $("bulk-text").addEventListener("input", updateBulkPreview);
    $("edit-form").addEventListener("submit", saveEdit);
    $("edit-cancel").addEventListener("click", () => $("edit-dialog").close());
    $("search").addEventListener("input", () => { shown = SHOW_STEP; renderList(); });
    $("filter").addEventListener("change", () => { shown = SHOW_STEP; renderList(); });
    $("sort").addEventListener("change", () => { shown = SHOW_STEP; renderList(); });
    $("more-btn").addEventListener("click", () => { shown += SHOW_STEP; renderList(); });
    $("refresh-btn").addEventListener("click", async () => { if (await loadAll()) toast("List refreshed."); });
    $("signout-btn").addEventListener("click", onSignOut);

    // If the session ends by itself (for example an expired token), go back to the sign-in screen.
    db.auth.onAuthStateChange((authEvent) => {
      if (authEvent === "SIGNED_OUT") setTimeout(resetSignedOutState, 0);
    });

    db.auth.getSession()
      .then(({ data }) => (data && data.session ? enterApp() : show("login")))
      .catch(() => show("login"));
  }

  boot();
})();
