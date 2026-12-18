/* Follower City — Realistic Real-Time 3D Web City (Three.js PBR)
   -----------------------------------------------------------------
   - Mobile-first & desktop smooth: adaptive shadow/DPR/light budget,
     single-finger look + simultaneous thumb D-pad, portrait FOV scaling,
     clean collapsible mobile menu, autocomplete search & house tour
   - Shareable direct house links (`?house=username`) + golden yard glow
   - Detailed architectural houses (9 styles), gardens, picket fences,
     mailboxes, welcome mats, chimney smoke, scenic valley hills & trees,
     Town Square fountain & warm fairy string lights, animated cars with
     headlights, soaring sky birds, drifting clouds, real-time sky/stars,
     glowing streetlights, and adorable animated cats & dogs
   - Privacy-safe: reads ONLY public_followers (never roblox_username/id)
   ----------------------------------------------------------------- */
import * as THREE from "three";

const STYLE_NAMES = [
  "Cozy cottage",
  "Modern box",
  "Townhouse",
  "Farmhouse",
  "Tall tower",
  "Seaside villa",
  "Luxury villa",
  "Glass penthouse",
  "Royal palace"
];
const STYLE_BADGES = [
  "Cozy Cottage",
  "Modern Box",
  "Brownstone Townhouse",
  "Country Farmhouse",
  "Storybook Tower",
  "Seaside Villa",
  "★ Luxury Villa",
  "★★ Glass Penthouse",
  "★★★ Royal Palace"
];
const MILESTONES = [
  { at: 100, name: "Beach", label: "Beach district" },
  { at: 500, name: "Hill", label: "Hill district" },
  { at: 1000, name: "Park", label: "Park district" }
];
const IG_RE = /^[a-z0-9._]{1,30}$/;
const POLL_MS = 45000;
const PAGE_SIZE = 1000;
const MAX_PAGES = 50;

// Exact spiral grid constants matching 5-CityLayout.lua
const LOT = 40;
const SIDEWALK = 2;
const STREET = 12;
const PAD = LOT + 2 * SIDEWALK; // 44
const PITCH = PAD + STREET;     // 56
const SIDEWALK_TOP = 0.4;
const LAWN_TOP = 0.6;
const OLD_TOWN_RINGS = 2;
const OUTER_MARGIN = 180;

const SAMPLE_FOLLOWERS = [
  { id: 1,  display_name: "demo_maya",         house_style: 1, plot_number: 1,  created_at: "2026-12-15T09:00:00Z" },
  { id: 2,  display_name: "demo_leo",          house_style: 2, plot_number: 2,  created_at: "2026-12-15T09:00:00Z" },
  { id: 3,  display_name: "demo_priya",        house_style: 3, plot_number: 3,  created_at: "2026-12-15T09:00:00Z" },
  { id: 4,  display_name: "demo_sam",          house_style: 4, plot_number: 4,  created_at: "2026-12-15T09:00:00Z" },
  { id: 5,  display_name: "demo_nora",         house_style: 5, plot_number: 5,  created_at: "2026-12-15T09:00:00Z" },
  { id: 6,  display_name: "demo_kai",          house_style: 6, plot_number: 6,  created_at: "2026-12-15T09:00:00Z" },
  { id: 7,  display_name: "demo_zoe",          house_style: 7, plot_number: 7,  created_at: "2026-12-15T09:00:00Z" },
  { id: 8,  display_name: "demo_arjun",        house_style: 8, plot_number: 8,  created_at: "2026-12-15T09:00:00Z" },
  { id: 9,  display_name: "demo_lina",         house_style: 9, plot_number: 9,  created_at: "2026-12-15T09:00:00Z" },
  { id: 10, display_name: "demo_omar",         house_style: 4, plot_number: 10, created_at: "2026-12-15T09:00:00Z" },
  { id: 11, display_name: "demo_roblox_test",  house_style: 5, plot_number: 11, created_at: "2026-12-15T09:00:00Z" },
  { id: 12, display_name: "demo_builder_test", house_style: 6, plot_number: 12, created_at: "2026-12-15T09:00:00Z" }
];

const __DUMMY_EL = {
  style: {},
  classList: { add() {}, remove() {}, toggle() { return false; } },
  setAttribute() {},
  addEventListener() {},
  blur() {},
  append() {},
  textContent: "",
  value: ""
};
const $ = (id) => document.getElementById(id) || __DUMMY_EL;
const IS_MOBILE = window.matchMedia("(pointer: coarse)").matches || window.innerWidth <= 960;

if (location.pathname.endsWith(".html")) {
  document.querySelectorAll(".admin-link").forEach((a) => a.setAttribute("href", "index.html"));
}

// ---------- Utility & Spiral Layout Math ----------
function isSecretKey(key) {
  if (/^sb_secret_/i.test(key)) return true;
  const parts = key.split(".");
  if (parts.length === 3) {
    try {
      const payload = JSON.parse(atob(parts[1].replace(/-/g, "+").replace(/_/g, "/")));
      return Boolean(payload && payload.role === "service_role");
    } catch (_) {
      return false;
    }
  }
  return false;
}

