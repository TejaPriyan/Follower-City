/* Follower City — Realistic Real-Time 3D Web City (Three.js PBR)
   -----------------------------------------------------------------
   - Mobile-first & desktop smooth: adaptive shadow/DPR/light budget,
     single-finger look + simultaneous thumb D-pad, portrait FOV scaling,
     clean collapsible mobile menu, autocomplete search & house tour
   - Shareable direct house links (`?house=username`) + golden yard glow
   - Detailed architectural houses (6 styles), gardens, picket fences,
     mailboxes, welcome mats, chimney smoke, scenic valley hills & trees,
     Town Square fountain & warm fairy string lights, animated cars with
     headlights, soaring sky birds, drifting clouds, real-time sky/stars,
     glowing streetlights, and adorable animated cats & dogs
   - Privacy-safe: reads ONLY public_followers (never roblox_username/id)
   ----------------------------------------------------------------- */
import * as THREE from "three";

const STYLE_NAMES = ["Cozy cottage", "Modern box", "Townhouse", "Farmhouse", "Tall tower", "Seaside villa"];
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
  { id: 7,  display_name: "demo_zoe",          house_style: 1, plot_number: 7,  created_at: "2026-12-15T09:00:00Z" },
  { id: 8,  display_name: "demo_arjun",        house_style: 2, plot_number: 8,  created_at: "2026-12-15T09:00:00Z" },
  { id: 9,  display_name: "demo_lina",         house_style: 3, plot_number: 9,  created_at: "2026-12-15T09:00:00Z" },
  { id: 10, display_name: "demo_omar",         house_style: 4, plot_number: 10, created_at: "2026-12-15T09:00:00Z" },
  { id: 11, display_name: "demo_roblox_test",  house_style: 5, plot_number: 11, created_at: "2026-12-15T09:00:00Z" },
  { id: 12, display_name: "demo_builder_test", house_style: 6, plot_number: 12, created_at: "2026-12-15T09:00:00Z" }
];

const $ = (id) => document.getElementById(id);
const IS_MOBILE = window.matchMedia("(pointer: coarse)").matches || window.innerWidth < 768;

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

// ---------- Procedural PBR Canvas Textures ----------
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
  tex.anisotropy = IS_MOBILE ? 2 : 4;
  return tex;
}

