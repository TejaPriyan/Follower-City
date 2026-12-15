#!/usr/bin/env node
/**
 * Builds the static Follower City admin website into `dist-admin/` for Vercel.
 *
 * Keeps real Supabase values out of git:
 *   - If SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY are set in the build environment
 *     (for example in Vercel > Project Settings > Environment Variables), writes them
 *     into `dist-admin/config.js`.
 *   - Otherwise copies the placeholder `2-admin-website/config.js` as-is so the site
 *     shows its friendly "Setup needed" message until configured.
 *   - Refuses to build if a secret / service_role key is accidentally supplied.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..", "..");
const SRC = path.join(ROOT, "2-admin-website");
const OUT = path.join(ROOT, "dist-admin");
const FILES = ["index.html", "app.js", "style.css", "config.js"];

function looksLikeSecretKey(key) {
  if (/^sb_secret_/i.test(key)) return true;
  const parts = key.split(".");
  if (parts.length === 3) {
    try {
      const payload = JSON.parse(Buffer.from(parts[1].replace(/-/g, "+").replace(/_/g, "/"), "base64").toString("utf8"));
      return Boolean(payload && payload.role === "service_role");
    } catch (_) {
      return false;
    }
  }
  return false;
}

const url = String(process.env.SUPABASE_URL || process.env.NEXT_PUBLIC_SUPABASE_URL || "").trim();
const key = String(process.env.SUPABASE_PUBLISHABLE_KEY || process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY || "").trim();

if (key && looksLikeSecretKey(key)) {
  console.error("ERROR: SUPABASE_PUBLISHABLE_KEY looks like a secret or service_role key. Refusing to build.");
  process.exit(1);
}

fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });

for (const name of FILES) {
  fs.copyFileSync(path.join(SRC, name), path.join(OUT, name));
}

if (url && key) {
  const generated =
    "// Generated at build time from environment variables (publishable values only).\n" +
    "window.FOLLOWER_CITY_CONFIG = {\n" +
    `  SUPABASE_URL: ${JSON.stringify(url)},\n` +
    `  SUPABASE_PUBLISHABLE_KEY: ${JSON.stringify(key)}\n` +
    "};\n";
  fs.writeFileSync(path.join(OUT, "config.js"), generated, "utf8");
  console.log("Built dist-admin/ with config.js generated from environment variables.");
} else {
  console.log("Built dist-admin/ with starter config.js (set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in Vercel).");
}