function formatDate(iso) {
  if (!iso || typeof iso !== "string") return "Joined recently";
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "Joined recently";
  const m = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  return `${d.getUTCDate()} ${m[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
}

function formatNumber(n) {
  return Number(n || 0).toLocaleString("en-US");
}

function formatClock(hour) {
  const h = ((hour % 24) + 24) % 24;
  const hh = Math.floor(h);
  const mm = Math.floor((h - hh) * 60);
  return `${String(hh).padStart(2, "0")}:${String(mm).padStart(2, "0")}`;
}

function hashInt(seed, salt) {
  let h = Math.imul((seed | 0) ^ Math.imul(salt | 0, 2654435761), 2246822519) >>> 0;
  h = Math.imul(h ^ (h >>> 13), 3266489917) >>> 0;
  return h >>> 0;
}

function hashPick(seed, salt, list) {
  return list[hashInt(seed, salt) % list.length];
}

function ringOf(n) {
  if (n < 1) return 1;
  let k = Math.max(1, Math.ceil((-1 + Math.sqrt(1 + n)) / 2));
  while (4 * k * (k + 1) < n) k++;
  while (k > 1 && 4 * (k - 1) * k >= n) k--;
  return k;
}

function ringsForPlots(count) {
  let k = 0;
  while (4 * k * (k + 1) < count) k++;
  return Math.max(3, k);
}

function cellOf(n) {
  const k = ringOf(n);
  const i = n - 4 * k * (k - 1) - 1;
  const side = Math.floor(i / (2 * k));
  const t = i - side * 2 * k;
  if (side === 0) return [k, -k + 1 + t];
  if (side === 1) return [k - 1 - t, k];
  if (side === 2) return [-k, k - 1 - t];
  return [-k + 1 + t, -k];
}

function facingOf(gx, gz) {
  if (Math.abs(gx) >= Math.abs(gz)) return [gx > 0 ? -1 : 1, 0];
  return [0, gz > 0 ? -1 : 1];
}

function plotTransform(n) {
  const [gx, gz] = cellOf(n);
  const [fx, fz] = facingOf(gx, gz);
  return { cx: gx * PITCH, cz: gz * PITCH, fx, fz, yaw: Math.atan2(-fx, -fz), ring: ringOf(n) };
}

let toastTimer = null;
function showToast(msg) {
  const el = $("toast");
  el.textContent = msg;
  el.classList.add("show");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove("show"), 4500);
}

// ---------- Procedural 4K-Grade PBR Canvas Textures + Micro-Relief Bump Maps ----------
const ALL_TEXTURES = [];
function makeTex(w, h, drawFn, repeatX = 1, repeatY = 1, isColor = true) {
  const cv = document.createElement("canvas");
  cv.width = w;
  cv.height = h;
  drawFn(cv.getContext("2d"), w, h);
  const tex = new THREE.CanvasTexture(cv);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(repeatX, repeatY);
  if (isColor) tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  ALL_TEXTURES.push(tex);
  return tex;
}

const TEX = (() => {
  const grass = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#5fc44b";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 9000; i++) {
      const x = hashInt(i, 11) % w, y = hashInt(i, 23) % h, v = hashInt(i, 37) % 4;
      c.fillStyle = v === 0 ? "#4eb03b" : v === 1 ? "#70d458" : v === 2 ? "#80df66" : "#58ba44";
      c.fillRect(x, y, 2, 5);
    }
  }, 6, 6);

  const asphalt = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#363d47";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 8000; i++) {
      const x = hashInt(i, 41) % w, y = hashInt(i, 53) % h;
      const lum = 46 + (hashInt(i, 67) % 34);
      c.fillStyle = `rgb(${lum},${lum + 3},${lum + 7})`;
      c.fillRect(x, y, 2, 2);
    }
  }, 18, 18);

  const cobble = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#9e8d78";
    c.fillRect(0, 0, w, h);
    const cols = 8, rows = 8, bw = w / cols, bh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (bw * 0.5);
      for (let col = -1; col <= cols; col++) {
        const shade = 178 + (hashInt(r * 19 + col, 7) % 36);
        const x = col * bw + off + 3, y = r * bh + 3, rw = bw - 6, rh = bh - 6;
        const g = c.createLinearGradient(x, y, x, y + rh);
        g.addColorStop(0, `rgb(${Math.min(255, shade + 24)},${Math.min(255, shade + 14)},${shade})`);
        g.addColorStop(1, `rgb(${shade + 4},${shade - 6},${shade - 18})`);
        c.fillStyle = g;
        c.beginPath();
        c.roundRect(x, y, rw, rh, 10);
        c.fill();
      }
    }
  }, 3, 3);

  const plaza = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#c9bca4";
    c.fillRect(0, 0, w, h);
    const n = 4, s = w / n;
    for (let r = 0; r < n; r++) for (let col = 0; col < n; col++) {
      const v = 220 + (hashInt(r * 13 + col, 9) % 20);
      c.fillStyle = `rgb(${Math.min(255, v + 10)},${Math.min(255, v + 4)},${v - 10})`;
      c.fillRect(col * s + 3, r * s + 3, s - 6, s - 6);
      c.strokeStyle = "rgba(255,255,255,0.34)";
      c.lineWidth = 2;
      c.strokeRect(col * s + 5, r * s + 5, s - 10, s - 10);
    }
  }, 5, 5);

  const sidewalk = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#bfc4c2";
    c.fillRect(0, 0, w, h);
    const n = 4, s = w / n;
    for (let r = 0; r < n; r++) for (let col = 0; col < n; col++) {
      const v = 214 + (hashInt(r * 7 + col, 3) % 18);
      c.fillStyle = `rgb(${v},${v},${v - 2})`;
      c.fillRect(col * s + 3, r * s + 3, s - 6, s - 6);
    }
  }, 4, 4);

  const brick = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#dbd0c2";
    c.fillRect(0, 0, w, h);
    const rows = 12, cols = 6, bw = w / cols, bh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (bw * 0.5);
      for (let col = -1; col <= cols; col++) {
        const rv = 188 + (hashInt(r * 31 + col, 17) % 44);
        const gv = 68 + (hashInt(r * 23 + col, 29) % 26);
        const bv = 48 + (hashInt(r * 17 + col, 43) % 20);
        const x = col * bw + off + 3, y = r * bh + 3;
        const g = c.createLinearGradient(x, y, x, y + bh - 5);
        g.addColorStop(0, `rgb(${Math.min(255, rv + 16)},${gv + 8},${bv + 6})`);
        g.addColorStop(1, `rgb(${rv - 10},${gv - 4},${bv - 4})`);
        c.fillStyle = g;
        c.fillRect(x, y, bw - 5, bh - 5);
      }
    }
  }, 2, 2);

  const siding = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#ffffff";
    c.fillRect(0, 0, w, h);
    const planks = 12, ph = h / planks;
    for (let i = 0; i < planks; i++) {
      const grad = c.createLinearGradient(0, i * ph, 0, (i + 1) * ph);
      grad.addColorStop(0, "#ffffff");
      grad.addColorStop(0.84, "#f5f4f0");
      grad.addColorStop(1, "#d8d5ce");
      c.fillStyle = grad;
      c.fillRect(0, i * ph, w, ph);
    }
  }, 2, 2);

  const stucco = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#ffffff";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 6500; i++) {
      const x = hashInt(i, 71) % w, y = hashInt(i, 79) % h;
      const v = 238 + (hashInt(i, 83) % 17);
      c.fillStyle = `rgb(${v},${v},${v - 3})`;
      c.fillRect(x, y, 4, 2);
    }
  }, 2, 2);

  const cedar = makeTex(512, 512, (c, w, h) => {
    const slats = 14, sw = w / slats;
    for (let i = 0; i < slats; i++) {
      const v = 178 + (hashInt(i, 97) % 32);
      const g = c.createLinearGradient(i * sw, 0, (i + 1) * sw, 0);
      g.addColorStop(0, `rgb(${Math.min(255, v + 42)},${v + 4},${v - 52})`);
      g.addColorStop(0.88, `rgb(${Math.min(255, v + 28)},${v - 8},${v - 62})`);
      g.addColorStop(1, "#7c4c24");
      c.fillStyle = g;
      c.fillRect(i * sw, 0, sw, h);
    }
  }, 2, 2);

  const shingles = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#dedede";
    c.fillRect(0, 0, w, h);
    const rows = 10, cols = 8, sw = w / cols, sh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (sw * 0.5);
      for (let col = -1; col <= cols; col++) {
        const lum = 205 + (hashInt(r * 29 + col, 13) % 42);
        const grad = c.createLinearGradient(0, r * sh, 0, (r + 1) * sh);
        grad.addColorStop(0, `rgb(${Math.min(255, lum + 12)},${Math.min(255, lum + 12)},${Math.min(255, lum + 12)})`);
        grad.addColorStop(0.82, `rgb(${lum - 20},${lum - 20},${lum - 20})`);
        grad.addColorStop(1, "rgb(112,112,112)");
        c.fillStyle = grad;
        c.fillRect(col * sw + off + 2, r * sh + 1, sw - 4, sh - 2);
      }
    }
  }, 3, 2);

  const stone = makeTex(512, 512, (c, w, h) => {
    c.fillStyle = "#a2a6ab";
    c.fillRect(0, 0, w, h);
    const rows = 6, cols = 4, bw = w / cols, bh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (bw * 0.45);
      for (let col = -1; col <= cols; col++) {
        const lum = 172 + (hashInt(r * 17 + col, 61) % 42);
        const x = col * bw + off + 3, y = r * bh + 3;
        const g = c.createLinearGradient(x, y, x, y + bh - 6);
        g.addColorStop(0, `rgb(${Math.min(255, lum + 16)},${Math.min(255, lum + 18)},${Math.min(255, lum + 20)})`);
        g.addColorStop(1, `rgb(${lum - 8},${lum - 6},${lum - 4})`);
        c.fillStyle = g;
        c.fillRect(x, y, bw - 6, bh - 6);
      }
    }
  }, 3, 1);

  const winDay = makeTex(256, 256, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, "#a8e6ff");
    g.addColorStop(0.5, "#60b3ea");
    g.addColorStop(1, "#3573ad");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    c.fillStyle = "rgba(255,255,255,0.34)";
    c.beginPath();
    c.moveTo(0, 0); c.lineTo(w * 0.68, 0); c.lineTo(0, h * 0.68); c.closePath(); c.fill();
    c.fillStyle = "#ffffff";
    c.fillRect(0, 0, w, 16); c.fillRect(0, h - 16, w, 16);
    c.fillRect(0, 0, 16, h); c.fillRect(w - 16, 0, 16, h);
    c.fillRect(w / 2 - 7, 0, 14, h); c.fillRect(0, h / 2 - 7, w, 14);
  }, 1, 1);

  const winEmissive = makeTex(128, 128, (c, w, h) => {
    const g = c.createRadialGradient(w * 0.5, h * 0.55, 8, w * 0.5, h * 0.5, w * 0.65);
    g.addColorStop(0, "#fff4c2");
    g.addColorStop(0.65, "#ffc764");
    g.addColorStop(1, "#d98834");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    c.fillStyle = "#1a1410";
    c.fillRect(0, 0, w, 9); c.fillRect(0, h - 9, w, 9);
    c.fillRect(0, 0, 9, h); c.fillRect(w - 9, 0, 9, h);
    c.fillRect(w / 2 - 4, 0, 8, h); c.fillRect(0, h / 2 - 4, w, 8);
  }, 1, 1);

  const glow = makeTex(128, 128, (c, w, h) => {
    const g = c.createRadialGradient(w / 2, h / 2, 2, w / 2, h / 2, w / 2);
    g.addColorStop(0, "rgba(255,244,205,1)");
    g.addColorStop(0.28, "rgba(255,214,125,0.62)");
    g.addColorStop(0.65, "rgba(255,185,85,0.16)");
    g.addColorStop(1, "rgba(255,170,60,0)");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
  }, 1, 1);

  const sand = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#ebd29a";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 2200; i++) {
      const x = hashInt(i, 101) % w, y = hashInt(i, 103) % h;
      c.fillStyle = i % 2 === 0 ? "#e2c588" : "#f5e2b5";
      c.fillRect(x, y, 2, 2);
    }
  }, 8, 4);

  const water = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#2b94c9";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 260; i++) {
      const x = hashInt(i, 131) % w, y = hashInt(i, 137) % h;
      c.fillStyle = i % 2 === 0 ? "rgba(180,235,255,0.22)" : "rgba(25,95,145,0.22)";
      c.fillRect(x, y, 26, 4);
    }
  }, 6, 4);

  const marble = makeTex(256, 256, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, w, h);
    g.addColorStop(0, "#fdfcfa");
    g.addColorStop(0.5, "#f4f2ee");
    g.addColorStop(1, "#faf8f4");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 16; i++) {
      c.strokeStyle = i % 3 === 0 ? "rgba(168,164,158,0.26)" : "rgba(196,190,180,0.18)";
      c.lineWidth = 1 + (hashInt(i, 149) % 3);
      c.beginPath();
      let x = (hashInt(i, 151) % w) - 40;
      let y = (hashInt(i, 157) % h);
      c.moveTo(x, y);
      for (let s = 0; s < 5; s++) {
        x += 34 + (hashInt(i * 11 + s, 163) % 32);
        y += ((hashInt(i * 13 + s, 167) % 44) - 22);
        c.lineTo(x, y);
      }
      c.stroke();
    }
    // Subtle ashlar stone block joints
    c.strokeStyle = "rgba(205,198,186,0.22)";
    c.lineWidth = 1;
    for (let r = 0; r < 4; r++) {
      const y = (r + 1) * (h / 4);
      c.beginPath(); c.moveTo(0, y); c.lineTo(w, y); c.stroke();
    }
  }, 2, 2);

  const marbleFloor = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#f7f4ee";
    c.fillRect(0, 0, w, h);
    const n = 4, s = w / n;
    for (let r = 0; r < n; r++) for (let col = 0; col < n; col++) {
      const v = 238 + (hashInt(r * 19 + col, 173) % 14);
      c.fillStyle = `rgb(${v},${v - 2},${v - 6})`;
      c.fillRect(col * s + 2, r * s + 2, s - 4, s - 4);
      c.strokeStyle = "rgba(214,180,98,0.26)";
      c.lineWidth = 1.5;
      c.strokeRect(col * s + 3, r * s + 3, s - 6, s - 6);
    }
    for (let i = 0; i < 12; i++) {
      c.strokeStyle = "rgba(176,172,165,0.2)";
      c.lineWidth = 1.4;
      c.beginPath();
      c.moveTo(hashInt(i, 179) % w, hashInt(i, 181) % h);
      c.lineTo((hashInt(i, 191) % w), (hashInt(i, 193) % h));
      c.stroke();
    }
  }, 3, 3);

  const goldBrush = makeTex(128, 128, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, w, h);
    g.addColorStop(0, "#ffe491");
    g.addColorStop(0.45, "#f0bf4c");
    g.addColorStop(1, "#ffdf82");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 140; i++) {
      const y = hashInt(i, 197) % h;
      c.fillStyle = i % 2 === 0 ? "rgba(255,250,220,0.16)" : "rgba(155,112,24,0.14)";
      c.fillRect(0, y, w, 1);
    }
  }, 2, 2);

  const poolTile = makeTex(256, 256, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, w, h);
    g.addColorStop(0, "#1dd6e8");
    g.addColorStop(0.5, "#36ecfa");
    g.addColorStop(1, "#14b9d6");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    const step = 16;
    c.strokeStyle = "rgba(255,255,255,0.22)";
    c.lineWidth = 1;
    for (let i = 0; i <= w; i += step) {
      c.beginPath(); c.moveTo(i, 0); c.lineTo(i, h); c.stroke();
      c.beginPath(); c.moveTo(0, i); c.lineTo(w, i); c.stroke();
    }
    // Luminous underwater caustic webs
    for (let i = 0; i < 42; i++) {
      const x = hashInt(i, 227) % w, y = hashInt(i, 229) % h;
      const r = 10 + (hashInt(i, 233) % 24);
      c.strokeStyle = "rgba(215,255,255,0.34)";
      c.lineWidth = 2;
      c.beginPath();
      c.ellipse(x, y, r, r * 0.52, (hashInt(i, 239) % 314) / 100, 0, Math.PI * 2);
      c.stroke();
    }
  }, 2, 2);

  const limestone = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#efe7da";
    c.fillRect(0, 0, w, h);
    const rows = 8, cols = 4, bw = w / cols, bh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (bw * 0.5);
      for (let col = -1; col <= cols; col++) {
        const v = 224 + (hashInt(r * 23 + col, 241) % 20);
        c.fillStyle = `rgb(${v},${v - 7},${v - 18})`;
        c.fillRect(col * bw + off + 1, r * bh + 1, bw - 2, bh - 2);
      }
    }
  }, 3, 2);

  const archWinDay = makeTex(256, 384, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, w, h);
    g.addColorStop(0, "#bce9ff");
    g.addColorStop(0.45, "#60a6db");
    g.addColorStop(1, "#2c5680");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    // Crisp specular diagonal reflection
    c.fillStyle = "rgba(255,255,255,0.32)";
    c.beginPath();
    c.moveTo(0, 0); c.lineTo(w * 0.78, 0); c.lineTo(0, h * 0.58); c.closePath(); c.fill();
    // Fine champagne-gold mullion grid
    c.fillStyle = "#f2ce6d";
    c.fillRect(0, 0, w, 10); c.fillRect(0, h - 10, w, 10);
    c.fillRect(0, 0, 10, h); c.fillRect(w - 10, 0, 10, h);
    c.fillRect(w / 2 - 4.5, 0, 9, h);
    c.fillRect(0, h * 0.34, w, 9);
    c.fillRect(0, h * 0.67, w, 9);
  }, 1, 1);

  const archWinEmissive = makeTex(128, 192, (c, w, h) => {
    const bg = c.createLinearGradient(0, 0, 0, h);
    bg.addColorStop(0, "#5c3312");
    bg.addColorStop(0.45, "#d88a2e");
    bg.addColorStop(1, "#854b1a");
    c.fillStyle = bg;
    c.fillRect(0, 0, w, h);
    // Warm golden crystal chandelier glow inside the upper pane!
    const ch = c.createRadialGradient(w * 0.5, h * 0.32, 4, w * 0.5, h * 0.36, w * 0.58);
    ch.addColorStop(0, "#ffffff");
    ch.addColorStop(0.26, "#fff2b5");
    ch.addColorStop(0.62, "#ffbe4f");
    ch.addColorStop(1, "rgba(210,115,30,0)");
    c.fillStyle = ch;
    c.fillRect(0, 0, w, h);
    // Chandelier crystal droplets silhouette sparkles
    c.fillStyle = "#fffbe0";
    for (let i = -2; i <= 2; i++) {
      c.beginPath();
      c.arc(w * 0.5 + i * 11, h * 0.30 + Math.abs(i) * 2.5, 3.2, 0, Math.PI * 2);
      c.fill();
    }
    // Dark mullion grid over warm interior
    c.fillStyle = "#2b1d12";
    c.fillRect(0, 0, w, 6); c.fillRect(0, h - 6, w, 6);
    c.fillRect(0, 0, 6, h); c.fillRect(w - 6, 0, 6, h);
    c.fillRect(w / 2 - 2.5, 0, 5, h);
    c.fillRect(0, h * 0.34, w, 5);
    c.fillRect(0, h * 0.67, w, 5);
  }, 1, 1);

  const curtainGlassDay = makeTex(512, 256, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, "#a8e6ff");
    g.addColorStop(0.45, "#4da0dc");
    g.addColorStop(1, "#204870");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    // Sweeping panoramic sky sheen bands
    c.fillStyle = "rgba(255,255,255,0.28)";
    c.beginPath();
    c.moveTo(48, 0); c.lineTo(212, 0); c.lineTo(88, h); c.lineTo(0, h); c.closePath(); c.fill();
    c.beginPath();
    c.moveTo(296, 0); c.lineTo(376, 0); c.lineTo(264, h); c.lineTo(192, h); c.closePath(); c.fill();
    // Sleek dark chrome mullions
    c.fillStyle = "#1d2734";
    for (let x = 0; x <= w; x += w / 4) c.fillRect(x - 3, 0, 6, h);
    c.fillRect(0, 0, w, 7); c.fillRect(0, h - 7, w, 7);
  }, 1, 1);

  const curtainGlassEmissive = makeTex(256, 128, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, "#ffdfa0");
    g.addColorStop(0.55, "#f0a94c");
    g.addColorStop(1, "#6b4322");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    // Recessed ceiling spotlights inside penthouse
    for (let i = 0; i < 4; i++) {
      const lx = (i + 0.5) * (w / 4);
      const rg = c.createRadialGradient(lx, 20, 2, lx, 34, 48);
      rg.addColorStop(0, "#fffbe8");
      rg.addColorStop(0.45, "rgba(255,220,145,0.75)");
      rg.addColorStop(1, "rgba(255,180,80,0)");
      c.fillStyle = rg;
      c.fillRect(lx - 48, 0, 96, h);
    }
    c.fillStyle = "#141820";
    for (let x = 0; x <= w; x += w / 4) c.fillRect(x - 2, 0, 4, h);
    c.fillRect(0, 0, w, 4); c.fillRect(0, h - 4, w, 4);
  }, 1, 1);

const hedge = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#2b8a42";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 4200; i++) {
      const x = hashInt(i, 251) % w, y = hashInt(i, 257) % h, v = hashInt(i, 263) % 3;
      c.fillStyle = v === 0 ? "#227335" : v === 1 ? "#38a350" : "#52bd62";
      c.fillRect(x, y, 4, 4);
    }
  }, 2, 2);

  return {
    grass, asphalt, cobble, plaza, sidewalk, brick, siding, stucco, cedar, shingles, stone,
    winDay, winEmissive, glow, sand, water,
    marble, marbleFloor, goldBrush, poolTile, limestone,
    archWinDay, archWinEmissive, curtainGlassDay, curtainGlassEmissive, hedge
  };
})();

// ---------- Three.js Scene, Crisp 4K-Grade Adaptive Renderer & Lighting ----------
const wrap = $("canvas-wrap");
const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: "high-performance" });
const MAX_ANISO = Math.min(8, renderer.capabilities.getMaxAnisotropy ? renderer.capabilities.getMaxAnisotropy() : 4);
for (const tx of ALL_TEXTURES) tx.anisotropy = MAX_ANISO;

let qualityMode = "auto"; // "auto" | "ultra" | "smooth"
let currentDpr = Math.min(window.devicePixelRatio || 1, IS_MOBILE ? 1.85 : 1.75);
renderer.setPixelRatio(currentDpr);
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = IS_MOBILE ? THREE.PCFShadowMap : THREE.PCFSoftShadowMap;
// NeutralToneMapping keeps true rich color saturation & crisp blacks without AgX's milky highlight fade!
renderer.toneMapping = THREE.NeutralToneMapping !== undefined ? THREE.NeutralToneMapping : THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.02;
renderer.outputColorSpace = THREE.SRGBColorSpace;
wrap.appendChild(renderer.domElement);

const scene = new THREE.Scene();
scene.fog = new THREE.FogExp2(0x96d2f7, 0.00028);

// Procedural Glossy Sky/Horizon Environment Maps (PMREMGenerator) so metallic
// cars, brushed gold, polished chrome, marble, and glass genuinely reflect!
const { dayEnvTex, nightEnvTex } = (() => {
  const pmrem = new THREE.PMREMGenerator(renderer);
  pmrem.compileEquirectangularShader();

  function bakeEnv(isNight) {
    const envScene = new THREE.Scene();
    const temps = [];
    const domeGeo = new THREE.SphereGeometry(60, 28, 18);
    const domeMat = new THREE.ShaderMaterial({
      side: THREE.BackSide,
      uniforms: {
        uTop: { value: isNight ? new THREE.Color().setRGB(0.06, 0.11, 0.26) : new THREE.Color().setRGB(0.42, 0.78, 1.38) },
        uMid: { value: isNight ? new THREE.Color().setRGB(0.16, 0.24, 0.48) : new THREE.Color().setRGB(0.84, 1.18, 1.62) },
        uHor: { value: isNight ? new THREE.Color().setRGB(0.92, 0.60, 0.30) : new THREE.Color().setRGB(1.62, 1.68, 1.78) },
        uGnd: { value: isNight ? new THREE.Color().setRGB(0.10, 0.12, 0.16) : new THREE.Color().setRGB(0.40, 0.46, 0.38) }
      },
      vertexShader: `
        varying vec3 vDir;
        void main() {
          vDir = normalize(position);
          gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        }
      `,
      fragmentShader: `
        uniform vec3 uTop;
        uniform vec3 uMid;
        uniform vec3 uHor;
        uniform vec3 uGnd;
        varying vec3 vDir;
        void main() {
          float y = vDir.y;
          vec3 col = y >= 0.0
            ? mix(mix(uHor, uMid, smoothstep(0.0, 0.26, y)), uTop, smoothstep(0.22, 0.85, y))
            : mix(uHor * 0.72, uGnd, smoothstep(0.0, 0.42, -y));
          gl_FragColor = vec4(col, 1.0);
        }
      `
    });
    envScene.add(new THREE.Mesh(domeGeo, domeMat));
    temps.push(domeGeo, domeMat);

    // Bright HDR solar/lunar highlight disc + soft sky reflection strips for liquid-gloss car/gold gleams
    const orbGeo = new THREE.SphereGeometry(5.5, 12, 10);
    const orbMat = new THREE.MeshBasicMaterial({
      color: isNight
        ? new THREE.Color().setRGB(3.0, 3.4, 4.4)
        : new THREE.Color().setRGB(5.8, 5.2, 4.2)
    });
    const orb = new THREE.Mesh(orbGeo, orbMat);
    orb.position.set(22, 26, 18);
    envScene.add(orb);
    temps.push(orbGeo, orbMat);

    const panelGeo = new THREE.PlaneGeometry(24, 5.5);
    const panelSpecs = isNight
      ? [
          { pos: [-26, 10, 14], col: [2.6, 1.7, 0.78] },
          { pos: [26, 9, -16],  col: [2.4, 1.6, 0.80] },
          { pos: [0, 16, -28],  col: [1.3, 2.0, 2.9] },
          { pos: [-14, 24, -18], col: [1.8, 2.1, 2.6] }
        ]
      : [
          { pos: [-28, 16, 12], col: [2.0, 2.15, 2.35] },
          { pos: [26, 14, -20], col: [2.2, 2.15, 2.0] },
          { pos: [0, 22, -26],  col: [1.95, 2.1, 2.3] },
          { pos: [-10, 30, 18], col: [2.4, 2.4, 2.3] }
        ];
    temps.push(panelGeo);
    for (const s of panelSpecs) {
      const m = new THREE.MeshBasicMaterial({
        color: new THREE.Color().setRGB(s.col[0], s.col[1], s.col[2]),
        side: THREE.DoubleSide
      });
      const p = new THREE.Mesh(panelGeo, m);
      p.position.set(s.pos[0], s.pos[1], s.pos[2]);
      p.lookAt(0, 0, 0);
      envScene.add(p);
      temps.push(m);
    }

    const rt = pmrem.fromScene(envScene, 0.018);
    for (const res of temps) res.dispose();
    return rt.texture;
  }

  const dayTex = bakeEnv(false);
  const nightTex = bakeEnv(true);
  pmrem.dispose();
  return { dayEnvTex: dayTex, nightEnvTex: nightTex };
})();
scene.environment = dayEnvTex;
scene.environmentIntensity = 0.88;

function computeFov(aspect) {
  return aspect < 1 ? Math.min(88, 56 / Math.pow(Math.max(0.42, aspect), 0.48)) : 56;
}
const initAspect = window.innerWidth / Math.max(1, window.innerHeight);
const camera = new THREE.PerspectiveCamera(computeFov(initAspect), initAspect, 0.4, 2400);

// Atmospheric Sky Dome Shader
const skyUniforms = {
  uTopColor: { value: new THREE.Color(0x2d7bd6) },
  uMidColor: { value: new THREE.Color(0x7cc0f0) },
  uBotColor: { value: new THREE.Color(0xd7ecfa) },
  uSunDir:   { value: new THREE.Vector3(0.4, 0.65, 0.3).normalize() },
  uSunGlow:  { value: new THREE.Color(0xfff1c4) }
};
const skyMesh = new THREE.Mesh(
  new THREE.SphereGeometry(1850, 28, 18),
  new THREE.ShaderMaterial({
    side: THREE.BackSide,
    depthWrite: false,
    uniforms: skyUniforms,
    vertexShader: `
      varying vec3 vDir;
      void main() {
        vDir = normalize(position);
        gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
      }
    `,
    fragmentShader: `
      uniform vec3 uTopColor;
      uniform vec3 uMidColor;
      uniform vec3 uBotColor;
      uniform vec3 uSunDir;
      uniform vec3 uSunGlow;
      varying vec3 vDir;
      void main() {
        float h = clamp(vDir.y, 0.0, 1.0);
        vec3 col = mix(uBotColor, uMidColor, smoothstep(0.0, 0.24, h));
        col = mix(col, uTopColor, smoothstep(0.22, 0.85, h));
        float sunAmt = max(dot(normalize(vDir), normalize(uSunDir)), 0.0);
        col += uSunGlow * (pow(sunAmt, 14.0) * 0.42 + pow(sunAmt, 220.0) * 0.9);
        gl_FragColor = vec4(col, 1.0);
      }
    `
  })
);
scene.add(skyMesh);

// Twinkling Starfield
const starMat = new THREE.PointsMaterial({ color: 0xffffff, size: 3.4, transparent: true, opacity: 0, depthWrite: false, fog: false });
{
  const pts = [];
  for (let i = 0; i < (IS_MOBILE ? 360 : 650); i++) {
    const u = (hashInt(i, 211) % 10000) / 10000;
    const v = (hashInt(i, 223) % 10000) / 10000;
    const theta = u * Math.PI * 2;
    const phi = Math.acos(0.12 + v * 0.88);
    const r = 1520;
    pts.push(r * Math.sin(phi) * Math.cos(theta), r * Math.cos(phi), r * Math.sin(phi) * Math.sin(theta));
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(pts, 3));
  scene.add(new THREE.Points(g, starMat));
}

const sunOrb = new THREE.Mesh(new THREE.SphereGeometry(28, 16, 16), new THREE.MeshBasicMaterial({ color: 0xfff5cf, fog: false }));
scene.add(sunOrb);
const moonOrb = new THREE.Mesh(new THREE.SphereGeometry(22, 16, 16), new THREE.MeshBasicMaterial({ color: 0xe6f0ff, fog: false }));
scene.add(moonOrb);

const hemiLight = new THREE.HemisphereLight(0xaad6ff, 0x4c6844, 0.88);
scene.add(hemiLight);

const sunLight = new THREE.DirectionalLight(0xfff5df, 1.8);
sunLight.castShadow = true;
let shadowRes = IS_MOBILE ? 1024 : 2048;
sunLight.shadow.mapSize.set(shadowRes, shadowRes);
sunLight.shadow.camera.near = 20;
sunLight.shadow.camera.far = 660;
const dShadow = IS_MOBILE ? 165 : 210;
sunLight.shadow.camera.left = -dShadow;
sunLight.shadow.camera.right = dShadow;
sunLight.shadow.camera.top = dShadow;
sunLight.shadow.camera.bottom = -dShadow;
sunLight.shadow.bias = -0.00045;
sunLight.shadow.normalBias = 0.03;
scene.add(sunLight);
scene.add(sunLight.target);

// Dynamic streetlight PointLight pool (tuned for blazing 60fps PBR shaders + warm street pools!)
const LAMP_POOL_SIZE = IS_MOBILE ? 4 : 6;
const lampLightPool = [];
for (let i = 0; i < LAMP_POOL_SIZE; i++) {
  const pl = new THREE.PointLight(0xffca7a, 0, 56, 1.5);
  scene.add(pl);
  lampLightPool.push(pl);
}

// Soft Glowing Round Fireflies at Sunset & Night (1 single GPU draw call, radial glow sprite!)
const fireflyMat = new THREE.PointsMaterial({
  map: TEX.glow,
  color: 0xffe082,
  size: 2.2,
  sizeAttenuation: true,
  transparent: true,
  opacity: 0,
  blending: THREE.AdditiveBlending,
  depthWrite: false
});
const fireflyCount = IS_MOBILE ? 70 : 120;
const fireflyBase = new Float32Array(fireflyCount * 3);
const fireflyPos = new Float32Array(fireflyCount * 3);
const fireflyGeo = new THREE.BufferGeometry();
for (let i = 0; i < fireflyCount; i++) {
  const ang = ((hashInt(i, 911) % 1000) / 1000) * Math.PI * 2;
  const rad = 24 + (hashInt(i, 919) % 125);
  fireflyBase[i * 3]     = Math.cos(ang) * rad;
  fireflyBase[i * 3 + 1] = 2.6 + (hashInt(i, 929) % 120) * 0.11;
  fireflyBase[i * 3 + 2] = Math.sin(ang) * rad;
  fireflyPos[i * 3]      = fireflyBase[i * 3];
  fireflyPos[i * 3 + 1]  = fireflyBase[i * 3 + 1];
  fireflyPos[i * 3 + 2]  = fireflyBase[i * 3 + 2];
}
fireflyGeo.setAttribute("position", new THREE.BufferAttribute(fireflyPos, 3));
scene.add(new THREE.Points(fireflyGeo, fireflyMat));

// GPU-Instanced Volumetric 3D Clouds (ALL 36 fluffy multi-puff clouds rendered in 1 single draw call!)
const cloudMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.92, metalness: 0.0, transparent: true, opacity: 0.94 });
const cloudPuffs = [];
const _cloudDummy = new THREE.Object3D();
let cloudInst = null;
{
  const puffGeo = new THREE.SphereGeometry(1, 10, 8);
  const cloudCount = IS_MOBILE ? 24 : 36;
  for (let i = 0; i < cloudCount; i++) {
    const cx = (hashInt(i, 347) % 1400) - 700;
    const cy = 215 + (hashInt(i, 349) % 85);
    const cz = (hashInt(i, 353) % 1400) - 700;
    const speed = 2.2 + (hashInt(i, 359) % 30) * 0.12;
    const puffs = 4 + (hashInt(i, 307) % 4);
    for (let p = 0; p < puffs; p++) {
      const rx = 14 + (hashInt(i * 11 + p, 311) % 16);
      const ry = 7 + (hashInt(i * 13 + p, 313) % 7);
      const rz = 11 + (hashInt(i * 17 + p, 317) % 12);
      const ox = (p - (puffs - 1) / 2) * 14;
      const oy = (hashInt(i * 19 + p, 331) % 7) - 2;
      const oz = (hashInt(i * 23 + p, 337) % 14) - 7;
      cloudPuffs.push({ x: cx + ox, y: cy + oy, z: cz + oz, sx: rx, sy: ry, sz: rz, speed });
    }
  }
  cloudInst = new THREE.InstancedMesh(puffGeo, cloudMat, cloudPuffs.length);
  cloudInst.frustumCulled = false;
  const dummy = new THREE.Object3D();
  for (let i = 0; i < cloudPuffs.length; i++) {
    const pf = cloudPuffs[i];
    dummy.position.set(pf.x, pf.y, pf.z);
    dummy.scale.set(pf.sx, pf.sy, pf.sz);
    dummy.updateMatrix();
    cloudInst.setMatrixAt(i, dummy.matrix);
  }
  cloudInst.instanceMatrix.needsUpdate = true;
  scene.add(cloudInst);
}

// Soaring Sky Birds
const birds = [];
{
  const birdMat = new THREE.MeshBasicMaterial({ color: 0x26313c, side: THREE.DoubleSide });
  const wingGeo = new THREE.PlaneGeometry(2.2, 0.7);
  for (let i = 0; i < 8; i++) {
    const b = new THREE.Group();
    const wL = new THREE.Mesh(wingGeo, birdMat); wL.position.x = -1.0; b.add(wL);
    const wR = new THREE.Mesh(wingGeo, birdMat); wR.position.x =  1.0; b.add(wR);
    scene.add(b);
    birds.push({
      group: b, wL, wR,
      radius: 95 + (hashInt(i, 401) % 140),
      height: 55 + (hashInt(i, 409) % 50),
      speed: 0.12 + (hashInt(i, 419) % 12) * 0.014,
      phase: (hashInt(i, 421) % 100) * 0.06
    });
  }
}

// Golden Highlight Ring that softly pulses around the searched / selected house
const selectionRing = new THREE.Group();
selectionRing.visible = false;
{
  const ringMat = new THREE.MeshBasicMaterial({ color: 0xffd84d, transparent: true, opacity: 0.85, side: THREE.DoubleSide });
  const ringGeo = new THREE.RingGeometry(21.2, 23.0, 4);
  ringGeo.rotateX(-Math.PI / 2);
  ringGeo.rotateY(Math.PI / 4);
  const ringMesh = new THREE.Mesh(ringGeo, ringMat);
  ringMesh.position.y = LAWN_TOP + 0.18;
  selectionRing.add(ringMesh);
  const beaconMat = new THREE.MeshBasicMaterial({ color: 0xffe47a, transparent: true, opacity: 0.0, visible: false, depthWrite: false, side: THREE.DoubleSide });
  const beacon = new THREE.Mesh(new THREE.CylinderGeometry(18, 19, 34, 4, 1, true), beaconMat);
  beacon.rotation.y = Math.PI / 4;
  beacon.position.y = 17;
  selectionRing.add(beacon);
  selectionRing.userData = { ringMat, beaconMat };
  scene.add(selectionRing);
}

// ---------- Shared Materials & Geometries (zero per-house leaks!) ----------
const MAT = {
  grass:     new THREE.MeshStandardMaterial({ map: TEX.grass, color: 0xe2ffd8, roughness: 0.90 }),
  grassAlt:  new THREE.MeshStandardMaterial({ map: TEX.grass, color: 0xc8f7bc, roughness: 0.90 }),
  hillFar:   new THREE.MeshStandardMaterial({ color: 0x3b8c42, roughness: 0.92 }),
  hillMid:   new THREE.MeshStandardMaterial({ color: 0x4ea850, roughness: 0.90 }),
  asphalt:   new THREE.MeshStandardMaterial({ map: TEX.asphalt, color: 0x707884, roughness: 0.88 }),
  cobble:    new THREE.MeshStandardMaterial({ map: TEX.cobble, roughness: 0.82 }),
  sidewalk:  new THREE.MeshStandardMaterial({ map: TEX.sidewalk, roughness: 0.82 }),
  plaza:     new THREE.MeshStandardMaterial({ map: TEX.plaza, roughness: 0.78 }),
  stone:     new THREE.MeshStandardMaterial({ map: TEX.stone, roughness: 0.82 }),
  brick:     new THREE.MeshStandardMaterial({ map: TEX.brick, roughness: 0.80 }),
  cedar:     new THREE.MeshStandardMaterial({ map: TEX.cedar, roughness: 0.74 }),
  trim:      new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.65 }),
  modernAccent: new THREE.MeshStandardMaterial({ color: 0x2b588c, roughness: 0.34, metalness: 0.44, envMapIntensity: 1.35 }),
  darkIron:  new THREE.MeshStandardMaterial({ color: 0x222a36, roughness: 0.40, metalness: 0.55 }),
  wood:      new THREE.MeshStandardMaterial({ color: 0x7d5230, roughness: 0.80 }),
  woodLight: new THREE.MeshStandardMaterial({ color: 0xb87e46, roughness: 0.74 }),
  brass:     new THREE.MeshStandardMaterial({ color: 0xf2c94c, roughness: 0.24, metalness: 0.88 }),
  signGreen: new THREE.MeshStandardMaterial({ color: 0x0b6e4e, roughness: 0.56 }),
  signGray:  new THREE.MeshStandardMaterial({ color: 0x2f3b4a, roughness: 0.62 }),
  fence:     new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.70 }),
  soil:      new THREE.MeshStandardMaterial({ color: 0x563822, roughness: 0.94 }),
  sand:      new THREE.MeshStandardMaterial({ map: TEX.sand, color: 0xfff0cc, roughness: 0.92 }),
  wetSand:   new THREE.MeshStandardMaterial({ map: TEX.sand, color: 0xd9bc82, roughness: 0.62 }),
  // Sparkling Caribbean water (single-pass — crystal-clear & 60fps fast!)
  water:     new THREE.MeshStandardMaterial({ map: TEX.water, color: 0x24b8f2, roughness: 0.14, metalness: 0.22, transparent: true, opacity: 0.90 }),
  glassRail: new THREE.MeshStandardMaterial({ color: 0xb8ecff, roughness: 0.10, metalness: 0.16, transparent: true, opacity: 0.46 }),
  window:    new THREE.MeshStandardMaterial({
    map: TEX.winDay,
    emissive: new THREE.Color(0xffd27a),
    emissiveMap: TEX.winEmissive,
    emissiveIntensity: 0.0,
    roughness: 0.14,
    metalness: 0.28,
    envMapIntensity: 1.35
  }),
  lampBulb:  new THREE.MeshStandardMaterial({
    color: 0xfff5d6,
    emissive: new THREE.Color(0xffcc66),
    emissiveIntensity: 0.2,
    roughness: 0.22
  }),
  lampGlowSprite: new THREE.SpriteMaterial({
    map: TEX.glow,
    color: 0xffd27d,
    transparent: true,
    opacity: 0.0,
    blending: THREE.AdditiveBlending,
    depthWrite: false
  }),
  neonMint:  new THREE.MeshStandardMaterial({
    color: 0x3df0b4,
    emissive: new THREE.Color(0x2fe0a2),
    emissiveIntensity: 1.0,
    roughness: 0.26
  }),
  boardDark: new THREE.MeshStandardMaterial({ color: 0x0c1926, roughness: 0.48 }),
  leafA:     new THREE.MeshStandardMaterial({ color: 0x2ea840, roughness: 0.82 }),
  leafB:     new THREE.MeshStandardMaterial({ color: 0x4cc44b, roughness: 0.80 }),
  leafPine:  new THREE.MeshStandardMaterial({ color: 0x1f7a3d, roughness: 0.86 }),
  leafPalm:  new THREE.MeshStandardMaterial({ color: 0x38b84c, roughness: 0.78 }),
  lineYellow:new THREE.MeshStandardMaterial({ color: 0xf7cf46, roughness: 0.72 }),
  lineWhite: new THREE.MeshStandardMaterial({ color: 0xf8faf6, roughness: 0.76 }),
  smoke:     new THREE.MeshBasicMaterial({ color: 0xf0f4f8, transparent: true, opacity: 0.38, depthWrite: false }),
  fountainDrop: new THREE.MeshBasicMaterial({ color: 0xdcf7ff, transparent: true, opacity: 0.88 }),
  mailboxBlue:  new THREE.MeshStandardMaterial({ color: 0x2878d8, roughness: 0.45 }),
  redAccent:    new THREE.MeshStandardMaterial({ color: 0xff3b3b, roughness: 0.50 }),
  matBrown:     new THREE.MeshStandardMaterial({ color: 0xa67346, roughness: 0.90 }),
  // Shared avatar & pet materials (zero duplicate allocations per house!)
  pants:     new THREE.MeshStandardMaterial({ color: 0x354d6e, roughness: 0.78 }),
  skin:      new THREE.MeshStandardMaterial({ color: 0xffd5ad, roughness: 0.68 }),
  petBelly:  new THREE.MeshStandardMaterial({ color: 0xfcf8f0, roughness: 0.86 }),
  dogNose:   new THREE.MeshStandardMaterial({ color: 0x1b1918, roughness: 0.4 }),
  catNose:   new THREE.MeshStandardMaterial({ color: 0xff92a8, roughness: 0.4 }),
  petEye:    new THREE.MeshStandardMaterial({ color: 0x111216, roughness: 0.2 }),
  invisibleHit: new THREE.MeshBasicMaterial({ visible: false }),
  tire:      new THREE.MeshStandardMaterial({ color: 0x20252b, roughness: 0.82 }),
  carGlass:  new THREE.MeshStandardMaterial({ color: 0x99dcff, roughness: 0.14, metalness: 0.25 }),
  headlight: new THREE.MeshStandardMaterial({ color: 0xfff9e2, emissive: new THREE.Color(0xffe9ab), emissiveIntensity: 0.22, roughness: 0.18 }),
  taillight: new THREE.MeshStandardMaterial({ color: 0xff3040, emissive: new THREE.Color(0xff2a38), emissiveIntensity: 0.45, roughness: 0.18 }),

  // Luxury PBR architectural & exotic vehicle materials (shared globally — zero per-house leaks!)
  marble:       new THREE.MeshStandardMaterial({ map: TEX.marble, color: 0xffffff, roughness: 0.18, metalness: 0.08, envMapIntensity: 1.15 }),
  marbleCream:  new THREE.MeshStandardMaterial({ map: TEX.marble, color: 0xfff7ea, roughness: 0.22, metalness: 0.07, envMapIntensity: 1.05 }),
  marbleDrive:  new THREE.MeshStandardMaterial({ map: TEX.marbleFloor, color: 0xffffff, roughness: 0.14, metalness: 0.14, envMapIntensity: 1.25 }),
  limestone:    new THREE.MeshStandardMaterial({ map: TEX.limestone, color: 0xfff6e8, roughness: 0.44, metalness: 0.05 }),
  gold:         new THREE.MeshStandardMaterial({ map: TEX.goldBrush, color: 0xffd562, roughness: 0.18, metalness: 0.94, envMapIntensity: 1.75 }),
  goldPolished: new THREE.MeshStandardMaterial({ color: 0xffe074, roughness: 0.10, metalness: 0.97, envMapIntensity: 1.9 }),
  chrome:       new THREE.MeshStandardMaterial({ color: 0xf4f9ff, roughness: 0.07, metalness: 0.98, envMapIntensity: 1.9 }),
  darkBronze:   new THREE.MeshStandardMaterial({ color: 0x222936, roughness: 0.24, metalness: 0.84, envMapIntensity: 1.4 }),
  carbonFiber:  new THREE.MeshStandardMaterial({ color: 0x181c24, roughness: 0.34, metalness: 0.48, envMapIntensity: 1.2 }),
  alloyRim:     new THREE.MeshStandardMaterial({ color: 0x323946, roughness: 0.18, metalness: 0.93, envMapIntensity: 1.65 }),
  brakeCaliper: new THREE.MeshStandardMaterial({ color: 0xffd414, roughness: 0.20, metalness: 0.45, envMapIntensity: 1.25 }),
  carCockpit:   new THREE.MeshPhysicalMaterial({ color: 0x0b1826, roughness: 0.06, metalness: 0.25, clearcoat: 1.0, clearcoatRoughness: 0.04, envMapIntensity: 1.9 }),
  leatherCream: new THREE.MeshStandardMaterial({ color: 0xfaf0dc, roughness: 0.62, metalness: 0.04 }),
  palaceDoor:   new THREE.MeshStandardMaterial({ color: 0x4d2818, roughness: 0.30, metalness: 0.18, envMapIntensity: 1.05 }),
  palaceWindow: new THREE.MeshStandardMaterial({
    map: TEX.archWinDay,
    emissive: new THREE.Color(0xffcc64),
    emissiveMap: TEX.archWinEmissive,
    emissiveIntensity: 0.0,
    roughness: 0.09,
    metalness: 0.36,
    envMapIntensity: 1.6
  }),
  modernGlass:  new THREE.MeshStandardMaterial({
    map: TEX.curtainGlassDay,
    emissive: new THREE.Color(0xffd482),
    emissiveMap: TEX.curtainGlassEmissive,
    emissiveIntensity: 0.0,
    roughness: 0.08,
    metalness: 0.44,
    envMapIntensity: 1.8
  }),
  poolWater:    new THREE.MeshStandardMaterial({
    map: TEX.poolTile,
    color: 0x2df5ff,
    emissive: new THREE.Color(0x0dd6eb),
    emissiveIntensity: 0.28,
    roughness: 0.07,
    metalness: 0.20,
    transparent: true,
    opacity: 0.92,
    envMapIntensity: 1.6
  }),
  poolWall:     new THREE.MeshStandardMaterial({ color: 0xe6fbff, roughness: 0.20, metalness: 0.10, envMapIntensity: 1.15 }),
  hedge:        new THREE.MeshStandardMaterial({ map: TEX.hedge, color: 0x42ad56, roughness: 0.72 }),
  loungerFabric:new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.80 }),
  signPlaqueDark:new THREE.MeshStandardMaterial({ color: 0x0e4d3c, roughness: 0.28, metalness: 0.25, envMapIntensity: 1.15 }),
  uplightGlow:  new THREE.MeshStandardMaterial({
    color: 0xfff5d6,
    emissive: new THREE.Color(0xffcb66),
    emissiveIntensity: 0.32,
    roughness: 0.15
  }),
  cyanAccent:   new THREE.MeshStandardMaterial({
    color: 0x7df8ff,
    emissive: new THREE.Color(0x1ce8ff),
    emissiveIntensity: 0.46,
    roughness: 0.16
  }),
  ledHeadlight: new THREE.MeshStandardMaterial({
    color: 0xf8fcff,
    emissive: new THREE.Color(0xdcf2ff),
    emissiveIntensity: 0.48,
    roughness: 0.10
  }),
  ledTailbar:   new THREE.MeshStandardMaterial({
    color: 0xff2233,
    emissive: new THREE.Color(0xff1426),
    emissiveIntensity: 0.58,
    roughness: 0.14
  }),
  lamboSignature: new THREE.MeshPhysicalMaterial({
    color: 0xff6a08,
    metalness: 0.90,
    roughness: 0.13,
    clearcoat: 1.0,
    clearcoatRoughness: 0.04,
    envMapIntensity: 1.9
  })
};

const LUXURY_CAR_MATS = [0x1466ff, 0xf01e2c, 0xdce7f5, 0x0aa86b, 0xffc614, 0x10d4f0].map(
  (hex) => new THREE.MeshPhysicalMaterial({
    color: hex,
    metalness: 0.90,
    roughness: 0.13,
    clearcoat: 1.0,
    clearcoatRoughness: 0.04,
    envMapIntensity: 1.85
  })
);

// Rich, vivid saturated architectural wall, siding & roof palettes!
const TINTED_WALLS  = [0xdab4ff, 0x7fd4ff, 0xffb38a, 0x8ae8b8, 0xffde59, 0xfff8ec].map((hex) => new THREE.MeshStandardMaterial({ map: TEX.stucco, color: hex, roughness: 0.76 }));
const TINTED_SIDING = [0xffffff, 0x85d7ff, 0xffbf80, 0x82ebba, 0xffe46b].map((hex) => new THREE.MeshStandardMaterial({ map: TEX.siding, color: hex, roughness: 0.74 }));
const TINTED_ROOFS  = [0xe63b28, 0x2068dc, 0x16945c, 0x7b42b5, 0xf0681e, 0x1298b5].map((hex) => new THREE.MeshStandardMaterial({ map: TEX.shingles, color: hex, roughness: 0.72 }));
const TINTED_DOORS  = [0xeb3646, 0x109c72, 0x2474e8, 0xf58c0a, 0x873beb].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.52 }));
const FLOWER_MATS   = [0xff4070, 0xffd60a, 0xffffff, 0xb86eff, 0xff7b24, 0x2ce8c2].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.60 }));
const SHIRT_MATS    = [0x3b82f6, 0xff5a1f, 0x10c988, 0xa855f7, 0xff499e, 0xffb800].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.68 }));
const HAIR_MATS     = [0x2b2019, 0x6b4226, 0xd49c48, 0x1b1c20].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.78 }));
const DOG_COAT_MATS = [0xe8a758, 0xd97d3b, 0x635043, 0xf7f2ea, 0xad7b4f].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.80 }));
const CAT_COAT_MATS = [0xf79945, 0x2b2f38, 0xfaf5ed, 0x9ca2ad, 0xe8b27d].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.80 }));
const COLLAR_MATS   = [0xff3647, 0x20bfab, 0x3b82f6, 0xff9f43, 0xe843f5].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.45 }));
const CAR_MATS      = [0x20d6c7, 0xff623b, 0xffb830, 0x3390e6, 0xff3b4e, 0x66d7ff].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.30, metalness: 0.32 }));
const UMBRELLA_MATS = [0xf24646, 0xffcf26, 0x3888ff, 0xff8a24, 0x2ec796, 0xd85ce8].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.68 }));

const GABLE_GEO = (() => {
  const shape = new THREE.Shape();
  shape.moveTo(-0.5, 0); shape.lineTo(0.5, 0); shape.lineTo(0, 1); shape.closePath();
  const g = new THREE.ExtrudeGeometry(shape, { depth: 1, bevelEnabled: false });
  g.translate(0, 0, -0.5);
  g.computeVertexNormals();
  return g;
})();
const BOX_GEO = new THREE.BoxGeometry(1, 1, 1);
const CYL_GEO = new THREE.CylinderGeometry(0.5, 0.5, 1, 12);
const CONE_GEO = new THREE.ConeGeometry(0.5, 1, 4);
const PINE_GEO = new THREE.ConeGeometry(0.5, 1, 7);
const UMBRELLA_GEO = new THREE.ConeGeometry(1, 0.42, 8);
const SPHERE_GEO = new THREE.SphereGeometry(0.5, 10, 8);
const CAT_EAR_GEO = new THREE.ConeGeometry(0.16, 0.36, 4);

// Shared Sculpted Luxury Architecture & Supercar Geometries (global — zero per-house leaks!)
function makeSideExtrude(pts, depth, bevelT, bevelS) {
  const shape = new THREE.Shape();
  shape.moveTo(pts[0][0], pts[0][1]);
  for (let i = 1; i < pts.length; i++) shape.lineTo(pts[i][0], pts[i][1]);
  shape.closePath();
  const g = new THREE.ExtrudeGeometry(shape, {
    depth,
    bevelEnabled: bevelT > 0,
    bevelThickness: bevelT,
    bevelSize: bevelS,
    bevelSegments: 3
  });
  g.translate(0, 0, -depth / 2);
  g.rotateY(-Math.PI / 2); // +X profile -> +Z forward nose, extruded width -> X
  g.computeVertexNormals();
  return g;
}

const LAMBO_BODY_GEO = (() => {
  const s = new THREE.Shape();
  s.moveTo(4.58, 0.46);
  s.lineTo(4.64, 0.62);
  s.lineTo(3.45, 1.00);
  s.lineTo(1.98, 1.26);
  s.lineTo(-1.45, 1.48);
  s.lineTo(-3.65, 1.58);
  s.lineTo(-4.46, 1.42);
  s.lineTo(-4.52, 0.64);
  s.lineTo(-4.16, 0.36);
  s.lineTo(-3.46, 0.36);
  // Sculpted rear wheel-arch cutout (center z=-2.52, y=0.76, r=0.92)
  s.absarc(-2.52, 0.76, 0.92, Math.PI * 1.13, -Math.PI * 0.13, true);
  s.lineTo(1.76, 0.36);
  // Sculpted front wheel-arch cutout (center z=+2.62, y=0.72, r=0.86)
  s.absarc(2.62, 0.72, 0.86, Math.PI * 1.13, -Math.PI * 0.13, true);
  s.lineTo(4.22, 0.36);
  s.closePath();
  const g = new THREE.ExtrudeGeometry(s, {
    depth: 3.52, bevelEnabled: true, bevelThickness: 0.22, bevelSize: 0.14, bevelSegments: 4
  });
  g.translate(0, 0, -1.76);
  g.rotateY(-Math.PI / 2);
  g.computeVertexNormals();
  return g;
})();

const LAMBO_CANOPY_GEO = makeSideExtrude([
  [2.05, 1.18], [0.45, 2.16], [-0.95, 2.20], [-3.40, 1.50], [-3.40, 1.18]
], 2.52, 0.26, 0.14);

const COUPE_BODY_GEO = (() => {
  const s = new THREE.Shape();
  s.moveTo(4.28, 0.48);
  s.lineTo(4.36, 0.76);
  s.lineTo(3.40, 1.14);
  s.lineTo(1.92, 1.34);
  s.lineTo(-1.85, 1.44);
  s.lineTo(-3.95, 1.42);
  s.lineTo(-4.32, 1.14);
  s.lineTo(-4.32, 0.56);
  s.lineTo(-3.95, 0.38);
  s.lineTo(-3.46, 0.38);
  s.absarc(-2.52, 0.76, 0.90, Math.PI * 1.13, -Math.PI * 0.13, true);
  s.lineTo(1.76, 0.38);
  s.absarc(2.62, 0.72, 0.85, Math.PI * 1.13, -Math.PI * 0.13, true);
  s.lineTo(3.98, 0.38);
  s.closePath();
  const g = new THREE.ExtrudeGeometry(s, {
    depth: 3.50, bevelEnabled: true, bevelThickness: 0.22, bevelSize: 0.14, bevelSegments: 4
  });
  g.translate(0, 0, -1.75);
  g.rotateY(-Math.PI / 2);
  g.computeVertexNormals();
  return g;
})();

const COUPE_CANOPY_GEO = makeSideExtrude([
  [1.92, 1.26], [0.46, 2.26], [-1.18, 2.26], [-3.10, 1.40], [-3.10, 1.26]
], 2.56, 0.24, 0.14);

const CONV_BODY_GEO = (() => {
  const s = new THREE.Shape();
  s.moveTo(4.24, 0.46);
  s.lineTo(4.34, 0.74);
  s.lineTo(3.32, 1.12);
  s.lineTo(1.74, 1.28);
  s.lineTo(1.42, 1.12);
  s.lineTo(-1.42, 1.12);
  s.lineTo(-1.74, 1.40);
  s.lineTo(-3.96, 1.40);
  s.lineTo(-4.28, 1.10);
  s.lineTo(-4.28, 0.54);
  s.lineTo(-3.95, 0.38);
  s.lineTo(-3.46, 0.38);
  s.absarc(-2.52, 0.76, 0.90, Math.PI * 1.13, -Math.PI * 0.13, true);
  s.lineTo(1.76, 0.38);
  s.absarc(2.62, 0.72, 0.85, Math.PI * 1.13, -Math.PI * 0.13, true);
  s.lineTo(3.95, 0.38);
  s.closePath();
  const g = new THREE.ExtrudeGeometry(s, {
    depth: 3.50, bevelEnabled: true, bevelThickness: 0.22, bevelSize: 0.14, bevelSegments: 4
  });
  g.translate(0, 0, -1.75);
  g.rotateY(-Math.PI / 2);
  g.computeVertexNormals();
  return g;
})();

const DOME_GEO = new THREE.SphereGeometry(0.5, 22, 12, 0, Math.PI * 2, 0, Math.PI * 0.52);
const FLUTED_COL_GEO = new THREE.CylinderGeometry(0.45, 0.52, 1, 16);
const TORUS_RING_GEO = new THREE.TorusGeometry(0.5, 0.07, 8, 24);
const ARCH_GEO = (() => {
  const s = new THREE.Shape();
  s.absarc(0, 0, 0.5, 0, Math.PI, false);
  s.lineTo(-0.5, 0);
  const g = new THREE.ExtrudeGeometry(s, { depth: 1, bevelEnabled: false });
  g.translate(0, 0, -0.5);
  g.computeVertexNormals();
  return g;
})();
const URN_GEO = (() => {
  const pts = [
    new THREE.Vector2(0.01, 0.0), new THREE.Vector2(0.42, 0.0), new THREE.Vector2(0.40, 0.16),
    new THREE.Vector2(0.20, 0.26), new THREE.Vector2(0.24, 0.42), new THREE.Vector2(0.48, 0.74),
    new THREE.Vector2(0.52, 0.94), new THREE.Vector2(0.44, 1.0), new THREE.Vector2(0.01, 0.96)
  ];
  return new THREE.LatheGeometry(pts, 14);
})();
const FINIAL_GEO = (() => {
  const pts = [
    new THREE.Vector2(0.01, 0.0), new THREE.Vector2(0.42, 0.0), new THREE.Vector2(0.22, 0.18),
    new THREE.Vector2(0.32, 0.32), new THREE.Vector2(0.14, 0.46), new THREE.Vector2(0.08, 0.72),
    new THREE.Vector2(0.01, 1.0)
  ];
  return new THREE.LatheGeometry(pts, 12);
})();

function addBox(parent, x, y, z, sx, sy, sz, mat, castShadow = true, rotY = 0) {
  const m = new THREE.Mesh(BOX_GEO, mat);
  m.scale.set(sx, sy, sz);
  m.position.set(x, y, z);
  if (rotY) m.rotation.y = rotY;
  m.castShadow = castShadow;
  m.receiveShadow = true;
  parent.add(m);
  return m;
}

function addCyl(parent, x, y, z, d, h, mat, castShadow = true) {
  const m = new THREE.Mesh(CYL_GEO, mat);
  m.scale.set(d, h, d);
  m.position.set(x, y, z);
  m.castShadow = castShadow;
  m.receiveShadow = true;
  parent.add(m);
  return m;
}

function addSphere(parent, x, y, z, d, mat, castShadow = true) {
  const m = new THREE.Mesh(SPHERE_GEO, mat);
  m.scale.set(d, d, d);
  m.position.set(x, y, z);
  m.castShadow = castShadow;
  m.receiveShadow = true;
  parent.add(m);
  return m;
}

// Track disposable per-world resources so rebuildWorld() never leaks WebGL memory
let disposables = [];

function fitText(ctx, text, x, y, maxW, maxH, color, weight = 700, family = "Barlow, system-ui, sans-serif") {
  let size = Math.max(12, Math.floor(maxH * 0.8));
  ctx.font = `${weight} ${size}px ${family}`;
  const m = ctx.measureText(text).width;
  if (m > maxW && m > 1) {
    size = Math.max(10, Math.floor(size * (maxW / m)));
    ctx.font = `${weight} ${size}px ${family}`;
  }
  ctx.fillStyle = color;
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText(text, x, y);
}

function makeSignPlane(w, h, cw, ch, drawFn, emissive = false) {
  const cv = document.createElement("canvas");
  cv.width = cw; cv.height = ch;
  drawFn(cv.getContext("2d"), cw, ch);
  const tex = new THREE.CanvasTexture(cv);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = MAX_ANISO;
  const mat = emissive
    ? new THREE.MeshBasicMaterial({ map: tex, transparent: true })
    : new THREE.MeshStandardMaterial({ map: tex, transparent: true, roughness: 0.55, emissive: 0xffffff, emissiveMap: tex, emissiveIntensity: 0.18 });
  const geo = new THREE.PlaneGeometry(w, h);
  disposables.push(tex, mat, geo);
  return new THREE.Mesh(geo, mat);
}

// ---------- Animated Elements ----------
let animatedPets = [];
let animatedTrees = [];
let animatedSmokes = [];
let animatedAvatars = [];
let animatedCars = [];
let fountainDrops = [];
let flagMesh = null;
let beachWaterMesh = null;
let lampPositions = [];

let _glowSprites = [];
function registerGlowSprite(sp) {
  sp.visible = false;
  _glowSprites.push(sp);
  return sp;
}

function addStreetlight(parent, x, y, z, rotY = 0) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  g.rotation.y = rotY;
  addCyl(g, 0, 0.45, 0, 1.35, 0.9, MAT.darkIron);
  addCyl(g, 0, 1.3, 0, 0.85, 0.9, MAT.darkIron);
  addCyl(g, 0, 5.4, 0, 0.42, 7.6, MAT.darkIron);
  addBox(g, 0, 9.2, -0.7, 0.25, 0.25, 1.8, MAT.darkIron);
  addBox(g, 0, 9.45, -1.5, 1.15, 0.22, 1.15, MAT.darkIron);
  addSphere(g, 0, 8.72, -1.5, 1.05, MAT.lampBulb, false);
  addBox(g, 0, 8.15, -1.5, 0.72, 0.16, 0.72, MAT.darkIron);

  const sp = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
  sp.position.set(0, 8.72, -1.5);
  sp.scale.set(7.5, 7.5, 1);
  g.add(sp);

  parent.add(g);
  return { group: g, localBulb: new THREE.Vector3(0, 8.72, -1.5) };
}

function addLushTree(parent, x, y, z, scale = 1, kind = "oak", animate = true) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  if (kind === "palm") {
    for (let i = 0; i < 5; i++) {
      const seg = new THREE.Mesh(CYL_GEO, MAT.woodLight);
      seg.scale.set((1.15 - i * 0.1) * scale, 2.3 * scale, (1.15 - i * 0.1) * scale);
      seg.position.set(i * 0.35 * scale, (1.0 + i * 2.1) * scale, i * 0.2 * scale);
      seg.rotation.z = -0.14;
      seg.castShadow = true;
      g.add(seg);
    }
    const crown = new THREE.Group();
    crown.position.set(1.6 * scale, 11.1 * scale, 0.9 * scale);
    for (let a = 0; a < 7; a++) {
      const ang = (a / 7) * Math.PI * 2;
      const frond = new THREE.Mesh(BOX_GEO, MAT.leafPalm);
      frond.scale.set(5.4 * scale, 0.25 * scale, 1.35 * scale);
      frond.position.set(Math.cos(ang) * 2.5 * scale, -0.35 * scale, Math.sin(ang) * 2.5 * scale);
      frond.rotation.y = -ang;
      frond.rotation.z = -0.28;
      frond.castShadow = true;
      crown.add(frond);
    }
    for (let c = 0; c < 3; c++) {
      addSphere(crown, Math.cos(c * 2.1) * 0.7 * scale, -0.6 * scale, Math.sin(c * 2.1) * 0.7 * scale, 0.75 * scale, MAT.wood, false);
    }
    g.add(crown);
    if (animate) animatedTrees.push({ node: crown, phase: x * 0.17 + z * 0.13, amp: 0.045 });
  } else if (kind === "pine") {
    addCyl(g, 0, 2.2 * scale, 0, 1.1 * scale, 4.4 * scale, MAT.wood, false);
    for (let t = 0; t < 3; t++) {
      const cone = new THREE.Mesh(PINE_GEO, MAT.leafPine);
      const w = (6.8 - t * 1.6) * scale;
      cone.scale.set(w, 5.2 * scale, w);
      cone.position.y = (5.2 + t * 3.1) * scale;
      g.add(cone);
    }
  } else {
    addCyl(g, 0, 2.6 * scale, 0, 1.05 * scale, 5.2 * scale, MAT.wood, animate);
    const crown = new THREE.Group();
    crown.position.set(0, 5.6 * scale, 0);
    addSphere(crown, 0, 1.1 * scale, 0, 5.4 * scale, MAT.leafA, animate);
    addSphere(crown, -1.8 * scale, 0.2 * scale, 1.2 * scale, 3.8 * scale, MAT.leafB, false);
    addSphere(crown,  1.9 * scale, 0.3 * scale, -1.0 * scale, 4.0 * scale, MAT.leafB, false);
    addSphere(crown,  0.3 * scale, 2.5 * scale, 0.4 * scale, 3.5 * scale, MAT.leafB, false);
    g.add(crown);
    if (animate) animatedTrees.push({ node: crown, phase: x * 0.13 + z * 0.19, amp: 0.025 });
  }
  parent.add(g);
}

function addFlowerbed(parent, x, y, z, w, d, seed) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  addBox(g, 0, 0.28, 0, w, 0.56, d, MAT.wood, false);
  addBox(g, 0, 0.52, 0, w - 0.35, 0.2, d - 0.35, MAT.soil, false);
  const count = Math.max(4, Math.floor(w * d * 0.55));
  for (let i = 0; i < count; i++) {
    const fx = (((hashInt(seed + i, 503) % 100) / 100) - 0.5) * (w - 0.8);
    const fz = (((hashInt(seed + i, 509) % 100) / 100) - 0.5) * (d - 0.8);
    addSphere(g, fx, 0.82, fz, 0.65, MAT.leafB, false);
    addSphere(g, fx, 1.12, fz, 0.42, hashPick(seed + i, 521, FLOWER_MATS), false);
  }
  parent.add(g);
}

// Animated Cats & Dogs using shared cached materials
function createPet(isDog, seed, homeX, homeY, homeZ, radius) {
  const root = new THREE.Group();
  root.position.set(homeX, homeY, homeZ);

  const coatMat = hashPick(seed, 601, isDog ? DOG_COAT_MATS : CAT_COAT_MATS);
  const noseMat = isDog ? MAT.dogNose : MAT.catNose;
  const collarMat = hashPick(seed, 613, COLLAR_MATS);
  const s = isDog ? 1.05 : 0.78;

  addBox(root, 0, 0.95 * s, 0, 0.78 * s, 0.68 * s, 1.55 * s, coatMat);
  addBox(root, 0, 0.72 * s, 0, 0.62 * s, 0.28 * s, 1.25 * s, MAT.petBelly, false);
  addBox(root, 0, 1.06 * s, 0.68 * s, 0.68 * s, 0.18 * s, 0.24 * s, collarMat, false);

  const head = new THREE.Group();
  head.position.set(0, 1.38 * s, 0.85 * s);
  addBox(head, 0, 0, 0, 0.72 * s, 0.64 * s, 0.68 * s, coatMat);
  addBox(head, 0, -0.1 * s, 0.42 * s, (isDog ? 0.42 : 0.3) * s, 0.28 * s, (isDog ? 0.36 : 0.18) * s, MAT.petBelly, false);
  addBox(head, 0, -0.02 * s, (isDog ? 0.62 : 0.52) * s, 0.14 * s, 0.1 * s, 0.08 * s, noseMat, false);
  addBox(head, -0.18 * s, 0.08 * s, 0.35 * s, 0.1 * s, 0.1 * s, 0.06 * s, MAT.petEye, false);
  addBox(head,  0.18 * s, 0.08 * s, 0.35 * s, 0.1 * s, 0.1 * s, 0.06 * s, MAT.petEye, false);

  if (isDog) {
    addBox(head, -0.4 * s, -0.02 * s, -0.04 * s, 0.16 * s, 0.46 * s, 0.28 * s, coatMat);
    addBox(head,  0.4 * s, -0.02 * s, -0.04 * s, 0.16 * s, 0.46 * s, 0.28 * s, coatMat);
  } else {
    const eL = new THREE.Mesh(CAT_EAR_GEO, coatMat); eL.scale.setScalar(s); eL.position.set(-0.22 * s, 0.46 * s, 0); head.add(eL);
    const eR = new THREE.Mesh(CAT_EAR_GEO, coatMat); eR.scale.setScalar(s); eR.position.set( 0.22 * s, 0.46 * s, 0); head.add(eR);
  }
  root.add(head);

  const legs = [];
  for (const [lx, lz] of [[-0.25, 0.52], [0.25, 0.52], [-0.25, -0.52], [0.25, -0.52]]) {
    const leg = new THREE.Group();
    leg.position.set(lx * s, 0.62 * s, lz * s);
    addBox(leg, 0, -0.31 * s, 0, 0.22 * s, 0.62 * s, 0.22 * s, coatMat);
    root.add(leg);
    legs.push(leg);
  }

  const tail = new THREE.Group();
  tail.position.set(0, 1.15 * s, -0.76 * s);
  const tMesh = addBox(tail, 0, (isDog ? 0.26 : 0.48) * s, -0.18 * s, 0.16 * s, (isDog ? 0.56 : 0.92) * s, 0.16 * s, coatMat);
  tMesh.rotation.x = isDog ? -0.45 : -0.25;
  root.add(tail);

  animatedPets.push({
    root, head, legs, tail, isDog, homeX, homeZ, radius,
    targetX: homeX, targetZ: homeZ,
    wait: (hashInt(seed, 631) % 30) * 0.1,
    speed: isDog ? 4.4 : 3.2,
    phase: (hashInt(seed, 641) % 100) * 0.06
  });
  return root;
}

// Cozy Animated Cars cruising smoothly around the city avenues
function addCruisingCars(worldGroup, loopHalf) {
  const numCars = IS_MOBILE ? 3 : 5;
  for (let i = 0; i < numCars; i++) {
    const car = new THREE.Group();
    const bodyMat = CAR_MATS[i % CAR_MATS.length];
    addBox(car, 0, 1.25, 0, 3.8, 1.4, 7.4, bodyMat);
    addBox(car, 0, 2.45, -0.3, 3.3, 1.25, 3.9, bodyMat);
    addBox(car, 0, 2.45, 1.68, 2.9, 0.95, 0.14, MAT.carGlass, false);
    addBox(car, 0, 2.45, -2.28, 2.9, 0.95, 0.14, MAT.carGlass, false);
    addBox(car, -1.68, 2.45, -0.3, 0.14, 0.95, 3.3, MAT.carGlass, false);
    addBox(car,  1.68, 2.45, -0.3, 0.14, 0.95, 3.3, MAT.carGlass, false);
    // Wheels
    for (const [wx, wz] of [[-1.95, 2.1], [1.95, 2.1], [-1.95, -2.1], [1.95, -2.1]]) {
      const wheel = new THREE.Mesh(CYL_GEO, MAT.tire);
      wheel.scale.set(1.25, 0.55, 1.25);
      wheel.rotation.z = Math.PI / 2;
      wheel.position.set(wx, 0.65, wz);
      car.add(wheel);
    }
    // Headlights (+Z front) & Taillights (-Z back)
    addBox(car, -1.25, 1.25, 3.74, 0.72, 0.44, 0.1, MAT.headlight, false);
    addBox(car,  1.25, 1.25, 3.74, 0.72, 0.44, 0.1, MAT.headlight, false);
    addBox(car, -1.25, 1.25, -3.74, 0.72, 0.4, 0.1, MAT.taillight, false);
    addBox(car,  1.25, 1.25, -3.74, 0.72, 0.4, 0.1, MAT.taillight, false);

    worldGroup.add(car);
    animatedCars.push({
      mesh: car,
      loopR: loopHalf,
      progress: i / numCars,
      speed: 0.015 + (i % 3) * 0.003
    });
  }
}

// Scenic Valley Hills & Perimeter Pine Forest (eliminates empty flat horizon!)
function addValleyScenery(worldGroup, citySpan) {
  const rInner = citySpan / 2 + OUTER_MARGIN + 30;
  // Rolling hillside mounds all around the perimeter
  for (let i = 0; i < 28; i++) {
    const ang = (i / 28) * Math.PI * 2;
    const dist = rInner + 90 + (hashInt(i, 809) % 160);
    const rad = 95 + (hashInt(i, 811) % 110);
    const h = 36 + (hashInt(i, 821) % 58);
    const mound = new THREE.Mesh(SPHERE_GEO, i % 2 === 0 ? MAT.hillMid : MAT.hillFar);
    mound.scale.set(rad * 2.1, h * 2.0, rad * 1.8);
    mound.position.set(Math.cos(ang) * dist, -h * 0.25, Math.sin(ang) * dist);
    worldGroup.add(mound);
  }
  // Forest tree ring outside the city (leaving gaps for Beach +Z, Hill +X, Park -Z)
  const treeCount = IS_MOBILE ? 36 : 64;
  for (let i = 0; i < treeCount; i++) {
    const ang = (i / treeCount) * Math.PI * 2;
    const cos = Math.cos(ang), sin = Math.sin(ang);
    // Keep district entrances open
    if (Math.abs(cos) < 0.28 || (cos > 0.78 && Math.abs(sin) < 0.28)) continue;
    const dist = citySpan / 2 + 52 + (hashInt(i, 827) % 105);
    addLushTree(worldGroup, cos * dist, 0, sin * dist, 1.35 + (hashInt(i, 829) % 6) * 0.15, i % 3 === 0 ? "oak" : "pine", false);
  }
}

// Architectural Window, Door & Chimney helpers
function addFramedWindow(parent, x, y, z, w, h, rotY = 0, shutterMat = null, flowerBox = false, seed = 1) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  g.rotation.y = rotY;
  addBox(g, 0, 0, 0.06, w, h, 0.12, MAT.window, false);
  addBox(g, 0,  h / 2 + 0.14, 0.12, w + 0.48, 0.28, 0.24, MAT.trim, false);
  addBox(g, 0, -h / 2 - 0.16, 0.22, w + 0.65, 0.32, 0.45, MAT.trim, false);
  addBox(g, -w / 2 - 0.12, 0, 0.1, 0.24, h, 0.2, MAT.trim, false);
  addBox(g,  w / 2 + 0.12, 0, 0.1, 0.24, h, 0.2, MAT.trim, false);
  if (shutterMat) {
    addBox(g, -w / 2 - 0.58, 0, 0.12, 0.72, h + 0.15, 0.14, shutterMat, false);
    addBox(g,  w / 2 + 0.58, 0, 0.12, 0.72, h + 0.15, 0.14, shutterMat, false);
  }
  if (flowerBox) {
    addBox(g, 0, -h / 2 - 0.52, 0.46, w + 0.2, 0.52, 0.65, MAT.wood, false);
    for (let i = -1; i <= 1; i++) {
      addSphere(g, i * (w * 0.28), -h / 2 - 0.14, 0.48, 0.52, MAT.leafB, false);
      addSphere(g, i * (w * 0.28), -h / 2 + 0.06, 0.48, 0.34, hashPick(seed + i * 7, 701, FLOWER_MATS), false);
    }
  }
  parent.add(g);
}

function addFrontDoor(parent, x, y, z, w, h, doorMat) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  g.rotation.y = Math.PI; // face outward toward the street (-Z)
  addBox(g, 0, h / 2, 0.1, w + 0.65, h + 0.45, 0.28, MAT.trim, false);
  addBox(g, 0, h / 2, 0.18, w, h, 0.22, doorMat, false);
  addBox(g, 0, h + 0.65, 0.14, w, 0.85, 0.16, MAT.window, false);
  addBox(g, 0, h + 1.15, 0.18, w + 0.65, 0.22, 0.28, MAT.trim, false);
  addSphere(g, w * 0.34, h * 0.46, 0.36, 0.26, MAT.brass, false);
  // Welcome mat & glowing porch lantern
  addBox(g, 0, 0.04, 1.25, w * 0.95, 0.08, 1.5, MAT.matBrown, false);
  addBox(g, -w * 0.72, h * 0.75, 0.35, 0.35, 0.65, 0.35, MAT.darkIron, false);
  addSphere(g, -w * 0.72, h * 0.75, 0.42, 0.32, MAT.lampBulb, false);
  const sconceGlow = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
  sconceGlow.position.set(-w * 0.72, h * 0.75, 0.55);
  sconceGlow.scale.set(2.4, 2.4, 1);
  g.add(sconceGlow);
  parent.add(g);
}

function addChimneyWithSmoke(parent, x, y, z, h, seed) {
  addBox(parent, x, y + h / 2, z, 2.2, h, 2.2, MAT.brick);
  addBox(parent, x, y + h + 0.2, z, 2.7, 0.42, 2.7, MAT.stone);
  const topY = y + h + 0.6;
  for (let i = 0; i < 3; i++) {
    const puff = new THREE.Mesh(SPHERE_GEO, MAT.smoke);
    puff.position.set(x, topY + i * 2.2, z);
    parent.add(puff);
    animatedSmokes.push({ mesh: puff, baseX: x, baseY: topY, baseZ: z, offset: i / 3 + (seed % 7) * 0.1 });
  }
}

// ---------- Luxury Architectural & Exotic Vehicle Helpers (shared global geos/mats!) ----------
function addFlutedColumn(parent, x, y, z, diam, height, colMat = MAT.marble, accentMat = MAT.gold) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  addBox(g, 0, 0.22, 0, diam * 1.48, 0.44, diam * 1.48, colMat);
  const bRing = new THREE.Mesh(TORUS_RING_GEO, accentMat);
  bRing.rotation.x = Math.PI / 2;
  bRing.scale.set(diam * 1.12, diam * 1.12, diam * 0.85);
  bRing.position.y = 0.48;
  g.add(bRing);

  const shaftH = Math.max(0.8, height - 1.04);
  const shaft = new THREE.Mesh(FLUTED_COL_GEO, colMat);
  shaft.scale.set(diam, shaftH, diam);
  shaft.position.y = 0.48 + shaftH / 2;
  shaft.castShadow = true;
  shaft.receiveShadow = true;
  g.add(shaft);

  const tRing = new THREE.Mesh(TORUS_RING_GEO, accentMat);
  tRing.rotation.x = Math.PI / 2;
  tRing.scale.set(diam * 1.06, diam * 1.06, diam * 0.85);
  tRing.position.y = height - 0.56;
  g.add(tRing);

  addBox(g, 0, height - 0.34, 0, diam * 1.44, 0.32, diam * 1.44, accentMat);
  addBox(g, 0, height - 0.10, 0, diam * 1.62, 0.20, diam * 1.62, colMat);
  parent.add(g);
}

function addArchedPalaceWindow(parent, x, y, z, w, h, rotY = 0) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  g.rotation.y = rotY;
  // Marble arched outer surround slightly proud of wall
  const archFrame = new THREE.Mesh(ARCH_GEO, MAT.marble);
  archFrame.scale.set(w + 0.48, (w + 0.48) * 0.5, 0.14);
  archFrame.position.set(0, h / 2, 0.07);
  g.add(archFrame);
  // Glass pane + semicircular arch crown
  addBox(g, 0, 0, 0.14, w, h, 0.08, MAT.palaceWindow, false);
  const archGlass = new THREE.Mesh(ARCH_GEO, MAT.palaceWindow);
  archGlass.scale.set(w, w * 0.5, 0.08);
  archGlass.position.set(0, h / 2, 0.14);
  g.add(archGlass);
  // Marble side pilasters, sill, and gold keystone & sill highlight
  addBox(g, -w / 2 - 0.16, 0, 0.14, 0.30, h + 0.12, 0.24, MAT.marble, false);
  addBox(g,  w / 2 + 0.16, 0, 0.14, 0.30, h + 0.12, 0.24, MAT.marble, false);
  addBox(g, 0, -h / 2 - 0.18, 0.20, w + 0.72, 0.32, 0.40, MAT.marble, false);
  addBox(g, 0, -h / 2 - 0.03, 0.24, w + 0.56, 0.10, 0.28, MAT.gold, false);
  addBox(g, 0,  h / 2 + w * 0.5 + 0.14, 0.18, 0.46, 0.52, 0.26, MAT.goldPolished, false);
  parent.add(g);
}

function addGrandPalaceDoor(parent, x, y, z, w, h) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  g.rotation.y = Math.PI; // face outward toward -Z street
  // Sculpted marble & gold portal surround
  addBox(g, 0, h / 2, 0.12, w + 1.1, h + 0.4, 0.36, MAT.marble, false);
  addBox(g, 0, h / 2, 0.16, w + 0.52, h + 0.14, 0.32, MAT.gold, false);
  // Double mahogany leaves inlaid with brushed gold panels & handles
  const leafW = w * 0.5 - 0.08;
  for (const side of [-1, 1]) {
    const lx = side * (w * 0.25 + 0.02);
    addBox(g, lx, h / 2, 0.24, leafW, h, 0.22, MAT.palaceDoor, false);
    addBox(g, lx, h * 0.68, 0.36, leafW * 0.68, h * 0.36, 0.06, MAT.gold, false);
    addBox(g, lx, h * 0.68, 0.38, leafW * 0.54, h * 0.28, 0.06, MAT.palaceDoor, false);
    addBox(g, lx, h * 0.26, 0.36, leafW * 0.68, h * 0.30, 0.06, MAT.gold, false);
    addBox(g, lx, h * 0.26, 0.38, leafW * 0.54, h * 0.22, 0.06, MAT.palaceDoor, false);
    addBox(g, side * 0.26, h * 0.46, 0.42, 0.12, 1.35, 0.14, MAT.goldPolished, false);
  }
  addBox(g, 0, h / 2, 0.34, 0.12, h, 0.14, MAT.gold, false);
  // Arched glowing golden fanlight transom
  const transFrame = new THREE.Mesh(ARCH_GEO, MAT.gold);
  transFrame.scale.set(w + 0.72, (w + 0.72) * 0.44, 0.28);
  transFrame.position.set(0, h + 0.12, 0.18);
  g.add(transFrame);
  const transGlass = new THREE.Mesh(ARCH_GEO, MAT.palaceWindow);
  transGlass.scale.set(w + 0.08, (w + 0.08) * 0.40, 0.14);
  transGlass.position.set(0, h + 0.12, 0.28);
  g.add(transGlass);
  // Twin glowing golden wall sconces
  for (const sx of [-w * 0.68, w * 0.68]) {
    addBox(g, sx, h * 0.72, 0.36, 0.34, 0.85, 0.34, MAT.gold, false);
    addSphere(g, sx, h * 0.72, 0.44, 0.42, MAT.uplightGlow, false);
    const sp = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
    sp.position.set(sx, h * 0.72, 0.65);
    sp.scale.set(3.2, 3.2, 1);
    g.add(sp);
  }
  parent.add(g);
}

function addBalustrade(parent, x, y, z, length, height = 1.45, rotY = 0, railMat = MAT.gold, postMat = MAT.marble) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  g.rotation.y = rotY;
  addBox(g, 0, 0.12, 0, length, 0.24, 0.34, postMat, false);
  addBox(g, 0, height, 0, length + 0.16, 0.18, 0.36, railMat, false);
  const count = Math.max(2, Math.floor(length / 1.15));
  for (let i = 0; i <= count; i++) {
    const bx = -length / 2 + (i / count) * length;
    const isEnd = i === 0 || i === count;
    addBox(g, bx, height * 0.5, 0, isEnd ? 0.34 : 0.16, height - 0.18, isEnd ? 0.34 : 0.16, postMat, false);
    if (isEnd) addSphere(g, bx, height + 0.22, 0, 0.32, railMat, false);
  }
  parent.add(g);
}

function addTopiaryUrn(parent, x, y, z, scale = 1, kind = "tier") {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  addBox(g, 0, 0.25 * scale, 0, 1.35 * scale, 0.5 * scale, 1.35 * scale, MAT.marble, false);
  const urn = new THREE.Mesh(URN_GEO, MAT.marble);
  urn.scale.setScalar(1.35 * scale);
  urn.position.y = 0.5 * scale;
  g.add(urn);
  const rim = new THREE.Mesh(TORUS_RING_GEO, MAT.gold);
  rim.rotation.x = Math.PI / 2;
  rim.scale.setScalar(1.35 * scale);
  rim.position.y = 1.82 * scale;
  g.add(rim);
  if (kind === "cone") {
    const c = new THREE.Mesh(PINE_GEO, MAT.hedge);
    c.scale.set(1.65 * scale, 3.2 * scale, 1.65 * scale);
    c.position.y = 3.35 * scale;
    g.add(c);
  } else {
    addCyl(g, 0, 2.55 * scale, 0, 0.24 * scale, 1.6 * scale, MAT.wood, false);
    addSphere(g, 0, 2.65 * scale, 0, 1.65 * scale, MAT.hedge, false);
    addSphere(g, 0, 3.95 * scale, 0, 1.12 * scale, MAT.hedge, false);
  }
  parent.add(g);
}

function addUplight(parent, x, y, z, spriteScale = 3.2) {
  addCyl(parent, x, y + 0.12, z, 0.42, 0.24, MAT.darkBronze, false);
  addSphere(parent, x, y + 0.26, z, 0.34, MAT.uplightGlow, false);
  const sp = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
  sp.position.set(x, y + 0.9, z);
  sp.scale.set(spriteScale, spriteScale, 1);
  parent.add(sp);
}

function addResortLounger(parent, x, y, z, rotY = 0, frameMat = MAT.gold) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  g.rotation.y = rotY;
  addBox(g, 0, 0.36, 0, 1.72, 0.14, 3.85, frameMat, false);
  for (const [lx, lz] of [[-0.72, -1.6], [0.72, -1.6], [-0.72, 1.6], [0.72, 1.6]]) {
    addBox(g, lx, 0.18, lz, 0.12, 0.36, 0.12, frameMat, false);
  }
  addBox(g, 0, 0.50, 0.48, 1.56, 0.18, 2.55, MAT.loungerFabric, false);
  const back = addBox(g, 0, 0.88, -1.22, 1.56, 0.18, 1.38, MAT.loungerFabric, false);
  back.rotation.x = 0.54;
  addBox(g, 0, 1.18, -1.56, 1.25, 0.22, 0.36, MAT.loungerFabric, false);
  parent.add(g);
}

function addLuxurySign(parent, x, y, z, displayName, variant = "gold") {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  const isChrome = variant === "chrome";
  const isVilla = variant === "villa";
  const postMat = isChrome ? MAT.chrome : isVilla ? MAT.limestone : MAT.marble;
  const frameMat = isChrome ? MAT.chrome : isVilla ? MAT.gold : MAT.goldPolished;
  const boardMat = isChrome ? MAT.darkBronze : isVilla ? MAT.palaceDoor : MAT.signPlaqueDark;

  addBox(g, -3.05, 1.55, 0, 0.46, 3.1, 0.46, postMat);
  addBox(g,  3.05, 1.55, 0, 0.46, 3.1, 0.46, postMat);
  addBox(g, -3.05, 3.18, 0, 0.62, 0.18, 0.62, frameMat, false);
  addBox(g,  3.05, 3.18, 0, 0.62, 0.18, 0.62, frameMat, false);
  addBox(g, 0, 2.25, 0, 6.4, 2.05, 0.34, frameMat);
  addBox(g, 0, 2.25, 0, 6.06, 1.70, 0.42, boardMat, false);
  if (isChrome) {
    addBox(g, 0, 3.32, 0, 6.44, 0.10, 0.40, MAT.cyanAccent, false);
  }
  const signFace = makeSignPlane(5.9, 1.62, 768, 192, (ctx, w, h) => {
    fitText(ctx, "@" + displayName, w / 2, h / 2, w * 0.92, h * 0.74, isChrome ? "#e8fbff" : "#fff7dc", 700);
  });
  signFace.position.set(0, 2.25, -0.24);
  signFace.rotation.y = Math.PI;
  g.add(signFace);
  parent.add(g);
}

// Ultra-Shiny Sculpted Metallic Exotic Cars ("supercar" Lamborghini wedge, "coupe", "convertible")
function addLuxuryCar(parent, x, y, z, rotY, paintMat, variant = "supercar") {
  const car = new THREE.Group();
  car.position.set(x, y, z);
  car.rotation.y = rotY;

  const isSuper = variant === "supercar";
  const isConv = variant === "convertible";

  // 4 Wide Dark Metallic Alloy Wheels with Spokes & Bright Yellow/Gold Brake Calipers
  // Tucked cleanly inside the sculpted curved wheel-arch cutouts!
  const wheelSpecs = [
    { wx: -1.78, wz:  2.62, rad: 0.72, w: 0.58, front: true },
    { wx:  1.78, wz:  2.62, rad: 0.72, w: 0.58, front: true },
    { wx: -1.80, wz: -2.52, rad: 0.78, w: 0.66, front: false },
    { wx:  1.80, wz: -2.52, rad: 0.78, w: 0.66, front: false }
  ];
  for (const wh of wheelSpecs) {
    const side = Math.sign(wh.wx);
    const wg = new THREE.Group();
    wg.position.set(wh.wx, wh.rad, wh.wz);

    // Dark recessed wheel-well backing liner
    const liner = new THREE.Mesh(CYL_GEO, MAT.carbonFiber);
    liner.rotation.z = Math.PI / 2;
    liner.scale.set(wh.rad * 2.04, 0.16, wh.rad * 2.04);
    liner.position.x = -side * (wh.w * 0.48);
    wg.add(liner);

    // Wide rubber tire
    const tire = new THREE.Mesh(CYL_GEO, MAT.tire);
    tire.rotation.z = Math.PI / 2;
    tire.scale.set(wh.rad * 2.0, wh.w, wh.rad * 2.0);
    tire.castShadow = true;
    wg.add(tire);

    // Deep dark gunmetal alloy rim barrel
    const rim = new THREE.Mesh(CYL_GEO, MAT.alloyRim);
    rim.rotation.z = Math.PI / 2;
    rim.scale.set(wh.rad * 1.46, wh.w + 0.04, wh.rad * 1.46);
    wg.add(rim);

    // Metallic brake rotor + bright yellow/gold brake caliper
    const rotor = new THREE.Mesh(CYL_GEO, MAT.chrome);
    rotor.rotation.z = Math.PI / 2;
    rotor.scale.set(wh.rad * 1.06, wh.w * 0.54, wh.rad * 1.06);
    rotor.position.x = side * (wh.w * 0.16);
    wg.add(rotor);

    addBox(wg, side * (wh.w * 0.34), wh.rad * 0.22, wh.front ? -wh.rad * 0.34 : wh.rad * 0.34,
      0.16, wh.rad * 0.58, wh.rad * 0.36, MAT.brakeCaliper, false);

    // 5 Metallic Alloy Rim Spokes + Gold Center Cap
    for (let s = 0; s < 5; s++) {
      const ang = (s / 5) * Math.PI * 2;
      const sp = new THREE.Mesh(BOX_GEO, MAT.alloyRim);
      sp.scale.set(0.08, wh.rad * 1.34, 0.11);
      sp.position.set(side * (wh.w * 0.49), 0, 0);
      sp.rotation.x = ang;
      wg.add(sp);
    }
    const cap = new THREE.Mesh(CYL_GEO, MAT.goldPolished);
    cap.rotation.z = Math.PI / 2;
    cap.scale.set(wh.rad * 0.34, 0.12, wh.rad * 0.34);
    cap.position.x = side * (wh.w * 0.50);
    wg.add(cap);

    car.add(wg);
  }

  // Seamless Sculpted Aerodynamic Fuselage with Built-in Wheel Arch Cutouts
  const bodyGeo = isSuper ? LAMBO_BODY_GEO : isConv ? CONV_BODY_GEO : COUPE_BODY_GEO;
  const body = new THREE.Mesh(bodyGeo, paintMat);
  body.castShadow = true;
  body.receiveShadow = true;
  car.add(body);

  // Dark inner chassis floor under wheel wells + Carbon-Fiber Aero Skirts, Side Air Intakes & Mirrors
  addBox(car, 0, 0.66, 0, 2.90, 0.58, 7.6, MAT.carbonFiber, false);
  for (const side of [-1, 1]) {
    // Low carbon-fiber aerodynamic side rocker skirt between wheels
    addBox(car, side * 1.98, 0.34, 0.08, 0.22, 0.14, 3.15, MAT.carbonFiber, false);

    // Dramatic Lamborghini angled carbon-fiber side air intake ahead of rear wheel
    const scoop = addBox(car, side * 1.97, 0.96, -0.96, 0.16, 0.58, 1.24, MAT.carbonFiber, false);
    scoop.rotation.y = side * 0.08;
    addBox(car, side * 2.05, 0.96, -0.92, 0.06, 0.10, 1.06, isSuper ? paintMat : MAT.chrome, false);

    // Aerodynamic side wing mirror on slim carbon stalk
    addBox(car, side * 1.96, 1.38, 1.18, 0.42, 0.08, 0.14, MAT.carbonFiber, false);
    addBox(car, side * 2.18, 1.44, 1.12, 0.36, 0.18, 0.32, paintMat, false);
  }

  // Cockpit / Canopy
  if (isConv) {
    // Open-top luxury roadster cockpit: dark floor, twin cream leather seats, chrome roll hoops, raked windshield
    addBox(car, 0, 0.84, -0.15, 2.38, 0.22, 2.65, MAT.carbonFiber, false);
    for (const sx of [-0.64, 0.64]) {
      addBox(car, sx, 1.02, -0.05, 0.88, 0.24, 1.12, MAT.leatherCream, false);
      const seatBack = addBox(car, sx, 1.48, -0.62, 0.84, 0.96, 0.22, MAT.leatherCream, false);
      seatBack.rotation.x = -0.24;
      addBox(car, sx, 1.98, -0.74, 0.48, 0.28, 0.20, MAT.leatherCream, false);
      const hoop = new THREE.Mesh(TORUS_RING_GEO, MAT.chrome);
      hoop.scale.set(0.68, 0.72, 0.68);
      hoop.position.set(sx, 1.84, -1.04);
      car.add(hoop);
    }
    // Steering wheel + dashboard
    addBox(car, 0, 1.32, 1.10, 2.38, 0.34, 0.62, MAT.carbonFiber, false);
    const wheelRing = new THREE.Mesh(TORUS_RING_GEO, MAT.darkBronze);
    wheelRing.scale.set(0.56, 0.56, 0.56);
    wheelRing.position.set(-0.64, 1.56, 0.76);
    wheelRing.rotation.x = 0.35;
    car.add(wheelRing);
    // Raked chrome-framed smoked windshield
    const ws = addBox(car, 0, 1.66, 1.34, 2.46, 0.98, 0.08, MAT.carCockpit, false);
    ws.rotation.x = -0.82;
    const wsTop = addBox(car, 0, 2.00, 1.00, 2.54, 0.09, 0.11, MAT.chrome, false);
    wsTop.rotation.x = -0.82;
    for (const sx of [-1.24, 1.24]) {
      const pil = addBox(car, sx, 1.66, 1.34, 0.09, 1.00, 0.11, MAT.chrome, false);
      pil.rotation.x = -0.82;
    }
  } else {
    // Low raked smoked-glass canopy
    const canopy = new THREE.Mesh(isSuper ? LAMBO_CANOPY_GEO : COUPE_CANOPY_GEO, MAT.carCockpit);
    canopy.castShadow = true;
    car.add(canopy);
    // Painted metallic roof cap & mid-engine louvers on supercar
    addBox(car, 0, isSuper ? 2.26 : 2.32, isSuper ? -0.35 : -0.38, 1.92, 0.12, 1.48, paintMat, false);
    if (isSuper) {
      for (let i = 0; i < 4; i++) {
        const lv = addBox(car, 0, 1.90 - i * 0.11, -1.72 - i * 0.44, 1.72, 0.08, 0.28, MAT.carbonFiber, false);
        lv.rotation.x = 0.28;
      }
    }
  }

  // Sharp Front Carbon-Fiber Splitter & Angled Front Intake Dams
  const noseZ = isSuper ? 4.54 : 4.28;
  addBox(car, 0, 0.32, noseZ, 3.86, 0.12, 0.72, MAT.carbonFiber, false);
  addBox(car, 0, 0.58, noseZ - 0.06, 3.44, 0.34, 0.26, MAT.carbonFiber, false);
  // Sculpted hood crease lines
  addBox(car, -0.84, 1.12, 2.90, 0.10, 0.08, 2.25, paintMat, false);
  addBox(car,  0.84, 1.12, 2.90, 0.10, 0.08, 2.25, paintMat, false);

  // Sleek Flush Aerodynamic Headlights hugging the leading wedge nose (zero chunky hood boxes!)
  for (const side of [-1, 1]) {
    const hl = new THREE.Group();
    hl.position.set(side * 1.32, isSuper ? 0.905 : 1.03, isSuper ? 4.24 : 4.00);
    hl.rotation.x = isSuper ? 0.31 : 0.37;
    hl.rotation.y = -side * 0.28; // fierce swept-back aerodynamic slant
    // Slim flush smoked-glass headlamp lens
    addBox(hl, 0, 0, 0, 0.88, 0.045, 0.34, MAT.carCockpit, false);
    if (isSuper) {
      // Razor-thin Lamborghini swept DRL blade + crisp outer Y-fork signature
      addBox(hl, -side * 0.06, 0.028, 0.04, 0.62, 0.032, 0.048, MAT.ledHeadlight, false);
      const yTop = addBox(hl, side * 0.24, 0.028, -0.04, 0.26, 0.032, 0.042, MAT.ledHeadlight, false);
      yTop.rotation.y = side * 0.58;
      const yBot = addBox(hl, side * 0.26, 0.028,  0.09, 0.24, 0.032, 0.042, MAT.ledHeadlight, false);
      yBot.rotation.y = -side * 0.42;
    } else {
      addBox(hl, 0, 0.028, 0.04, 0.74, 0.034, 0.055, MAT.ledHeadlight, false);
      addBox(hl, side * 0.26, 0.028, -0.05, 0.20, 0.032, 0.045, MAT.ledHeadlight, false);
    }
    const glowSp = new THREE.Sprite(MAT.lampGlowSprite);
    glowSp.position.set(0, 0.14, 0.28);
    glowSp.scale.set(2.3, 2.3, 1);
    hl.add(glowSp);
    car.add(hl);
  }

  // Rear Fascia, Glowing Crimson Rear LED Lightbar, Diffuser & Chrome Exhausts
  const tailZ = isSuper ? -4.56 : -4.34;
  addBox(car, 0, 0.94, tailZ, 3.62, 0.62, 0.16, MAT.carbonFiber, false);
  addBox(car, 0, 1.24, tailZ - 0.06, 3.48, 0.12, 0.10, MAT.ledTailbar, false);
  for (const side of [-1, 1]) {
    const chv = addBox(car, side * 1.48, 1.16, tailZ - 0.07, 0.46, 0.09, 0.10, MAT.ledTailbar, false);
    chv.rotation.z = side * 0.42;
  }
  // Aggressive carbon rear diffuser with 4 vertical aero fins
  addBox(car, 0, 0.44, tailZ + 0.04, 3.52, 0.26, 0.54, MAT.carbonFiber, false);
  for (const fx of [-1.24, -0.50, 0.50, 1.24]) {
    addBox(car, fx, 0.44, tailZ - 0.12, 0.08, 0.34, 0.46, MAT.carbonFiber, false);
  }
  // Quad gleaming chrome exhaust tips
  for (const ex of [-0.42, -0.14, 0.14, 0.42]) {
    const pipe = new THREE.Mesh(CYL_GEO, MAT.chrome);
    pipe.rotation.x = Math.PI / 2;
    pipe.scale.set(0.22, 0.34, 0.22);
    pipe.position.set(ex, 0.64, tailZ - 0.10);
    car.add(pipe);
  }

  // Rear Wing Spoiler (Pedestal aero wing on supercar, sleek ducktail lip on coupe/convertible)
  if (isSuper) {
    for (const sx of [-0.94, 0.94]) {
      const strut = addBox(car, sx, 1.72, -3.96, 0.11, 0.72, 0.44, MAT.carbonFiber, false);
      strut.rotation.x = -0.34;
    }
    addBox(car, 0, 2.04, -4.16, 4.18, 0.10, 0.68, MAT.carbonFiber, true);
    addBox(car, 0, 2.09, -4.34, 4.12, 0.05, 0.14, paintMat, false);
    for (const sx of [-2.08, 2.08]) {
      const ep = addBox(car, sx, 2.02, -4.16, 0.08, 0.42, 0.78, MAT.carbonFiber, false);
      ep.rotation.x = -0.14;
    }
  } else {
    addBox(car, 0, 1.46, tailZ + 0.16, 3.26, 0.12, 0.34, MAT.carbonFiber, false);
  }

  parent.add(car);
  return car;
}

// ---------- Bespoke Signature Estate (Grand White-Marble & Brushed-Gold Palace + Supercar) ----------
function buildSignaturePalace(house, row) {
  const lightAnchors = [];

  // 1. Polished White-Marble & Gold Perimeter Estate Wall + Wide Open Golden Entrance Gates
  const wallH = 1.05;
  addBox(house, -19.2, wallH / 2, 0, 0.65, wallH, 38.4, MAT.marble, false);
  addBox(house,  19.2, wallH / 2, 0, 0.65, wallH, 38.4, MAT.marble, false);
  addBox(house, 0, wallH / 2, 19.2, 38.4, wallH, 0.65, MAT.marble, false);
  addBox(house, -15.4, wallH / 2, -19.2, 7.6, wallH, 0.65, MAT.marble, false);
  addBox(house,  15.4, wallH / 2, -19.2, 7.6, wallH, 0.65, MAT.marble, false);
  // Gold coping & side estate railings (keep front wing low & clean so pool, supercar & sign shine unobstructed!)
  addBox(house, -19.2, wallH + 0.08, 0, 0.78, 0.14, 38.6, MAT.gold, false);
  addBox(house,  19.2, wallH + 0.08, 0, 0.78, 0.14, 38.6, MAT.gold, false);
  addBox(house, 0, wallH + 0.08, 19.2, 38.6, 0.14, 0.78, MAT.gold, false);
  addBox(house, -15.4, wallH + 0.08, -19.2, 7.8, 0.14, 0.78, MAT.gold, false);
  addBox(house,  15.4, wallH + 0.08, -19.2, 7.8, 0.14, 0.78, MAT.gold, false);
  // Grand Marble Gate Piers flanking a wide 23-unit grand arrival opening with Glowing Golden Pillar Orbs
  for (const [px, pz, tall] of [[-11.6, -19.1, true], [11.6, -19.1, true], [-19.1, -19.1, false], [19.1, -19.1, false]]) {
    const ph = tall ? 4.4 : 3.2;
    addBox(house, px, ph / 2, pz, 1.55, ph, 1.55, MAT.marble);
    addBox(house, px, 0.32, pz, 1.82, 0.64, 1.82, MAT.marbleCream, false);
    addBox(house, px, ph + 0.14, pz, 1.85, 0.26, 1.85, MAT.gold);
    addCyl(house, px, ph + 0.40, pz, 0.54, 0.32, MAT.goldPolished, false);
    addSphere(house, px, ph + 0.92, pz, 0.92, MAT.uplightGlow, false);
    const orbSp = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
    orbSp.position.set(px, ph + 0.92, pz);
    orbSp.scale.set(5.2, 5.2, 1);
    house.add(orbSp);
    if (tall) lightAnchors.push(new THREE.Vector3(px, ph + 1.2, pz));
  }
  // Open Swung-Inward Golden Estate Gate Leaves (cleanly clear of pool deck, loungers & supercar!)
  for (const side of [-1, 1]) {
    const gate = new THREE.Group();
    gate.position.set(side * 10.8, 0.15, -18.9);
    gate.rotation.y = side * 1.38; // swung wide open almost straight inward, ending at z = -15.56
    const gw = 3.4;
    const gx = -side * (gw / 2);
    addBox(gate, gx, 0.35, 0, gw, 0.22, 0.18, MAT.gold, false);
    addBox(gate, gx, 3.45, 0, gw, 0.22, 0.18, MAT.gold, false);
    addBox(gate, gx, 1.90, 0, gw, 0.14, 0.16, MAT.gold, false);
    for (let i = 0; i <= 5; i++) {
      const bx = -side * (0.25 + (i / 5) * (gw - 0.5));
      addBox(gate, bx, 1.92, 0, 0.11, 3.25, 0.11, MAT.goldPolished, false);
      addSphere(gate, bx, 3.68, 0, 0.22, MAT.goldPolished, false);
    }
    const med = new THREE.Mesh(TORUS_RING_GEO, MAT.goldPolished);
    med.scale.set(0.95, 0.95, 0.6);
    med.position.set(gx, 1.9, 0);
    gate.add(med);
    house.add(gate);
  }

  // 2. Polished Inlaid Marble Driveway & Arrival Motor Court
  addBox(house, 2.4, 0.05, -12.4, 24.8, 0.10, 13.8, MAT.marbleDrive, false);
  // Gold inlay borders framing the arrival court
  addBox(house, 2.4, 0.11, -18.6, 23.6, 0.03, 0.22, MAT.gold, false);
  addBox(house, 14.5, 0.11, -12.4, 0.22, 0.03, 12.6, MAT.gold, false);
  // Circular marble-and-gold arrival medallion centered before the grand stairs
  addCyl(house, -0.5, 0.09, -13.8, 6.2, 0.06, MAT.marble, false);
  const courtRing = new THREE.Mesh(TORUS_RING_GEO, MAT.gold);
  courtRing.rotation.x = Math.PI / 2;
  courtRing.scale.set(6.0, 6.0, 1.2);
  courtRing.position.set(-0.5, 0.12, -13.8);
  house.add(courtRing);

  // 3. Sleek Metallic Lamborghini-Style Supercar showcased prominently in full unobstructed view!
  addLuxuryCar(house, 6.4, 0.10, -13.6, Math.PI + 0.56, MAT.lamboSignature, "supercar");

  // 4. Glowing Turquoise Infinity Pool & Resort Loungers (front-left garden terrace, well clear of gate!)
  addBox(house, -12.8, 0.22, -9.7, 10.2, 0.44, 10.2, MAT.marble, false);
  addBox(house, -12.8, 0.46, -11.4, 9.0, 0.12, 6.0, MAT.poolWall, false);
  // Infinity pool basin with glowing turquoise water & shimmering front waterfall edge
  addBox(house, -12.8, 0.48, -11.4, 8.2, 0.22, 5.2, MAT.poolWater, false);
  addBox(house, -12.8, 0.30, -14.08, 8.2, 0.48, 0.16, MAT.poolWater, false);
  // Underwater luminous edge strips along pool interior
  addBox(house, -12.8, 0.56, -8.82, 8.0, 0.08, 0.10, MAT.cyanAccent, false);
  addBox(house, -16.85, 0.56, -11.4, 0.10, 0.08, 5.1, MAT.cyanAccent, false);
  // Twin Resort Sun Loungers + Gold-Trimmed Side Table on the sunlit rear pool terrace facing the pool!
  addResortLounger(house, -15.2, 0.44, -6.4, Math.PI, MAT.gold);
  addResortLounger(house, -10.4, 0.44, -6.4, Math.PI, MAT.gold);
  addCyl(house, -12.8, 0.80, -6.4, 0.90, 0.72, MAT.marble, false);
  addCyl(house, -12.8, 1.18, -6.4, 0.98, 0.08, MAT.goldPolished, false);

  // 5. Elevated Marble Grand Palace Podium & Sweeping Double Entry Staircase
  addBox(house, 0, 0.90, 5.2, 31.6, 1.80, 17.6, MAT.marble);
  addBox(house, 0, 1.82, 5.2, 32.0, 0.18, 18.0, MAT.gold, false);
  // Solid marble portico foundation under the colossal columns
  addBox(house, 0, 0.90, -4.6, 14.6, 1.80, 4.4, MAT.marble);
  addBox(house, 0, 1.82, -4.6, 14.9, 0.16, 4.7, MAT.gold, false);
  // Sweeping monumental central staircase meeting the portico podium cleanly at z = -6.8
  for (let s = 0; s < 6; s++) {
    const sh = 0.30;
    const sw = 10.6 - s * 0.55;
    addBox(house, 0, 0.15 + s * sh, -9.9 + s * 0.60, sw, sh, 0.78, MAT.marble);
    addBox(house, 0, 0.29 + s * sh, -10.26 + s * 0.60, sw + 0.06, 0.05, 0.08, MAT.gold, false);
  }
  // Flanking sweeping stair cheeks + golden stair newel lamps
  for (const side of [-1, 1]) {
    addBox(house, side * 5.4, 0.95, -8.4, 0.68, 1.9, 3.6, MAT.marble);
    addBox(house, side * 5.4, 1.96, -8.4, 0.80, 0.16, 3.8, MAT.gold, false);
    addBox(house, side * 5.7, 1.35, -10.3, 1.02, 2.7, 1.02, MAT.marble);
    addBox(house, side * 5.7, 2.76, -10.3, 1.16, 0.16, 1.16, MAT.gold, false);
    addSphere(house, side * 5.7, 3.30, -10.3, 0.78, MAT.uplightGlow, false);
    const sp = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
    sp.position.set(side * 5.7, 3.30, -10.3);
    sp.scale.set(4.0, 4.0, 1);
    house.add(sp);
  }

  // 6. Two-Story Shiny White-Marble & Brushed-Gold Grand Palace Body
  // First Floor: Central Grand Pavilion + Symmetrical Left & Right Wings
  addBox(house, 0, 5.3, 4.8, 15.2, 7.0, 15.4, MAT.marble);
  addBox(house, -11.4, 5.2, 5.8, 8.2, 6.8, 13.0, MAT.marble);
  addBox(house,  11.4, 5.2, 5.8, 8.2, 6.8, 13.0, MAT.marble);
  // Corner marble pilasters & brushed-gold mid-frieze belt molding
  for (const qx of [-15.4, -7.4, 7.4, 15.4]) {
    addBox(house, qx, 5.3, -0.7, 0.72, 7.0, 0.72, MAT.marbleCream);
    addBox(house, qx, 11.9, 0.0, 0.68, 5.8, 0.68, MAT.marbleCream);
  }
  addBox(house, 0, 8.85, 5.0, 31.8, 0.42, 16.4, MAT.marble);
  addBox(house, 0, 9.10, 5.0, 32.1, 0.16, 16.7, MAT.gold, false);

  // Second Floor (stepped gently inward to create a grand wrap-around balcony)
  addBox(house, 0, 11.9, 5.2, 14.4, 5.8, 14.2, MAT.marble);
  addBox(house, -10.8, 11.8, 6.2, 7.8, 5.6, 11.6, MAT.marble);
  addBox(house,  10.8, 11.8, 6.2, 7.8, 5.6, 11.6, MAT.marble);

  // Upper Wrap-Around Balustrade Balcony (front left, front right, center loggia & sides!)
  addBox(house, 0, 9.00, -3.0, 13.8, 0.34, 2.4, MAT.marble);
  addBalustrade(house, -11.2, 9.18, -0.65, 8.0, 1.45, 0, MAT.gold, MAT.marble);
  addBalustrade(house,  11.2, 9.18, -0.65, 8.0, 1.45, 0, MAT.gold, MAT.marble);
  addBalustrade(house, 0, 9.18, -4.05, 11.2, 1.45, 0, MAT.gold, MAT.marble);
  addBalustrade(house, -15.4, 9.18, 5.6, 12.4, 1.45, Math.PI / 2, MAT.gold, MAT.marble);
  addBalustrade(house,  15.4, 9.18, 5.6, 12.4, 1.45, Math.PI / 2, MAT.gold, MAT.marble);

  // Grand Classical Entablature Cornice & Rooftop Parapet Balustrade
  addBox(house, 0, 14.95, 5.4, 30.8, 0.62, 15.2, MAT.marble);
  addBox(house, 0, 15.32, 5.4, 31.3, 0.22, 15.6, MAT.goldPolished, false);
  addBalustrade(house, -10.8, 15.44, -0.1, 7.6, 1.20, 0, MAT.gold, MAT.marble);
  addBalustrade(house,  10.8, 15.44, -0.1, 7.6, 1.20, 0, MAT.gold, MAT.marble);

  // 7. Grand Two-Story Classical Pediment Portico with 4 Fluted Marble Columns
  for (const cx of [-5.8, -2.2, 2.2, 5.8]) {
    addFlutedColumn(house, cx, 1.88, -5.8, 1.12, 12.84, MAT.marble, MAT.gold);
    addUplight(house, cx, 1.90, -6.52, 3.6);
  }
  lightAnchors.push(new THREE.Vector3(0, 10.5, -5.8));

  // Portico Entablature & Triangular Classical Pediment with Gold Raking Cornices
  addBox(house, 0, 15.15, -4.6, 14.6, 0.92, 4.6, MAT.marble);
  addBox(house, 0, 14.72, -4.6, 14.8, 0.18, 4.8, MAT.gold, false);
  addBox(house, 0, 15.64, -4.6, 15.0, 0.20, 5.0, MAT.goldPolished, false);
  const ped = new THREE.Mesh(GABLE_GEO, MAT.marble);
  ped.scale.set(14.8, 3.3, 4.6);
  ped.position.set(0, 15.72, -4.6);
  ped.castShadow = true;
  house.add(ped);
  // Gleaming brushed-gold raking pediment slopes + central golden sunburst crest
  const slopeLen = Math.hypot(7.6, 3.35);
  const slopeAng = Math.atan2(3.35, 7.6);
  for (const side of [-1, 1]) {
    const rake = addBox(house, side * 3.8, 17.42, -4.6, slopeLen, 0.28, 5.0, MAT.goldPolished, false);
    rake.rotation.z = -side * slopeAng;
  }
  const crest = new THREE.Mesh(TORUS_RING_GEO, MAT.goldPolished);
  crest.scale.set(1.65, 1.65, 0.8);
  crest.position.set(0, 17.05, -6.96);
  house.add(crest);
  addSphere(house, 0, 17.05, -6.96, 0.65, MAT.goldPolished, false);

  // 8. Grand Double Gold-Inlaid Doors & Arched Panoramic Mullioned Windows
  addGrandPalaceDoor(house, 0, 1.82, -2.92, 4.4, 5.8);
  // Ground floor arched windows (wings + portico flanks + sides)
  addArchedPalaceWindow(house, -11.4, 4.9, -0.72, 3.4, 4.2, Math.PI);
  addArchedPalaceWindow(house,  11.4, 4.9, -0.72, 3.4, 4.2, Math.PI);
  addArchedPalaceWindow(house, -5.0,  4.9, -2.92, 2.3, 3.9, Math.PI);
  addArchedPalaceWindow(house,  5.0,  4.9, -2.92, 2.3, 3.9, Math.PI);
  addArchedPalaceWindow(house, -15.52, 4.9, 5.8, 3.4, 4.0, -Math.PI / 2);
  addArchedPalaceWindow(house,  15.52, 4.9, 5.8, 3.4, 4.0,  Math.PI / 2);
  // Upper floor panoramic arched windows with warm chandelier glow at night
  addArchedPalaceWindow(house, 0, 11.7, -1.92, 3.6, 3.8, Math.PI);
  addArchedPalaceWindow(house, -4.8, 11.7, -1.92, 2.2, 3.5, Math.PI);
  addArchedPalaceWindow(house,  4.8, 11.7, -1.92, 2.2, 3.5, Math.PI);
  addArchedPalaceWindow(house, -10.8, 11.6, 0.38, 3.2, 3.6, Math.PI);
  addArchedPalaceWindow(house,  10.8, 11.6, 0.38, 3.2, 3.6, Math.PI);
  addArchedPalaceWindow(house, -14.72, 11.6, 6.2, 3.0, 3.5, -Math.PI / 2);
  addArchedPalaceWindow(house,  14.72, 11.6, 6.2, 3.0, 3.5,  Math.PI / 2);

  // 9. Ornate Elevated Domed Cupola with Gleaming Brushed-Gold Dome & Gold Spire Finial
  const domeZ = 3.2;
  addCyl(house, 0, 17.5, domeZ, 9.6, 4.4, MAT.marble);
  const drumRingB = new THREE.Mesh(TORUS_RING_GEO, MAT.gold);
  drumRingB.rotation.x = Math.PI / 2;
  drumRingB.scale.set(9.8, 9.8, 1.8);
  drumRingB.position.set(0, 15.6, domeZ);
  house.add(drumRingB);
  const drumRingT = new THREE.Mesh(TORUS_RING_GEO, MAT.goldPolished);
  drumRingT.rotation.x = Math.PI / 2;
  drumRingT.scale.set(9.9, 9.9, 1.9);
  drumRingT.position.set(0, 19.72, domeZ);
  house.add(drumRingT);
  // Ring of 8 slender golden colonnettes & clerestory glowing panes around the drum
  for (let i = 0; i < 8; i++) {
    const ang = (i / 8) * Math.PI * 2;
    const rx = Math.cos(ang) * 4.95;
    const rz = domeZ + Math.sin(ang) * 4.95;
    addCyl(house, rx, 17.7, rz, 0.38, 3.8, MAT.gold, false);
    const wAng = ang + Math.PI / 8;
    addBox(house, Math.cos(wAng) * 4.84, 17.8, domeZ + Math.sin(wAng) * 4.84, 1.25, 2.35, 0.14, MAT.palaceWindow, false, -wAng + Math.PI / 2);
  }
  // Gleaming Brushed-Gold Palace Dome rising proudly above the pediment
  const dome = new THREE.Mesh(DOME_GEO, MAT.gold);
  dome.scale.set(9.6, 8.6, 9.6);
  dome.position.set(0, 19.72, domeZ);
  dome.castShadow = true;
  house.add(dome);
  // Miniature Golden Lantern Cupola + Sculpted Gold Spire Finial
  addCyl(house, 0, 24.45, domeZ, 1.75, 1.35, MAT.marble, false);
  addCyl(house, 0, 24.45, domeZ, 1.88, 0.78, MAT.uplightGlow, false);
  const capDome = new THREE.Mesh(DOME_GEO, MAT.goldPolished);
  capDome.scale.set(2.0, 1.5, 2.0);
  capDome.position.set(0, 25.05, domeZ);
  house.add(capDome);
  const finial = new THREE.Mesh(FINIAL_GEO, MAT.goldPolished);
  finial.scale.set(0.88, 1.85, 0.88);
  finial.position.set(0, 25.60, domeZ);
  house.add(finial);

  // 10. Manicured Sculpted Hedges, Topiaries, Palms & Unobstructed Luxury @name Plaque
  addBox(house, -17.6, 0.85, -3.5, 1.5, 1.7, 9.6, MAT.hedge, false);
  addBox(house,  17.6, 0.85, -3.5, 1.5, 1.7, 9.6, MAT.hedge, false);
  addBox(house, -11.4, 0.65, -2.4, 6.2, 1.3, 1.4, MAT.hedge, false);
  addBox(house,  11.4, 0.65, -2.4, 6.2, 1.3, 1.4, MAT.hedge, false);
  addTopiaryUrn(house, -7.8, 0, -4.5, 1.0, "tier");
  addTopiaryUrn(house,  7.8, 0, -4.5, 1.0, "tier");
  addTopiaryUrn(house, 15.8, 0, -16.8, 1.05, "cone");
  addTopiaryUrn(house, -17.6, 0, -16.8, 1.05, "cone");
  addUplight(house, -11.4, 0.1, -1.6, 3.0);
  addUplight(house,  11.4, 0.1, -1.6, 3.0);
  addLushTree(house, -16.4, 0, 15.2, 0.95, "palm");
  addLushTree(house,  16.4, 0, 15.2, 0.95, "palm");

  // Mounted cleanly above the low front-right terrace wall with zero fence or pier overlap!
  addLuxurySign(house, -15.4, 0.8, -19.35, row.display_name, "gold");

  return {
    lightAnchors,
    avatarPos: [14.2, 0.10, -14.8],
    petLocal: [-4.4, -14.4],
    petRadius: 2.6,
    hitHeight: 28
  };
}

// ---------- Style 7: Luxury Villa (Architectural Limestone & Cedar + Plunge Pool + Rooftop Pergola + GT Coupe) ----------
function buildLuxuryVilla(house, row) {
  const plot = row.plot_number;
  const lightAnchors = [];

  // Low modern limestone & warm cedar architectural perimeter wall with wide open driveway
  addBox(house, -19.2, 0.70, 0, 0.55, 1.4, 38.4, MAT.limestone, false);
  addBox(house,  19.2, 0.70, 0, 0.55, 1.4, 38.4, MAT.limestone, false);
  addBox(house, 0, 0.70, 19.2, 38.4, 1.4, 0.55, MAT.limestone, false);
  addBox(house, -14.6, 0.70, -19.2, 9.2, 1.4, 0.55, MAT.limestone, false);
  addBox(house,  15.6, 0.70, -19.2, 7.2, 1.4, 0.55, MAT.limestone, false);
  addBox(house, -14.6, 1.48, -19.2, 9.2, 0.18, 0.62, MAT.cedar, false);
  addBox(house,  15.6, 1.48, -19.2, 7.2, 0.18, 0.62, MAT.cedar, false);
  // Warm architectural entrance pillars flanking wide open motor court
  for (const px of [-9.8, 11.8]) {
    addBox(house, px, 1.55, -19.1, 1.15, 3.1, 1.15, MAT.limestone);
    addBox(house, px, 3.16, -19.1, 1.25, 0.16, 1.25, MAT.darkBronze, false);
    addBox(house, px, 2.20, -19.72, 0.26, 1.05, 0.14, MAT.uplightGlow, false);
    const sp = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
    sp.position.set(px, 2.20, -19.95);
    sp.scale.set(3.6, 3.6, 1);
    house.add(sp);
    lightAnchors.push(new THREE.Vector3(px, 3.1, -19.1));
  }

  // Architectural stone-slab driveway + glowing bollard path
  addBox(house, 4.5, 0.05, -11.8, 19.6, 0.10, 14.4, MAT.marbleDrive, false);
  for (const bz of [-16.6, -12.6, -8.6]) {
    addBox(house, -4.6, 0.65, bz, 0.34, 1.3, 0.34, MAT.darkBronze, false);
    addBox(house, -4.6, 1.12, bz, 0.38, 0.24, 0.38, MAT.uplightGlow, false);
  }

  // Glossy Metallic Sports Coupe showcased cleanly in the open driveway
  const carPaint = hashPick(plot, 91, LUXURY_CAR_MATS);
  addLuxuryCar(house, 6.4, 0.10, -12.4, Math.PI + 0.56, carPaint, "coupe");

  // Sunken Turquoise Plunge Pool + Resort Lounger (front-left terrace)
  addBox(house, -12.2, 0.20, -10.8, 10.6, 0.40, 10.0, MAT.limestone, false);
  addBox(house, -12.2, 0.42, -9.8, 8.8, 0.18, 6.8, MAT.poolWall, false);
  addBox(house, -12.2, 0.46, -9.8, 8.0, 0.20, 6.0, MAT.poolWater, false);
  addBox(house, -12.2, 0.54, -6.82, 7.8, 0.08, 0.08, MAT.cyanAccent, false);
  addResortLounger(house, -12.2, 0.40, -14.6, Math.PI / 2, MAT.darkBronze);

  // Main Two-Story Limestone & Warm Cedar Designer Villa
  addBox(house, 0, 0.55, 5.4, 28.4, 1.1, 15.6, MAT.limestone);
  // Ground floor: limestone living salon + warm cedar right pavilion
  addBox(house, -3.0, 4.6, 5.4, 20.4, 7.2, 13.4, MAT.limestone);
  addBox(house, 10.4, 4.8, 6.0, 7.4, 7.6, 12.0, MAT.cedar);
  // Panoramic floor-to-ceiling living room curtain glass + dark bronze surround
  addBox(house, -5.2, 4.6, -1.36, 11.4, 5.6, 0.14, MAT.modernGlass, false);
  addBox(house, -5.2, 7.46, -1.42, 11.8, 0.26, 0.34, MAT.darkBronze, false);
  addBox(house, -5.2, 1.74, -1.42, 11.8, 0.26, 0.34, MAT.darkBronze, false);
  // Architectural cedar pivot entry door
  addBox(house, 3.2, 4.1, -1.36, 3.6, 6.0, 0.32, MAT.darkBronze, false);
  addBox(house, 3.2, 4.1, -1.44, 3.0, 5.6, 0.22, MAT.cedar, false);
  addBox(house, 4.3, 4.0, -1.58, 0.12, 2.2, 0.14, MAT.goldPolished, false);
  addUplight(house, 5.8, 1.1, -1.6, 3.2);
  addUplight(house, -11.6, 1.1, -1.6, 3.2);
  lightAnchors.push(new THREE.Vector3(1.0, 6.2, -2.5));

  // Dramatic Cantilevered Second Story + Cedar Soffit + Glass Balcony Rail
  addBox(house, 0.6, 8.55, 4.4, 27.6, 0.68, 15.2, MAT.cedar);
  addBox(house, 1.8, 11.8, 5.6, 22.8, 6.0, 12.6, MAT.marble);
  addBox(house, 1.8, 15.05, 5.2, 24.4, 0.56, 14.0, MAT.limestone);
  addBox(house, 1.8, 11.8, -0.76, 17.6, 4.4, 0.14, MAT.modernGlass, false);
  addBox(house, -13.25, 4.6, 5.4, 0.14, 5.2, 8.4, MAT.modernGlass, false);
  addBox(house, 13.26, 11.8, 5.6, 0.14, 4.2, 7.8, MAT.modernGlass, false);
  // Glass front terrace railing
  addBox(house, -5.6, 9.85, -3.05, 14.8, 1.85, 0.14, MAT.glassRail, false);
  addBox(house, -5.6, 10.82, -3.05, 14.9, 0.12, 0.22, MAT.darkBronze, false);

  // Rooftop Pergola Lounge Terrace (y = 15.33 to 19.2)
  addBox(house, -1.5, 15.38, 4.8, 14.8, 0.16, 10.4, MAT.cedar, false);
  addBox(house, -1.5, 16.25, -0.25, 14.8, 1.55, 0.12, MAT.glassRail, false);
  addBox(house, -1.5, 17.05, -0.25, 14.9, 0.12, 0.20, MAT.darkBronze, false);
  // Dark bronze pergola columns + slatted warm cedar roof rafters
  for (const [px, pz] of [[-8.2, 0.6], [5.2, 0.6], [-8.2, 9.2], [5.2, 9.2]]) {
    addBox(house, px, 17.35, pz, 0.42, 3.9, 0.42, MAT.darkBronze);
  }
  addBox(house, -1.5, 19.35, 0.6, 14.2, 0.32, 0.38, MAT.darkBronze);
  addBox(house, -1.5, 19.35, 9.2, 14.2, 0.32, 0.38, MAT.darkBronze);
  for (let rx = -7.8; rx <= 4.8; rx += 1.4) {
    addBox(house, rx, 19.62, 4.9, 0.28, 0.26, 9.6, MAT.cedar, false);
  }
  // Rooftop L-lounge sofa + warm glowing pendant orbs
  addBox(house, -3.5, 15.85, 6.6, 6.4, 0.85, 2.0, MAT.loungerFabric, false);
  addBox(house, -6.2, 15.85, 4.4, 2.0, 0.85, 4.4, MAT.loungerFabric, false);
  addBox(house, -2.5, 15.72, 3.6, 2.8, 0.52, 1.8, MAT.marble, false);
  for (const lx of [-4.5, -1.5, 1.5]) {
    addSphere(house, lx, 18.95, 4.9, 0.46, MAT.uplightGlow, false);
  }

  // Manicured Hedges, Palms & Villa Sign
  addBox(house, -17.6, 0.72, -3.2, 1.4, 1.44, 8.8, MAT.hedge, false);
  addBox(house,  17.6, 0.72, -3.2, 1.4, 1.44, 8.8, MAT.hedge, false);
  addFlowerbed(house, 15.4, 0, -16.6, 4.8, 2.0, plot * 19);
  addLushTree(house, -16.2, 0, 14.5, 1.0, "palm");
  addLushTree(house,  16.2, 0, 14.5, 0.9, "oak");
  addLuxurySign(house, -14.8, 0.5, -19.35, row.display_name, "villa");

  return {
    lightAnchors,
    avatarPos: [13.8, 0.10, -14.8],
    petLocal: [-3.2, -13.5],
    petRadius: 3.2,
    hitHeight: 22
  };
}

// ---------- Style 8: Glass Penthouse (Cantilevered Glass & Chrome + Cyan Trim + Reflection Pool + Convertible) ----------
function buildGlassPenthouse(house, row) {
  const plot = row.plot_number;
  const lightAnchors = [];

  // Sleek Dark-Bronze & Mirror-Chrome Architectural Perimeter + Wide Open Showcase Front
  addBox(house, -19.2, 0.65, 0, 0.46, 1.3, 38.4, MAT.darkBronze, false);
  addBox(house,  19.2, 0.65, 0, 0.46, 1.3, 38.4, MAT.darkBronze, false);
  addBox(house, 0, 0.65, 19.2, 38.4, 1.3, 0.46, MAT.darkBronze, false);
  addBox(house, -14.8, 0.65, -19.2, 8.8, 1.3, 0.46, MAT.darkBronze, false);
  addBox(house,  15.6, 0.65, -19.2, 7.2, 1.3, 0.46, MAT.darkBronze, false);
  addBox(house, -14.8, 1.36, -19.2, 8.8, 0.12, 0.52, MAT.chrome, false);
  addBox(house,  15.6, 1.36, -19.2, 7.2, 0.12, 0.52, MAT.chrome, false);
  for (const px of [-10.2, 11.8]) {
    addBox(house, px, 1.65, -19.1, 0.96, 3.3, 0.96, MAT.darkBronze);
    addBox(house, px, 3.36, -19.1, 1.08, 0.14, 1.08, MAT.chrome, false);
    addBox(house, px, 1.75, -19.64, 0.16, 2.7, 0.12, MAT.cyanAccent, false);
    const sp = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
    sp.position.set(px, 3.3, -19.1);
    sp.scale.set(3.4, 3.4, 1);
    house.add(sp);
    lightAnchors.push(new THREE.Vector3(px, 3.3, -19.1));
  }

  // Polished Slate & Chrome Driveway
  addBox(house, 4.6, 0.05, -11.8, 19.6, 0.10, 14.4, MAT.marbleDrive, false);
  addBox(house, 4.6, 0.11, -18.5, 18.8, 0.03, 0.16, MAT.chrome, false);

  // Sleek Glossy Metallic Open-Top Convertible Showcased Out Front
  const carPaint = hashPick(plot, 97, LUXURY_CAR_MATS);
  addLuxuryCar(house, 6.2, 0.10, -12.6, Math.PI + 0.58, carPaint, "convertible");

  // Architectural Mirror Reflection Pool with Floating White-Marble Stepping Stones
  addBox(house, -11.6, 0.18, -10.8, 11.4, 0.36, 10.2, MAT.darkBronze, false);
  addBox(house, -11.6, 0.38, -10.8, 10.6, 0.18, 9.4, MAT.poolWater, false);
  // Glowing cyan perimeter LED waterline
  addBox(house, -11.6, 0.46, -15.46, 10.5, 0.08, 0.08, MAT.cyanAccent, false);
  addBox(house, -11.6, 0.46, -6.14,  10.5, 0.08, 0.08, MAT.cyanAccent, false);
  // Floating architectural stepping slabs across the reflection pool & steps onto podium
  for (let i = 0; i < 4; i++) {
    addBox(house, -8.2 + i * 1.4, 0.46, -14.2 + i * 2.5, 2.6, 0.12, 1.4, MAT.marble, false);
  }
  addBox(house, 0, 0.25, -4.2, 4.4, 0.50, 1.4, MAT.darkBronze, false);
  addBox(house, 0, 0.55, -3.1, 4.4, 0.55, 1.4, MAT.darkBronze, false);

  // Multi-Level Glass & Chrome Penthouse Villa
  // Raised Dark-Chrome Podium
  addBox(house, 0, 0.60, 5.4, 28.4, 1.2, 15.8, MAT.darkBronze);
  addBox(house, 0, 1.24, 5.4, 28.8, 0.12, 16.2, MAT.chrome, false);

  // Level 1: Shimmering Panoramic Glass Salon framed in Mirror Chrome + Glowing Cyan Accent
  addBox(house, 0, 4.85, 5.4, 22.8, 7.1, 13.4, MAT.modernGlass);
  addBox(house, 0, 8.65, 5.0, 26.8, 0.56, 15.2, MAT.chrome);
  addBox(house, 0, 8.68, -2.68, 27.0, 0.22, 0.18, MAT.cyanAccent, false);
  // Structural Chrome Perimeter Columns around Level 1
  for (const cx of [-11.6, -3.8, 3.8, 11.6]) {
    addBox(house, cx, 4.85, -1.42, 0.46, 7.2, 0.46, MAT.chrome);
    addBox(house, cx, 4.85, 12.2,  0.46, 7.2, 0.46, MAT.chrome);
  }
  // Pivot Glass & Chrome Entry Portal
  addBox(house, 0, 4.35, -1.48, 3.8, 6.2, 0.24, MAT.chrome, false);
  addBox(house, 0, 4.35, -1.54, 3.3, 5.8, 0.16, MAT.carCockpit, false);
  addBox(house, 1.2, 4.2, -1.66, 0.12, 2.4, 0.14, MAT.chrome, false);
  addUplight(house, -3.8, 1.26, -1.9, 3.0);
  addUplight(house,  3.8, 1.26, -1.9, 3.0);
  lightAnchors.push(new THREE.Vector3(0, 7.5, -2.6));

  // Level 2: Dramatic Cantilevered Upper Glass Box + Sky Deck + Glowing Cyan Fascia Strip
  addBox(house, -3.2, 12.0, 4.4, 19.2, 6.1, 12.4, MAT.modernGlass);
  addBox(house, -3.2, 15.30, 4.0, 21.2, 0.52, 14.0, MAT.chrome);
  addBox(house, -3.2, 15.32, -3.08, 21.4, 0.22, 0.18, MAT.cyanAccent, false);
  for (const cx of [-12.9, -3.2, 6.5]) {
    addBox(house, cx, 12.0, -1.86, 0.42, 6.2, 0.42, MAT.chrome);
  }
  // Sculptural Angled Chrome V-Strut supporting the cantilevered corner
  const strut = addBox(house, -11.4, 5.0, -2.0, 0.38, 7.8, 0.38, MAT.chrome);
  strut.rotation.z = 0.22;
  // Open Sky-Deck on the right wing (x = +6.5..+13.2, y = 8.93)
  addBox(house, 9.8, 9.85, -2.4, 6.8, 1.8, 0.14, MAT.glassRail, false);
  addBox(house, 9.8, 10.80, -2.4, 6.9, 0.12, 0.20, MAT.chrome, false);
  addResortLounger(house, 9.8, 8.94, 4.2, Math.PI, MAT.chrome);

  // Level 3: Shimmering Glass Crown / Sky Atrium with Glowing Cyan Perimeter Halo
  addBox(house, 1.8, 17.85, 6.0, 11.4, 4.6, 8.8, MAT.modernGlass);
  addBox(house, 1.8, 20.38, 5.8, 13.4, 0.42, 10.4, MAT.chrome);
  addBox(house, 1.8, 20.40, 0.52, 13.6, 0.22, 0.18, MAT.cyanAccent, false);
  addBox(house, 1.8, 20.40, 11.08, 13.6, 0.22, 0.18, MAT.cyanAccent, false);
  addBox(house, -4.98, 20.40, 5.8, 0.18, 0.22, 10.6, MAT.cyanAccent, false);
  addBox(house,  8.58, 20.40, 5.8, 0.18, 0.22, 10.6, MAT.cyanAccent, false);
  // Warm interior ceiling glow strip visible from outside
  addBox(house, 1.8, 19.95, 1.5, 9.6, 0.14, 0.24, MAT.uplightGlow, false);

  // Sculpted Modern Boxwood Cubes, Palms & Chrome Sign
  for (const hz of [-15.8, -10.8, -5.8]) {
    addBox(house, 17.6, 0.80, hz, 1.6, 1.6, 1.6, MAT.hedge, false);
  }
  addBox(house, -17.6, 0.80, -3.0, 1.5, 1.6, 7.2, MAT.hedge, false);
  addLushTree(house, -16.2, 0, 14.8, 1.0, "palm");
  addLushTree(house,  16.2, 0, 14.8, 1.0, "palm");
  addLuxurySign(house, -14.8, 0.4, -19.35, row.display_name, "chrome");

  return {
    lightAnchors,
    avatarPos: [13.8, 0.10, -14.8],
    petLocal: [-3.4, -14.2],
    petRadius: 2.8,
    hitHeight: 24
  };
}

// ---------- Style 9: Royal Palace (Marble & Gold Estate + Domed Roof + Courtyard Fountain + Luxury Supercar) ----------
function buildRoyalPalace(house, row) {
  const plot = row.plot_number;
  const lightAnchors = [];

  // Cream-Marble & Gold Ornamental Perimeter Wall with Wide Open Royal Arrival Court
  addBox(house, -19.2, 0.70, 0, 0.56, 1.4, 38.4, MAT.marbleCream, false);
  addBox(house,  19.2, 0.70, 0, 0.56, 1.4, 38.4, MAT.marbleCream, false);
  addBox(house, 0, 0.70, 19.2, 38.4, 1.4, 0.56, MAT.marbleCream, false);
  addBox(house, -15.0, 0.70, -19.2, 8.4, 1.4, 0.56, MAT.marbleCream, false);
  addBox(house,  15.6, 0.70, -19.2, 7.2, 1.4, 0.56, MAT.marbleCream, false);
  addBox(house, -15.0, 1.48, -19.2, 8.5, 0.16, 0.66, MAT.gold, false);
  addBox(house,  15.6, 1.48, -19.2, 7.3, 0.16, 0.66, MAT.gold, false);
  for (const px of [-10.6, 11.8]) {
    addBox(house, px, 1.95, -19.1, 1.38, 3.9, 1.38, MAT.marbleCream);
    addBox(house, px, 3.98, -19.1, 1.62, 0.24, 1.62, MAT.gold);
    addSphere(house, px, 4.56, -19.1, 0.84, MAT.uplightGlow, false);
    const sp = registerGlowSprite(new THREE.Sprite(MAT.lampGlowSprite));
    sp.position.set(px, 4.56, -19.1);
    sp.scale.set(4.6, 4.6, 1);
    house.add(sp);
    lightAnchors.push(new THREE.Vector3(px, 4.6, -19.1));
  }

  // Polished Marble Driveway + Courtyard Paving
  addBox(house, 2.4, 0.05, -12.2, 24.4, 0.10, 14.0, MAT.marbleDrive, false);

  // Metallic Luxury Sports Car Showcased Cleanly in the Driveway
  const carPaint = hashPick(plot, 103, LUXURY_CAR_MATS);
  addLuxuryCar(house, 6.6, 0.10, -12.8, Math.PI + 0.56, carPaint, "supercar");

  // Ornate Courtyard Marble & Gold Tiered Water Feature (front-left courtyard)
  const fx = -11.4, fz = -11.0;
  addCyl(house, fx, 0.48, fz, 7.8, 0.96, MAT.marble);
  const fRim = new THREE.Mesh(TORUS_RING_GEO, MAT.gold);
  fRim.rotation.x = Math.PI / 2;
  fRim.scale.set(7.8, 7.8, 1.4);
  fRim.position.set(fx, 0.96, fz);
  house.add(fRim);
  addCyl(house, fx, 0.72, fz, 6.8, 0.62, MAT.poolWater, false);
  addCyl(house, fx, 1.75, fz, 1.5, 2.5, MAT.marble);
  addCyl(house, fx, 2.85, fz, 3.2, 0.42, MAT.marble);
  addSphere(house, fx, 3.45, fz, 0.72, MAT.goldPolished, false);
  for (let i = 0; i < 8; i++) {
    const d = new THREE.Mesh(SPHERE_GEO, MAT.fountainDrop);
    d.scale.set(0.28, 0.28, 0.28);
    house.add(d);
    fountainDrops.push({ mesh: d, baseX: fx, baseY: 3.45, baseZ: fz, angle: (i / 8) * Math.PI * 2, phase: (i % 4) * 0.25, maxR: 2.5, arcH: 1.5, drop: 2.5 });
  }

  // Grand Marble & Gold Royal Palace
  addBox(house, 0, 0.70, 5.4, 28.0, 1.4, 15.8, MAT.marbleCream);
  addBox(house, 0, 1.44, 5.4, 28.4, 0.16, 16.2, MAT.gold, false);
  // Solid marble portico podium under the 4 front columns
  addBox(house, 0, 0.70, -4.0, 11.4, 1.4, 3.6, MAT.marbleCream);
  addBox(house, 0, 1.44, -4.0, 11.7, 0.14, 3.9, MAT.gold, false);
  // Central Entry Steps meeting portico podium cleanly at z = -5.8
  for (let s = 0; s < 5; s++) {
    addBox(house, 0, 0.14 + s * 0.28, -8.8 + s * 0.62, 8.6 - s * 0.4, 0.28, 0.74, MAT.marble);
  }
  // Two-Story Main Royal Block + Symmetrical Projecting Bays
  addBox(house, 0, 7.9, 5.4, 25.4, 13.0, 13.6, MAT.marbleCream);
  addBox(house, 0, 8.1, 5.4, 26.2, 0.36, 14.4, MAT.gold, false);
  addBox(house, 0, 14.55, 5.4, 26.8, 0.56, 14.8, MAT.marble);
  addBox(house, 0, 14.92, 5.4, 27.2, 0.22, 15.2, MAT.goldPolished, false);

  // 4-Column Classical Portico + Royal Balcony Above
  for (const cx of [-4.6, -1.8, 1.8, 4.6]) {
    addFlutedColumn(house, cx, 1.44, -4.6, 0.96, 6.7, MAT.marble, MAT.gold);
    addUplight(house, cx, 1.48, -5.25, 3.0);
  }
  addBox(house, 0, 8.32, -3.4, 11.4, 0.44, 4.0, MAT.marble);
  addBox(house, 0, 8.58, -3.4, 11.7, 0.16, 4.3, MAT.gold, false);
  addBalustrade(house, 0, 8.64, -5.25, 11.0, 1.35, 0, MAT.gold, MAT.marble);
  lightAnchors.push(new THREE.Vector3(0, 7.2, -4.8));

  // Grand Gold-Inlaid Doors & Arched Chandelier Windows
  addGrandPalaceDoor(house, 0, 1.44, -1.42, 4.0, 5.4);
  for (const wx of [-9.0, 9.0]) {
    addArchedPalaceWindow(house, wx, 4.6, -1.42, 3.0, 3.8, Math.PI);
    addArchedPalaceWindow(house, wx, 11.2, -1.42, 3.0, 3.6, Math.PI);
  }
  addArchedPalaceWindow(house, 0, 11.3, -1.42, 3.4, 3.8, Math.PI);
  addArchedPalaceWindow(house, -12.76, 4.6, 5.4, 3.0, 3.8, -Math.PI / 2);
  addArchedPalaceWindow(house,  12.76, 4.6, 5.4, 3.0, 3.8,  Math.PI / 2);

  // Central Royal Dome + Twin Corner Gold-Capped Turret Cupolas
  addCyl(house, 0, 16.0, 5.2, 8.0, 2.2, MAT.marble);
  const centralDome = new THREE.Mesh(DOME_GEO, MAT.marble);
  centralDome.scale.set(7.8, 6.8, 7.8);
  centralDome.position.set(0, 17.1, 5.2);
  centralDome.castShadow = true;
  house.add(centralDome);
  const cRing = new THREE.Mesh(TORUS_RING_GEO, MAT.goldPolished);
  cRing.rotation.x = Math.PI / 2;
  cRing.scale.set(8.0, 8.0, 1.6);
  cRing.position.set(0, 17.1, 5.2);
  house.add(cRing);
  const cFinial = new THREE.Mesh(FINIAL_GEO, MAT.goldPolished);
  cFinial.scale.set(0.85, 2.2, 0.85);
  cFinial.position.set(0, 20.5, 5.2);
  house.add(cFinial);

  for (const tx of [-10.4, 10.4]) {
    addCyl(house, tx, 15.8, 2.8, 3.6, 1.8, MAT.marble);
    const tDome = new THREE.Mesh(DOME_GEO, MAT.gold);
    tDome.scale.set(3.6, 3.2, 3.6);
    tDome.position.set(tx, 16.7, 2.8);
    house.add(tDome);
    addSphere(house, tx, 18.6, 2.8, 0.55, MAT.goldPolished, false);
  }

  // Manicured Topiaries, Hedges, Palms & Royal Sign
  addTopiaryUrn(house, -6.2, 0, -4.4, 0.95, "cone");
  addTopiaryUrn(house,  6.2, 0, -4.4, 0.95, "cone");
  addTopiaryUrn(house, 15.8, 0, -16.6, 1.0, "tier");
  addBox(house, -17.6, 0.72, -3.2, 1.4, 1.44, 9.2, MAT.hedge, false);
  addBox(house,  17.6, 0.72, -3.2, 1.4, 1.44, 9.2, MAT.hedge, false);
  addLushTree(house, -16.2, 0, 14.8, 0.95, "palm");
  addLushTree(house,  16.2, 0, 14.8, 0.95, "palm");
  addLuxurySign(house, -15.0, 0.5, -19.35, row.display_name, "gold");

  return {
    lightAnchors,
    avatarPos: [14.0, 0.10, -14.8],
    petLocal: [-4.2, -14.8],
    petRadius: 2.8,
    hitHeight: 24
  };
}

// ---------- Build One Detailed Follower House + Garden + Mailbox + Yard Pet ----------
function buildFollowerHouse(worldGroup, clickables, row) {
  const tr = plotTransform(row.plot_number);
  const house = new THREE.Group();
  house.position.set(tr.cx, LAWN_TOP, tr.cz);
  house.rotation.y = tr.yaw;

  const plot = row.plot_number;
  const style = Math.max(1, Math.min(9, Number(row.house_style) || 1));
  const isSignatureEstate = String(row.display_name || "").toLowerCase() === "teja_priyan_007";
  const isLuxury = isSignatureEstate || style >= 7;

  let luxuryMeta = null;
  let stdLamp = null;

  if (isLuxury) {
    if (isSignatureEstate) {
      luxuryMeta = buildSignaturePalace(house, row);
    } else if (style === 7) {
      luxuryMeta = buildLuxuryVilla(house, row);
    } else if (style === 8) {
      luxuryMeta = buildGlassPenthouse(house, row);
    } else {
      luxuryMeta = buildRoyalPalace(house, row);
    }
  } else {
    const wallMat = hashPick(plot, 1, TINTED_WALLS);
    const sidingMat = hashPick(plot, 2, TINTED_SIDING);
    const roofMat = hashPick(plot, 3, TINTED_ROOFS);
    const doorMat = hashPick(plot, 4, TINTED_DOORS);

    // White picket perimeter fence with gate posts
    const fH = 2.0;
    addBox(house, -19.2, fH / 2, 0, 0.35, fH, 38.4, MAT.fence, false);
    addBox(house,  19.2, fH / 2, 0, 0.35, fH, 38.4, MAT.fence, false);
    addBox(house, 0, fH / 2, 19.2, 38.4, fH, 0.35, MAT.fence, false);
    addBox(house, -12.6, fH / 2, -19.2, 13.2, fH, 0.35, MAT.fence, false);
    addBox(house,  12.6, fH / 2, -19.2, 13.2, fH, 0.35, MAT.fence, false);
    for (const [px, pz] of [[-19.2,-19.2],[-6,-19.2],[6,-19.2],[19.2,-19.2],[-19.2,19.2],[19.2,19.2]]) {
      addBox(house, px, fH * 0.65, pz, 0.72, fH * 1.3, 0.72, MAT.trim);
    }

    // Cute yard mailbox beside the front gate
    addBox(house, 7.6, 1.5, -18.2, 0.3, 3.0, 0.3, MAT.wood, false);
    addBox(house, 7.6, 3.15, -18.2, 0.85, 0.72, 1.35, MAT.mailboxBlue, false);
    addBox(house, 8.08, 3.35, -18.0, 0.1, 0.55, 0.2, MAT.redAccent, false);

    // Stepping-stone garden walk + flowerbeds
    for (let z = -18.5; z <= -8.5; z += 2.3) addBox(house, 0, 0.08, z, 3.6, 0.16, 1.5, MAT.sidewalk, false);
    addFlowerbed(house, -9.8, 0, -14.2, 5.2, 2.2, plot * 13);
    addFlowerbed(house,  9.8, 0, -14.2, 5.2, 2.2, plot * 17 + 5);

    if (style === 1) {
      // 1. Cozy cottage
      addBox(house, 0, 0.6, 2, 19.2, 1.2, 14.8, MAT.stone);
      addBox(house, 0, 5.2, 2, 18.4, 8.2, 14.0, wallMat);
      for (const sx of [-9.1, 9.1]) for (const sz of [-4.9, 8.9]) addBox(house, sx, 5.2, sz, 0.55, 8.2, 0.55, MAT.trim);
      const gable = new THREE.Mesh(GABLE_GEO, roofMat);
      gable.scale.set(21.4, 6.2, 16.4); gable.position.set(0, 9.2, 2); gable.castShadow = true; gable.receiveShadow = true;
      house.add(gable);
      addBox(house, 0, 15.42, 2, 0.55, 0.42, 16.7, MAT.trim, false);
      addBox(house, 0, 9.25, -6.15, 21.6, 0.34, 0.42, MAT.trim, false);
      addBox(house, 0, 0.5, -6.4, 6.2, 1.0, 3.2, MAT.stone);
      addCyl(house, -2.5, 4.1, -7.6, 0.45, 6.4, MAT.trim);
      addCyl(house,  2.5, 4.1, -7.6, 0.45, 6.4, MAT.trim);
      const porchRoof = new THREE.Mesh(GABLE_GEO, roofMat);
      porchRoof.scale.set(6.8, 2.4, 3.8); porchRoof.position.set(0, 7.2, -6.5); porchRoof.castShadow = true;
      house.add(porchRoof);
      addFrontDoor(house, 0, 1.0, -5.05, 3.0, 5.5, doorMat);
      addFramedWindow(house, -5.6, 5.2, -5.05, 2.8, 3.0, Math.PI, doorMat, true, plot);
      addFramedWindow(house,  5.6, 5.2, -5.05, 2.8, 3.0, Math.PI, doorMat, true, plot + 1);
      addFramedWindow(house, -9.25, 5.2, 2, 3.4, 3.0, -Math.PI / 2, doorMat, false, plot);
      addFramedWindow(house,  9.25, 5.2, 2, 3.4, 3.0,  Math.PI / 2, doorMat, false, plot);
      addChimneyWithSmoke(house, 5.8, 10.5, 4.2, 5.4, plot);
    } else if (style === 2) {
      // 2. Modern box (Crisp Pearl White + Architectural Cobalt & Warm Cedar!)
      addBox(house, 0, 0.5, 2, 22.0, 1.0, 15.6, MAT.stone);
      addBox(house, -1.8, 5.2, 2, 18.0, 8.6, 14.2, MAT.trim);
      addBox(house, 8.2, 5.2, 2.5, 4.2, 8.6, 12.6, MAT.cedar);
      addBox(house, 1.5, 11.8, 2.4, 17.4, 5.4, 13.4, MAT.modernAccent);
      addBox(house, 1.5, 14.8, 2.4, 18.8, 0.7, 14.8, MAT.trim);
      addBox(house, -1.8, 9.7, 1.5, 19.6, 0.65, 16.0, MAT.cedar);
      addBox(house, -7.2, 11.1, -5.8, 8.6, 2.0, 0.16, MAT.glassRail, false);
      addBox(house, -7.2, 12.15, -5.8, 8.7, 0.14, 0.24, MAT.trim, false);
      addFrontDoor(house, -4.6, 1.0, -5.15, 3.2, 5.8, doorMat);
      addFramedWindow(house, 2.4, 5.2, -5.15, 6.4, 4.2, Math.PI, null, false, plot);
      addFramedWindow(house, 2.0, 11.8, -4.35, 8.8, 3.2, Math.PI, null, false, plot + 2);
      addFramedWindow(house, -10.85, 5.2, 2, 6.2, 4.0, -Math.PI / 2, null, false, plot);
    } else if (style === 3) {
      // 3. Brownstone townhouse
      addBox(house, 0, 1.1, 2, 16.8, 2.2, 14.8, MAT.stone);
      addBox(house, 0, 9.2, 2, 16.2, 14.2, 14.2, MAT.brick);
      addBox(house, 0, 8.6, 2, 16.8, 0.5, 14.8, MAT.stone);
      addBox(house, 0, 16.4, 2, 17.6, 0.9, 15.6, MAT.stone);
      const mansard = new THREE.Mesh(GABLE_GEO, roofMat);
      mansard.scale.set(16.8, 4.4, 14.8); mansard.position.set(0, 16.8, 2); mansard.castShadow = true;
      house.add(mansard);
      addBox(house, 0, 18.3, -4.2, 4.6, 3.2, 3.6, MAT.trim);
      addFramedWindow(house, 0, 18.4, -6.05, 2.6, 2.2, Math.PI, null, false, plot);
      for (let s = 0; s < 4; s++) addBox(house, 0, 0.35 + s * 0.5, -8.2 + s * 0.8, 5.4, 0.55, 1.0, MAT.stone);
      addBox(house, -2.6, 2.2, -6.8, 0.16, 2.2, 3.4, MAT.darkIron, false);
      addBox(house,  2.6, 2.2, -6.8, 0.16, 2.2, 3.4, MAT.darkIron, false);
      addFrontDoor(house, 0, 2.1, -5.15, 3.0, 5.6, doorMat);
      addFramedWindow(house, -4.8, 5.6, -5.15, 2.6, 3.4, Math.PI, null, true, plot);
      addFramedWindow(house,  4.8, 5.6, -5.15, 2.6, 3.4, Math.PI, null, true, plot + 1);
      for (const wx of [-4.8, 0, 4.8]) addFramedWindow(house, wx, 12.6, -5.15, 2.6, 3.6, Math.PI, null, false, plot);
      addChimneyWithSmoke(house, -5.6, 17.5, 4.5, 4.2, plot);
    } else if (style === 4) {
      // 4. Country farmhouse
      addBox(house, -1.5, 0.6, 2, 19.6, 1.2, 14.4, MAT.stone);
      addBox(house, -1.5, 5.6, 2, 19.0, 9.0, 13.8, sidingMat);
      const roof = new THREE.Mesh(GABLE_GEO, roofMat);
      roof.scale.set(21.6, 6.4, 16.0); roof.position.set(-1.5, 10.0, 2); roof.castShadow = true;
      house.add(roof);
      addBox(house, -1.5, 0.6, -6.9, 19.4, 1.2, 4.2, MAT.woodLight);
      addBox(house, -1.5, 7.6, -6.9, 20.4, 0.6, 4.8, roofMat);
      for (const cx of [-10.2, -4.4, 1.4, 7.2]) addCyl(house, cx, 4.3, -8.5, 0.42, 6.4, MAT.trim);
      addBox(house, -7.3, 2.3, -8.5, 5.6, 0.25, 0.25, MAT.trim, false);
      addBox(house,  4.3, 2.3, -8.5, 5.6, 0.25, 0.25, MAT.trim, false);
      addCyl(house, 11.4, 7.6, 3.0, 6.2, 15.2, MAT.brick);
      addSphere(house, 11.4, 15.2, 3.0, 6.3, MAT.stone);
      addFrontDoor(house, -1.5, 1.2, -4.95, 3.0, 5.5, doorMat);
      addFramedWindow(house, -7.2, 5.4, -4.95, 3.0, 3.2, Math.PI, roofMat, true, plot);
      addFramedWindow(house,  4.2, 5.4, -4.95, 3.0, 3.2, Math.PI, roofMat, true, plot + 1);
      addChimneyWithSmoke(house, -6.5, 11.4, 4.2, 5.2, plot);
    } else if (style === 5) {
      // 5. Storybook tall tower
      addBox(house, 0, 1.2, 2, 14.6, 2.4, 14.6, MAT.stone);
      addBox(house, 0, 12.8, 2, 13.6, 21.0, 13.6, wallMat);
      addBox(house, 0, 9.2, 2, 14.4, 0.55, 14.4, MAT.stone);
      addBox(house, 0, 16.0, 2, 14.4, 0.55, 14.4, MAT.stone);
      addBox(house, 0, 23.2, 2, 15.0, 0.85, 15.0, MAT.stone);
      const spire = new THREE.Mesh(CONE_GEO, roofMat);
      spire.scale.set(21.4, 8.8, 21.4); spire.rotation.y = Math.PI / 4; spire.position.set(0, 28.0, 2); spire.castShadow = true;
      house.add(spire);
      addCyl(house, 0, 33.0, 2, 0.3, 2.4, MAT.brass);
      addSphere(house, 0, 34.4, 2, 0.9, MAT.brass);
      addFrontDoor(house, 0, 1.4, -4.85, 3.2, 5.8, doorMat);
      for (const y of [12.4, 19.2]) {
        addFramedWindow(house, -3.4, y, -4.85, 2.5, 3.2, Math.PI, doorMat, false, plot);
        addFramedWindow(house,  3.4, y, -4.85, 2.5, 3.2, Math.PI, doorMat, false, plot + 1);
        addBox(house, 0, y - 1.8, -5.6, 9.6, 0.3, 1.4, MAT.stone);
        addBox(house, 0, y - 0.9, -6.2, 9.6, 1.4, 0.16, MAT.darkIron, false);
        addFramedWindow(house, -6.85, y, 2, 2.8, 3.2, -Math.PI / 2, null, false, plot);
        addFramedWindow(house,  6.85, y, 2, 2.8, 3.2,  Math.PI / 2, null, false, plot);
      }
    } else {
      // 6. Mediterranean seaside villa
      const terraMat = TINTED_ROOFS[4];
      const seaShutter = TINTED_ROOFS[5];
      addBox(house, 0, 0.5, 2, 22.8, 1.0, 15.2, MAT.stone);
      addBox(house, 0, 4.9, 2, 21.8, 8.0, 14.0, TINTED_WALLS[5]);
      const hip = new THREE.Mesh(CONE_GEO, terraMat);
      hip.scale.set(31.5, 4.4, 21.2); hip.rotation.y = Math.PI / 4; hip.position.set(0, 11.1, 2); hip.castShadow = true;
      house.add(hip);
      addBox(house, 5.8, 11.2, 3.2, 7.6, 4.6, 7.6, TINTED_WALLS[5]);
      const cap = new THREE.Mesh(CONE_GEO, terraMat);
      cap.scale.set(12.0, 3.2, 12.0); cap.rotation.y = Math.PI / 4; cap.position.set(5.8, 15.1, 3.2); cap.castShadow = true;
      house.add(cap);
      addBox(house, 0, 0.5, -6.6, 12.0, 1.0, 3.4, MAT.plaza);
      for (const cx of [-5.2, -1.8, 1.8, 5.2]) addCyl(house, cx, 4.0, -7.8, 0.65, 6.2, MAT.trim);
      addBox(house, 0, 7.3, -6.6, 12.8, 0.9, 3.8, terraMat);
      addFrontDoor(house, 0, 1.0, -5.05, 3.2, 5.6, seaShutter);
      addFramedWindow(house, -7.4, 5.0, -5.05, 3.4, 3.2, Math.PI, seaShutter, true, plot);
      addFramedWindow(house,  7.4, 5.0, -5.05, 3.4, 3.2, Math.PI, seaShutter, true, plot + 1);
      addFramedWindow(house,  5.8, 11.4, -0.65, 2.8, 2.4, Math.PI, seaShutter, false, plot);
    }

    addLushTree(house, -14.2, 0, -6.2, style === 6 ? 1.0 : 0.95, style === 6 ? "palm" : "oak", plot <= 10);
    addLushTree(house, 14.5, 0, 11.5, 0.8, "oak", false);
  const lamp = addStreetlight(house, 15.4, 0, -17.2, 0);
  // Only push close streetlights on odd/front plots or luxury to keep glow clean!
  stdLamp = lamp;

    // Framed wooden & emerald @name yard sign
    addCyl(house, -9.0, 2.2, -17.0, 0.36, 4.4, MAT.wood);
    addCyl(house, -2.6, 2.2, -17.0, 0.36, 4.4, MAT.wood);
    addBox(house, -5.8, 4.2, -17.0, 7.6, 2.3, 0.36, MAT.trim);
    addBox(house, -5.8, 4.2, -17.0, 7.2, 1.95, 0.42, MAT.signGreen);
    const nameSign = makeSignPlane(7.0, 1.85, 768, 192, (ctx, w, h) => {
      fitText(ctx, "@" + row.display_name, w / 2, h / 2, w * 0.92, h * 0.78, "#ffffff", 700);
    });
    nameSign.position.set(-5.8, 4.2, -17.24);
    nameSign.rotation.y = Math.PI;
    house.add(nameSign);
  }

  // Follower character (using shared cached materials!)
  const avatar = new THREE.Group();
  const avPos = luxuryMeta ? luxuryMeta.avatarPos : [4.8, 0, -11.4];
  avatar.position.set(avPos[0], avPos[1], avPos[2]);
  const shirt = hashPick(plot, 7, SHIRT_MATS);
  const hair = hashPick(plot, 8, HAIR_MATS);
  addBox(avatar, -0.42, 1.0, 0, 0.68, 2.0, 0.7, MAT.pants);
  addBox(avatar,  0.42, 1.0, 0, 0.68, 2.0, 0.7, MAT.pants);
  addBox(avatar,  0,    3.0, 0, 1.75, 2.0, 0.92, shirt);
  addBox(avatar, -1.25, 2.95, 0, 0.58, 1.85, 0.62, MAT.skin);
  addBox(avatar,  1.25, 2.95, 0, 0.58, 1.85, 0.62, MAT.skin);
  addSphere(avatar, 0, 4.65, 0, 1.32, MAT.skin);
  addBox(avatar, 0, 5.15, -0.05, 1.38, 0.52, 1.35, hair, false);
  house.add(avatar);
  if (isSignatureEstate || plot <= 10) {
    animatedAvatars.push({ node: avatar, baseY: avPos[1], phase: plot * 0.7 });
  }

  // Yard pets (cap cleanly for silky 60fps on phones; always include Town Square & signature estates)
  if (isSignatureEstate || plot <= (IS_MOBILE ? 4 : 8)) {
    const isDog = isSignatureEstate ? true : (plot % 2 === 1);
    const lx = luxuryMeta ? luxuryMeta.petLocal[0] : (plot % 2 === 0 ? -9.5 : 10.5);
    const lz = luxuryMeta ? luxuryMeta.petLocal[1] : -10.5;
    const petRad = luxuryMeta ? luxuryMeta.petRadius : 5.2;
    const px = tr.cx + (lx * Math.cos(tr.yaw) + lz * Math.sin(tr.yaw));
    const pz = tr.cz + (-lx * Math.sin(tr.yaw) + lz * Math.cos(tr.yaw));
    worldGroup.add(createPet(isDog, plot * 31, px, LAWN_TOP + (luxuryMeta ? 0.10 : 0), pz, petRad));
  }

  worldGroup.add(house);
  house.updateMatrixWorld(true);
  if (stdLamp) {
    lampPositions.push(stdLamp.localBulb.clone().applyMatrix4(stdLamp.group.matrixWorld));
  } else if (luxuryMeta) {
    for (const lp of luxuryMeta.lightAnchors) {
      lampPositions.push(lp.clone().applyMatrix4(house.matrixWorld));
    }
  }

  const hitH = luxuryMeta ? luxuryMeta.hitHeight : (style === 5 ? 34 : 18);
  const hitMesh = new THREE.Mesh(BOX_GEO, MAT.invisibleHit);
  hitMesh.scale.set(isLuxury ? 34 : 28, hitH, isLuxury ? 34 : 28);
  hitMesh.position.set(tr.cx, hitH / 2, tr.cz);
  hitMesh.userData = { row };
  worldGroup.add(hitMesh);
  clickables.push(hitMesh);
}

// ---------- Town Square (Fountain, Fairy String Lights, Cafe Umbrellas, Board, Signpost, Pets) ----------
function buildTownSquare(worldGroup, count, previewAll) {
  const sq = new THREE.Group();
  addBox(sq, 0, SIDEWALK_TOP / 2, 0, PAD, SIDEWALK_TOP, PAD, MAT.plaza, false);

  for (let i = -3; i <= 3; i++) {
    addBox(sq, i * 3.4, 0.06,  PAD / 2 + 6, 1.8, 0.04, 7.5, MAT.lineWhite, false);
    addBox(sq, i * 3.4, 0.06, -PAD / 2 - 6, 1.8, 0.04, 7.5, MAT.lineWhite, false);
    addBox(sq,  PAD / 2 + 6, 0.06, i * 3.4, 7.5, 0.04, 1.8, MAT.lineWhite, false);
    addBox(sq, -PAD / 2 - 6, 0.06, i * 3.4, 7.5, 0.04, 1.8, MAT.lineWhite, false);
  }

  const cornerPos = [[-17, -17], [17, -17], [-17, 17], [17, 17]];
  for (const [cx, cz] of cornerPos) {
    addFlowerbed(sq, cx, SIDEWALK_TOP, cz, 6.2, 6.2, Math.abs(cx * 3 + cz * 7));
    const lamp = addStreetlight(sq, cx * 0.86, SIDEWALK_TOP, cz * 0.86, Math.atan2(-cx, -cz));
    sq.updateMatrixWorld(true);
    lampPositions.push(lamp.localBulb.clone().applyMatrix4(lamp.group.matrixWorld));
  }

  // Warm café fairy string lights draped along the left & right plaza lampposts!
  for (const sx of [-14.6, 14.6]) {
    for (let i = 0; i <= 8; i++) {
      const f = i / 8;
      const z = -14.6 + f * 29.2;
      const sag = Math.sin(f * Math.PI) * 1.4;
      addSphere(sq, sx, 9.1 - sag, z, 0.42, MAT.lampBulb, false);
    }
  }

  // Park benches + cozy striped café umbrellas
  for (const [bx, uIdx] of [[-14, 0], [14, 4]]) {
    addBox(sq, bx, SIDEWALK_TOP + 0.9, 10, 5.4, 0.32, 1.5, MAT.woodLight);
    addBox(sq, bx, SIDEWALK_TOP + 1.7, 10.6, 5.4, 1.1, 0.25, MAT.woodLight);
    addBox(sq, bx - 2.1, SIDEWALK_TOP + 0.45, 10, 0.35, 0.9, 1.3, MAT.darkIron);
    addBox(sq, bx + 2.1, SIDEWALK_TOP + 0.45, 10, 0.35, 0.9, 1.3, MAT.darkIron);
    addCyl(sq, bx, SIDEWALK_TOP + 3.4, 11.4, 0.28, 6.8, MAT.trim);
    const umb = new THREE.Mesh(UMBRELLA_GEO, UMBRELLA_MATS[uIdx]);
    umb.scale.set(3.4, 3.0, 3.4);
    umb.position.set(bx, SIDEWALK_TOP + 7.0, 11.4);
    umb.castShadow = true;
    sq.add(umb);
  }

  // Central Tiered Marble Fountain
  const fx = 0, fz = 14;
  addCyl(sq, fx, SIDEWALK_TOP + 0.65, fz, 10.2, 1.3, MAT.stone);
  addCyl(sq, fx, SIDEWALK_TOP + 0.95, fz, 8.8, 0.9, MAT.water, false);
  addCyl(sq, fx, SIDEWALK_TOP + 2.4, fz, 2.2, 3.6, MAT.stone);
  addCyl(sq, fx, SIDEWALK_TOP + 3.8, fz, 4.4, 0.55, MAT.stone);
  for (let i = 0; i < 12; i++) {
    const d = new THREE.Mesh(SPHERE_GEO, MAT.fountainDrop);
    d.scale.set(0.36, 0.36, 0.36);
    sq.add(d);
    fountainDrops.push({ mesh: d, baseX: fx, baseY: SIDEWALK_TOP + 4.2, baseZ: fz, angle: (i / 12) * Math.PI * 2, phase: (i % 4) * 0.25 });
  }

  // Welcome Sign
  addCyl(sq, -6.8, 3.4, -7.8, 0.65, 6.8, MAT.wood);
  addCyl(sq,  6.8, 3.4, -7.8, 0.65, 6.8, MAT.wood);
  addBox(sq, 0, 6.6, -7.8, 17.0, 5.4, 0.52, MAT.trim);
  addBox(sq, 0, 6.6, -7.8, 16.4, 4.9, 0.62, MAT.signGreen);
  const welcomeFace = makeSignPlane(16.0, 4.6, 1024, 320, (ctx, w, h) => {
    fitText(ctx, "FOLLOWER CITY", w / 2, h * 0.36, w * 0.92, h * 0.44, "#ffffff", 700, "Fraunces, Georgia, serif");
    fitText(ctx, "Follow @teja_x_ai to get your own house!", w / 2, h * 0.74, w * 0.92, h * 0.23, "#d6ffe5", 600);
  });
  welcomeFace.position.set(0, 6.6, -7.45);
  sq.add(welcomeFace);

  // Giant Overhead Live Follower Board
  let prevM = 0, capText = "Every district is open!", frac = 1;
  for (const m of MILESTONES) {
    if (count < m.at) {
      frac = Math.max(0, Math.min(1, (count - prevM) / Math.max(1, m.at - prevM)));
      capText = `${m.label} opens at ${formatNumber(m.at)} followers - ${formatNumber(m.at - count)} to go`;
      break;
    }
    prevM = m.at;
  }
  addBox(sq, -11, 6.4, 0, 1.5, 12.6, 1.5, MAT.darkIron);
  addBox(sq,  11, 6.4, 0, 1.5, 12.6, 1.5, MAT.darkIron);
  addBox(sq, -11, 0.9, 0, 3.2, 1.1, 3.2, MAT.stone);
  addBox(sq,  11, 0.9, 0, 3.2, 1.1, 3.2, MAT.stone);
  addBox(sq, 0, 18.6, 0, 27.0, 11.4, 1.2, MAT.boardDark);
  addBox(sq, 0, 24.5, 0, 27.8, 0.65, 1.6, MAT.neonMint, false);
  addBox(sq, 0, 12.7, 0, 27.8, 0.65, 1.6, MAT.neonMint, false);

  const drawBoard = (ctx, w, h) => {
    fitText(ctx, "FOLLOWERS", w / 2, h * 0.16, w * 0.9, h * 0.18, "#3ce3aa", 700);
    fitText(ctx, formatNumber(count), w / 2, h * 0.46, w * 0.9, h * 0.44, "#ffd861", 700, "Fraunces, Georgia, serif");
    const bx = w * 0.1, by = h * 0.70, bw = w * 0.8, bh = h * 0.085;
    ctx.fillStyle = "#263a49"; ctx.fillRect(bx, by, bw, bh);
    ctx.fillStyle = "#2ecc96"; ctx.fillRect(bx, by, Math.max(10, bw * frac), bh);
    fitText(ctx, capText, w / 2, h * 0.88, w * 0.92, h * 0.135, "#cde0e8", 600);
  };
  const bFront = makeSignPlane(25.8, 10.6, 1024, 440, drawBoard, true);
  bFront.position.set(0, 18.6, 0.66); sq.add(bFront);
  const bBack = makeSignPlane(25.8, 10.6, 1024, 440, drawBoard, true);
  bBack.position.set(0, 18.6, -0.66); bBack.rotation.y = Math.PI; sq.add(bBack);

  // District Signpost (-13, 4)
  addCyl(sq, -13, 6.2, 4, 0.85, 11.6, MAT.wood);
  const dirs = [
    { m: MILESTONES[0], dx: 0, dz: 1, yaw: Math.PI / 2,  y: 5.6 },
    { m: MILESTONES[1], dx: 1, dz: 0, yaw: 0,            y: 7.8 },
    { m: MILESTONES[2], dx: 0, dz: -1, yaw: -Math.PI / 2, y: 10.0 }
  ];
  for (const d of dirs) {
    const open = previewAll || count >= d.m.at;
    const sx = -13 + d.dx * 4.5, sz = 4 + d.dz * 4.5;
    addBox(sq, sx, d.y, sz, 8.6, 1.7, 0.34, open ? MAT.signGreen : MAT.signGray, true, d.yaw);
    const face = makeSignPlane(8.2, 1.55, 680, 152, (ctx, w, h) => {
      fitText(ctx, d.m.name.toUpperCase(), w / 2, h * 0.36, w * 0.9, h * 0.5, "#ffffff", 700);
      fitText(ctx, open ? "OPEN - this way!" : `opens at ${d.m.at} followers`, w / 2, h * 0.76, w * 0.9, h * 0.3, open ? "#aaffbe" : "#e5e9ed", 600);
    });
    face.position.set(sx + Math.sin(d.yaw) * 0.22, d.y, sz + Math.cos(d.yaw) * 0.22);
    face.rotation.y = d.yaw;
    sq.add(face);
  }

  // Playful cats & dogs around Town Square
  sq.add(createPet(true,  901, -7.5, SIDEWALK_TOP,  8.5, 5.5));
  sq.add(createPet(false, 902,  8.5, SIDEWALK_TOP,  6.5, 5.5));
  sq.add(createPet(true,  903,  6.0, SIDEWALK_TOP, -13.0, 5.0));
  sq.add(createPet(false, 904, -8.0, SIDEWALK_TOP, -12.0, 5.0));

  worldGroup.add(sq);
}

// ---------- Milestone Districts (Beach 100, Hill 500, Park 1000) ----------
function buildDistricts(worldGroup, half, count, previewAll) {
  const isOpen = (at) => previewAll || count >= at;
  const dg = new THREE.Group();

  if (isOpen(100)) {
    const z0 = half;
    addBox(dg, 0, 0.16, z0 + 48, 290, 0.32, 96, MAT.sand, false);
    addBox(dg, 0, 0.06, z0 + 106, 290, 0.24, 24, MAT.wetSand, false);
    beachWaterMesh = new THREE.Mesh(BOX_GEO, MAT.water);
    beachWaterMesh.scale.set(310, 0.32, 110);
    beachWaterMesh.position.set(0, -0.05, z0 + 168);
    dg.add(beachWaterMesh);

    addBox(dg, 0, 1.4, z0 + 116, 14, 0.75, 96, MAT.woodLight);
    for (let pz = z0 + 76; pz <= z0 + 158; pz += 18) {
      addCyl(dg, -6.2, 0.5, pz, 1.1, 3.4, MAT.wood);
      addCyl(dg,  6.2, 0.5, pz, 1.1, 3.4, MAT.wood);
    }
    const pierLamp = addStreetlight(dg, -5.8, 1.75, z0 + 158, 0);
    dg.updateMatrixWorld(true);
    lampPositions.push(pierLamp.localBulb.clone().applyMatrix4(pierLamp.group.matrixWorld));

    for (let i = 0; i < 6; i++) {
      const ux = -95 + i * 38 + (i >= 3 ? 16 : 0), uz = z0 + 46 + (i % 2) * 18;
      addCyl(dg, ux, 4.0, uz, 0.42, 8.0, MAT.trim);
      const canopy = new THREE.Mesh(UMBRELLA_GEO, UMBRELLA_MATS[i]);
      canopy.scale.set(5.2, 5.2, 5.2);
      canopy.position.set(ux, 8.2, uz); canopy.castShadow = true;
      dg.add(canopy);
      addBox(dg, ux + 2.2, 0.75, uz + 2.0, 2.2, 0.4, 5.2, MAT.trim);
    }
    for (const px of [-110, -52, 52, 110]) addLushTree(dg, px, 0.3, z0 + 20, 1.25, "palm");
    dg.add(createPet(true, 950, -24, 0.32, z0 + 42, 12));

    addBox(dg, -18, 4.4, z0 + 8, 14.4, 4.4, 0.5, MAT.trim);
    addBox(dg, -18, 4.4, z0 + 8, 13.8, 3.9, 0.6, MAT.signGreen);
    const bs = makeSignPlane(13.4, 3.7, 420, 140, (ctx, w, h) => {
      fitText(ctx, "BEACH", w / 2, h * 0.36, w * 0.9, h * 0.45, "#ffffff", 700, "Fraunces, Georgia, serif");
      fitText(ctx, "Opened at 100 followers!", w / 2, h * 0.74, w * 0.9, h * 0.25, "#aaffbe", 600);
    });
    bs.position.set(-18, 4.4, z0 + 7.64); bs.rotation.y = Math.PI; dg.add(bs);
  }

  if (isOpen(500)) {
    const x0 = half;
    addBox(dg, x0 + 65, 0.2, 0, 130, 0.4, 220, MAT.grass, false);
    const tiers = [[104, 144, 4], [84, 116, 8], [64, 90, 12], [48, 68, 16], [34, 48, 20], [22, 30, 24]];
    for (const [sx, sz, h] of tiers) addBox(dg, x0 + 70, h / 2, 0, sx, h, sz, MAT.grassAlt);
    for (let i = 0; i < 12; i++) addBox(dg, x0 + 18 + i * 3.6, 1 + i * 2.0, 0, 4.4, 2.0, 9.5, MAT.stone);
    addCyl(dg, x0 + 70, 32, -6, 0.55, 16, MAT.trim);
    flagMesh = addBox(dg, x0 + 74.5, 38, -6, 8.5, 4.5, 0.28, MAT.redAccent);
    for (const lz of [-10, 10]) {
      const hl = addStreetlight(dg, x0 + 61, 24, lz, Math.PI / 2);
      dg.updateMatrixWorld(true);
      lampPositions.push(hl.localBulb.clone().applyMatrix4(hl.group.matrixWorld));
    }
    for (const [tx, tz] of [[34,-66],[96,-54],[34,66],[96,54]]) addLushTree(dg, x0 + tx, 0.4, tz, 1.2, "pine");

    addBox(dg, x0 + 8, 4.4, -16, 0.6, 4.4, 14.2, MAT.signGreen);
    const hs = makeSignPlane(13.4, 3.7, 420, 140, (ctx, w, h) => {
      fitText(ctx, "HILL", w / 2, h * 0.36, w * 0.9, h * 0.45, "#ffffff", 700, "Fraunces, Georgia, serif");
      fitText(ctx, "Opened at 500 followers!", w / 2, h * 0.74, w * 0.9, h * 0.25, "#aaffbe", 600);
    });
    hs.position.set(x0 + 7.64, 4.4, -16); hs.rotation.y = -Math.PI / 2; dg.add(hs);
  }

  if (isOpen(1000)) {
    const z0 = -half;
    addBox(dg, 0, 0.2, z0 - 65, 224, 0.4, 134, MAT.grass, false);
    addBox(dg, 0, 0.45, z0 - 65, 12, 0.22, 122, MAT.plaza, false);
    addBox(dg, 0, 0.45, z0 - 65, 174, 0.22, 10, MAT.plaza, false);
    addCyl(dg, 0, 1.2, z0 - 65, 22, 1.7, MAT.stone);
    addCyl(dg, 0, 1.5, z0 - 65, 19.2, 1.4, MAT.water, false);
    addCyl(dg, 0, 4.2, z0 - 65, 4.2, 6.0, MAT.stone);
    addCyl(dg, -56, 0.38, z0 - 84, 36, 0.3, MAT.water, false);
    for (const [tx, tz] of [[-78,-34],[-34,-34],[34,-34],[78,-34],[-80,-96],[44,-92],[82,-92]]) {
      addLushTree(dg, tx, 0.4, z0 + tz, 1.25, "oak");
    }
    for (const [lx, lz] of [[-12,-24],[12,-24],[-12,-104],[12,-104]]) {
      const pl = addStreetlight(dg, lx, 0.4, z0 + lz, 0);
      dg.updateMatrixWorld(true);
      lampPositions.push(pl.localBulb.clone().applyMatrix4(pl.group.matrixWorld));
    }
    dg.add(createPet(true,  960, 22, 0.45, z0 - 52, 12));
    dg.add(createPet(false, 961, -22, 0.45, z0 - 44, 10));

    addBox(dg, -16, 4.4, z0 - 8, 14.2, 4.4, 0.6, MAT.signGreen);
    const ps = makeSignPlane(13.4, 3.7, 420, 140, (ctx, w, h) => {
      fitText(ctx, "PARK", w / 2, h * 0.36, w * 0.9, h * 0.45, "#ffffff", 700, "Fraunces, Georgia, serif");
      fitText(ctx, "Opened at 1,000 followers!", w / 2, h * 0.74, w * 0.9, h * 0.25, "#aaffbe", 600);
    });
    ps.position.set(-16, 4.4, z0 - 7.64); dg.add(ps);
  }

  worldGroup.add(dg);
}

// ---------- World State & Leak-Free Rebuild ----------
let worldGroup = new THREE.Group();
scene.add(worldGroup);

let followers = [];
let seenIds = new Set();
let lastVersion = null;
let previewDistricts = false;
let cityHalf = 260;
let clickables = [];
let selectedFollowerId = null;

function clearWorld() {
  scene.remove(worldGroup);
  for (const res of disposables) {
    if (res && typeof res.dispose === "function") res.dispose();
  }
  disposables = [];
  worldGroup = new THREE.Group();
  scene.add(worldGroup);
  animatedPets = [];
  animatedTrees = [];
  animatedSmokes = [];
  animatedAvatars = [];
  animatedCars = [];
  fountainDrops = [];
  lampPositions = [];
  _glowSprites = [];
  clickables = [];
  flagMesh = null;
  beachWaterMesh = null;
}

function rebuildWorld() {
  clearWorld();

  const maxPlot = followers.reduce((m, r) => Math.max(m, r.plot_number), 0);
  const rings = ringsForPlots(Math.max(48, maxPlot + 12));
  const span = (2 * rings + 1) * PITCH;
  cityHalf = span / 2;

  const outer = new THREE.Mesh(BOX_GEO, MAT.grass);
  outer.scale.set(span + OUTER_MARGIN * 3, 0.6, span + OUTER_MARGIN * 3);
  outer.position.set(0, -0.45, 0);
  outer.receiveShadow = true;
  worldGroup.add(outer);

  const road = new THREE.Mesh(BOX_GEO, MAT.asphalt);
  road.scale.set(span, 0.22, span);
  road.position.set(0, -0.09, 0);
  road.receiveShadow = true;
  worldGroup.add(road);

  for (let d = -cityHalf + 20; d <= cityHalf - 20; d += 18) {
    if (Math.abs(d) < 30) continue;
    addBox(worldGroup, d, 0.04, 28, 7.5, 0.03, 0.55, MAT.lineYellow, false);
    addBox(worldGroup, d, 0.04, -28, 7.5, 0.03, 0.55, MAT.lineYellow, false);
    addBox(worldGroup, 28, 0.04, d, 0.55, 0.03, 7.5, MAT.lineYellow, false);
    addBox(worldGroup, -28, 0.04, d, 0.55, 0.03, 7.5, MAT.lineYellow, false);
  }

  const totalPlots = 4 * rings * (rings + 1);
  for (let p = 1; p <= totalPlots; p++) {
    const [gx, gz] = cellOf(p);
    const r = ringOf(p);
    const px = gx * PITCH, pz = gz * PITCH;
    addBox(worldGroup, px, SIDEWALK_TOP / 2, pz, PAD, SIDEWALK_TOP, PAD, r <= OLD_TOWN_RINGS ? MAT.cobble : MAT.sidewalk, false);
    addBox(worldGroup, px, LAWN_TOP / 2, pz, LOT, LAWN_TOP, LOT, (gx + gz) % 2 === 0 ? MAT.grass : MAT.grassAlt, false);
  }

  buildTownSquare(worldGroup, followers.length, previewDistricts);
  for (const row of followers) buildFollowerHouse(worldGroup, clickables, row);
  buildDistricts(worldGroup, cityHalf, followers.length, previewDistricts);
  addValleyScenery(worldGroup, span);
  addCruisingCars(worldGroup, PITCH * 1.5); // outer Old Town boulevard loop (84 studs)

  // Collapse thousands of static world meshes into ~85 GPU InstancedMesh batches (35x-45x fewer draw calls!)
  batchStaticMeshes(worldGroup);

  const count = followers.length;
  $("status-count").textContent = `${formatNumber(count)} follower${count === 1 ? "" : "s"} in the city`;
  $("mobile-count").textContent = `${formatNumber(count)}`;
  $("map-sub").textContent = `${formatNumber(count)} home${count === 1 ? "" : "s"} • Tap any pin or district to fly there`;
  refreshFeaturedEstates();
  if ($("map-modal").classList.contains("open")) drawCityMap();
}

// ---------- GPU Static InstancedMesh Batcher (40x Draw-Call Reduction -> Locked 60 FPS!) ----------
function batchStaticMeshes(root) {
  root.updateMatrixWorld(true);

  // Mark every dynamic/animated subtree so it stays individually animated
  const dynamicRoots = new Set();
  for (const p of animatedPets) dynamicRoots.add(p.root);
  for (const t of animatedTrees) dynamicRoots.add(t.node);
  for (const s of animatedSmokes) dynamicRoots.add(s.mesh);
  for (const a of animatedAvatars) dynamicRoots.add(a.node);
  for (const c of animatedCars) dynamicRoots.add(c.mesh);
  for (const d of fountainDrops) dynamicRoots.add(d.mesh);
  for (const h of clickables) dynamicRoots.add(h);
  if (flagMesh) dynamicRoots.add(flagMesh);
  if (beachWaterMesh) dynamicRoots.add(beachWaterMesh);

  const buckets = new Map();

  function walk(node, isDyn) {
    const dyn = isDyn || dynamicRoots.has(node);
    if (dyn) return;
    if (node.isMesh && !node.isInstancedMesh && !Array.isArray(node.material) && node.material && node.material.visible !== false) {
      const key = `${node.geometry.uuid}|${node.material.uuid}|${node.castShadow ? 1 : 0}|${node.receiveShadow ? 1 : 0}`;
      let list = buckets.get(key);
      if (!list) {
        list = [];
        buckets.set(key, list);
      }
      list.push(node);
      return;
    }
    const kids = node.children;
    for (let i = 0; i < kids.length; i++) walk(kids[i], false);
  }
  walk(root, false);

  for (const list of buckets.values()) {
    if (list.length < 2) continue;
    const first = list[0];
    const inst = new THREE.InstancedMesh(first.geometry, first.material, list.length);
    inst.castShadow = first.castShadow;
    inst.receiveShadow = first.receiveShadow;
    inst.frustumCulled = false;
    for (let i = 0; i < list.length; i++) {
      const m = list[i];
      inst.setMatrixAt(i, m.matrixWorld);
      if (m.parent) m.parent.remove(m);
    }
    inst.instanceMatrix.needsUpdate = true;
    root.add(inst);
    disposables.push(inst);
  }
}

// ---------- Live Data Sync (privacy-safe: public_followers only) ----------
function getConfig() {
  const cfg = window.FOLLOWER_CITY_CONFIG || {};
  const url = String(cfg.SUPABASE_URL || "").trim().replace(/\/+$/, "").replace(/\/rest\/v1$/, "");
  const key = String(cfg.SUPABASE_PUBLISHABLE_KEY || "").trim();
  if (!url || !key || /PASTE-YOUR/i.test(url + key)) return null;
  if (isSecretKey(key)) return null;
  try {
    const u = new URL(url);
    if (u.protocol !== "https:" || u.pathname.replace(/\/+$/, "") !== "" || u.search || u.hash) return null;
    return { url: u.origin, key };
  } catch (_) {
    return null;
  }
}

function cleanRows(rawList) {
  if (!Array.isArray(rawList)) return [];
  const seenPlots = new Set();
  const out = [];
  for (const r of rawList) {
    if (!r || typeof r !== "object") continue;
    const plot = Number(r.plot_number);
    const id = Number(r.id);
    const name = typeof r.display_name === "string" ? r.display_name : "";
    if (!Number.isInteger(plot) || plot < 1 || seenPlots.has(plot)) continue;
    if (!Number.isInteger(id) || id < 1) continue;
    if (!IG_RE.test(name)) continue;
    seenPlots.add(plot);
    out.push({
      id,
      display_name: name,
      house_style: Math.max(1, Math.min(9, Math.floor(Number(r.house_style) || 1))),
      plot_number: plot,
      created_at: typeof r.created_at === "string" ? r.created_at : ""
    });
  }
  return out;
}

async function fetchJson(cfg, pathAndQuery) {
  const headers = { Accept: "application/json", apikey: cfg.key };
  if (cfg.key.startsWith("eyJ")) headers.Authorization = "Bearer " + cfg.key;
  const res = await fetch(cfg.url + pathAndQuery, { headers });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

async function syncFollowers(cfg, firstRun) {
  try {
    let version = null;
    try {
      const verRows = await fetchJson(cfg, "/rest/v1/public_city_version?select=total,max_plot,version");
      if (Array.isArray(verRows) && verRows[0]) {
        version = `${verRows[0].total}|${verRows[0].max_plot}|${verRows[0].version}`;
      }
    } catch (_) {
      // Optional fingerprint view missing
    }
    if (!firstRun && version && version === lastVersion) return;

    const all = [];
    let afterPlot = 0;
    for (let page = 0; page < MAX_PAGES; page++) {
      const chunk = await fetchJson(
        cfg,
        `/rest/v1/public_followers?select=id,display_name,house_style,plot_number,created_at&plot_number=gt.${afterPlot}&order=plot_number.asc&limit=${PAGE_SIZE}`
      );
      if (!Array.isArray(chunk) || chunk.length === 0) break;
      all.push(...chunk);
      if (chunk.length < PAGE_SIZE) break;
      afterPlot = Number(chunk[chunk.length - 1].plot_number) || afterPlot + PAGE_SIZE;
    }

    const cleaned = cleanRows(all);
    const newcomers = [];
    if (!firstRun) {
      for (const r of cleaned) {
        if (!seenIds.has(r.id)) newcomers.push("@" + r.display_name);
      }
    }
    seenIds = new Set(cleaned.map((r) => r.id));
    followers = cleaned;
    lastVersion = version;
    rebuildWorld();

    if (newcomers.length === 1) {
      showToast(`Welcome, ${newcomers[0]}! The city now has ${formatNumber(followers.length)} followers.`);
    } else if (newcomers.length > 1) {
      showToast(`Welcome, ${newcomers[0]} and ${newcomers.length - 1} more! The city now has ${formatNumber(followers.length)} followers.`);
    }
  } catch (_) {
    if (firstRun) {
      followers = SAMPLE_FOLLOWERS;
      rebuildWorld();
    }
  }
}

// ---------- Real-Time Time-of-Day Cycle (Zero-Alloc + Texel-Snapped Shadows!) ----------
const TIME_MODES = [
  { key: "auto",   label: "Time: Auto" },
  { key: "day",    label: "Time: Day" },
  { key: "sunset", label: "Time: Sunset" },
  { key: "night",  label: "Time: Night" }
];
let timeModeIdx = 0;
let simHour = 14.0;
let lastClockStr = "";
let lastLampCamX = 1e9, lastLampCamZ = 1e9, lastLampPower = -1;
const _sunDir = new THREE.Vector3();
const _lampScratch = [];

const COL_DAY_TOP   = new THREE.Color(0x2570cc);
const COL_DAY_MID   = new THREE.Color(0x7ac3f5);
const COL_DAY_BOT   = new THREE.Color(0xdcf1ff);
const COL_SUN_TOP   = new THREE.Color(0x282f62);
const COL_SUN_MID   = new THREE.Color(0xdc6850);
const COL_SUN_BOT   = new THREE.Color(0xffbe74);
const COL_NIGHT_TOP = new THREE.Color(0x050a16);
const COL_NIGHT_MID = new THREE.Color(0x0d1932);
const COL_NIGHT_BOT = new THREE.Color(0x1a2c4d);

function applyTimeOfDay(hour) {
  const h = ((hour % 24) + 24) % 24;
  const clk = formatClock(h);
  if (clk !== lastClockStr) {
    lastClockStr = clk;
    $("clock-tag").textContent = clk;
    $("mobile-clock").textContent = clk;
    $("menu-clock").textContent = clk;
  }

  const sunAngle = ((h - 6) / 24) * Math.PI * 2;
  const sinE = Math.sin(sunAngle);
  const cosE = Math.cos(sunAngle);
  _sunDir.set(cosE * 0.85, sinE, 0.36).normalize();

  const dayFactor = THREE.MathUtils.smoothstep(sinE, -0.05, 0.32);
  const sunsetFactor = Math.exp(-Math.pow((sinE - 0.06) / 0.17, 2));
  const nightFactor = 1.0 - dayFactor;

  skyUniforms.uSunDir.value.copy(_sunDir);
  skyUniforms.uTopColor.value.copy(COL_NIGHT_TOP).lerp(COL_DAY_TOP, dayFactor).lerp(COL_SUN_TOP, sunsetFactor * 0.85);
  skyUniforms.uMidColor.value.copy(COL_NIGHT_MID).lerp(COL_DAY_MID, dayFactor).lerp(COL_SUN_MID, sunsetFactor * 0.9);
  skyUniforms.uBotColor.value.copy(COL_NIGHT_BOT).lerp(COL_DAY_BOT, dayFactor).lerp(COL_SUN_BOT, sunsetFactor * 0.92);
  skyUniforms.uSunGlow.value.setRGB(
    1.0,
    THREE.MathUtils.lerp(0.55, 0.94, dayFactor) * (1 - sunsetFactor * 0.2),
    THREE.MathUtils.lerp(0.32, 0.78, dayFactor) * (1 - sunsetFactor * 0.45)
  );

  scene.fog.color.copy(skyUniforms.uBotColor.value).lerp(skyUniforms.uMidColor.value, 0.35);
  cloudMat.color.setRGB(
    THREE.MathUtils.lerp(0.24, 1.0, dayFactor) + sunsetFactor * 0.12,
    THREE.MathUtils.lerp(0.30, 0.98, dayFactor) - sunsetFactor * 0.14,
    THREE.MathUtils.lerp(0.45, 0.99, dayFactor) - sunsetFactor * 0.25
  );
  starMat.opacity = THREE.MathUtils.clamp((nightFactor - 0.35) * 1.4, 0, 0.95);

  sunOrb.position.copy(_sunDir).multiplyScalar(1450);
  sunOrb.visible = sinE > -0.1;
  moonOrb.position.copy(_sunDir).multiplyScalar(-1450);
  moonOrb.visible = sinE < 0.15;

  // Texel-snap shadow center in crisp world steps so building shadows NEVER shimmer when moving!
  const snapStep = Math.max(4, Math.round((2 * dShadow) / Math.max(256, shadowRes) * 12));
  const sx = Math.round(camera.position.x / snapStep) * snapStep;
  const sz = Math.round(camera.position.z / snapStep) * snapStep;

  scene.fog.density = THREE.MathUtils.lerp(0.00068, 0.00024, dayFactor);
  if (sinE >= -0.05) {
    sunLight.position.set(sx + _sunDir.x * 260, Math.max(38, _sunDir.y * 280), sz + _sunDir.z * 260);
    sunLight.target.position.set(sx, 0, sz);
    sunLight.color.setRGB(1.0, THREE.MathUtils.lerp(0.70, 0.97, dayFactor), THREE.MathUtils.lerp(0.44, 0.90, dayFactor));
    sunLight.intensity = 0.45 + dayFactor * 1.28;
  } else {
    sunLight.position.set(sx - _sunDir.x * 220, Math.max(45, -_sunDir.y * 240), sz - _sunDir.z * 220);
    sunLight.target.position.set(sx, 0, sz);
    sunLight.color.setHex(0x90bcff);
    sunLight.intensity = 0.48;
  }

  hemiLight.color.setHex(nightFactor > 0.5 ? 0x456eb2 : 0xbbe6ff);
  hemiLight.groundColor.setHex(nightFactor > 0.5 ? 0x1a2838 : 0x52824c);
  hemiLight.intensity = THREE.MathUtils.lerp(0.72, 0.48, nightFactor);

  // Keep metals/glass super glossy while matte walls & roofs stay deeply saturated!
  const wantEnv = nightFactor > 0.55 ? nightEnvTex : dayEnvTex;
  if (scene.environment !== wantEnv) scene.environment = wantEnv;
  scene.environmentIntensity = nightFactor > 0.55
    ? THREE.MathUtils.lerp(0.72, 0.95, nightFactor)
    : THREE.MathUtils.lerp(0.62, 0.68, dayFactor);
  renderer.toneMappingExposure = THREE.MathUtils.lerp(1.02, 1.15, nightFactor) + sunsetFactor * 0.05;

  const lampPower = THREE.MathUtils.smoothstep(nightFactor + sunsetFactor * 0.45, 0.18, 0.85);
  const lightOn = lampPower > 0.04;
  if (_glowSprites.length > 0 && _glowSprites[0].visible !== lightOn) {
    for (let i = 0; i < _glowSprites.length; i++) _glowSprites[i].visible = lightOn;
  }
  MAT.window.emissiveIntensity = lampPower * 1.38;
  MAT.lampBulb.emissiveIntensity = 0.15 + lampPower * 2.25;
  MAT.lampGlowSprite.opacity = lampPower * 0.88;
  MAT.headlight.emissiveIntensity = 0.2 + lampPower * 2.4;
  MAT.palaceWindow.emissiveIntensity = lampPower * 1.65;
  MAT.modernGlass.emissiveIntensity = lampPower * 1.48;
  MAT.poolWater.emissiveIntensity = 0.22 + lampPower * 0.98;
  MAT.uplightGlow.emissiveIntensity = 0.28 + lampPower * 2.4;
  MAT.cyanAccent.emissiveIntensity = 0.35 + lampPower * 1.9;
  MAT.ledHeadlight.emissiveIntensity = 0.35 + lampPower * 2.85;
  MAT.ledTailbar.emissiveIntensity = 0.50 + lampPower * 2.6;
  fireflyMat.opacity = lampPower * 0.82;

  const movedSq = (camera.position.x - lastLampCamX) ** 2 + (camera.position.z - lastLampCamZ) ** 2;
  const powerChanged = Math.abs(lampPower - lastLampPower) > 0.025 || (lampPower <= 0.04 && lastLampPower > 0.04);
  if (movedSq > 36 || powerChanged) {
    lastLampCamX = camera.position.x;
    lastLampCamZ = camera.position.z;
    lastLampPower = lampPower;
    if (lampPower > 0.04 && lampPositions.length > 0) {
      const cx = camera.position.x, cz = camera.position.z;
      _lampScratch.length = lampPositions.length;
      for (let i = 0; i < lampPositions.length; i++) {
        const p = lampPositions[i];
        const dx = p.x - cx, dz = p.z - cz;
        if (!_lampScratch[i]) _lampScratch[i] = { p, d2: 0 };
        _lampScratch[i].p = p;
        _lampScratch[i].d2 = dx * dx + dz * dz;
      }
      _lampScratch.sort((a, b) => a.d2 - b.d2);
      for (let i = 0; i < LAMP_POOL_SIZE; i++) {
        const pl = lampLightPool[i];
        if (i < _lampScratch.length && _lampScratch[i].d2 < 320 * 320) {
          pl.position.copy(_lampScratch[i].p);
          pl.intensity = lampPower * 24;
        } else {
          pl.intensity = 0;
        }
      }
    } else {
      for (const pl of lampLightPool) pl.intensity = 0;
    }
  }
}

// ---------- Visual Quality Engine (Auto / 4K Ultra / Smooth 60 + Live FPS Guard) ----------
let fpsFrames = 0;
let fpsAccum = 0;
let currentFps = 60;
let autoLowStreak = 0;

function applyQuality(mode, silent = false) {
  qualityMode = mode;
  const nativeDpr = window.devicePixelRatio || 1;
  let targetDpr = currentDpr;
  let targetShadow = shadowRes;

  if (mode === "ultra") {
    targetDpr = Math.min(Math.max(nativeDpr, 2.0), 3.0);
    targetShadow = IS_MOBILE ? 2048 : 4096;
  } else if (mode === "smooth") {
    targetDpr = Math.min(nativeDpr, 1.15);
    targetShadow = 1024;
  } else {
    targetDpr = Math.min(nativeDpr, IS_MOBILE ? 1.6 : 1.5);
    targetShadow = IS_MOBILE ? 1024 : 2048;
  }

  currentDpr = targetDpr;
  renderer.setPixelRatio(currentDpr);
  renderer.setSize(window.innerWidth, window.innerHeight);

  if (targetShadow !== shadowRes) {
    shadowRes = targetShadow;
    sunLight.shadow.mapSize.set(shadowRes, shadowRes);
    if (sunLight.shadow.map) {
      sunLight.shadow.map.dispose();
      sunLight.shadow.map = null;
    }
  }

  document.querySelectorAll("#quality-seg .seg-btn").forEach((b) => {
    b.classList.toggle("active", b.dataset.quality === mode);
  });
  if (!silent) {
    const label = mode === "ultra" ? "4K Ultra visuals enabled" : mode === "smooth" ? "Smooth 60 FPS mode enabled" : "Auto 4K / 60 FPS enabled";
    showToast(label);
  }
}

document.querySelectorAll("#quality-seg .seg-btn").forEach((b) => {
  b.addEventListener("click", () => applyQuality(b.dataset.quality, false));
});

// ---------- Camera, Smooth Damped Physics, Menu Sheet, Interactive Map & House Tour ----------
function isPortrait() {
  return window.innerHeight > window.innerWidth;
}
function spawnPreset() {
  return isPortrait()
    ? { x: 2, y: 12.2, z: 37.5, yaw: 0.04, pitch: 0.11 }
    : { x: 8, y: 10.8, z: 43.0, yaw: 0.16, pitch: 0.09 };
}

const cam = spawnPreset();
let glideTarget = null;
let velX = 0, velY = 0, velZ = 0;
let yawVel = 0, pitchVel = 0;

function closeMenuSheet() {
  $("menu-sheet").classList.remove("open");
  $("menu-backdrop").classList.remove("open");
  $("btn-menu").setAttribute("aria-expanded", "false");
}

function openMenuSheet() {
  closeCityMap();
  $("menu-sheet").classList.add("open");
  $("menu-backdrop").classList.add("open");
  $("btn-menu").setAttribute("aria-expanded", "true");
}

function closeCityMap() {
  $("map-modal").classList.remove("open");
  $("map-backdrop").classList.remove("open");
  $("btn-map").classList.remove("active");
}

function openCityMap() {
  closeMenuSheet();
  $("map-modal").classList.add("open");
  $("map-backdrop").classList.add("open");
  $("btn-map").classList.add("active");
  drawCityMap();
}

function setPreset(name) {
  closeMenuSheet();
  closeCityMap();
  const h = cityHalf;
  if ((name === "beach" || name === "hill" || name === "park") && !previewDistricts) {
    const need = name === "beach" ? 100 : name === "hill" ? 500 : 1000;
    if (followers.length < need) {
      previewDistricts = true;
      updateActionButtons();
      rebuildWorld();
    }
  }
  const map = {
    spawn:  spawnPreset(),
    street: { x: 30,      y: 9.0,  z: 38,      yaw: 0.58,          pitch: -0.04 },
    beach:  { x: 0,       y: 18,   z: h - 32,  yaw: Math.PI,       pitch: -0.10 },
    hill:   { x: h - 32,  y: 20,   z: 0,       yaw: -Math.PI / 2,  pitch: 0.05 },
    park:   { x: 0,       y: 16,   z: -h + 32, yaw: 0,             pitch: -0.08 },
    bird:   isPortrait()
      ? { x: 145, y: 142, z: 175, yaw: 0.68, pitch: -0.68 }
      : { x: 140, y: 148, z: 165, yaw: 0.68, pitch: -0.70 }
  };
  glideTarget = map[name];
  velX = velY = velZ = yawVel = pitchVel = 0;
  document.querySelectorAll("[data-preset]").forEach((b) => {
    b.classList.toggle("active", b.dataset.preset === name);
  });
}

function setTimeModeByKey(key) {
  const idx = TIME_MODES.findIndex((m) => m.key === key);
  if (idx < 0) return;
  timeModeIdx = idx;
  if (key === "day") simHour = 13.5;
  else if (key === "sunset") simHour = 17.85;
  else if (key === "night") simHour = 21.8;
  updateActionButtons();
}

function cycleTimeMode() {
  const next = TIME_MODES[(timeModeIdx + 1) % TIME_MODES.length].key;
  setTimeModeByKey(next);
}

function updateActionButtons() {
  const mode = TIME_MODES[timeModeIdx];
  document.querySelectorAll('[data-action="time"]').forEach((b) => {
    b.textContent = mode.label;
    b.classList.add("active");
  });
  document.querySelectorAll("#time-seg .seg-btn").forEach((b) => {
    b.classList.toggle("active", b.dataset.time === mode.key);
  });
  document.querySelectorAll('[data-action="districts"]').forEach((b) => {
    b.classList.toggle("active", previewDistricts);
  });
  $("districts-pill").textContent = previewDistricts ? "On" : "Off";
}

document.querySelectorAll("[data-preset]").forEach((b) => {
  b.addEventListener("click", () => setPreset(b.dataset.preset));
});
document.querySelectorAll("[data-map-preset]").forEach((b) => {
  b.addEventListener("click", () => setPreset(b.dataset.mapPreset));
});
document.querySelectorAll('[data-action="time"]').forEach((b) => {
  b.addEventListener("click", cycleTimeMode);
});
document.querySelectorAll("#time-seg .seg-btn").forEach((b) => {
  b.addEventListener("click", () => setTimeModeByKey(b.dataset.time));
});
$("clock-tag").addEventListener("click", cycleTimeMode);
$("mobile-status-chip").addEventListener("click", cycleTimeMode);

document.querySelectorAll('[data-action="districts"]').forEach((b) => {
  b.addEventListener("click", () => {
    previewDistricts = !previewDistricts;
    updateActionButtons();
    rebuildWorld();
  });
});

$("btn-menu").addEventListener("click", () => {
  if ($("menu-sheet").classList.contains("open")) closeMenuSheet();
  else openMenuSheet();
});
$("menu-backdrop").addEventListener("click", closeMenuSheet);
$("menu-close").addEventListener("click", closeMenuSheet);

$("btn-map").addEventListener("click", () => {
  if ($("map-modal").classList.contains("open")) closeCityMap();
  else openCityMap();
});
$("map-backdrop").addEventListener("click", closeCityMap);
$("map-close").addEventListener("click", closeCityMap);

// ---------- Interactive Live City Map Renderer & Click-to-Fly ----------
let minimapPins = [];
let minimapDistrictZones = [];

function refreshFeaturedEstates() {
  const strip = $("featured-strip");
  const container = $("featured-chips");
  container.textContent = "";
  const featured = followers
    .filter((r) => (Number(r.house_style) || 1) >= 7 || String(r.display_name || "").toLowerCase() === "teja_priyan_007")
    .sort((a, b) => (b.house_style || 1) - (a.house_style || 1))
    .slice(0, 6);
  if (!featured.length) {
    strip.classList.remove("has-items");
    return;
  }
  strip.classList.add("has-items");
  for (const r of featured) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "featured-btn";
    const stars = r.house_style >= 9 || r.display_name === "teja_priyan_007" ? "★★★" : r.house_style === 8 ? "★★" : "★";
    btn.textContent = `${stars} @${r.display_name}`;
    btn.addEventListener("click", () => {
      closeCityMap();
      focusHouse(r, true);
    });
    container.append(btn);
  }
}

function drawCityMap() {
  const cv = $("minimap-canvas");
  if (!cv || !cv.getContext) return;
  const rect = cv.getBoundingClientRect();
  const cssSize = Math.max(240, Math.round(rect.width || 360));
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  if (cv.width !== Math.round(cssSize * dpr) || cv.height !== Math.round(cssSize * dpr)) {
    cv.width = Math.round(cssSize * dpr);
    cv.height = Math.round(cssSize * dpr);
  }
  const ctx = cv.getContext("2d");
  ctx.save();
  ctx.scale(dpr, dpr);

  const W = cssSize, H = cssSize;
  const worldExtent = cityHalf + 118;
  const toX = (wx) => W * 0.5 + (wx / worldExtent) * (W * 0.44);
  const toY = (wz) => H * 0.5 + (wz / worldExtent) * (H * 0.44);
  const sUnit = (W * 0.44) / worldExtent;

  const bg = ctx.createRadialGradient(W * 0.5, H * 0.5, 10, W * 0.5, H * 0.5, W * 0.62);
  bg.addColorStop(0, "#142736");
  bg.addColorStop(1, "#0a1520");
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, W, H);

  const halfPx = cityHalf * sUnit;
  ctx.fillStyle = "rgba(42, 66, 82, 0.48)";
  ctx.strokeStyle = "rgba(105, 240, 195, 0.25)";
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ctx.roundRect(W * 0.5 - halfPx, H * 0.5 - halfPx, halfPx * 2, halfPx * 2, 10);
  ctx.fill();
  ctx.stroke();

  ctx.strokeStyle = "rgba(255, 255, 255, 0.08)";
  ctx.lineWidth = 1;
  const step = PITCH * sUnit;
  for (let gx = -3; gx <= 3; gx++) {
    const pos = W * 0.5 + (gx + 0.5) * step;
    if (Math.abs(pos - W * 0.5) < halfPx) {
      ctx.beginPath(); ctx.moveTo(pos, H * 0.5 - halfPx); ctx.lineTo(pos, H * 0.5 + halfPx); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(W * 0.5 - halfPx, pos); ctx.lineTo(W * 0.5 + halfPx, pos); ctx.stroke();
    }
  }

  minimapDistrictZones = [
    { key: "beach", label: "BEACH", sub: "100", x: W * 0.5, y: toY(cityHalf + 64), w: 96, h: 32, col: "#35c9f0", open: previewDistricts || followers.length >= 100 },
    { key: "hill",  label: "HILL",  sub: "500", x: toX(cityHalf + 66), y: H * 0.5, w: 62, h: 48, col: "#44d47c", open: previewDistricts || followers.length >= 500 },
    { key: "park",  label: "PARK",  sub: "1k",  x: W * 0.5, y: toY(-cityHalf - 64), w: 96, h: 32, col: "#ffd45c", open: previewDistricts || followers.length >= 1000 }
  ];
  for (const dz of minimapDistrictZones) {
    ctx.save();
    ctx.fillStyle = dz.open ? "rgba(255,255,255,0.11)" : "rgba(255,255,255,0.04)";
    ctx.strokeStyle = dz.open ? dz.col : "rgba(255,255,255,0.22)";
    if (!dz.open) ctx.setLineDash([4, 3]);
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.roundRect(dz.x - dz.w / 2, dz.y - dz.h / 2, dz.w, dz.h, 8);
    ctx.fill();
    ctx.stroke();
    ctx.setLineDash([]);
    ctx.fillStyle = dz.open ? dz.col : "#9cb4ad";
    ctx.font = "800 10.5px Barlow, system-ui, sans-serif";
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillText(dz.open ? dz.label : `${dz.label} (${dz.sub})`, dz.x, dz.y);
    ctx.restore();
  }

  const sqHalf = Math.max(11, 22 * sUnit);
  ctx.fillStyle = "rgba(19, 138, 103, 0.85)";
  ctx.strokeStyle = "#7cf2c8";
  ctx.lineWidth = 1.6;
  ctx.beginPath();
  ctx.roundRect(W * 0.5 - sqHalf, H * 0.5 - sqHalf, sqHalf * 2, sqHalf * 2, 5);
  ctx.fill();
  ctx.stroke();
  ctx.fillStyle = "#ffffff";
  ctx.font = "800 9px Barlow, system-ui, sans-serif";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("SQ", W * 0.5, H * 0.5 + 0.5);

  minimapPins = [];
  for (const r of followers) {
    const tr = plotTransform(r.plot_number);
    const px = toX(tr.cx);
    const py = toY(tr.cz);
    const isSig = String(r.display_name || "").toLowerCase() === "teja_priyan_007";
    const style = Number(r.house_style) || 1;
    const isSelected = r.id === selectedFollowerId;

    const pinR = (isSig || style >= 9) ? 7.5 : style >= 7 ? 6.5 : 5.2;
    const color = (isSig || style >= 9) ? "#ffd45c" : style === 8 ? "#48e5ff" : style === 7 ? "#ffad42" : "#38e0a8";

    if (isSelected || isSig || style >= 7) {
      ctx.beginPath();
      ctx.arc(px, py, pinR + (isSelected ? 5.5 : 3.2), 0, Math.PI * 2);
      ctx.fillStyle = isSelected ? "rgba(255, 255, 255, 0.28)" : style === 8 ? "rgba(72, 229, 255, 0.22)" : "rgba(255, 212, 92, 0.22)";
      ctx.fill();
    }

    ctx.beginPath();
    ctx.arc(px, py, pinR, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
    ctx.lineWidth = isSelected ? 2 : 1.2;
    ctx.strokeStyle = isSelected ? "#ffffff" : "#08141f";
    ctx.stroke();

    minimapPins.push({ x: px, y: py, r: Math.max(14, pinR + 8), row: r });
  }

  const ux = toX(cam.x);
  const uy = toY(cam.z);
  const lookAngle = Math.atan2(-Math.cos(cam.yaw), -Math.sin(cam.yaw));
  ctx.save();
  ctx.translate(ux, uy);
  ctx.rotate(lookAngle);
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.arc(0, 0, 22, -0.45, 0.45);
  ctx.closePath();
  ctx.fillStyle = "rgba(255, 255, 255, 0.22)";
  ctx.fill();
  ctx.restore();

  ctx.beginPath();
  ctx.arc(ux, uy, 5, 0, Math.PI * 2);
  ctx.fillStyle = "#ffffff";
  ctx.fill();
  ctx.lineWidth = 2;
  ctx.strokeStyle = "#0e8a66";
  ctx.stroke();

  ctx.restore();
}

$("minimap-canvas").addEventListener("pointerdown", (e) => {
  const rect = $("minimap-canvas").getBoundingClientRect();
  const x = e.clientX - rect.left;
  const y = e.clientY - rect.top;

  let best = null, bestD = Infinity;
  for (const p of minimapPins) {
    const d = Math.hypot(x - p.x, y - p.y);
    if (d <= p.r && d < bestD) { best = p; bestD = d; }
  }
  if (best) {
    closeCityMap();
    focusHouse(best.row, true);
    return;
  }

  for (const dz of minimapDistrictZones) {
    if (Math.abs(x - dz.x) <= dz.w * 0.55 && Math.abs(y - dz.y) <= dz.h * 0.65) {
      setPreset(dz.key);
      return;
    }
  }

  const cx = rect.width * 0.5, cy = rect.height * 0.5;
  if (Math.hypot(x - cx, y - cy) < 24) {
    setPreset("spawn");
  }
});

// ---------- House Focus & Bottom Sheet ----------
function focusHouse(row, doGlide = true) {
  selectedFollowerId = row.id;
  const tr = plotTransform(row.plot_number);
  selectionRing.position.set(tr.cx, 0, tr.cz);
  selectionRing.visible = true;

  const styleIdx = Math.max(0, Math.min(STYLE_BADGES.length - 1, (Number(row.house_style) || 1) - 1));
  const isSig = String(row.display_name || "").toLowerCase() === "teja_priyan_007";
  const card = $("card");
  card.classList.remove("tier-gold", "tier-cyan");
  if (isSig || styleIdx === 8 || styleIdx === 6) card.classList.add("tier-gold");
  else if (styleIdx === 7) card.classList.add("tier-cyan");

  $("card-name").textContent = "@" + row.display_name;
  $("card-joined").textContent = formatDate(row.created_at);
  $("card-plot").textContent = "#" + row.plot_number;
  $("card-style").textContent = isSig ? "★★★ Royal Palace" : STYLE_BADGES[styleIdx];
  card.classList.add("open");
  document.body.classList.add("card-open");

  if (doGlide) {
    const isGrand = isSig || (Number(row.house_style) || 1) >= 7;
    const dist = isPortrait() ? (isGrand ? 38 : 36) : (isGrand ? 37 : 31);
    glideTarget = {
      x: tr.cx + tr.fx * dist,
      y: isPortrait() ? (isGrand ? 14.5 : 10.5) : (isGrand ? 12.8 : 9.5),
      z: tr.cz + tr.fz * dist,
      yaw: Math.atan2(tr.fx, tr.fz),
      pitch: isPortrait() ? (isGrand ? 0.04 : -0.04) : (isGrand ? -0.09 : -0.07)
    };
    velX = velY = velZ = yawVel = pitchVel = 0;
  }
}

function closeHouseCard() {
  $("card").classList.remove("open");
  document.body.classList.remove("card-open");
  selectionRing.visible = false;
  selectedFollowerId = null;
}

$("card-close").onclick = closeHouseCard;

function stepTour(delta) {
  if (!followers.length) return;
  closeMenuSheet();
  closeCityMap();
  const curIdx = followers.findIndex((f) => f.id === selectedFollowerId);
  const next = curIdx < 0
    ? 0
    : (curIdx + delta + followers.length) % followers.length;
  focusHouse(followers[next], true);
}

$("card-prev").onclick = () => stepTour(-1);
$("card-next").onclick = () => stepTour(1);
$("btn-tour").onclick = () => stepTour(1);

$("card-share").onclick = async () => {
  const row = followers.find((f) => f.id === selectedFollowerId);
  if (!row) return;
  const shareUrl = `${location.origin}${location.pathname}?house=${encodeURIComponent(row.display_name)}`;
  if (navigator.share) {
    try {
      await navigator.share({ title: `@${row.display_name}'s House — Follower City`, url: shareUrl });
      return;
    } catch (_) {
      // Fall through to clipboard copy
    }
  }
  try {
    await navigator.clipboard.writeText(shareUrl);
    showToast(`Copied link to @${row.display_name}'s house!`);
  } catch (_) {
    showToast(shareUrl);
  }
};

