// Website tests: drives 2-admin-website in a real browser (Playwright + Chromium) against a pretend supabase-js
// (mock-supabase.js, which mimics the database rules). 84 checks: sign-in, add, bulk add, luxury upgrades, edit, hide, delete, errors, phone layout.
//   npm install playwright && npx playwright install chromium      (once)
//   node tools/web-tests/ui-test.js
// Screenshots are written to tools/web-tests/shots/.   Exit code 0 = everything passed.
const { chromium } = require("playwright");
const fs = require("fs");

const http = require("http");
const path = require("path");

// This file lives in tools/web-tests/. The site under test is ../../2-admin-website, served by a tiny
// built-in web server on a free port, so nothing else has to be started.
const SP = __dirname;
const SITE = path.resolve(__dirname, "..", "..", "2-admin-website");
let BASE = "";
function startSite() {
  const types = { ".html": "text/html", ".js": "application/javascript", ".css": "text/css" };
  return new Promise((resolve) => {
    const server = http.createServer((req, res) => {
      const name = decodeURIComponent((req.url || "/").split("?")[0]).replace(/^\/+/, "") || "index.html";
      const file = path.join(SITE, name);
      if (!file.startsWith(SITE + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) {
        res.writeHead(404);
        res.end("not found");
        return;
      }
      res.writeHead(200, { "Content-Type": types[path.extname(file)] || "application/octet-stream" });
      if (name === "index.html") {
        // The mock test swaps CDN supabase-js for mock-supabase.js, so strip SRI only in the test server.
        const html = fs.readFileSync(file, "utf8").replace(/\s+integrity="[^"]*"/g, "");
        res.end(html);
      } else {
        fs.createReadStream(file).pipe(res);
      }
    });
    server.listen(0, "127.0.0.1", () => resolve(server));
  });
}
const mockJs = fs.readFileSync(SP + "/mock-supabase.js", "utf8");
fs.mkdirSync(SP + "/shots", { recursive: true });

const cfg = (key, url) =>
  `window.FOLLOWER_CITY_CONFIG = { SUPABASE_URL: ${JSON.stringify(url || "https://abcdefghijkl.supabase.co")}, SUPABASE_PUBLISHABLE_KEY: ${JSON.stringify(key || "sb_publishable_TESTKEY_0123456789abcdef")} };`;

let pass = 0, fail = 0;
function check(label, cond, extra) {
  if (cond) { pass++; console.log("PASS  " + label); }
  else { fail++; console.log("FAIL  " + label + (extra !== undefined ? "  -> " + JSON.stringify(extra) : "")); }
}
const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

async function open(browser, config, viewport) {
  const ctx = await browser.newContext({ viewport: viewport || { width: 1280, height: 900 } });
  const page = await ctx.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push("pageerror: " + e.message));
  page.on("console", (m) => {
    if (m.type() === "error" && !/Failed to load resource|ERR_FAILED|fonts\./.test(m.text())) errors.push("console: " + m.text());
  });
  await page.route("**/cdn.jsdelivr.net/**", (r) => r.fulfill({ contentType: "application/javascript", body: mockJs }));
  await page.route("**/fonts.googleapis.com/**", (r) => r.abort());
  await page.route("**/fonts.gstatic.com/**", (r) => r.abort());
  if (config !== undefined) await page.route("**/config.js", (r) => r.fulfill({ contentType: "application/javascript", body: config }));
  await page.goto(BASE);
  return { ctx, page, errors };
}

const rowFor = (page, name) =>
  page.locator("#registry-body tr").filter({ has: page.locator("td.cell-name .name-main").filter({ hasText: new RegExp("^" + esc(name) + "$") }) });
const until = (page, fn, arg) => page.waitForFunction(fn, arg, { timeout: 5000 });
const toastHas = (page, text) => until(page, (t) => document.getElementById("toast").textContent.includes(t), text);
const text = (page, sel) => page.locator(sel).first().textContent();
async function counterMatchesDb(page) {
  const [shownText, real] = await page.evaluate(() => [
    document.getElementById("count-number").textContent,
    window.__mock.db.followers.filter((r) => !r.hidden).length
  ]);
  return Number(shownText.replace(/,/g, "")) === real;
}
async function login(page, email, pw) {
  await page.fill("#login-email", email);
  await page.fill("#login-password", pw);
  await page.click("#login-submit");
}
async function rowCount(page) { return page.locator("#registry-body tr").count(); }

