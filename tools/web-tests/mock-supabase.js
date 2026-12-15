// Test double for supabase-js, used only by the browser test.
// It mimics the rules in 01-tables.sql / 02-security.sql closely enough to exercise the website.
(function () {
  const ADMIN = { email: "admin@example.com", password: "correct-horse", id: "u-admin" };
  const STRANGER = { email: "stranger@example.com", password: "letmein-123", id: "u-stranger" };
  const ALLOWED = ["display_name", "roblox_username", "roblox_user_id", "house_style", "hidden"];

  const mock = (window.__mock = {
    clientCreated: 0, lastUrl: null, lastKey: null, calls: [],
    netDown: false, failNextInsert: null, failAfter: null, insertCalls: 0, db: null
  });

  const db = { followers: [], nextId: 1 };
  mock.db = db;
  const iso = (i) => new Date(Date.UTC(2026, 0, 1, 0, 0, i)).toISOString();
  for (let i = 1; i <= 120; i++) {
    db.followers.push({
      id: i, display_name: "demo_" + String(i).padStart(3, "0"),
      roblox_username: i === 3 ? "builderman" : null, roblox_user_id: null,
      house_style: 1 + (i % 6), plot_number: i, hidden: i % 30 === 0, created_at: iso(i)
    });
  }
  db.nextId = 121;

  let session = null;
  try { session = JSON.parse(localStorage.getItem("mock-session") || "null"); } catch (e) { session = null; }
  const listeners = [];
  const isAdmin = () => Boolean(session && session.user.id === ADMIN.id);
  const clone = (o) => JSON.parse(JSON.stringify(o));

  const auth = {
    async getSession() { return { data: { session }, error: null }; },
    async signInWithPassword({ email, password }) {
      if (mock.netDown) return { data: null, error: { message: "Failed to fetch" } };
      const u = [ADMIN, STRANGER].find((x) => x.email === email && x.password === password);
      if (!u) return { data: null, error: { message: "Invalid login credentials" } };
      session = { user: { id: u.id, email: u.email } };
      localStorage.setItem("mock-session", JSON.stringify(session));
      listeners.forEach((cb) => cb("SIGNED_IN", session));
      return { data: { session }, error: null };
    },
    async signOut() {
      session = null;
      localStorage.removeItem("mock-session");
      listeners.forEach((cb) => cb("SIGNED_OUT", null));
      return { error: null };
    },
    onAuthStateChange(cb) { listeners.push(cb); return { data: { subscription: { unsubscribe() {} } } }; }
  };

  function lowestFreePlot(all) {
    const used = new Set(all.map((r) => r.plot_number));
    let n = 1;
    while (used.has(n)) n++;
    return n;
  }

  // Same checks as the table constraints; only looks at fields that are present.
  function validate(f, selfId, pending) {
    const check = (name) => ({ code: "23514", message: 'new row for relation "followers" violates check constraint "' + name + '"' });
    if ("display_name" in f && !/^[a-z0-9._]{1,30}$/.test(f.display_name || "")) return check("followers_display_name_format");
    if ("roblox_username" in f && f.roblox_username != null && !/^[A-Za-z0-9_]{3,20}$/.test(f.roblox_username)) return check("followers_roblox_username_format");
    if ("roblox_user_id" in f && f.roblox_user_id != null && !(f.roblox_user_id > 0)) return check("followers_roblox_user_id_positive");
    if ("house_style" in f && !(f.house_style >= 1 && f.house_style <= 9)) return check("followers_house_style_range");
    if ("display_name" in f && db.followers.concat(pending || []).some((x) => x.id !== selfId && x.display_name === f.display_name)) {
      return { code: "23505", message: 'duplicate key value violates unique constraint "followers_display_name_key"' };
    }
    return null;
  }

  function finish(q, list) {
    if (q.mode === "single") {
      if (list.length !== 1) return { data: null, error: { code: "PGRST116", message: "JSON object requested, multiple (or no) rows returned" } };
      return { data: list[0], error: null };
    }
    if (q.mode === "maybe") return { data: list[0] || null, error: null };
    return { data: list, error: null };
  }

  function run(q) {
    mock.calls.push({ table: q.table, op: q.op, n: q.rowsIn ? q.rowsIn.length : undefined, range: q.range });
    if (mock.netDown) return { data: null, error: { message: "Failed to fetch" } };
    if (!session) return { data: null, error: { code: "42501", message: "permission denied for table " + q.table } };
    if (q.table === "admins") return finish(q, isAdmin() ? [{ user_id: ADMIN.id }] : []);
    if (q.table !== "followers") return { data: null, error: { code: "PGRST205", message: "Could not find the table 'public." + q.table + "' in the schema cache" } };

    const admin = isAdmin();
    let list = db.followers.filter((r) => admin || !r.hidden);
    for (const [c, v] of q.filters) list = list.filter((r) => String(r[c]) === String(v));

    if (q.op === "select") {
      if (q.order) {
        const [c, asc] = q.order;
        list = list.slice().sort((a, b) => (a[c] < b[c] ? -1 : a[c] > b[c] ? 1 : 0) * (asc ? 1 : -1));
      }
      if (q.range) list = list.slice(q.range[0], q.range[1] + 1);
      return finish(q, clone(list));
    }

    if (q.op === "insert") {
      mock.insertCalls++;
      if (mock.failNextInsert) { const e = mock.failNextInsert; mock.failNextInsert = null; return { data: null, error: e }; }
      if (mock.failAfter !== null && mock.insertCalls > mock.failAfter) {
        mock.failAfter = null;
        return { data: null, error: { code: "XX000", message: "simulated failure" } };
      }
      if (!admin) return { data: null, error: { code: "42501", message: 'new row violates row-level security policy for table "followers"' } };
      for (const r of q.rowsIn) {
        if (Object.keys(r).some((k) => !ALLOWED.includes(k))) return { data: null, error: { code: "42501", message: "permission denied for table followers" } };
      }
      const pending = [];
      for (const r of q.rowsIn) {
        const err = validate(r, null, pending);
        if (err) return { data: null, error: err };
        pending.push({
          id: db.nextId + pending.length, display_name: r.display_name,
          roblox_username: r.roblox_username == null ? null : r.roblox_username,
          roblox_user_id: r.roblox_user_id == null ? null : r.roblox_user_id,
          house_style: r.house_style == null ? 1 : r.house_style,
          plot_number: lowestFreePlot(db.followers.concat(pending)),
          hidden: Boolean(r.hidden), created_at: new Date().toISOString()
        });
      }
      db.nextId += pending.length;
      db.followers.push(...pending);
      return finish(q, q.returning ? clone(pending) : []);
    }

    if (!admin) return finish(q, []); // update / delete touch no rows for non-admins

    if (q.op === "update") {
      if (Object.keys(q.patch).some((k) => !ALLOWED.includes(k))) return { data: null, error: { code: "42501", message: "permission denied for table followers" } };
      const err = list.length ? validate(q.patch, list[0].id, []) : null;
      if (err) return { data: null, error: err };
      list.forEach((t) => Object.assign(t, q.patch));
      return finish(q, q.returning ? clone(list) : []);
    }

    if (q.op === "delete") {
      const ids = new Set(list.map((r) => r.id));
      db.followers = db.followers.filter((r) => !ids.has(r.id));
      mock.db = db;
      return finish(q, q.returning ? clone(list) : []);
    }
    return { data: null, error: { message: "unsupported" } };
  }

  function from(table) {
    const q = { table, op: "select", filters: [], patch: null, rowsIn: null, returning: false, order: null, range: null, mode: "many" };
    const api = {
      select() { q.returning = true; return api; },
      insert(p) { q.op = "insert"; q.rowsIn = Array.isArray(p) ? p : [p]; return api; },
      update(p) { q.op = "update"; q.patch = p; return api; },
      delete() { q.op = "delete"; return api; },
      eq(c, v) { q.filters.push([c, v]); return api; },
      order(c, o) { q.order = [c, !(o && o.ascending === false)]; return api; },
      range(a, b) { q.range = [a, b]; return api; },
      single() { q.mode = "single"; return api; },
      maybeSingle() { q.mode = "maybe"; return api; },
      then(res, rej) { return Promise.resolve().then(() => run(q)).then(res, rej); }
    };
    return api;
  }

  window.supabase = {
    createClient(url, key) {
      mock.clientCreated++; mock.lastUrl = url; mock.lastKey = key;
      return { auth, from };
    }
  };
})();