const TEX = (() => {
  const grass = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#5c9e49";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 3200; i++) {
      const x = hashInt(i, 11) % w, y = hashInt(i, 23) % h, v = hashInt(i, 37) % 3;
      c.fillStyle = v === 0 ? "#4e8c3d" : v === 1 ? "#6cb154" : "#78bc5e";
      c.fillRect(x, y, 2, 4);
    }
  }, 6, 6);

  const asphalt = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#343940";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 2400; i++) {
      const x = hashInt(i, 41) % w, y = hashInt(i, 53) % h;
      const lum = 44 + (hashInt(i, 67) % 28);
      c.fillStyle = `rgb(${lum},${lum + 2},${lum + 5})`;
      c.fillRect(x, y, 2, 2);
    }
  }, 18, 18);

  const cobble = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#8a7a68";
    c.fillRect(0, 0, w, h);
    const cols = 8, rows = 8, bw = w / cols, bh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (bw * 0.5);
      for (let col = -1; col <= cols; col++) {
        const shade = 152 + (hashInt(r * 19 + col, 7) % 36);
        c.fillStyle = `rgb(${shade + 14},${shade + 2},${shade - 14})`;
        c.beginPath();
        c.roundRect(col * bw + off + 2, r * bh + 2, bw - 4, bh - 4, 6);
        c.fill();
      }
    }
  }, 3, 3);

  const plaza = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#b4a790";
    c.fillRect(0, 0, w, h);
    const n = 4, s = w / n;
    for (let r = 0; r < n; r++) for (let col = 0; col < n; col++) {
      const v = 198 + (hashInt(r * 13 + col, 9) % 20);
      c.fillStyle = `rgb(${v + 10},${v + 2},${v - 14})`;
      c.fillRect(col * s + 2, r * s + 2, s - 4, s - 4);
    }
  }, 5, 5);

  const sidewalk = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#a6aaa8";
    c.fillRect(0, 0, w, h);
    const n = 4, s = w / n;
    for (let r = 0; r < n; r++) for (let col = 0; col < n; col++) {
      const v = 186 + (hashInt(r * 7 + col, 3) % 16);
      c.fillStyle = `rgb(${v},${v},${v - 3})`;
      c.fillRect(col * s + 2, r * s + 2, s - 4, s - 4);
    }
  }, 4, 4);

  const brick = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#c9bfb2";
    c.fillRect(0, 0, w, h);
    const rows = 12, cols = 6, bw = w / cols, bh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (bw * 0.5);
      for (let col = -1; col <= cols; col++) {
        const rv = 158 + (hashInt(r * 31 + col, 17) % 38);
        const gv = 74 + (hashInt(r * 23 + col, 29) % 24);
        const bv = 58 + (hashInt(r * 17 + col, 43) % 18);
        c.fillStyle = `rgb(${rv},${gv},${bv})`;
        c.fillRect(col * bw + off + 2, r * bh + 2, bw - 3, bh - 3);
      }
    }
  }, 2, 2);

  const siding = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#f2eee6";
    c.fillRect(0, 0, w, h);
    const planks = 12, ph = h / planks;
    for (let i = 0; i < planks; i++) {
      const grad = c.createLinearGradient(0, i * ph, 0, (i + 1) * ph);
      grad.addColorStop(0, "#ffffff");
      grad.addColorStop(0.84, "#ebe6dc");
      grad.addColorStop(1, "#c8c0b2");
      c.fillStyle = grad;
      c.fillRect(0, i * ph, w, ph);
    }
  }, 2, 2);

  const stucco = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#f2ece2";
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 2200; i++) {
      const x = hashInt(i, 71) % w, y = hashInt(i, 79) % h;
      const v = 226 + (hashInt(i, 83) % 26);
      c.fillStyle = `rgb(${v},${v - 4},${v - 10})`;
      c.fillRect(x, y, 3, 2);
    }
  }, 2, 2);

  const cedar = makeTex(256, 256, (c, w, h) => {
    const slats = 14, sw = w / slats;
    for (let i = 0; i < slats; i++) {
      const v = 146 + (hashInt(i, 97) % 34);
      c.fillStyle = `rgb(${v + 28},${v - 10},${v - 54})`;
      c.fillRect(i * sw, 0, sw - 2, h);
      c.fillStyle = "#5c3b20";
      c.fillRect((i + 1) * sw - 2, 0, 2, h);
    }
  }, 2, 2);

  const shingles = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#cfcfcf";
    c.fillRect(0, 0, w, h);
    const rows = 10, cols = 8, sw = w / cols, sh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (sw * 0.5);
      for (let col = -1; col <= cols; col++) {
        const lum = 192 + (hashInt(r * 29 + col, 13) % 45);
        const grad = c.createLinearGradient(0, r * sh, 0, (r + 1) * sh);
        grad.addColorStop(0, `rgb(${lum},${lum},${lum})`);
        grad.addColorStop(0.82, `rgb(${lum - 24},${lum - 24},${lum - 24})`);
        grad.addColorStop(1, "rgb(105,105,105)");
        c.fillStyle = grad;
        c.fillRect(col * sw + off + 1, r * sh + 1, sw - 2, sh - 1);
      }
    }
  }, 3, 2);

  const stone = makeTex(256, 256, (c, w, h) => {
    c.fillStyle = "#7e8082";
    c.fillRect(0, 0, w, h);
    const rows = 6, cols = 4, bw = w / cols, bh = h / rows;
    for (let r = 0; r < rows; r++) {
      const off = (r % 2) * (bw * 0.45);
      for (let col = -1; col <= cols; col++) {
        const lum = 132 + (hashInt(r * 17 + col, 61) % 40);
        c.fillStyle = `rgb(${lum},${lum + 2},${lum + 1})`;
        c.fillRect(col * bw + off + 2, r * bh + 2, bw - 4, bh - 4);
      }
    }
  }, 3, 1);

  const winDay = makeTex(128, 128, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, "#7eb8da");
    g.addColorStop(0.55, "#4c7fa6");
    g.addColorStop(1, "#2f4e6a");
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    c.fillStyle = "rgba(255,255,255,0.24)";
    c.beginPath();
    c.moveTo(0, 0); c.lineTo(w * 0.65, 0); c.lineTo(0, h * 0.65); c.closePath(); c.fill();
    c.fillStyle = "#f4f1ea";
    c.fillRect(0, 0, w, 9); c.fillRect(0, h - 9, w, 9);
    c.fillRect(0, 0, 9, h); c.fillRect(w - 9, 0, 9, h);
    c.fillRect(w / 2 - 4, 0, 8, h); c.fillRect(0, h / 2 - 4, w, 8);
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

  return { grass, asphalt, cobble, plaza, sidewalk, brick, siding, stucco, cedar, shingles, stone, winDay, winEmissive, glow, sand, water };
})();

// ---------- Three.js Scene, Adaptive Renderer & Lighting ----------
const wrap = $("canvas-wrap");
const renderer = new THREE.WebGLRenderer({ antialias: !IS_MOBILE, powerPreference: "high-performance" });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, IS_MOBILE ? 1.5 : 2));
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.08;
renderer.outputColorSpace = THREE.SRGBColorSpace;
wrap.appendChild(renderer.domElement);

const scene = new THREE.Scene();
scene.fog = new THREE.FogExp2(0x8ec5ea, 0.00105);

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

const sunLight = new THREE.DirectionalLight(0xfff5df, 1.75);
sunLight.castShadow = true;
const shadowRes = IS_MOBILE ? 1024 : 2048;
sunLight.shadow.mapSize.set(shadowRes, shadowRes);
sunLight.shadow.camera.near = 20;
sunLight.shadow.camera.far = 650;
const dShadow = IS_MOBILE ? 160 : 210;
sunLight.shadow.camera.left = -dShadow;
sunLight.shadow.camera.right = dShadow;
sunLight.shadow.camera.top = dShadow;
sunLight.shadow.camera.bottom = -dShadow;
sunLight.shadow.bias = -0.0005;
scene.add(sunLight);
scene.add(sunLight.target);