(async () => {
  const site = await startSite();
  BASE = "http://127.0.0.1:" + site.address().port + "/index.html";
  const browser = await chromium.launch();

  // ===== Setup screens =====
  {
    const indexDisk = fs.readFileSync(path.join(SITE, "index.html"), "utf8");
    check("supabase-js CDN script is version-pinned with SRI hash", /@supabase\/supabase-js@\d+\.\d+\.\d+\/dist\/umd\/supabase\.js"[\s\S]*?integrity="sha384-[A-Za-z0-9+/=]+"/.test(indexDisk));
    const { ctx, page } = await open(browser); // real config.js with the starter text
    check("starter config.js shows the setup screen", await page.isVisible("#setup-error") && (await text(page, "#setup-message")).includes("config.js"));
    check("starter config: no client created, login hidden", (await page.evaluate(() => window.__mock.clientCreated)) === 0 && !(await page.isVisible("#login-view")));
    await page.screenshot({ path: SP + "/shots/setup.png" });
    await ctx.close();
  }
  {
    const { ctx, page } = await open(browser, cfg("sb_secret_abcdefghijklmnopqrstuvwxyz"));
    check("sb_secret_ key is refused", (await text(page, "#setup-message")).includes("secret key") && (await page.evaluate(() => window.__mock.clientCreated)) === 0);
    await ctx.close();
  }
  {
    const payload = Buffer.from(JSON.stringify({ iss: "supabase", role: "service_role" })).toString("base64url");
    const { ctx, page } = await open(browser, cfg("eyJhbGciOiJIUzI1NiJ9." + payload + ".c2lnbmF0dXJlc2lnbmF0dXJlc2ln"));
    check("legacy service_role JWT is refused", (await text(page, "#setup-message")).includes("secret key") && (await page.evaluate(() => window.__mock.clientCreated)) === 0);
    await ctx.close();
  }
  {
    const payload = Buffer.from(JSON.stringify({ iss: "supabase", role: "anon" })).toString("base64url");
    const { ctx, page } = await open(browser, cfg("eyJhbGciOiJIUzI1NiJ9." + payload + ".c2lnbmF0dXJlc2lnbmF0dXJlc2ln"));
    check("legacy anon JWT is accepted", await page.isVisible("#login-view") && (await page.evaluate(() => window.__mock.clientCreated)) === 1);
    await ctx.close();
  }
  {
    const { ctx, page } = await open(browser, cfg(null, "https://abcdefghijkl.supabase.co/rest/v1/"));
    check("URL with a path after .supabase.co is refused", (await text(page, "#setup-message")).includes("nothing after"));
    await ctx.close();
  }
  {
    const { ctx, page } = await open(browser, cfg(null, "https://abcdefghijkl.supabase.co/?a=1"));
    check("URL with a query string is refused", (await text(page, "#setup-message")).includes("nothing after"));
    await ctx.close();
  }

  // ===== Main admin flow =====
  const { ctx, page, errors } = await open(browser, cfg());
  check("good config shows the sign-in screen", await page.isVisible("#login-view"));
  check("client is created with the clean project URL and key", (await page.evaluate(() => [window.__mock.lastUrl, window.__mock.lastKey])).join("|") === "https://abcdefghijkl.supabase.co|sb_publishable_TESTKEY_0123456789abcdef");
  await page.screenshot({ path: SP + "/shots/login-desktop.png" });

  await login(page, "admin@example.com", "wrong");
  await until(page, () => !document.getElementById("login-error").hidden);
  check("wrong password message", (await text(page, "#login-error")) === "Wrong email or password.");

  await page.evaluate(() => (window.__mock.netDown = true));
  await login(page, "admin@example.com", "correct-horse");
  await until(page, () => document.getElementById("login-error").textContent.includes("Can't reach"));
  check("network failure message", true);
  await page.evaluate(() => (window.__mock.netDown = false));

  await login(page, "stranger@example.com", "letmein-123");
  await until(page, () => document.getElementById("login-error").textContent.includes("isn't the city admin"));
  check("non-admin login is turned away", !(await page.isVisible("#app-view")) && (await page.evaluate(() => localStorage.getItem("mock-session"))) === null);

  await login(page, "admin@example.com", "correct-horse");
  await until(page, () => document.querySelectorAll("#registry-body tr").length > 0);
  check("admin sees the app", await page.isVisible("#app-view") && !(await page.isVisible("#login-view")));
  check("counter shows visible followers (116)", (await text(page, "#count-number")) === "116", await text(page, "#count-number"));
  check("hidden note", (await text(page, "#count-note")) === "4 hidden, not counted");
  check("next milestone text", (await text(page, "#milestone-text")) === "Hill district opens at 500 followers. 384 to go.", await text(page, "#milestone-text"));
  check("progress bar is 4%", (await page.locator("#milestone-bar").evaluate((e) => e.style.width)) === "4%");
  check("first page shows 50 rows", (await rowCount(page)) === 50);
  check("newest first by default", (await text(page, "#registry-body tr td.cell-name .name-main")) === "demo_120");
  check("hidden person has Hidden badge", (await rowFor(page, "demo_120").locator(".badge").textContent()) === "Hidden");
  check("form house style menu has Random + 9", (await page.locator("#add-style option").count()) === 10);
  check("edit house style menu has 9 styles", (await page.locator("#edit-style option").count()) === 9);
  check("luxury upgrade options have friendly tier labels",
    (await page.locator('#add-style option[value="7"]').textContent()).includes("Luxury villa") &&
    (await page.locator('#add-style option[value="8"]').textContent()).includes("Glass penthouse") &&
    (await page.locator('#add-style option[value="9"]').textContent()).includes("Royal palace"));
  await page.screenshot({ path: SP + "/shots/app-desktop.png" });

  // pagination
  await page.click("#more-btn");
  check("show more -> 100 rows", (await rowCount(page)) === 100);
  check("button now offers the last 20", (await text(page, "#more-btn")) === "Show 20 more");
  await page.click("#more-btn");
  check("show more -> 120 rows and button gone", (await rowCount(page)) === 120 && !(await page.isVisible("#more-btn")));

  // search / filter / sort
  await page.fill("#search", "builderman");
  check("search by Roblox name", (await rowCount(page)) === 1 && (await text(page, "#registry-body td.cell-name .name-main")) === "demo_003");
  check("result line", (await text(page, "#result-line")) === "Showing 1 of 1 (120 in total)", await text(page, "#result-line"));
  check("Roblox name shows as a second line only when there is one",
    (await rowFor(page, "demo_003").locator(".name-sub").textContent()) === "Roblox: builderman");
  await page.fill("#search", "demo_004");
  check("no second line without a Roblox name", (await rowFor(page, "demo_004").locator(".name-sub").count()) === 0);
  await page.fill("#search", "@DEMO_003");
  check("search ignores @ and case", (await rowCount(page)) === 1);
  await page.fill("#search", "#12");
  check("search accepts #plot", (await rowCount(page)) >= 1 && (await rowFor(page, "demo_012").count()) === 1);
  await page.fill("#search", "zzzz");
  check("no match message", (await page.isVisible("#empty-note")) && !(await page.isVisible("#registry")));
  await page.fill("#search", "");
  await page.selectOption("#filter", "hidden");
  check("filter: hidden only (4)", (await rowCount(page)) === 4);
  await page.selectOption("#filter", "visible");
  check("filter: in the city (116 → first 50)", (await rowCount(page)) === 50 && (await text(page, "#result-line")).startsWith("Showing 50 of 116"));
  await page.selectOption("#filter", "all");
  await page.selectOption("#sort", "name");
  check("sort by name", (await text(page, "#registry-body td.cell-name .name-main")) === "demo_001");
  await page.selectOption("#sort", "newest");

  // add one
  await page.fill("#add-name", "@New.Friend");
  await page.fill("#add-roblox", "Roblox");
  await page.selectOption("#add-style", "3");
  await page.click("#add-submit");
  await toastHas(page, "Added @new.friend on plot 121");
  let added = await page.evaluate(() => window.__mock.db.followers.find((r) => r.display_name === "new.friend"));
  check("single add saved correctly", added && added.roblox_username === "Roblox" && added.house_style === 3 && added.plot_number === 121, added);
  check("single add: form cleared, new row on top, counter in sync",
    (await page.inputValue("#add-name")) === "" && (await text(page, "#registry-body td.cell-name .name-main")) === "new.friend" && (await counterMatchesDb(page)));
  await page.fill("#add-name", "new.friend");
  await page.click("#add-submit");
  await until(page, () => !document.getElementById("add-error").hidden);
  check("duplicate is explained", (await text(page, "#add-error")).includes("already in the city on plot 121"), await text(page, "#add-error"));
  await page.fill("#add-name", "john smith");
  await page.click("#add-submit");
  check("name with a space is refused", (await text(page, "#add-error")).includes("no spaces"), await text(page, "#add-error"));
  await page.fill("#add-name", "ok.name");
  await page.fill("#add-roblox", "ab");
  await page.click("#add-submit");
  check("short Roblox name is refused", (await text(page, "#add-error")).includes("3 to 20"));
  await page.fill("#add-roblox", "");
  await page.selectOption("#add-style", "random");
  await page.fill("#add-name", "random.one");
  await page.click("#add-submit");
  await toastHas(page, "Added @random.one");
  added = await page.evaluate(() => window.__mock.db.followers.find((r) => r.display_name === "random.one"));
  check("random style is 1 to 6", added && added.house_style >= 1 && added.house_style <= 6, added);

  // bulk add
  await page.fill("#bulk-text", "bulk_one\nbulk_two, bulk_three\nhttps://www.instagram.com/bulk_four/?hl=en\nhttps://www.instagram.com/@bulk_five/\n@BULK_ONE\nnew.friend\njohn smith\n");
  const preview = await text(page, "#bulk-preview");
  check("bulk preview counts everything", preview.startsWith("5 new names are ready. 1 already in the city (skipped). 1 repeated in your list (skipped). 1 can't be used: “john smith”."), preview);
  check("bulk button says how many", (await text(page, "#bulk-submit")) === "Add 5 followers");
  await page.click("#bulk-submit");
  await toastHas(page, "Added 5 followers on plots");
  const bulkRows = await page.evaluate(() => window.__mock.db.followers.filter((r) => r.display_name.startsWith("bulk_")).sort((a, b) => a.plot_number - b.plot_number).map((r) => r.display_name + ":" + r.plot_number));
  check("bulk rows get consecutive plots in pasted order", bulkRows.join(",") === "bulk_one:123,bulk_two:124,bulk_three:125,bulk_four:126,bulk_five:127", bulkRows);
  check("bulk box cleared and counter in sync", (await page.inputValue("#bulk-text")) === "" && (await counterMatchesDb(page)));

  await page.check("#bulk-reverse");
  await page.fill("#bulk-text", "rev_a\nrev_b\nrev_c");
  await page.click("#bulk-submit");
  await toastHas(page, "Added 3 followers");
  const revRows = await page.evaluate(() => window.__mock.db.followers.filter((r) => r.display_name.startsWith("rev_")).sort((a, b) => a.plot_number - b.plot_number).map((r) => r.display_name));
  check("'first name is newest' puts the LAST pasted name on the lowest plot", revRows.join(",") === "rev_c,rev_b,rev_a", revRows);
  await page.uncheck("#bulk-reverse");

  await page.evaluate(() => (window.__mock.failNextInsert = { code: "XX000", message: "boom" }));
  await page.fill("#bulk-text", "fail_a\nfail_b\nfail_c");
  await page.click("#bulk-submit");
  await toastHas(page, "Added 0 of 3. Stopped: Something went wrong: boom");
  check("failed bulk add keeps the names in the box", (await page.inputValue("#bulk-text")) === "fail_a\nfail_b\nfail_c");

  const big = Array.from({ length: 150 }, (_, i) => "part_" + String(i).padStart(3, "0")).join("\n");
  await page.evaluate(() => { window.__mock.insertCalls = 0; window.__mock.failAfter = 1; });
  await page.fill("#bulk-text", big);
  page.once("dialog", (d) => d.accept());
  await page.click("#bulk-submit");
  await toastHas(page, "Added 100 of 150");
  const left = (await page.inputValue("#bulk-text")).split("\n");
  check("partial failure keeps only the 50 not added, in order", left.length === 50 && left[0] === "part_100" && left[49] === "part_149", [left.length, left[0], left[left.length - 1]]);
  check("100 saved before the failure", (await page.evaluate(() => window.__mock.db.followers.filter((r) => r.display_name.startsWith("part_")).length)) === 100);
  check("bulk random styles stay in standard 1 to 6",
    await page.evaluate(() => window.__mock.db.followers.filter((r) => r.display_name.startsWith("part_")).every((r) => r.house_style >= 1 && r.house_style <= 6)));
  await page.fill("#bulk-text", "");

  // edit
  await page.fill("#search", "demo_005");
  await page.getByRole("button", { name: "Edit demo_005" }).click();
  await page.waitForSelector("#edit-dialog[open]");
  check("edit dialog is prefilled", (await page.inputValue("#edit-name")) === "demo_005" && (await page.inputValue("#edit-style")) === "6" && (await text(page, "#edit-plot")).startsWith("Plot 5."));
  await page.screenshot({ path: SP + "/shots/edit-desktop.png" });
  await page.fill("#edit-name", "bad name");
  await page.click("#edit-save");
  check("edit: bad name stays open with message", (await page.locator("#edit-dialog").evaluate((d) => d.open)) && (await text(page, "#edit-error")).includes("no spaces"));
  await page.fill("#edit-name", "demo_006");
  await page.click("#edit-save");
  check("edit: duplicate name refused", (await text(page, "#edit-error")).includes("already in the city"));
  await page.fill("#edit-name", "five.star");
  await page.fill("#edit-roblox-id", "abc");
  await page.click("#edit-save");
  check("edit: non-numeric Roblox ID refused", (await text(page, "#edit-error")).includes("number"));
  await page.fill("#edit-roblox-id", "0");
  await page.click("#edit-save");
  check("edit: zero Roblox ID refused", (await text(page, "#edit-error")).includes("positive number"));
  await page.fill("#edit-roblox", "Roblox");
  await page.fill("#edit-roblox-id", "https://www.roblox.com/users/1/profile");
  await page.selectOption("#edit-style", "2");
  await page.click("#edit-save");
  await toastHas(page, "Saved @five.star");
  const edited = await page.evaluate(() => window.__mock.db.followers.find((r) => r.id === 5));
  check("edit saved every field, plot unchanged", edited.display_name === "five.star" && edited.roblox_username === "Roblox" && edited.roblox_user_id === 1 && edited.house_style === 2 && edited.plot_number === 5, edited);
  check("edit dialog closed", !(await page.locator("#edit-dialog").evaluate((d) => d.open)));
  await page.fill("#search", "demo_007");
  await page.getByRole("button", { name: "Edit demo_007" }).click();
  await page.click("#edit-cancel");
  check("cancel closes without saving", !(await page.locator("#edit-dialog").evaluate((d) => d.open)));

  // hide / show
  await page.getByRole("button", { name: "Hide demo_007" }).click();
  await toastHas(page, "@demo_007 is hidden");
  check("hide: badge, label and counter", (await rowFor(page, "demo_007").locator(".badge").textContent()) === "Hidden" && (await page.getByRole("button", { name: "Show demo_007" }).count()) === 1 && (await counterMatchesDb(page)));
  await page.getByRole("button", { name: "Show demo_007" }).click();
  await toastHas(page, "@demo_007 is back in the city");
  check("show: back in the city, counter in sync", (await rowFor(page, "demo_007").locator(".badge").textContent()) === "In the city" && (await counterMatchesDb(page)));

  // delete + plot reuse
  await page.fill("#search", "demo_010");
  page.once("dialog", (d) => d.dismiss());
  await page.getByRole("button", { name: "Delete demo_010" }).click();
  check("delete: Cancel keeps the follower", (await rowCount(page)) === 1 && (await page.evaluate(() => window.__mock.db.followers.some((r) => r.display_name === "demo_010"))));
  let confirmText = "";
  page.once("dialog", (d) => { confirmText = d.message(); d.accept(); });
  await page.getByRole("button", { name: "Delete demo_010" }).click();
  await toastHas(page, "Deleted @demo_010");
  check("delete: confirm text explains plot + Hide alternative", confirmText.includes("plot 10") && confirmText.includes("use Hide instead"), confirmText);
  check("delete: gone from database, counter in sync", !(await page.evaluate(() => window.__mock.db.followers.some((r) => r.display_name === "demo_010"))) && (await counterMatchesDb(page)));
  await page.fill("#search", "");
  await page.fill("#add-name", "refill.ten");
  await page.click("#add-submit");
  await toastHas(page, "Added @refill.ten on plot 10");
  check("the freed plot 10 is reused", true);

  // luxury house styles 7, 8, 9 (add, registry badge, edit upgrade)
  await page.fill("#add-name", "lux.villa");
  await page.selectOption("#add-style", "7");
  await page.click("#add-submit");
  await toastHas(page, "Added @lux.villa");
  const lux7 = await page.evaluate(() => window.__mock.db.followers.find((r) => r.display_name === "lux.villa"));
  check("add luxury style 7 saves Luxury villa", lux7 && lux7.house_style === 7, lux7);
  check("registry shows Luxury villa with luxury badge",
    (await rowFor(page, "lux.villa").locator(".house-name").textContent()) === "Luxury villa" &&
    (await rowFor(page, "lux.villa").locator(".luxury-badge").textContent()).includes("★") &&
    (await rowFor(page, "lux.villa").locator(".badge").textContent()) === "In the city");

  await page.fill("#add-name", "lux.pent");
  await page.selectOption("#add-style", "8");
  await page.click("#add-submit");
  await toastHas(page, "Added @lux.pent");
  const lux8 = await page.evaluate(() => window.__mock.db.followers.find((r) => r.display_name === "lux.pent"));
  check("add luxury style 8 saves Glass penthouse", lux8 && lux8.house_style === 8, lux8);
  check("registry shows Glass penthouse with 2-star luxury badge",
    (await rowFor(page, "lux.pent").locator(".house-name").textContent()) === "Glass penthouse" &&
    (await rowFor(page, "lux.pent").locator(".luxury-badge").textContent()).includes("★★"));

  await page.fill("#search", "lux.villa");
  await page.getByRole("button", { name: "Edit lux.villa" }).click();
  await page.waitForSelector("#edit-dialog[open]");
  check("edit dialog preselects luxury style 7", (await page.inputValue("#edit-style")) === "7");
  await page.selectOption("#edit-style", "9");
  await page.click("#edit-save");
  await toastHas(page, "Saved @lux.villa");
  const lux9 = await page.evaluate(() => window.__mock.db.followers.find((r) => r.display_name === "lux.villa"));
  check("edit upgrades follower to style 9 (Royal palace)", lux9 && lux9.house_style === 9, lux9);
  check("registry updates to Royal palace with 3-star badge",
    (await rowFor(page, "lux.villa").locator(".house-name").textContent()) === "Royal palace" &&
    (await rowFor(page, "lux.villa").locator(".luxury-badge").textContent()).includes("★★★"));
  await page.fill("#search", "");

  check("admin UI never mentions owner or teja_priyan_007",
    await page.evaluate(() => !/\bowner\b|teja_priyan_007/i.test(document.body.textContent)));

  // session survives a reload, then sign out
  await page.reload();
  await until(page, () => !document.getElementById("app-view").hidden && document.querySelectorAll("#registry-body tr").length > 0);
  check("reload keeps you signed in", await page.isVisible("#app-view"));
  await page.click("#signout-btn");
  check("sign out returns to sign-in", await page.isVisible("#login-view") && !(await page.isVisible("#app-view")));

  check("no JavaScript errors during the whole flow", errors.length === 0, errors);
  await ctx.close();

  // ===== Text in the database is never treated as HTML =====
  {
    const t = await open(browser, cfg());
    await t.page.evaluate(() => window.__mock.db.followers.push({ id: 9000, display_name: "<img src=x onerror=window.__pwned=1>", roblox_username: "<b>bold</b>", roblox_user_id: null, house_style: 1, plot_number: 999, hidden: false, created_at: new Date().toISOString() }));
    await login(t.page, "admin@example.com", "correct-horse");
    await until(t.page, () => document.querySelectorAll("#registry-body tr").length > 0);
    check("HTML in names is shown as text, never run", (await t.page.locator("#registry-body img, #registry-body b").count()) === 0 && (await t.page.evaluate(() => window.__pwned)) === undefined);
    await t.ctx.close();
  }

  // ===== More than 1000 followers: the site must read every page =====
  {
    const t = await open(browser, cfg());
    await t.page.evaluate(() => { for (let i = 0; i < 1300; i++) window.__mock.db.followers.push({ id: 5000 + i, display_name: "mass_" + i, roblox_username: null, roblox_user_id: null, house_style: 1, plot_number: 2000 + i, hidden: false, created_at: new Date(Date.UTC(2026, 5, 1, 0, 0, i)).toISOString() }); });
    await login(t.page, "admin@example.com", "correct-horse");
    await until(t.page, () => document.querySelectorAll("#registry-body tr").length > 0);
    const pagesAsked = await t.page.evaluate(() => window.__mock.calls.filter((c) => c.table === "followers" && c.op === "select").map((c) => c.range.join("-")));
    check("1,416 followers are fetched in 2 requests (0-999, 1000-1999)", pagesAsked.join(",") === "0-999,1000-1999", pagesAsked);
    check("counter shows 1,416 and all districts open", (await counterMatchesDb(t.page)) && (await text(t.page, "#milestone-text")) === "All three districts are open." && (await t.page.locator("#milestone-bar").evaluate((e) => e.style.width)) === "100%");
    await t.ctx.close();
  }

  // ===== Phone =====
  {
    const t = await open(browser, cfg(), { width: 390, height: 844 });
    await t.page.evaluate(() => window.__mock.db.followers.push({ id: 9100, display_name: "lux.mobile", roblox_username: null, roblox_user_id: null, house_style: 9, plot_number: 121, hidden: false, created_at: new Date(Date.UTC(2026, 1, 1, 0, 0, 1)).toISOString() }));
    await t.page.screenshot({ path: SP + "/shots/login-mobile.png" });
    await login(t.page, "admin@example.com", "correct-horse");
    await until(t.page, () => document.querySelectorAll("#registry-body tr").length > 0);
    const overflow = await t.page.evaluate(() => [document.documentElement.scrollWidth, window.innerWidth]);
    check("phone: no sideways scrolling", overflow[0] <= overflow[1], overflow);
    check("phone: table header hidden visually, rows stacked", (await t.page.locator("#registry-body tr").first().evaluate((r) => getComputedStyle(r).display)) === "grid");
    await t.page.screenshot({ path: SP + "/shots/app-mobile-top.png" });
    await t.page.locator("#registry-area, .registry-area").first().scrollIntoViewIfNeeded();
    await t.page.screenshot({ path: SP + "/shots/app-mobile-list.png" });
    await t.page.getByRole("button", { name: "Edit demo_119" }).first().click();
    await t.page.waitForSelector("#edit-dialog[open]");
    await t.page.screenshot({ path: SP + "/shots/edit-mobile.png" });
    const dlg = await t.page.locator("#edit-dialog").evaluate((d) => { const b = d.getBoundingClientRect(); return [Math.round(b.left), Math.round(b.right), window.innerWidth]; });
    check("phone: edit dialog fits the screen", dlg[0] >= 0 && dlg[1] <= dlg[2], dlg);
    check("phone: no JavaScript errors", t.errors.length === 0, t.errors);
    await t.ctx.close();
  }

  await browser.close();
  site.close();
  console.log(`\nRESULT: ${pass} passed, ${fail} failed`);
  process.exit(fail ? 1 : 0);
})().catch((e) => { console.error("TEST CRASHED:", e); process.exit(2); });