// Autocomplete Search Dropdown (built strictly with textContent — zero innerHTML!)
const sugBox = $("suggestions");
function renderSuggestions(query) {
  sugBox.textContent = "";
  if (!followers.length) { sugBox.classList.remove("open"); return; }
  const q = query.trim().replace(/^@+/, "").replace(/^#+/, "").toLowerCase();
  const matches = q
    ? followers.filter((r) => r.display_name.includes(q) || String(r.plot_number) === q).slice(0, 8)
    : followers.slice(0, 6);
  if (!matches.length) { sugBox.classList.remove("open"); return; }
  for (const r of matches) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "sug-item";
    const left = document.createElement("span");
    left.textContent = "@" + r.display_name;
    const right = document.createElement("span");
    right.className = "sug-meta";
    const isSig = String(r.display_name || "").toLowerCase() === "teja_priyan_007";
    const st = Number(r.house_style) || 1;
    if (isSig || st >= 7) {
      const star = document.createElement("span");
      star.className = "sug-tier";
      star.textContent = (isSig || st >= 9) ? "★★★" : st === 8 ? "★★" : "★";
      right.append(star);
    }
    const plotTxt = document.createElement("span");
    plotTxt.textContent = "#" + r.plot_number;
    right.append(plotTxt);
    btn.append(left, right);
    btn.addEventListener("pointerdown", (ev) => {
      ev.preventDefault();
      $("find-input").value = "@" + r.display_name;
      sugBox.classList.remove("open");
      focusHouse(r, true);
      $("find-input").blur();
    });
    sugBox.append(btn);
  }
  sugBox.classList.add("open");
}