// Dynamic streetlight PointLight pool (tuned for phone & desktop)
const LAMP_POOL_SIZE = IS_MOBILE ? 6 : 10;
const lampLightPool = [];
for (let i = 0; i < LAMP_POOL_SIZE; i++) {
  const pl = new THREE.PointLight(0xffca7a, 0, 50, 1.6);
  scene.add(pl);
  lampLightPool.push(pl);
}

// Drifting Volumetric-Style 3D Clouds
const cloudGroup = new THREE.Group();
const cloudMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.95, metalness: 0.0, transparent: true, opacity: 0.92 });
const clouds = [];
{
  const puffGeo = new THREE.SphereGeometry(1, 10, 8);
  for (let i = 0; i < (IS_MOBILE ? 22 : 34); i++) {
    const cg = new THREE.Group();
    const puffs = 4 + (hashInt(i, 307) % 4);
    for (let p = 0; p < puffs; p++) {
      const rx = 14 + (hashInt(i * 11 + p, 311) % 16);
      const ry = 7 + (hashInt(i * 13 + p, 313) % 7);
      const rz = 11 + (hashInt(i * 17 + p, 317) % 12);
      const m = new THREE.Mesh(puffGeo, cloudMat);
      m.scale.set(rx, ry, rz);
      m.position.set((p - (puffs - 1) / 2) * 14, (hashInt(i * 19 + p, 331) % 7) - 2, (hashInt(i * 23 + p, 337) % 14) - 7);
      cg.add(m);
    }
    cg.position.set((hashInt(i, 347) % 1400) - 700, 138 + (hashInt(i, 349) % 72), (hashInt(i, 353) % 1400) - 700);
    clouds.push({ mesh: cg, speed: 2.2 + (hashInt(i, 359) % 30) * 0.12 });
    cloudGroup.add(cg);
  }
  scene.add(cloudGroup);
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
  const beaconMat = new THREE.MeshBasicMaterial({ color: 0xffe47a, transparent: true, opacity: 0.14, depthWrite: false, side: THREE.DoubleSide });
  const beacon = new THREE.Mesh(new THREE.CylinderGeometry(18, 19, 34, 4, 1, true), beaconMat);
  beacon.rotation.y = Math.PI / 4;
  beacon.position.y = 17;
  selectionRing.add(beacon);
  selectionRing.userData = { ringMat, beaconMat };
  scene.add(selectionRing);
}