$("find-input").addEventListener("focus", () => {
  closeMenuSheet();
  closeCityMap();
  renderSuggestions($("find-input").value);
});
$("find-input").addEventListener("input", () => renderSuggestions($("find-input").value));
$("find-input").addEventListener("blur", () => setTimeout(() => sugBox.classList.remove("open"), 150));

$("find-form").addEventListener("submit", (e) => {
  e.preventDefault();
  sugBox.classList.remove("open");
  const raw = $("find-input").value.trim().replace(/^@+/, "").replace(/^#+/, "").toLowerCase();
  if (!raw) return;
  const match = followers.find((r) => r.display_name === raw || String(r.plot_number) === raw || r.display_name.includes(raw));
  if (!match) {
    showToast(`No house found for "${raw}".`);
    return;
  }
  focusHouse(match, true);
  $("find-input").blur();
});

// ---------- Keyboard, Analog Virtual Thumb Joystick, Multi-Touch Look & Pinch Zoom ----------
const keys = new Set();
window.addEventListener("keydown", (e) => {
  if (document.activeElement && document.activeElement.tagName === "INPUT") return;
  if (e.code === "KeyM") {
    if ($("map-modal").classList.contains("open")) closeCityMap();
    else openCityMap();
    return;
  }
  if (e.code === "Escape") {
    closeCityMap();
    closeMenuSheet();
    closeHouseCard();
    return;
  }
  keys.add(e.code);
  glideTarget = null;
});
window.addEventListener("keyup", (e) => keys.delete(e.code));

// Floating 360° Analog Virtual Thumb Joystick (smooth variable speed!)
let joyPointerId = null;
let joyX = 0, joyY = 0;
const joyEl = $("joystick");
const joyKnob = $("joy-knob");
const JOY_MAX_R = 34;

function updateJoystick(clientX, clientY) {
  const rect = joyEl.getBoundingClientRect();
  const cx = rect.left + rect.width * 0.5;
  const cy = rect.top + rect.height * 0.5;
  const dx = clientX - cx;
  const dy = clientY - cy;
  const dist = Math.hypot(dx, dy);
  const clamped = Math.min(JOY_MAX_R, dist);
  const ang = Math.atan2(dy, dx);
  const kx = Math.cos(ang) * clamped;
  const ky = Math.sin(ang) * clamped;
  joyKnob.style.transform = `translate3d(${kx.toFixed(1)}px, ${ky.toFixed(1)}px, 0)`;
  const deadzone = 4;
  if (dist < deadzone) {
    joyX = 0;
    joyY = 0;
  } else {
    const mag = (clamped - deadzone) / (JOY_MAX_R - deadzone);
    joyX = Math.cos(ang) * mag;
    joyY = Math.sin(ang) * mag;
  }
}

function resetJoystick() {
  joyPointerId = null;
  joyX = 0;
  joyY = 0;
  joyKnob.style.transform = "translate3d(0, 0, 0)";
  joyEl.classList.remove("active");
}

joyEl.addEventListener("pointerdown", (e) => {
  e.stopPropagation();
  if (joyPointerId !== null) return;
  joyPointerId = e.pointerId;
  joyEl.classList.add("active");
  glideTarget = null;
  closeMenuSheet();
  if (joyEl.setPointerCapture) {
    try { joyEl.setPointerCapture(e.pointerId); } catch (_) {}
  }
  updateJoystick(e.clientX, e.clientY);
});
joyEl.addEventListener("pointermove", (e) => {
  if (e.pointerId !== joyPointerId) return;
  e.stopPropagation();
  updateJoystick(e.clientX, e.clientY);
});
joyEl.addEventListener("pointerup", (e) => { if (e.pointerId === joyPointerId) resetJoystick(); });
joyEl.addEventListener("pointercancel", (e) => { if (e.pointerId === joyPointerId) resetJoystick(); });

// Multi-Touch Canvas Drag Look + 2-Finger Pinch-to-Zoom + Tap House Inspect
const raycaster = new THREE.Raycaster();
const pointerNdc = new THREE.Vector2();
const activePointers = new Map();
let dragPointerId = null, moved = false, startX = 0, startY = 0, lastX = 0, lastY = 0;
let lastPinchDist = null;

renderer.domElement.addEventListener("pointerdown", (e) => {
  if (e.pointerId === joyPointerId) return;
  activePointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
  closeMenuSheet();

  if (activePointers.size === 2) {
    const pts = Array.from(activePointers.values());
    lastPinchDist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
    dragPointerId = null;
    moved = true;
    glideTarget = null;
    return;
  }

  if (dragPointerId !== null) return;
  dragPointerId = e.pointerId;
  moved = false;
  startX = lastX = e.clientX;
  startY = lastY = e.clientY;
  glideTarget = null;
  yawVel = pitchVel = 0;
});

window.addEventListener("pointermove", (e) => {
  if (activePointers.has(e.pointerId)) {
    activePointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
  }
  if (activePointers.size === 2) {
    const pts = Array.from(activePointers.values());
    const dist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
    if (lastPinchDist !== null) {
      const delta = dist - lastPinchDist;
      cam.y = Math.max(4.5, Math.min(230, cam.y - delta * 0.22));
    }
    lastPinchDist = dist;
    return;
  }

  if (e.pointerId !== dragPointerId) return;
  const dx = e.clientX - lastX, dy = e.clientY - lastY;
  if (Math.hypot(e.clientX - startX, e.clientY - startY) > (IS_MOBILE ? 10 : 5)) moved = true;
  lastX = e.clientX; lastY = e.clientY;
  const sens = IS_MOBILE ? 0.0056 : 0.0048;
  cam.yaw -= dx * sens;
  cam.pitch = Math.max(-1.35, Math.min(1.15, cam.pitch - dy * sens));
  yawVel = -dx * sens * 14;
  pitchVel = -dy * sens * 10;
});

const endDrag = (e) => {
  activePointers.delete(e.pointerId);
  if (activePointers.size < 2) lastPinchDist = null;
  if (e.pointerId !== dragPointerId) return;
  if (!moved) {
    const rect = renderer.domElement.getBoundingClientRect();
    pointerNdc.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
    pointerNdc.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;
    raycaster.setFromCamera(pointerNdc, camera);
    const hits = raycaster.intersectObjects(clickables, false);
    if (hits.length > 0 && hits[0].distance < 290 && hits[0].object.userData.row) {
      focusHouse(hits[0].object.userData.row, false);
    }
  }
  dragPointerId = null;
};
window.addEventListener("pointerup", endDrag);
window.addEventListener("pointercancel", endDrag);

renderer.domElement.addEventListener("wheel", (e) => {
  e.preventDefault();
  glideTarget = null;
  velY += Math.sign(e.deltaY) * 28;
}, { passive: false });

window.addEventListener("resize", () => {
  const aspect = window.innerWidth / Math.max(1, window.innerHeight);
  camera.aspect = aspect;
  camera.fov = computeFov(aspect);
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth, window.innerHeight);
  if ($("map-modal").classList.contains("open")) drawCityMap();
});

// ---------- Main Silky-Smooth 60 FPS Animation Loop ----------
let prevTime = performance.now();
let mapRedrawAccum = 0;

function animate(now) {
  requestAnimationFrame(animate);
  const rawDt = (now - prevTime) / 1000;
  const dt = Math.min(0.05, Math.max(0.001, rawDt));
  const t = now * 0.001;
  prevTime = now;

  fpsFrames++;
  fpsAccum += rawDt;
  if (fpsAccum >= 0.9) {
    currentFps = Math.round(fpsFrames / fpsAccum);
    const fpsStr = `${Math.min(120, currentFps)} FPS`;
    $("fps-tag").textContent = fpsStr;
    $("menu-fps").textContent = fpsStr;
    if (qualityMode === "auto") {
      if (currentFps < 44 && currentDpr > 1.1) {
        autoLowStreak++;
        if (autoLowStreak >= 2) {
          currentDpr = Math.max(1.0, +(currentDpr - 0.25).toFixed(2));
          renderer.setPixelRatio(currentDpr);
          renderer.setSize(window.innerWidth, window.innerHeight);
          autoLowStreak = 0;
        }
      } else {
        autoLowStreak = 0;
      }
    }
    fpsFrames = 0;
    fpsAccum = 0;
  }

  if (glideTarget) {
    const k = 1 - Math.exp(-dt * 6.8);
    cam.x += (glideTarget.x - cam.x) * k;
    cam.y += (glideTarget.y - cam.y) * k;
    cam.z += (glideTarget.z - cam.z) * k;
    const dyaw = ((glideTarget.yaw - cam.yaw + Math.PI * 3) % (Math.PI * 2)) - Math.PI;
    cam.yaw += dyaw * k;
    cam.pitch += (glideTarget.pitch - cam.pitch) * k;
    if (Math.hypot(glideTarget.x - cam.x, glideTarget.y - cam.y, glideTarget.z - cam.z) < 0.22 && Math.abs(dyaw) < 0.008) {
      Object.assign(cam, glideTarget);
      glideTarget = null;
    }
  } else {
    if (dragPointerId === null && (Math.abs(yawVel) > 0.002 || Math.abs(pitchVel) > 0.002)) {
      cam.yaw += yawVel * dt;
      cam.pitch = Math.max(-1.35, Math.min(1.15, cam.pitch + pitchVel * dt));
      const damp = Math.exp(-dt * 9.5);
      yawVel *= damp;
      pitchVel *= damp;
    }

    const maxSpeed = (keys.has("ShiftLeft") || keys.has("ShiftRight") ? 96 : 52);
    const fx = -Math.sin(cam.yaw), fz = -Math.cos(cam.yaw);
    const rx = Math.cos(cam.yaw), rz = -Math.sin(cam.yaw);
    let inFwd = -joyY;
    let inRight = joyX;
    let inUp = 0;
    if (keys.has("KeyW") || keys.has("ArrowUp"))    inFwd += 1;
    if (keys.has("KeyS") || keys.has("ArrowDown"))  inFwd -= 1;
    if (keys.has("KeyD") || keys.has("ArrowRight")) inRight += 1;
    if (keys.has("KeyA") || keys.has("ArrowLeft"))  inRight -= 1;
    if (keys.has("KeyE") || keys.has("Space"))      inUp += 1;
    if (keys.has("KeyQ"))                           inUp -= 1;

    const len = Math.hypot(inFwd, inRight);
    if (len > 1) { inFwd /= len; inRight /= len; }

    const targetVx = (fx * inFwd + rx * inRight) * maxSpeed;
    const targetVz = (fz * inFwd + rz * inRight) * maxSpeed;
    const targetVy = inUp * maxSpeed * 0.7;

    const accel = 1 - Math.exp(-dt * 11.0);
    velX += (targetVx - velX) * accel;
    velZ += (targetVz - velZ) * accel;
    velY += (targetVy - velY) * (1 - Math.exp(-dt * 9.0));

    cam.x += velX * dt;
    cam.z += velZ * dt;
    cam.y = Math.max(4.5, Math.min(240, cam.y + velY * dt));

    const bound = cityHalf + 210;
    cam.x = Math.max(-bound, Math.min(bound, cam.x));
    cam.z = Math.max(-bound, Math.min(bound, cam.z));
  }

  camera.position.set(cam.x, cam.y, cam.z);
  camera.rotation.order = "YXZ";
  camera.rotation.y = cam.yaw;
  camera.rotation.x = cam.pitch;
  skyMesh.position.copy(camera.position);

  if (TIME_MODES[timeModeIdx].key === "auto") {
    simHour = (simHour + dt * (24 / 360)) % 24;
  }
  applyTimeOfDay(simHour);

  if (fireflyMat.opacity > 0.02) {
    for (let i = 0; i < fireflyCount; i++) {
      const i3 = i * 3;
      fireflyPos[i3]     = fireflyBase[i3]     + Math.sin(t * 0.8 + i * 1.3) * 2.4;
      fireflyPos[i3 + 1] = fireflyBase[i3 + 1] + Math.sin(t * 1.5 + i * 0.7) * 1.2;
      fireflyPos[i3 + 2] = fireflyBase[i3 + 2] + Math.cos(t * 0.7 + i * 1.1) * 2.4;
    }
    fireflyGeo.attributes.position.needsUpdate = true;
  }

  if (cloudInst) {
    const d = _cloudDummy;
    for (let i = 0; i < cloudPuffs.length; i++) {
      const pf = cloudPuffs[i];
      pf.x += pf.speed * dt;
      if (pf.x > 750) pf.x = -750;
      d.position.set(pf.x, pf.y, pf.z);
      d.scale.set(pf.sx, pf.sy, pf.sz);
      d.updateMatrix();
      cloudInst.setMatrixAt(i, d.matrix);
    }
    cloudInst.instanceMatrix.needsUpdate = true;
  }

  for (const b of birds) {
    const a = t * b.speed + b.phase;
    b.group.position.set(Math.cos(a) * b.radius, b.height + Math.sin(t * 1.1 + b.phase) * 3.5, Math.sin(a) * b.radius);
    b.group.rotation.y = -a;
    const flap = Math.sin(t * 7.5 + b.phase) * 0.45;
    b.wL.rotation.z = flap;
    b.wR.rotation.z = -flap;
  }

  for (const tr of animatedTrees) {
    tr.node.rotation.z = Math.sin(t * 1.35 + tr.phase) * tr.amp;
    tr.node.rotation.x = Math.cos(t * 1.05 + tr.phase) * tr.amp * 0.6;
  }

  for (const sm of animatedSmokes) {
    const p = (t * 0.28 + sm.offset) % 1;
    sm.mesh.position.set(sm.baseX + Math.sin(p * 4) * 0.8 + p * 2.2, sm.baseY + p * 8.5, sm.baseZ + p * 0.8);
    const sc = 0.7 + p * 2.2;
    sm.mesh.scale.set(sc, sc * 0.85, sc);
  }

  for (const av of animatedAvatars) av.node.position.y = (av.baseY || 0) + Math.sin(t * 2.2 + av.phase) * 0.08;

  for (const dr of fountainDrops) {
    const p = (t * 0.95 + dr.phase) % 1;
    const r = p * (dr.maxR || 3.1);
    const h = 4.2 * p * (1 - p) * (dr.arcH || 2.8);
    dr.mesh.position.set(dr.baseX + Math.cos(dr.angle) * r, dr.baseY + h - (dr.drop || 0.6) * p, dr.baseZ + Math.sin(dr.angle) * r);
  }
  TEX.poolTile.offset.x = (t * 0.015) % 1;
  TEX.poolTile.offset.y = (t * 0.009) % 1;

  for (const c of animatedCars) {
    c.progress = (c.progress + c.speed * dt) % 1;
    const seg = c.progress * 4;
    const R = c.loopR;
    let x = 0, z = 0, yaw = 0;
    if (seg < 1)      { x = -R + seg * 2 * R; z =  R; yaw =  Math.PI / 2; }
    else if (seg < 2) { x =  R; z =  R - (seg - 1) * 2 * R; yaw =  Math.PI; }
    else if (seg < 3) { x =  R - (seg - 2) * 2 * R; z = -R; yaw = -Math.PI / 2; }
    else              { x = -R; z = -R + (seg - 3) * 2 * R; yaw = 0; }
    c.mesh.position.set(x, 0.05, z);
    c.mesh.rotation.y = yaw;
  }

  if (selectionRing.visible) {
    const pulse = 0.65 + 0.35 * Math.sin(t * 4.2);
    selectionRing.userData.ringMat.opacity = 0.62 + pulse * 0.35;
    selectionRing.userData.beaconMat.opacity = 0.02 + pulse * 0.035;
  }

  if (beachWaterMesh) {
    beachWaterMesh.position.y = -0.05 + Math.sin(t * 1.8) * 0.14;
    TEX.water.offset.x = (t * 0.025) % 1;
  }
  if (flagMesh) flagMesh.rotation.y = Math.sin(t * 4.5) * 0.16;

  for (const pet of animatedPets) {
    pet.tail.rotation.z = Math.sin(t * (pet.isDog ? 11.5 : 4.2) + pet.phase) * (pet.isDog ? 0.55 : 0.35);
    pet.head.rotation.y = Math.sin(t * 1.4 + pet.phase) * 0.18;
    if (pet.wait > 0) {
      pet.wait -= dt;
      for (const leg of pet.legs) leg.rotation.x *= 0.85;
      if (pet.wait <= 0) {
        const ang = Math.random() * Math.PI * 2;
        const rad = Math.random() * pet.radius;
        pet.targetX = pet.homeX + Math.cos(ang) * rad;
        pet.targetZ = pet.homeZ + Math.sin(ang) * rad;
      }
    } else {
      const dx = pet.targetX - pet.root.position.x;
      const dz = pet.targetZ - pet.root.position.z;
      const dist = Math.hypot(dx, dz);
      if (dist < 0.35) {
        pet.wait = 1.2 + Math.random() * 2.6;
      } else {
        const step = Math.min(dist, pet.speed * dt);
        pet.root.position.x += (dx / dist) * step;
        pet.root.position.z += (dz / dist) * step;
        pet.root.rotation.y = Math.atan2(dx, dz);
        const swing = Math.sin(t * (pet.isDog ? 11 : 9) + pet.phase) * 0.52;
        pet.legs[0].rotation.x =  swing;
        pet.legs[1].rotation.x = -swing;
        pet.legs[2].rotation.x = -swing;
        pet.legs[3].rotation.x =  swing;
      }
    }
  }

  renderer.render(scene, camera);

  if ($("map-modal").classList.contains("open")) {
    mapRedrawAccum += dt;
    if (mapRedrawAccum >= 0.1) {
      mapRedrawAccum = 0;
      drawCityMap();
    }
  }
}