// ---------- Shared Materials & Geometries (zero per-house leaks!) ----------
const MAT = {
  grass:     new THREE.MeshStandardMaterial({ map: TEX.grass, roughness: 0.92 }),
  grassAlt:  new THREE.MeshStandardMaterial({ map: TEX.grass, color: 0xeaf5e4, roughness: 0.92 }),
  hillFar:   new THREE.MeshStandardMaterial({ color: 0x4b874e, roughness: 0.95 }),
  hillMid:   new THREE.MeshStandardMaterial({ color: 0x5d9d57, roughness: 0.94 }),
  asphalt:   new THREE.MeshStandardMaterial({ map: TEX.asphalt, roughness: 0.88 }),
  cobble:    new THREE.MeshStandardMaterial({ map: TEX.cobble, roughness: 0.86 }),
  sidewalk:  new THREE.MeshStandardMaterial({ map: TEX.sidewalk, roughness: 0.85 }),
  plaza:     new THREE.MeshStandardMaterial({ map: TEX.plaza, roughness: 0.82 }),
  stone:     new THREE.MeshStandardMaterial({ map: TEX.stone, roughness: 0.86 }),
  brick:     new THREE.MeshStandardMaterial({ map: TEX.brick, roughness: 0.86 }),
  cedar:     new THREE.MeshStandardMaterial({ map: TEX.cedar, roughness: 0.78 }),
  trim:      new THREE.MeshStandardMaterial({ color: 0xf6f3ec, roughness: 0.72 }),
  darkIron:  new THREE.MeshStandardMaterial({ color: 0x2a2e35, roughness: 0.45, metalness: 0.55 }),
  wood:      new THREE.MeshStandardMaterial({ color: 0x6f4d32, roughness: 0.84 }),
  woodLight: new THREE.MeshStandardMaterial({ color: 0x9b7048, roughness: 0.8 }),
  brass:     new THREE.MeshStandardMaterial({ color: 0xdcb448, roughness: 0.3, metalness: 0.85 }),
  signGreen: new THREE.MeshStandardMaterial({ color: 0x0d5c45, roughness: 0.65 }),
  signGray:  new THREE.MeshStandardMaterial({ color: 0x6b727c, roughness: 0.75 }),
  fence:     new THREE.MeshStandardMaterial({ color: 0xf7f5ef, roughness: 0.78 }),
  soil:      new THREE.MeshStandardMaterial({ color: 0x563c28, roughness: 0.96 }),
  sand:      new THREE.MeshStandardMaterial({ map: TEX.sand, roughness: 0.95 }),
  wetSand:   new THREE.MeshStandardMaterial({ map: TEX.sand, color: 0xd4bb88, roughness: 0.65 }),
  // Glossy single-pass water (fast on phones — no expensive transmission FBO pass!)
  water:     new THREE.MeshStandardMaterial({ map: TEX.water, color: 0x3ba8dc, roughness: 0.16, metalness: 0.18, transparent: true, opacity: 0.88 }),
  glassRail: new THREE.MeshStandardMaterial({ color: 0xbce6ff, roughness: 0.12, metalness: 0.1, transparent: true, opacity: 0.42 }),
  window:    new THREE.MeshStandardMaterial({
    map: TEX.winDay,
    emissive: new THREE.Color(0xffcf78),
    emissiveMap: TEX.winEmissive,
    emissiveIntensity: 0.0,
    roughness: 0.18,
    metalness: 0.25
  }),
  lampBulb:  new THREE.MeshStandardMaterial({
    color: 0xfff3d1,
    emissive: new THREE.Color(0xffc966),
    emissiveIntensity: 0.15,
    roughness: 0.25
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
    color: 0x35e0a5,
    emissive: new THREE.Color(0x2ecc96),
    emissiveIntensity: 0.9,
    roughness: 0.3
  }),
  boardDark: new THREE.MeshStandardMaterial({ color: 0x101d28, roughness: 0.55 }),
  leafA:     new THREE.MeshStandardMaterial({ color: 0x3f8b46, roughness: 0.88 }),
  leafB:     new THREE.MeshStandardMaterial({ color: 0x52a34f, roughness: 0.86 }),
  leafPine:  new THREE.MeshStandardMaterial({ color: 0x2f6b3e, roughness: 0.9 }),
  leafPalm:  new THREE.MeshStandardMaterial({ color: 0x459a4e, roughness: 0.82 }),
  lineYellow:new THREE.MeshStandardMaterial({ color: 0xe6be46, roughness: 0.8 }),
  lineWhite: new THREE.MeshStandardMaterial({ color: 0xeceee8, roughness: 0.82 }),
  smoke:     new THREE.MeshBasicMaterial({ color: 0xe8edf2, transparent: true, opacity: 0.36, depthWrite: false }),
  fountainDrop: new THREE.MeshBasicMaterial({ color: 0xcff3ff, transparent: true, opacity: 0.8 }),
  mailboxBlue:  new THREE.MeshStandardMaterial({ color: 0x2f628f, roughness: 0.55 }),
  redAccent:    new THREE.MeshStandardMaterial({ color: 0xd94343, roughness: 0.6 }),
  matBrown:     new THREE.MeshStandardMaterial({ color: 0x8d633d, roughness: 0.95 }),
  // Shared avatar & pet materials (zero duplicate allocations per house!)
  pants:     new THREE.MeshStandardMaterial({ color: 0x33455e, roughness: 0.8 }),
  skin:      new THREE.MeshStandardMaterial({ color: 0xf4caa2, roughness: 0.72 }),
  petBelly:  new THREE.MeshStandardMaterial({ color: 0xf7f2e8, roughness: 0.88 }),
  dogNose:   new THREE.MeshStandardMaterial({ color: 0x1b1918, roughness: 0.4 }),
  catNose:   new THREE.MeshStandardMaterial({ color: 0xf497a9, roughness: 0.4 }),
  petEye:    new THREE.MeshStandardMaterial({ color: 0x111216, roughness: 0.2 }),
  invisibleHit: new THREE.MeshBasicMaterial({ visible: false }),
  tire:      new THREE.MeshStandardMaterial({ color: 0x1f2328, roughness: 0.85 }),
  carGlass:  new THREE.MeshStandardMaterial({ color: 0x8ec4e6, roughness: 0.18, metalness: 0.2 }),
  headlight: new THREE.MeshStandardMaterial({ color: 0xfff8dc, emissive: new THREE.Color(0xffe7a8), emissiveIntensity: 0.2, roughness: 0.2 }),
  taillight: new THREE.MeshStandardMaterial({ color: 0xe63946, emissive: new THREE.Color(0xff2a38), emissiveIntensity: 0.4, roughness: 0.2 })
};

const TINTED_WALLS  = [0xf4ebdc, 0xe7eff4, 0xf5e2d6, 0xe5efe2, 0xeee4ef, 0xf7eed8].map((hex) => new THREE.MeshStandardMaterial({ map: TEX.stucco, color: hex, roughness: 0.86 }));
const TINTED_SIDING = [0xf7f2e8, 0xe4eef4, 0xf4e4da, 0xe2efe4, 0xf6edd4].map((hex) => new THREE.MeshStandardMaterial({ map: TEX.siding, color: hex, roughness: 0.82 }));
const TINTED_ROOFS  = [0xa8473c, 0x475e78, 0x3f7053, 0x764c69, 0xb86d3b, 0x3b6e7f].map((hex) => new THREE.MeshStandardMaterial({ map: TEX.shingles, color: hex, roughness: 0.82 }));
const TINTED_DOORS  = [0x754229, 0x245e4e, 0x8c3434, 0x304a72, 0x996426].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.65 }));
const FLOWER_MATS   = [0xeb566e, 0xffca3a, 0xfaf7f0, 0xaa6ee0, 0xff8c3a, 0xff70a6].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.72 }));
const SHIRT_MATS    = [0x3b82f6, 0xea580c, 0x10b981, 0xa855f7, 0xec4899, 0xf59e0b].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.75 }));
const HAIR_MATS     = [0x2b2019, 0x5c3a21, 0xb88642, 0x1b1c20].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.82 }));
const DOG_COAT_MATS = [0xd89b52, 0xc77438, 0x56463b, 0xf2ece4, 0x9b6e46].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.85 }));
const CAT_COAT_MATS = [0xe89042, 0x262930, 0xf5efe6, 0x8f949e, 0xd9a774].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.85 }));
const COLLAR_MATS   = [0xe63946, 0x2a9d8f, 0x3b82f6, 0xf4a261, 0xd946ef].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.5 }));
const CAR_MATS      = [0x2ec4b6, 0xe76f51, 0xf4a261, 0x457b9d, 0xe63946, 0x8ecae6].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.35, metalness: 0.3 }));
const UMBRELLA_MATS = [0xde4646, 0xfac83c, 0x3c82dc, 0xf58c32, 0x46b48c, 0xc85ac8].map((hex) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.75 }));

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
  tex.anisotropy = IS_MOBILE ? 2 : 4;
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

  const sp = new THREE.Sprite(MAT.lampGlowSprite);
  sp.position.set(0, 8.72, -1.5);
  sp.scale.set(7.5, 7.5, 1);
  g.add(sp);

  parent.add(g);
  return { group: g, localBulb: new THREE.Vector3(0, 8.72, -1.5) };
}