window.__CITY_DEBUG = {
  getStats: () => ({
    drawCalls: renderer.info.render.calls,
    triangles: renderer.info.render.triangles,
    geometries: renderer.info.memory.geometries,
    textures: renderer.info.memory.textures,
    dpr: renderer.getPixelRatio(),
    fps: currentFps,
    quality: qualityMode,
    followers: followers.length
  }),
  setTimeMode: setTimeModeByKey,
  setQuality: (m) => applyQuality(m, true),
  openMap: openCityMap,
  closeMap: closeCityMap,
  openMenu: openMenuSheet,
  closeMenu: closeMenuSheet,
  focusPlot: (p) => {
    const f = followers.find((r) => r.plot_number === p);
    if (f) focusHouse(f, true);
  }
};

// ---------- Boot ----------
(async function boot() {
  const cfg = getConfig();
  if (cfg) {
    await syncFollowers(cfg, true);
    setInterval(() => syncFollowers(cfg, false), POLL_MS);
  } else {
    followers = SAMPLE_FOLLOWERS;
    rebuildWorld();
  }

  const houseParam = new URLSearchParams(location.search).get("house");
  if (houseParam) {
    const clean = houseParam.trim().replace(/^@+/, "").toLowerCase();
    const found = followers.find((r) => r.display_name === clean || String(r.plot_number) === clean);
    if (found) focusHouse(found, true);
  }

  updateActionButtons();
  $("loading").style.display = "none";
  requestAnimationFrame(animate);
})();