function addLushTree(parent, x, y, z, scale = 1, kind = "oak") {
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
    animatedTrees.push({ node: crown, phase: x * 0.17 + z * 0.13, amp: 0.045 });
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
    addCyl(g, 0, 2.6 * scale, 0, 1.05 * scale, 5.2 * scale, MAT.wood);
    const crown = new THREE.Group();
    crown.position.set(0, 5.6 * scale, 0);
    addSphere(crown, 0, 1.1 * scale, 0, 5.4 * scale, MAT.leafA);
    addSphere(crown, -1.8 * scale, 0.2 * scale, 1.2 * scale, 3.8 * scale, MAT.leafB);
    addSphere(crown,  1.9 * scale, 0.3 * scale, -1.0 * scale, 4.0 * scale, MAT.leafB);
    addSphere(crown,  0.3 * scale, 2.5 * scale, 0.4 * scale, 3.5 * scale, MAT.leafB);
    g.add(crown);
    animatedTrees.push({ node: crown, phase: x * 0.13 + z * 0.19, amp: 0.025 });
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
    addLushTree(worldGroup, cos * dist, 0, sin * dist, 1.35 + (hashInt(i, 829) % 6) * 0.15, i % 3 === 0 ? "oak" : "pine");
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
  const sconceGlow = new THREE.Sprite(MAT.lampGlowSprite);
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

// ---------- Build One Detailed Follower House + Garden + Mailbox + Yard Pet ----------
function buildFollowerHouse(worldGroup, clickables, row) {
  const tr = plotTransform(row.plot_number);
  const house = new THREE.Group();
  house.position.set(tr.cx, LAWN_TOP, tr.cz);
  house.rotation.y = tr.yaw;

  const plot = row.plot_number;
  const style = Math.max(1, Math.min(6, Number(row.house_style) || 1));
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
    // 2. Modern box
    addBox(house, 0, 0.5, 2, 22.0, 1.0, 15.6, MAT.stone);
    addBox(house, -1.8, 5.2, 2, 18.0, 8.6, 14.2, MAT.trim);
    addBox(house, 8.2, 5.2, 2.5, 4.2, 8.6, 12.6, MAT.cedar);
    addBox(house, 1.5, 11.8, 2.4, 17.4, 5.4, 13.4, MAT.darkIron);
    addBox(house, 1.5, 14.8, 2.4, 18.8, 0.7, 14.8, MAT.trim);
    addBox(house, -1.8, 9.7, 1.5, 19.6, 0.65, 16.0, MAT.cedar);
    addBox(house, -7.2, 11.1, -5.8, 8.6, 2.0, 0.16, MAT.glassRail, false);
    addBox(house, -7.2, 12.15, -5.8, 8.7, 0.14, 0.24, MAT.darkIron, false);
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

  addLushTree(house, -14.2, 0, -6.2, style === 6 ? 1.0 : 0.95, style === 6 ? "palm" : "oak");
  addLushTree(house, 14.5, 0, 11.5, 0.8, "oak");
  const lamp = addStreetlight(house, 15.4, 0, -17.2, 0);

  // Follower character (using shared cached materials!)
  const avatar = new THREE.Group();
  avatar.position.set(4.8, 0, -11.4);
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
  animatedAvatars.push({ node: avatar, phase: plot * 0.7 });

  // Framed wooden & emerald @name yard sign
  addCyl(house, -9.0, 2.2, -17.0, 0.36, 4.4, MAT.wood);
  addCyl(house, -2.6, 2.2, -17.0, 0.36, 4.4, MAT.wood);
  addBox(house, -5.8, 4.2, -17.0, 7.6, 2.3, 0.36, MAT.trim);
  addBox(house, -5.8, 4.2, -17.0, 7.2, 1.95, 0.42, MAT.signGreen);
  const nameSign = makeSignPlane(7.0, 1.85, 384, 96, (ctx, w, h) => {
    fitText(ctx, "@" + row.display_name, w / 2, h / 2, w * 0.92, h * 0.78, "#ffffff", 700);
  });
  nameSign.position.set(-5.8, 4.2, -17.24);
  nameSign.rotation.y = Math.PI;
  house.add(nameSign);

  // Yard pets (cap at 30 on desktop / 16 on mobile for silky FPS)
  if (plot <= (IS_MOBILE ? 16 : 30)) {
    const isDog = plot % 2 === 1;
    const lx = plot % 2 === 0 ? -9.5 : 10.5;
    const lz = -10.5;
    const px = tr.cx + (lx * Math.cos(tr.yaw) + lz * Math.sin(tr.yaw));
    const pz = tr.cz + (-lx * Math.sin(tr.yaw) + lz * Math.cos(tr.yaw));
    worldGroup.add(createPet(isDog, plot * 31, px, LAWN_TOP, pz, 5.2));
  }

  worldGroup.add(house);
  house.updateMatrixWorld(true);
  lampPositions.push(lamp.localBulb.clone().applyMatrix4(lamp.group.matrixWorld));

  const hitMesh = new THREE.Mesh(BOX_GEO, MAT.invisibleHit);
  hitMesh.scale.set(28, style === 5 ? 34 : 18, 28);
  hitMesh.position.set(tr.cx, style === 5 ? 17 : 9, tr.cz);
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
  const welcomeFace = makeSignPlane(16.0, 4.6, 512, 160, (ctx, w, h) => {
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
  const bFront = makeSignPlane(25.8, 10.6, 560, 240, drawBoard, true);
  bFront.position.set(0, 18.6, 0.66); sq.add(bFront);
  const bBack = makeSignPlane(25.8, 10.6, 560, 240, drawBoard, true);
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
    const face = makeSignPlane(8.2, 1.55, 340, 76, (ctx, w, h) => {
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

  const count = followers.length;
  $("status-count").textContent = `${formatNumber(count)} follower${count === 1 ? "" : "s"} in the city`;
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
      house_style: Math.max(1, Math.min(6, Math.floor(Number(r.house_style) || 1))),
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

// ---------- Real-Time Time-of-Day Cycle ----------
const TIME_MODES = [
  { key: "auto",   label: "Time: Real-Time" },
  { key: "day",    label: "Time: Day" },
  { key: "sunset", label: "Time: Sunset" },
  { key: "night",  label: "Time: Night" }
];
let timeModeIdx = 0;
let simHour = 14.0;

const COL_DAY_TOP   = new THREE.Color(0x2874cc);
const COL_DAY_MID   = new THREE.Color(0x7ac1f2);
const COL_DAY_BOT   = new THREE.Color(0xdaf0ff);
const COL_SUN_TOP   = new THREE.Color(0x2e3566);
const COL_SUN_MID   = new THREE.Color(0xd96b52);
const COL_SUN_BOT   = new THREE.Color(0xffbe76);
const COL_NIGHT_TOP = new THREE.Color(0x060b18);
const COL_NIGHT_MID = new THREE.Color(0x0e1a33);
const COL_NIGHT_BOT = new THREE.Color(0x1b2c4b);

function applyTimeOfDay(hour) {
  const h = ((hour % 24) + 24) % 24;
  $("clock-tag").textContent = formatClock(h);

  const sunAngle = ((h - 6) / 24) * Math.PI * 2;
  const sinE = Math.sin(sunAngle);
  const cosE = Math.cos(sunAngle);
  const sunDir = new THREE.Vector3(cosE * 0.85, sinE, 0.36).normalize();

  const dayFactor = THREE.MathUtils.smoothstep(sinE, -0.05, 0.32);
  const sunsetFactor = Math.exp(-Math.pow((sinE - 0.06) / 0.17, 2));
  const nightFactor = 1.0 - dayFactor;

  skyUniforms.uSunDir.value.copy(sunDir);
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

  sunOrb.position.copy(sunDir).multiplyScalar(1450);
  sunOrb.visible = sinE > -0.1;
  moonOrb.position.copy(sunDir).multiplyScalar(-1450);
  moonOrb.visible = sinE < 0.15;

  if (sinE >= -0.05) {
    sunLight.position.set(camera.position.x + sunDir.x * 260, Math.max(35, sunDir.y * 280), camera.position.z + sunDir.z * 260);
    sunLight.target.position.set(camera.position.x, 0, camera.position.z);
    sunLight.color.setRGB(1.0, THREE.MathUtils.lerp(0.68, 0.96, dayFactor), THREE.MathUtils.lerp(0.42, 0.88, dayFactor));
    sunLight.intensity = 0.45 + dayFactor * 1.55;
  } else {
    sunLight.position.set(camera.position.x - sunDir.x * 220, Math.max(45, -sunDir.y * 240), camera.position.z - sunDir.z * 220);
    sunLight.target.position.set(camera.position.x, 0, camera.position.z);
    sunLight.color.setHex(0x88b4ff);
    sunLight.intensity = 0.48;
  }

  hemiLight.color.setHex(nightFactor > 0.5 ? 0x456ba8 : 0xb2dcff);
  hemiLight.groundColor.setHex(nightFactor > 0.5 ? 0x1b2634 : 0x4e6c45);
  hemiLight.intensity = THREE.MathUtils.lerp(0.95, 0.52, nightFactor);

  const lampPower = THREE.MathUtils.smoothstep(nightFactor + sunsetFactor * 0.45, 0.18, 0.85);
  MAT.window.emissiveIntensity = lampPower * 1.35;
  MAT.lampBulb.emissiveIntensity = 0.15 + lampPower * 2.2;
  MAT.lampGlowSprite.opacity = lampPower * 0.86;
  MAT.headlight.emissiveIntensity = 0.2 + lampPower * 2.4;

  if (lampPower > 0.04 && lampPositions.length > 0) {
    const cx = camera.position.x, cz = camera.position.z;
    const ranked = lampPositions
      .map((p) => ({ p, d2: (p.x - cx) * (p.x - cx) + (p.z - cz) * (p.z - cz) }))
      .sort((a, b) => a.d2 - b.d2);
    for (let i = 0; i < LAMP_POOL_SIZE; i++) {
      const pl = lampLightPool[i];
      if (i < ranked.length && ranked[i].d2 < 320 * 320) {
        pl.position.copy(ranked[i].p);
        pl.intensity = lampPower * 24;
      } else {
        pl.intensity = 0;
      }
    }
  } else {
    for (const pl of lampLightPool) pl.intensity = 0;
  }
}

// ---------- Camera, Mobile Drawer, Autocomplete Search & House Tour ----------
function isPortrait() {
  return window.innerHeight > window.innerWidth;
}
function spawnPreset() {
  return isPortrait()
    ? { x: 2, y: 12.0, z: 34.5, yaw: 0.05, pitch: 0.12 }
    : { x: 8, y: 10.5, z: 42.0, yaw: 0.16, pitch: 0.09 };
}

const cam = spawnPreset();
let glideTarget = null;

function closeMobileDrawer() {
  $("mobile-drawer").classList.remove("open");
  $("btn-menu").setAttribute("aria-expanded", "false");
}

function setPreset(name) {
  closeMobileDrawer();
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
    bird:   { x: 140,     y: 150,  z: 165,     yaw: 0.68,          pitch: -0.70 }
  };
  glideTarget = map[name];
  document.querySelectorAll("[data-preset]").forEach((b) => {
    b.classList.toggle("active", b.dataset.preset === name);
  });
}

function updateActionButtons() {
  const mode = TIME_MODES[timeModeIdx];
  document.querySelectorAll('[data-action="time"]').forEach((b) => {
    b.textContent = mode.label;
    b.classList.add("active");
  });
  document.querySelectorAll('[data-action="districts"]').forEach((b) => {
    b.textContent = previewDistricts ? "Districts: Preview" : "Preview Districts";
    b.classList.toggle("active", previewDistricts);
  });
}

document.querySelectorAll("[data-preset]").forEach((b) => {
  b.addEventListener("click", () => setPreset(b.dataset.preset));
});
document.querySelectorAll('[data-action="time"]').forEach((b) => {
  b.addEventListener("click", () => {
    timeModeIdx = (timeModeIdx + 1) % TIME_MODES.length;
    const key = TIME_MODES[timeModeIdx].key;
    if (key === "day") simHour = 13.5;
    else if (key === "sunset") simHour = 17.85;
    else if (key === "night") simHour = 22.0;
    updateActionButtons();
  });
});
document.querySelectorAll('[data-action="districts"]').forEach((b) => {
  b.addEventListener("click", () => {
    previewDistricts = !previewDistricts;
    updateActionButtons();
    rebuildWorld();
  });
});

$("btn-menu").addEventListener("click", () => {
  const open = $("mobile-drawer").classList.toggle("open");
  $("btn-menu").setAttribute("aria-expanded", String(open));
});

function focusHouse(row, doGlide = true) {
  selectedFollowerId = row.id;
  const tr = plotTransform(row.plot_number);
  selectionRing.position.set(tr.cx, 0, tr.cz);
  selectionRing.visible = true;

  $("card-name").textContent = "@" + row.display_name;
  $("card-joined").textContent = formatDate(row.created_at);
  $("card-plot").textContent = "#" + row.plot_number;
  $("card-style").textContent = STYLE_NAMES[(row.house_style || 1) - 1] || STYLE_NAMES[0];
  $("card").classList.add("open");

  if (doGlide) {
    const dist = isPortrait() ? 38 : 31;
    glideTarget = {
      x: tr.cx + tr.fx * dist,
      y: isPortrait() ? 10.5 : 9.5,
      z: tr.cz + tr.fz * dist,
      yaw: Math.atan2(tr.fx, tr.fz),
      pitch: -0.07
    };
  }
}

$("card-close").onclick = () => {
  $("card").classList.remove("open");
  selectionRing.visible = false;
  selectedFollowerId = null;
};

function stepTour(delta) {
  if (!followers.length) return;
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
    right.className = "sug-plot";
    right.textContent = "#" + r.plot_number;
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

$("find-input").addEventListener("focus", () => renderSuggestions($("find-input").value));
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

// Keyboard & Simultaneous Multi-Touch D-pad + Drag Look
const keys = new Set();
window.addEventListener("keydown", (e) => {
  if (document.activeElement && document.activeElement.tagName === "INPUT") return;
  keys.add(e.code);
  glideTarget = null;
});
window.addEventListener("keyup", (e) => keys.delete(e.code));

document.querySelectorAll(".dpad button").forEach((b) => {
  const code = b.dataset.key;
  b.addEventListener("pointerdown", (e) => {
    e.stopPropagation();
    keys.add(code);
    glideTarget = null;
  });
  const release = () => keys.delete(code);
  b.addEventListener("pointerup", release);
  b.addEventListener("pointerleave", release);
  b.addEventListener("pointercancel", release);
});

const raycaster = new THREE.Raycaster();
const pointerNdc = new THREE.Vector2();
let dragPointerId = null, moved = false, startX = 0, startY = 0, lastX = 0, lastY = 0;

renderer.domElement.addEventListener("pointerdown", (e) => {
  if (dragPointerId !== null) return; // ignore extra simultaneous fingers (e.g. D-pad thumb)
  dragPointerId = e.pointerId;
  moved = false;
  startX = lastX = e.clientX;
  startY = lastY = e.clientY;
  glideTarget = null;
  closeMobileDrawer();
});
window.addEventListener("pointermove", (e) => {
  if (e.pointerId !== dragPointerId) return;
  const dx = e.clientX - lastX, dy = e.clientY - lastY;
  if (Math.hypot(e.clientX - startX, e.clientY - startY) > (IS_MOBILE ? 10 : 5)) moved = true;
  lastX = e.clientX; lastY = e.clientY;
  const sens = IS_MOBILE ? 0.0068 : 0.0055;
  cam.yaw -= dx * sens;
  cam.pitch = Math.max(-1.35, Math.min(1.15, cam.pitch - dy * sens));
});
const endDrag = (e) => {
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
  cam.y = Math.max(4.5, Math.min(260, cam.y + Math.sign(e.deltaY) * 5));
}, { passive: false });

window.addEventListener("resize", () => {
  const aspect = window.innerWidth / Math.max(1, window.innerHeight);
  camera.aspect = aspect;
  camera.fov = computeFov(aspect);
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth, window.innerHeight);
});

// ---------- Main Real-Time Animation Loop ----------
let prevTime = performance.now();
function animate(now) {
  requestAnimationFrame(animate);
  const dt = Math.min(0.05, (now - prevTime) / 1000);
  const t = now * 0.001;
  prevTime = now;

  if (glideTarget) {
    const k = 1 - Math.exp(-dt * 6.5);
    cam.x += (glideTarget.x - cam.x) * k;
    cam.y += (glideTarget.y - cam.y) * k;
    cam.z += (glideTarget.z - cam.z) * k;
    let dyaw = ((glideTarget.yaw - cam.yaw + Math.PI * 3) % (Math.PI * 2)) - Math.PI;
    cam.yaw += dyaw * k;
    cam.pitch += (glideTarget.pitch - cam.pitch) * k;
    if (Math.hypot(glideTarget.x - cam.x, glideTarget.y - cam.y, glideTarget.z - cam.z) < 0.25 && Math.abs(dyaw) < 0.01) {
      Object.assign(cam, glideTarget);
      glideTarget = null;
    }
  } else {
    const speed = (keys.has("ShiftLeft") || keys.has("ShiftRight") ? 96 : 44) * dt;
    const fx = -Math.sin(cam.yaw), fz = -Math.cos(cam.yaw);
    const rx = Math.cos(cam.yaw), rz = -Math.sin(cam.yaw);
    if (keys.has("KeyW") || keys.has("ArrowUp"))    { cam.x += fx * speed; cam.z += fz * speed; }
    if (keys.has("KeyS") || keys.has("ArrowDown"))  { cam.x -= fx * speed; cam.z -= fz * speed; }
    if (keys.has("KeyD") || keys.has("ArrowRight")) { cam.x += rx * speed; cam.z += rz * speed; }
    if (keys.has("KeyA") || keys.has("ArrowLeft"))  { cam.x -= rx * speed; cam.z -= rz * speed; }
    if (keys.has("KeyE") || keys.has("Space"))      { cam.y = Math.min(260, cam.y + speed * 0.7); }
    if (keys.has("KeyQ"))                           { cam.y = Math.max(4.5, cam.y - speed * 0.7); }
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

  for (const cl of clouds) {
    cl.mesh.position.x += cl.speed * dt;
    if (cl.mesh.position.x > 750) cl.mesh.position.x = -750;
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

  for (const av of animatedAvatars) av.node.position.y = Math.sin(t * 2.2 + av.phase) * 0.08;

  for (const dr of fountainDrops) {
    const p = (t * 0.95 + dr.phase) % 1;
    const r = p * 3.1;
    const h = 4.2 * p * (1 - p) * 2.8;
    dr.mesh.position.set(dr.baseX + Math.cos(dr.angle) * r, dr.baseY + h - 0.6 * p, dr.baseZ + Math.sin(dr.angle) * r);
  }

  // Smooth cruising cars around the square avenue loop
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
    selectionRing.userData.ringMat.opacity = 0.55 + pulse * 0.4;
    selectionRing.userData.beaconMat.opacity = 0.06 + pulse * 0.1;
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
}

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

  // Support shareable direct house link: ?house=username
  const houseParam = new URLSearchParams(location.search).get("house");
  if (houseParam) {
    const clean = houseParam.trim().replace(/^@+/, "").toLowerCase();
    const found = followers.find((r) => r.display_name === clean || String(r.plot_number) === clean);
    if (found) focusHouse(found, true);
  }

  $("loading").style.display = "none";
  requestAnimationFrame(animate);
})();
