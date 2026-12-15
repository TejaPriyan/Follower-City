/* Follower City — Live 3D Web Walkthrough
   ---------------------------------------------------------------
   Reads ONLY visible followers from Supabase's `public_followers` view
   (using the publishable key in config.js) and builds the 3D city in WebGL2:
     - Exact spiral plot layout matching 5-CityLayout.lua
     - All 6 house styles matching 6-HouseBuilder.lua
     - Town Square with welcome sign, live follower board & district signpost
     - Milestone districts: Beach (100), Hill (500), Park (1,000) + preview toggle
     - Clickable houses showing ONLY { @name, joined, plot, style }
     - Search bar to fly straight to any follower's house
     - Auto-checks `public_city_version` every 45 seconds for live updates
   Never requests or displays Roblox usernames or user IDs.
   --------------------------------------------------------------- */
(function () {
  "use strict";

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

  // Layout constants matching 5-CityLayout.lua
  const LOT = 40;
  const SIDEWALK = 2;
  const STREET = 12;
  const PAD = LOT + 2 * SIDEWALK;   // 44
  const PITCH = PAD + STREET;       // 56
  const SIDEWALK_TOP = 0.4;
  const LAWN_TOP = 0.6;
  const OLD_TOWN_RINGS = 2;
  const OUTER_MARGIN = 160;

  // Sample fallback followers used only when config.js still has starter placeholders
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

  // ---------- Helpers ----------
  const $ = (id) => document.getElementById(id);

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
    const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    return `${d.getUTCDate()} ${months[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
  }

  function formatNumber(n) {
    return Number(n || 0).toLocaleString("en-US");
  }

  let toastTimer = null;
  function showToast(msg) {
    const el = $("toast");
    el.textContent = msg;
    el.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove("show"), 5000);
  }

  // Deterministic pseudo-random per plot
  function hashPick(plot, salt, list) {
    let h = Math.imul(plot ^ (salt * 2654435761), 2246822519) >>> 0;
    h = Math.imul(h ^ (h >>> 13), 3266489917) >>> 0;
    return list[h % list.length];
  }

  // ---------- Exact Spiral Plot Math (mirrors 5-CityLayout.lua) ----------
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
    // Local +Z faces outward from front door; local -Z is toward the street? Wait:
    // In HouseBuilder, front is -Z (facing direction (fx, fz)). So yaw aligns local -Z with (fx, fz).
    const yaw = Math.atan2(-fx, -fz);
    return {
      cx: gx * PITCH,
      cz: gz * PITCH,
      fx, fz, yaw,
      ring: ringOf(n)
    };
  }

  // ---------- WebGL2 Setup ----------
  const canvas = $("gl");
  const gl = canvas.getContext("webgl2", { antialias: true });
  if (!gl) {
    $("loading").textContent = "Your browser does not support WebGL2 3D graphics.";
    return;
  }

  // If running locally on /city.html (not Vercel clean URL), link Admin to index.html
  if (location.pathname.endsWith(".html")) {
    $("admin-link").setAttribute("href", "index.html");
  }

  const vsSolid = `#version 300 es
  in vec3 aPos;
  in vec3 aNorm;
  in vec3 aCol;
  in float aNeon;
  uniform mat4 uVP;
  out vec3 vNorm;
  out vec3 vCol;
  out float vNeon;
  out vec3 vPos;
  void main() {
    vPos = aPos;
    vNorm = aNorm;
    vCol = aCol;
    vNeon = aNeon;
    gl_Position = uVP * vec4(aPos, 1.0);
  }`;

  const fsSolid = `#version 300 es
  precision highp float;
  in vec3 vNorm;
  in vec3 vCol;
  in float vNeon;
  in vec3 vPos;
  uniform vec3 uSun;
  uniform vec3 uSky;
  uniform vec3 uCam;
  uniform float uNight;
  out vec4 outColor;
  void main() {
    vec3 n = normalize(vNorm);
    float ndl = max(dot(n, uSun), 0.0);
    float hemi = mix(0.55, 1.0, n.y * 0.5 + 0.5);
    float dayLight = (0.45 * hemi + 0.62 * ndl);
    float nightLight = (0.28 * hemi + 0.22 * ndl);
    vec3 lit = vCol * mix(dayLight, nightLight, uNight);
    if (uNight > 0.5) {
      lit += vec3(0.03, 0.06, 0.14) * vCol;
    }
    vec3 col = mix(lit, min(vec3(1.0), vCol * 1.15 + vec3(0.12, 0.10, 0.04)), vNeon);
    float dist = length(vPos - uCam);
    float fog = clamp((dist - 320.0) / 900.0, 0.0, 0.68);
    col = mix(col, uSky, fog);
    outColor = vec4(col, 1.0);
  }`;

  const vsTex = `#version 300 es
  in vec3 aPos;
  in vec2 aUv;
  uniform mat4 uVP;
  out vec2 vUv;
  void main() {
    vUv = aUv;
    gl_Position = uVP * vec4(aPos, 1.0);
  }`;

  const fsTex = `#version 300 es
  precision highp float;
  in vec2 vUv;
  uniform sampler2D uTex;
  uniform float uNight;
  out vec4 outColor;
  void main() {
    vec4 t = texture(uTex, vUv);
    if (t.a < 0.06) discard;
    outColor = vec4(t.rgb * mix(1.0, 0.94, uNight), t.a);
  }`;

  function compile(type, src) {
    const s = gl.createShader(type);
    gl.shaderSource(s, src);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    return s;
  }
  function makeProgram(vs, fs) {
    const p = gl.createProgram();
    gl.attachShader(p, compile(gl.VERTEX_SHADER, vs));
    gl.attachShader(p, compile(gl.FRAGMENT_SHADER, fs));
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
    return p;
  }

  const progSolid = makeProgram(vsSolid, fsSolid);
  const progTex = makeProgram(vsTex, fsTex);
  const locSolid = {
    aPos: gl.getAttribLocation(progSolid, "aPos"),
    aNorm: gl.getAttribLocation(progSolid, "aNorm"),
    aCol: gl.getAttribLocation(progSolid, "aCol"),
    aNeon: gl.getAttribLocation(progSolid, "aNeon"),
    uVP: gl.getUniformLocation(progSolid, "uVP"),
    uSun: gl.getUniformLocation(progSolid, "uSun"),
    uSky: gl.getUniformLocation(progSolid, "uSky"),
    uCam: gl.getUniformLocation(progSolid, "uCam"),
    uNight: gl.getUniformLocation(progSolid, "uNight")
  };
  const locTex = {
    aPos: gl.getAttribLocation(progTex, "aPos"),
    aUv: gl.getAttribLocation(progTex, "aUv"),
    uVP: gl.getUniformLocation(progTex, "uVP"),
    uTex: gl.getUniformLocation(progTex, "uTex"),
    uNight: gl.getUniformLocation(progTex, "uNight")
  };

  // ---------- Procedural Geometry Builder ----------
  function makeBuilder() {
    const day = [];
    const night = [];

    function pushTri(arr, a, b, c, n, col, neon) {
      const r = col[0] / 255, g = col[1] / 255, bl = col[2] / 255;
      arr.push(
        a[0], a[1], a[2], n[0], n[1], n[2], r, g, bl, neon,
        b[0], b[1], b[2], n[0], n[1], n[2], r, g, bl, neon,
        c[0], c[1], c[2], n[0], n[1], n[2], r, g, bl, neon
      );
    }

    function pushQuad(arr, a, b, c, d, n, col, neon) {
      pushTri(arr, a, b, c, n, col, neon);
      pushTri(arr, a, c, d, n, col, neon);
    }

    function box(cx, cy, cz, sx, sy, sz, col, yaw, nightCol, nightNeon, dayNeon) {
      const c = Math.cos(yaw || 0), s = Math.sin(yaw || 0);
      const tf = (x, y, z) => [cx + x * c + z * s, cy + y, cz - x * s + z * c];
      const nf = (x, y, z) => [x * c + z * s, y, -x * s + z * c];
      const hx = sx / 2, hy = sy / 2, hz = sz / 2;
      const V = [
        tf(-hx,-hy,-hz), tf(hx,-hy,-hz), tf(hx,hy,-hz), tf(-hx,hy,-hz),
        tf(-hx,-hy,hz),  tf(hx,-hy,hz),  tf(hx,hy,hz),  tf(-hx,hy,hz)
      ];
      const F = [
        [0,1,2,3, nf(0,0,-1)], [5,4,7,6, nf(0,0,1)], [4,0,3,7, nf(-1,0,0)],
        [1,5,6,2, nf(1,0,0)],  [3,2,6,7, nf(0,1,0)], [4,5,1,0, nf(0,-1,0)]
      ];
      const nc = nightCol || col;
      const dn = dayNeon ? 1 : 0;
      const nn = nightNeon ? 1 : dn;
      for (const f of F) {
        pushQuad(day, V[f[0]], V[f[1]], V[f[2]], V[f[3]], f[4], col, dn);
        pushQuad(night, V[f[0]], V[f[1]], V[f[2]], V[f[3]], f[4], nc, nn);
      }
    }

    function cyl(cx, cy, cz, diam, height, col, nightCol, nightNeon) {
      const N = 10, r = diam / 2, hy = height / 2;
      const nc = nightCol || col;
      const nn = nightNeon ? 1 : 0;
      for (let i = 0; i < N; i++) {
        const a0 = (2 * Math.PI * i) / N, a1 = (2 * Math.PI * (i + 1)) / N;
        const am = (a0 + a1) / 2;
        const x0 = cx + Math.cos(a0) * r, z0 = cz + Math.sin(a0) * r;
        const x1 = cx + Math.cos(a1) * r, z1 = cz + Math.sin(a1) * r;
        const nSide = [Math.cos(am), 0, Math.sin(am)];
        pushQuad(day, [x0, cy - hy, z0], [x1, cy - hy, z1], [x1, cy + hy, z1], [x0, cy + hy, z0], nSide, col, 0);
        pushQuad(night, [x0, cy - hy, z0], [x1, cy - hy, z1], [x1, cy + hy, z1], [x0, cy + hy, z0], nSide, nc, nn);
        pushTri(day, [cx, cy + hy, cz], [x0, cy + hy, z0], [x1, cy + hy, z1], [0, 1, 0], col, 0);
        pushTri(night, [cx, cy + hy, cz], [x0, cy + hy, z0], [x1, cy + hy, z1], [0, 1, 0], nc, nn);
      }
    }

    function ball(cx, cy, cz, diam, col, nightCol, nightNeon) {
      const r = diam / 2;
      const A = 8, B = 5;
      const nc = nightCol || col;
      const nn = nightNeon ? 1 : 0;
      const pt = (i, j) => {
        const th = (Math.PI * j) / B, ph = (2 * Math.PI * i) / A;
        return [Math.sin(th) * Math.cos(ph), Math.cos(th), Math.sin(th) * Math.sin(ph)];
      };
      for (let j = 0; j < B; j++) for (let i = 0; i < A; i++) {
        const q = [pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1)];
        const w = q.map((u) => [cx + u[0] * r, cy + u[1] * r, cz + u[2] * r]);
        const nx = (q[0][0] + q[2][0]) / 2, ny = (q[0][1] + q[2][1]) / 2, nz = (q[0][2] + q[2][2]) / 2;
        const len = Math.hypot(nx, ny, nz) || 1;
        const n = [nx / len, ny / len, nz / len];
        pushQuad(day, w[0], w[1], w[2], w[3], n, col, 0);
        pushQuad(night, w[0], w[1], w[2], w[3], n, nc, nn);
      }
    }

    function upload() {
      const bDay = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, bDay);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(day), gl.STATIC_DRAW);
      const bNight = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, bNight);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(night), gl.STATIC_DRAW);
      return { day: { buf: bDay, count: day.length / 10 }, night: { buf: bNight, count: night.length / 10 } };
    }

    return { box, cyl, ball, upload };
  }

  // ---------- Textures for 3D Signs ----------
  function makeSignQuad(cx, cy, cz, w, h, yaw, drawFn, cw, ch) {
    const cv = document.createElement("canvas");
    cv.width = cw || 512;
    cv.height = ch || 200;
    const ctx = cv.getContext("2d");
    ctx.clearRect(0, 0, cv.width, cv.height);
    drawFn(ctx, cv.width, cv.height);

    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, cv);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

    const c = Math.cos(yaw || 0), s = Math.sin(yaw || 0);
    const tf = (x, y, z) => [cx + x * c + z * s, cy + y, cz - x * s + z * c];
    const hw = w / 2, hh = h / 2;
    // Quad faces local +Z
    const TL = tf(-hw,  hh, 0);
    const TR = tf( hw,  hh, 0);
    const BL = tf(-hw, -hh, 0);
    const BR = tf( hw, -hh, 0);

    const verts = new Float32Array([
      TL[0], TL[1], TL[2], 0, 0,
      TR[0], TR[1], TR[2], 1, 0,
      BR[0], BR[1], BR[2], 1, 1,
      TL[0], TL[1], TL[2], 0, 0,
      BR[0], BR[1], BR[2], 1, 1,
      BL[0], BL[1], BL[2], 0, 1
    ]);
    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, verts, gl.STATIC_DRAW);
    return { buf, tex };
  }

  function fitText(ctx, text, x, y, maxW, maxH, color, weight) {
    let size = Math.max(12, Math.floor(maxH * 0.78));
    ctx.font = `${weight || 700} ${size}px Barlow, system-ui, sans-serif`;
    const m = ctx.measureText(text).width;
    if (m > maxW && m > 1) {
      size = Math.max(10, Math.floor(size * (maxW / m)));
      ctx.font = `${weight || 700} ${size}px Barlow, system-ui, sans-serif`;
    }
    ctx.fillStyle = color;
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillText(text, x, y);
  }

  // ---------- City Palettes ----------
  const PAL_WALLS = [[242,232,214],[228,236,242],[245,222,210],[226,238,224],[240,228,238],[244,238,218]];
  const PAL_ROOFS = [[178,74,62],[74,98,128],[66,118,86],[134,82,118],[184,116,58],[58,124,142]];
  const PAL_DOORS = [[118,68,42],[44,98,84],[144,54,54],[54,78,118],[156,104,42]];
  const PAL_SHIRTS = [[66,133,244],[234,88,12],[16,185,129],[168,85,247],[236,72,153],[245,158,11]];
  const GLASS_DAY = [150, 190, 215];
  const GLASS_NIGHT = [255, 218, 125];
  const LAMP_DAY = [228, 228, 214];
  const LAMP_NIGHT = [255, 226, 150];
  const SIGN_GREEN = [13, 92, 69];
  const SIGN_GRAY = [110, 116, 124];
  const WOOD = [110, 78, 52];
  const DARK = [44, 46, 52];
  const TRIM = [244, 240, 230];
  const STONE = [176, 174, 166];

  // ---------- Build One Follower House ----------
  function addHouse(B, signs, houseBoxes, row) {
    const tr = plotTransform(row.plot_number);
    const { cx, cz, yaw } = tr;
    const c = Math.cos(yaw), s = Math.sin(yaw);
    // Helper mapping house-local (lx, ly, lz) -> world; -Z faces the street!
    const W = (lx, ly, lz) => [cx + lx * c + lz * s, LAWN_TOP + ly, cz - lx * s + lz * c];
    const hBox = (lx, ly, lz, sx, sy, sz, col, nCol, nNeon) => {
      const p = W(lx, ly, lz);
      B.box(p[0], p[1], p[2], sx, sy, sz, col, yaw, nCol, nNeon, false);
    };
    const hCyl = (lx, ly, lz, d, h, col) => {
      const p = W(lx, ly, lz);
      B.cyl(p[0], p[1], p[2], d, h, col);
    };
    const hBall = (lx, ly, lz, d, col, nCol, nNeon) => {
      const p = W(lx, ly, lz);
      B.ball(p[0], p[1], p[2], d, col, nCol, nNeon);
    };
    const win = (lx, ly, lz, sx, sy, sz) => hBox(lx, ly, lz, sx, sy, sz, GLASS_DAY, GLASS_NIGHT, true);

    const wall = hashPick(row.plot_number, 1, PAL_WALLS);
    const roof = hashPick(row.plot_number, 2, PAL_ROOFS);
    const door = hashPick(row.plot_number, 3, PAL_DOORS);
    const style = Math.max(1, Math.min(6, Number(row.house_style) || 1));

    // Garden path
    hBox(0, 0.1, -14.5, 4.2, 0.2, 10, [192, 188, 176]);

    // 6 distinct house styles matching 6-HouseBuilder.lua
    if (style === 1) {
      // Cozy cottage
      hBox(0, 4.5, 1, 18, 9, 14, wall);
      hBox(0, 9.6, 1, 20.5, 1.4, 16.5, roof);
      hBox(0, 11.2, 1, 15.5, 2.0, 12.5, roof);
      hBox(0, 12.8, 1, 10.0, 1.4, 8.5, roof);
      hBox(5.5, 12.6, 3, 2.2, 4.5, 2.2, [152, 82, 72]);
      hBox(0, 3.3, -6.1, 3.4, 6.4, 0.4, door);
      win(-5.4, 4.8, -6.1, 3.2, 2.8, 0.35);
      win(5.4, 4.8, -6.1, 3.2, 2.8, 0.35);
      win(-9.1, 4.8, 1, 0.35, 2.8, 4.4);
      win(9.1, 4.8, 1, 0.35, 2.8, 4.4);
    } else if (style === 2) {
      // Modern box
      hBox(-2, 4.5, 2, 18, 9, 14, [238, 240, 244]);
      hBox(2, 10.6, 3, 14, 5.2, 11, DARK);
      hBox(-2, 9.3, 2, 19.2, 0.8, 15.2, DARK);
      hBox(2, 13.4, 3, 15.2, 0.7, 12.2, TRIM);
      hBox(-3.5, 3.5, -5.1, 3.4, 6.8, 0.4, door);
      win(2.8, 4.6, -5.1, 5.8, 3.6, 0.35);
      win(2.0, 10.6, -2.6, 7.6, 2.8, 0.35);
      win(-11.1, 4.6, 2, 0.35, 3.6, 6.0);
    } else if (style === 3) {
      // Townhouse
      hBox(0, 7.2, 1, 15, 14.4, 14, [186, 104, 82]);
      hBox(0, 14.9, 1, 16.4, 1.1, 15.2, DARK);
      hBox(0, 15.8, 1, 15.4, 1.0, 14.2, TRIM);
      hBox(0, 3.4, -6.1, 3.2, 6.4, 0.4, door);
      hBox(0, 0.5, -7.2, 4.8, 1.0, 2.2, STONE);
      win(-4.5, 4.5, -6.1, 2.8, 3.0, 0.35);
      win(4.5, 4.5, -6.1, 2.8, 3.0, 0.35);
      win(-4.5, 10.5, -6.1, 2.8, 3.0, 0.35);
      win(0, 10.5, -6.1, 2.8, 3.0, 0.35);
      win(4.5, 10.5, -6.1, 2.8, 3.0, 0.35);
    } else if (style === 4) {
      // Farmhouse + silo
      hBox(-1, 4.8, 1, 20, 9.6, 14, [242, 236, 224]);
      hBox(-1, 10.4, 1, 22, 1.8, 16, [74, 114, 78]);
      hBox(-1, 12.2, 1, 16, 2.0, 11.5, [74, 114, 78]);
      // Front porch
      hBox(-1, 0.5, -7.6, 18, 1.0, 3.4, WOOD);
      hBox(-1, 7.6, -7.6, 18.6, 0.6, 3.8, [74, 114, 78]);
      hBox(-8.5, 4.0, -9.0, 0.7, 7.0, 0.7, TRIM);
      hBox(6.5, 4.0, -9.0, 0.7, 7.0, 0.7, TRIM);
      // Silo
      hCyl(12.2, 7.0, 2.5, 5.8, 14, [182, 68, 58]);
      hBall(12.2, 14.2, 2.5, 5.8, STONE);
      hBox(-1, 3.6, -6.1, 3.4, 6.4, 0.4, door);
      win(-6.5, 5.0, -6.1, 3.2, 2.8, 0.35);
      win(4.5, 5.0, -6.1, 3.2, 2.8, 0.35);
    } else if (style === 5) {
      // Tall tower
      hBox(0, 11.5, 1, 13, 23, 13, wall);
      hBox(0, 23.6, 1, 15, 1.2, 15, roof);
      hBox(0, 25.4, 1, 10.5, 2.4, 10.5, roof);
      hBox(0, 27.6, 1, 5.2, 2.2, 5.2, roof);
      hBox(0, 3.4, -5.6, 3.2, 6.4, 0.4, door);
      for (const y of [4.8, 11.2, 17.6]) {
        win(-3.4, y, -5.6, 2.5, 3.0, 0.35);
        win(3.4, y, -5.6, 2.5, 3.0, 0.35);
        win(-6.6, y, 1, 0.35, 3.0, 3.2);
        win(6.6, y, 1, 0.35, 3.0, 3.2);
      }
    } else {
      // Seaside villa
      hBox(0, 4.2, 1, 22, 8.4, 14, [246, 234, 214]);
      hBox(0, 8.9, 1, 24, 1.1, 16, [212, 108, 76]);
      hBox(0, 10.1, 1, 16, 1.4, 11, [212, 108, 76]);
      hBox(0, 3.2, -6.1, 3.6, 6.2, 0.4, [42, 142, 164]);
      win(-6.4, 4.4, -6.1, 4.2, 3.0, 0.35);
      win(6.4, 4.4, -6.1, 4.2, 3.0, 0.35);
      // Mini palm tree in yard
      hCyl(-13.5, 4.5, -6, 1.1, 9, [150, 112, 78]);
      hBox(-13.5, 9.2, -6, 7.5, 0.7, 1.6, [66, 156, 78]);
      hBox(-13.5, 9.2, -6, 1.6, 0.7, 7.5, [76, 168, 82]);
    }

    // Yard tree + streetlamp
    if (style !== 6) {
      hCyl(-13.5, 3.0, -4, 1.2, 6, WOOD);
      hBall(-13.5, 7.2, -4, 6.0, [68, 134, 72]);
    }
    hCyl(13.5, 4.8, -14, 0.55, 9.6, DARK);
    hBall(13.5, 9.8, -14, 1.6, LAMP_DAY, LAMP_NIGHT, true);

    // Blocky follower avatar standing beside front path
    const shirt = hashPick(row.plot_number, 5, PAL_SHIRTS);
    const pants = [52, 68, 92];
    const skin = [245, 205, 165];
    hBox(4.3, 1.0, -10.5, 0.85, 2.0, 0.85, pants);
    hBox(5.3, 1.0, -10.5, 0.85, 2.0, 0.85, pants);
    hBox(4.8, 3.0, -10.5, 1.9, 2.0, 1.0, shirt);
    hBox(3.4, 3.0, -10.5, 0.75, 1.9, 0.8, skin);
    hBox(6.2, 3.0, -10.5, 0.75, 1.9, 0.8, skin);
    hBox(4.8, 4.7, -10.5, 1.25, 1.25, 1.25, skin);

    // Yard @name sign facing the street (-Z)
    hBox(-6.5, 2.2, -16.5, 0.45, 4.4, 0.45, WOOD);
    hBox(-6.5, 4.3, -16.5, 9.2, 2.4, 0.4, SIGN_GREEN);
    const sp = W(-6.5, 4.3, -16.78);
    signs.push(
      makeSignQuad(sp[0], sp[1], sp[2], 9.0, 2.2, yaw + Math.PI, (ctx, w, h) => {
        fitText(ctx, "@" + row.display_name, w / 2, h / 2, w * 0.92, h * 0.78, "#ffffff", 700);
      }, 384, 96)
    );

    // Bounding box for raycast clicking
    houseBoxes.push({
      row,
      cx, cz, yaw,
      min: [cx - 18, 0, cz - 18],
      max: [cx + 18, style === 5 ? 29 : 16, cz + 18]
    });
  }

  // ---------- Milestone Districts (Beach +Z, Hill +X, Park -Z) ----------
  function addDistricts(B, signs, half, activeCount, previewAll) {
    const isOpen = (at) => previewAll || activeCount >= at;

    // 1. Beach (+Z)
    if (isOpen(100)) {
      const z0 = half;
      B.box(0, 0.15, z0 + 48, 280, 0.3, 96, [238, 214, 160]);       // dry sand
      B.box(0, 0.05, z0 + 106, 280, 0.25, 22, [214, 188, 136]);     // wet sand
      B.box(0, -0.1, z0 + 160, 290, 0.3, 92, [58, 150, 210]);       // sea
      // Pier
      B.box(0, 1.4, z0 + 115, 14, 0.8, 92, [160, 114, 72]);
      for (let pz = z0 + 78; pz <= z0 + 154; pz += 18) {
        B.cyl(-5.8, 0.6, pz, 1.2, 3.2, WOOD);
        B.cyl(5.8, 0.6, pz, 1.2, 3.2, WOOD);
      }
      // Beach umbrellas & palm trees
      const uCols = [[222,70,70],[250,200,60],[60,130,220],[245,140,50],[70,180,140],[200,90,200]];
      for (let i = 0; i < 6; i++) {
        const ux = -95 + i * 38 + (i >= 3 ? 16 : 0);
        const uz = z0 + 46 + (i % 2) * 18;
        B.cyl(ux, 4.0, uz, 0.5, 8, TRIM);
        B.box(ux, 8.2, uz, 8.5, 0.9, 8.5, uCols[i]);
      }
      for (const px of [-110, -52, 52, 110]) {
        const pz = z0 + 22;
        B.cyl(px, 7.5, pz, 1.5, 15, [150, 112, 78]);
        B.box(px, 15.2, pz, 12, 0.8, 2.2, [58, 150, 72]);
        B.box(px, 15.2, pz, 2.2, 0.8, 12, [84, 172, 84]);
      }
      // Entrance sign
      B.box(-18, 4.2, z0 + 8, 14, 4.2, 0.5, SIGN_GREEN);
      B.box(-23, 2.2, z0 + 8, 0.6, 4.4, 0.6, WOOD);
      B.box(-13, 2.2, z0 + 8, 0.6, 4.4, 0.6, WOOD);
      signs.push(makeSignQuad(-18, 4.2, z0 + 7.65, 13.6, 3.8, Math.PI, (ctx, w, h) => {
        fitText(ctx, "BEACH", w / 2, h * 0.36, w * 0.9, h * 0.45, "#ffffff", 700);
        fitText(ctx, "Opened at 100 followers!", w / 2, h * 0.74, w * 0.9, h * 0.25, "#aaffbe", 600);
      }, 420, 140));
    }

    // 2. Hill (+X)
    if (isOpen(500)) {
      const x0 = half;
      B.box(x0 + 62, 0.2, 0, 124, 0.4, 210, [92, 148, 82]);
      // Terraced climbable hill
      const tiers = [
        [100, 140, 4], [80, 112, 8], [62, 88, 12], [46, 66, 16], [32, 46, 20], [20, 28, 24]
      ];
      for (const [sx, sz, h] of tiers) {
        B.box(x0 + 68, h / 2, 0, sx, h, sz, [86, 142, 76]);
      }
      // Steps up front
      for (let i = 0; i < 12; i++) {
        B.box(x0 + 18 + i * 3.5, 1 + i * 2.0, 0, 4.2, 2.0, 9, STONE);
      }
      // Summit flag & lamps
      B.cyl(x0 + 68, 32, -6, 0.6, 16, TRIM);
      B.box(x0 + 72.5, 38, -6, 8.5, 4.5, 0.3, [222, 70, 70]);
      for (const lz of [-10, 10]) {
        B.cyl(x0 + 60, 28, lz, 0.5, 8, DARK);
        B.ball(x0 + 60, 32.3, lz, 1.6, LAMP_DAY, LAMP_NIGHT, true);
      }
      B.box(x0 + 8, 4.2, -16, 0.5, 4.2, 14, SIGN_GREEN);
      signs.push(makeSignQuad(x0 + 7.65, 4.2, -16, 13.6, 3.8, -Math.PI / 2, (ctx, w, h) => {
        fitText(ctx, "HILL", w / 2, h * 0.36, w * 0.9, h * 0.45, "#ffffff", 700);
        fitText(ctx, "Opened at 500 followers!", w / 2, h * 0.74, w * 0.9, h * 0.25, "#aaffbe", 600);
      }, 420, 140));
    }

    // 3. Park (-Z)
    if (isOpen(1000)) {
      const z0 = -half;
      B.box(0, 0.2, z0 - 65, 220, 0.4, 130, [94, 154, 86]);
      // Stone cross paths + center fountain
      B.box(0, 0.45, z0 - 65, 12, 0.2, 120, [206, 200, 186]);
      B.box(0, 0.45, z0 - 65, 170, 0.2, 10, [206, 200, 186]);
      B.cyl(0, 1.3, z0 - 65, 22, 1.8, STONE);
      B.cyl(0, 1.6, z0 - 65, 19, 1.5, [70, 160, 210]);
      B.cyl(0, 4.2, z0 - 65, 4.5, 6.2, STONE);
      B.ball(0, 8.2, z0 - 65, 3.6, [180, 232, 255], [140, 210, 255], true);
      // Pond
      B.cyl(-55, 0.38, z0 - 84, 34, 0.3, [70, 160, 210]);
      // Park trees & lamps
      for (const [tx, tz] of [[-78,-35],[-34,-34],[34,-34],[78,-35],[-80,-96],[44,-92],[82,-92]]) {
        B.cyl(tx, 4.0, z0 + tz, 1.5, 8, WOOD);
        B.ball(tx, 9.6, z0 + tz, 8.5, [64, 136, 72]);
      }
      for (const [lx, lz] of [[-12,-24],[12,-24],[-12,-104],[12,-104]]) {
        B.cyl(lx, 4.8, z0 + lz, 0.55, 9.6, DARK);
        B.ball(lx, 9.9, z0 + lz, 1.6, LAMP_DAY, LAMP_NIGHT, true);
      }
      B.box(-16, 4.2, z0 - 8, 14, 4.2, 0.5, SIGN_GREEN);
      signs.push(makeSignQuad(-16, 4.2, z0 - 7.65, 13.6, 3.8, 0, (ctx, w, h) => {
        fitText(ctx, "PARK", w / 2, h * 0.36, w * 0.9, h * 0.45, "#ffffff", 700);
        fitText(ctx, "Opened at 1,000 followers!", w / 2, h * 0.74, w * 0.9, h * 0.25, "#aaffbe", 600);
      }, 420, 140));
    }
  }

  // ---------- Scene State ----------
  let followers = [];
  let seenIds = new Set();
  let lastVersion = null;
  let isLive = false;
  let isNight = false;
  let previewDistricts = false;
  let cityHalf = 260;

  let meshCity = null;
  let meshDistricts = null;
  let signsCity = [];
  let signsDistricts = [];
  let houseBoxes = [];

  function freeSignQuads(list) {
    for (const q of list) {
      gl.deleteBuffer(q.buf);
      gl.deleteTexture(q.tex);
    }
    list.length = 0;
  }

  function freeMesh(pair) {
    if (!pair) return;
    gl.deleteBuffer(pair.day.buf);
    gl.deleteBuffer(pair.night.buf);
  }

  function captionFor(count) {
    let prev = 0;
    for (const m of MILESTONES) {
      if (count < m.at) {
        const frac = Math.max(0, Math.min(1, (count - prev) / Math.max(1, m.at - prev)));
        return {
          text: `${m.label} opens at ${formatNumber(m.at)} followers - ${formatNumber(m.at - count)} to go`,
          frac
        };
      }
      prev = m.at;
    }
    return { text: "Every district is open!", frac: 1 };
  }

  function rebuildWorld() {
    freeMesh(meshCity);
    freeMesh(meshDistricts);
    freeSignQuads(signsCity);
    freeSignQuads(signsDistricts);
    houseBoxes = [];

    const maxPlot = followers.reduce((m, r) => Math.max(m, r.plot_number), 0);
    const rings = ringsForPlots(Math.max(48, maxPlot + 12));
    const span = (2 * rings + 1) * PITCH;
    cityHalf = span / 2;

    const B = makeBuilder();

    // Outer grass + road slab
    B.box(0, -0.45, 0, span + OUTER_MARGIN * 2, 0.5, span + OUTER_MARGIN * 2, [96, 150, 84]);
    B.box(0, -0.1, 0, span, 0.22, span, [58, 60, 64]);

    // Town square (0, 0)
    B.box(0, SIDEWALK_TOP / 2, 0, PAD, SIDEWALK_TOP, PAD, [205, 190, 160]);

    // Empty plots + sidewalks in spiral
    const totalPlots = 4 * rings * (rings + 1);
    for (let p = 1; p <= totalPlots; p++) {
      const [gx, gz] = cellOf(p);
      const r = ringOf(p);
      const px = gx * PITCH, pz = gz * PITCH;
      const swCol = r <= OLD_TOWN_RINGS ? [172, 148, 120] : [196, 196, 190];
      const lawnCol = (gx + gz) % 2 === 0 ? [112, 168, 92] : [104, 160, 86];
      B.box(px, SIDEWALK_TOP / 2, pz, PAD, SIDEWALK_TOP, PAD, swCol);
      B.box(px, LAWN_TOP / 2, pz, LOT, LAWN_TOP, LOT, lawnCol);
    }

    // Welcome sign in Town Square
    B.box(-6.8, 3.2, -7.5, 0.7, 6.4, 0.7, WOOD);
    B.box(6.8, 3.2, -7.5, 0.7, 6.4, 0.7, WOOD);
    B.box(0, 6.4, -7.5, 16.5, 5.2, 0.6, SIGN_GREEN);
    signsCity.push(makeSignQuad(0, 6.4, -7.12, 16.0, 4.8, 0, (ctx, w, h) => {
      fitText(ctx, "FOLLOWER CITY", w / 2, h * 0.36, w * 0.92, h * 0.44, "#ffffff", 700);
      fitText(ctx, "Follow to get your own house!", w / 2, h * 0.74, w * 0.92, h * 0.24, "#d4ffe4", 600);
    }, 512, 160));

    // Giant Overhead Follower Board (double-sided)
    const count = followers.length;
    const cap = captionFor(count);
    B.box(-11, 6.3, 0, 1.5, 12.6, 1.5, [60, 66, 74]);
    B.box(11, 6.3, 0, 1.5, 12.6, 1.5, [60, 66, 74]);
    B.box(-11, 0.9, 0, 3.0, 1.0, 3.0, [48, 52, 58]);
    B.box(11, 0.9, 0, 3.0, 1.0, 3.0, [48, 52, 58]);
    B.box(0, 18.5, 0, 26.8, 11.4, 1.2, [14, 26, 36]);
    B.box(0, 24.4, 0, 27.6, 0.7, 1.6, [46, 204, 150], 0, [46, 204, 150], true, true);
    B.box(0, 12.6, 0, 27.6, 0.7, 1.6, [46, 204, 150], 0, [46, 204, 150], true, true);

    const drawBoard = (ctx, w, h) => {
      fitText(ctx, "FOLLOWERS", w / 2, h * 0.16, w * 0.9, h * 0.18, "#2ecc96", 700);
      fitText(ctx, formatNumber(count), w / 2, h * 0.46, w * 0.9, h * 0.44, "#ffd65a", 700);
      // Progress bar
      const bx = w * 0.1, by = h * 0.70, bw = w * 0.8, bh = h * 0.08;
      ctx.fillStyle = "#2a3a48";
      ctx.fillRect(bx, by, bw, bh);
      ctx.fillStyle = "#2ecc96";
      ctx.fillRect(bx, by, Math.max(8, bw * cap.frac), bh);
      fitText(ctx, cap.text, w / 2, h * 0.88, w * 0.92, h * 0.14, "#becdd7", 600);
    };
    signsCity.push(makeSignQuad(0, 18.5, 0.7, 25.8, 10.6, 0, drawBoard, 520, 220));
    signsCity.push(makeSignQuad(0, 18.5, -0.7, 25.8, 10.6, Math.PI, drawBoard, 520, 220));

    // District Signpost in Town Square (-13, 4)
    B.cyl(-13, 6.1, 4, 0.9, 11.4, WOOD);
    const dirs = [
      { m: MILESTONES[0], dx: 0, dz: 1, yaw: Math.PI / 2, y: 5.6 },
      { m: MILESTONES[1], dx: 1, dz: 0, yaw: 0,           y: 7.8 },
      { m: MILESTONES[2], dx: 0, dz: -1, yaw: -Math.PI / 2, y: 10.0 }
    ];
    for (const d of dirs) {
      const open = previewDistricts || count >= d.m.at;
      const col = open ? SIGN_GREEN : SIGN_GRAY;
      const sx = -13 + d.dx * 4.5, sz = 4 + d.dz * 4.5;
      B.box(sx, d.y, sz, 8.6, 1.7, 0.35, col, d.yaw);
      const qx = sx + Math.sin(d.yaw) * 0.25;
      const qz = sz + Math.cos(d.yaw) * 0.25;
      signsCity.push(makeSignQuad(qx, d.y, qz, 8.2, 1.55, d.yaw, (ctx, w, h) => {
        fitText(ctx, d.m.name.toUpperCase(), w / 2, h * 0.36, w * 0.9, h * 0.5, "#ffffff", 700);
        fitText(ctx, open ? "OPEN - this way!" : `opens at ${d.m.at} followers`, w / 2, h * 0.76, w * 0.9, h * 0.3, open ? "#aaffbe" : "#e2e2e2", 600);
      }, 320, 72));
    }

    // Build all follower houses
    for (const row of followers) addHouse(B, signsCity, houseBoxes, row);
    meshCity = B.upload();

    // Build districts separately
    const BD = makeBuilder();
    addDistricts(BD, signsDistricts, cityHalf, count, previewDistricts);
    meshDistricts = BD.upload();

    updateStatusBar();
  }

  function updateStatusBar() {
    const dot = $("live-dot");
    const count = followers.length;
    const label = `${formatNumber(count)} follower${count === 1 ? "" : "s"} in the city`;
    if (isLive) {
      dot.classList.remove("demo");
      $("status-count").textContent = `${label} • Live from Supabase`;
    } else {
      dot.classList.add("demo");
      $("status-count").textContent = `${label} • Sample preview`;
    }
  }

  // ---------- Live Supabase Fetching (read-only, public_followers only) ----------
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

  async function supaGet(cfg, pathAndQuery) {
    const headers = { Accept: "application/json", apikey: cfg.key };
    if (cfg.key.startsWith("eyJ")) headers.Authorization = "Bearer " + cfg.key;
    const res = await fetch(cfg.url + pathAndQuery, { headers });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return res.json();
  }

  async function syncFromSupabase(cfg, firstRun) {
    try {
      // Lightweight version check first (same as Roblox game)
      let version = null;
      try {
        const verRows = await supaGet(cfg, "/rest/v1/public_city_version?select=total,max_plot,version");
        if (Array.isArray(verRows) && verRows[0]) {
          version = `${verRows[0].total}|${verRows[0].max_plot}|${verRows[0].version}`;
        }
      } catch (_) {
        // Optional view missing — fall through to full fetch
      }
      if (!firstRun && version && version === lastVersion) return;

      const all = [];
      let afterPlot = 0;
      for (let page = 0; page < MAX_PAGES; page++) {
        const chunk = await supaGet(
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
      isLive = true;
      rebuildWorld();

      if (newcomers.length === 1) {
        showToast(`Welcome, ${newcomers[0]}! The city now has ${formatNumber(followers.length)} followers.`);
      } else if (newcomers.length > 1) {
        showToast(`Welcome, ${newcomers[0]} and ${newcomers.length - 1} more! The city now has ${formatNumber(followers.length)} followers.`);
      }
    } catch (_) {
      if (firstRun) {
        followers = SAMPLE_FOLLOWERS;
        isLive = false;
        rebuildWorld();
      }
    }
  }

  // ---------- Camera & Controls ----------
  const cam = { x: 4, y: 10, z: 38, yaw: 0.1, pitch: 0.12 };

  function setPreset(name, btnId) {
    const h = cityHalf;
    const map = {
      spawn:  { x: 4,      y: 10,  z: 38,     yaw: 0.1,           pitch: 0.12 },
      street: { x: 26,     y: 8,   z: 34,     yaw: 0.55,          pitch: -0.04 },
      beach:  { x: 0,      y: 18,  z: h - 30, yaw: Math.PI,       pitch: -0.10 },
      hill:   { x: h - 30, y: 20,  z: 0,      yaw: -Math.PI / 2,  pitch: 0.05 },
      park:   { x: 0,      y: 16,  z: -h + 30,yaw: 0,             pitch: -0.08 },
      bird:   { x: 135,    y: 155, z: 160,    yaw: 0.68,          pitch: -0.72 }
    };
    if ((name === "beach" || name === "hill" || name === "park") && !previewDistricts) {
      const need = name === "beach" ? 100 : name === "hill" ? 500 : 1000;
      if (followers.length < need) {
        previewDistricts = true;
        $("btn-districts").classList.add("active");
        $("btn-districts").textContent = "Districts: Preview";
        rebuildWorld();
      }
    }
    Object.assign(cam, map[name]);
    for (const id of ["btn-spawn", "btn-street", "btn-beach", "btn-hill", "btn-park", "btn-bird"]) {
      $(id).classList.toggle("active", id === btnId);
    }
  }

  $("btn-spawn").onclick = () => setPreset("spawn", "btn-spawn");
  $("btn-street").onclick = () => setPreset("street", "btn-street");
  $("btn-beach").onclick = () => setPreset("beach", "btn-beach");
  $("btn-hill").onclick = () => setPreset("hill", "btn-hill");
  $("btn-park").onclick = () => setPreset("park", "btn-park");
  $("btn-bird").onclick = () => setPreset("bird", "btn-bird");

  $("btn-night").onclick = (e) => {
    isNight = !isNight;
    e.target.textContent = isNight ? "Night" : "Day";
    e.target.classList.toggle("active", isNight);
  };
  $("btn-districts").onclick = (e) => {
    previewDistricts = !previewDistricts;
    e.target.textContent = previewDistricts ? "Districts: Preview" : "Preview Districts";
    e.target.classList.toggle("active", previewDistricts);
    rebuildWorld();
  };
  $("card-close").onclick = () => $("card").classList.remove("open");

  function openCard(row) {
    $("card-name").textContent = "@" + row.display_name;
    $("card-joined").textContent = formatDate(row.created_at);
    $("card-plot").textContent = "#" + row.plot_number;
    $("card-style").textContent = STYLE_NAMES[(row.house_style || 1) - 1] || STYLE_NAMES[0];
    $("card").classList.add("open");
  }

  // Search bar: fly straight to a follower's house
  $("find-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const raw = $("find-input").value.trim().replace(/^@+/, "").replace(/^#+/, "").toLowerCase();
    if (!raw) return;
    const match = houseBoxes.find((hb) =>
      hb.row.display_name === raw ||
      String(hb.row.plot_number) === raw ||
      hb.row.display_name.includes(raw)
    );
    if (!match) {
      showToast(`No house found for "${raw}".`);
      return;
    }
    const tr = plotTransform(match.row.plot_number);
    // Stand on the street right in front of their house facing the door
    cam.x = tr.cx + tr.fx * 34;
    cam.z = tr.cz + tr.fz * 34;
    cam.y = 10.5;
    cam.yaw = Math.atan2(tr.fx, tr.fz);
    cam.pitch = -0.07;
    openCard(match.row);
    $("find-input").blur();
  });

  // Keyboard & D-pad
  const keys = new Set();
  window.addEventListener("keydown", (e) => {
    if (document.activeElement && document.activeElement.tagName === "INPUT") return;
    keys.add(e.code);
  });
  window.addEventListener("keyup", (e) => keys.delete(e.code));
  document.querySelectorAll(".dpad button").forEach((b) => {
    const code = b.dataset.key;
    b.addEventListener("pointerdown", () => keys.add(code));
    b.addEventListener("pointerup", () => keys.delete(code));
    b.addEventListener("pointerleave", () => keys.delete(code));
    b.addEventListener("pointercancel", () => keys.delete(code));
  });

  let dragging = false, moved = false, lastX = 0, lastY = 0;
  canvas.addEventListener("pointerdown", (e) => {
    dragging = true; moved = false; lastX = e.clientX; lastY = e.clientY;
  });
  window.addEventListener("pointerup", (e) => {
    if (dragging && !moved) pickHouse(e.clientX, e.clientY);
    dragging = false;
  });
  window.addEventListener("pointermove", (e) => {
    if (!dragging) return;
    const dx = e.clientX - lastX, dy = e.clientY - lastY;
    if (Math.hypot(dx, dy) > 4) moved = true;
    lastX = e.clientX; lastY = e.clientY;
    cam.yaw -= dx * 0.0055;
    cam.pitch = Math.max(-1.35, Math.min(1.2, cam.pitch - dy * 0.0055));
  });
  canvas.addEventListener("wheel", (e) => {
    e.preventDefault();
    cam.y = Math.max(4, Math.min(260, cam.y + Math.sign(e.deltaY) * 5));
  }, { passive: false });

  // ---------- Matrix & Raycast ----------
  function perspective(fov, aspect, near, far) {
    const f = 1 / Math.tan(fov / 2), nf = 1 / (near - far);
    return new Float32Array([
      f / aspect, 0, 0, 0,
      0, f, 0, 0,
      0, 0, (far + near) * nf, -1,
      0, 0, 2 * far * near * nf, 0
    ]);
  }
  function lookMat(cx, cy, cz, yaw, pitch) {
    const cp = Math.cos(pitch), sp = Math.sin(pitch);
    const sy = Math.sin(yaw), cyw = Math.cos(yaw);
    const fx = -sy * cp, fy = sp, fz = -cyw * cp;
    const rx = cyw, ry = 0, rz = -sy;
    const ux = ry * fz - rz * fy, uy = rz * fx - rx * fz, uz = rx * fy - ry * fx;
    return new Float32Array([
      rx, ux, -fx, 0,
      ry, uy, -fy, 0,
      rz, uz, -fz, 0,
      -(rx * cx + ry * cy + rz * cz),
      -(ux * cx + uy * cy + uz * cz),
      (fx * cx + fy * cy + fz * cz), 1
    ]);
  }
  function mul4(a, b) {
    const o = new Float32Array(16);
    for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) {
      o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3];
    }
    return o;
  }

  function pickHouse(clientX, clientY) {
    const rect = canvas.getBoundingClientRect();
    const nx = ((clientX - rect.left) / rect.width) * 2 - 1;
    const ny = 1 - ((clientY - rect.top) / rect.height) * 2;
    const t = Math.tan((55 * Math.PI) / 360);
    const dx = nx * (rect.width / Math.max(1, rect.height)) * t, dy = ny * t, dz = -1;
    const cp = Math.cos(cam.pitch), sp = Math.sin(cam.pitch);
    const sy = Math.sin(cam.yaw), cyw = Math.cos(cam.yaw);
    const fx = -sy * cp, fy = sp, fz = -cyw * cp;
    const rx = cyw, ry = 0, rz = -sy;
    const ux = ry * fz - rz * fy, uy = rz * fx - rx * fz, uz = rx * fy - ry * fx;
    const vx = rx * dx + ux * dy - fx * dz;
    const vy = ry * dx + uy * dy - fy * dz;
    const vz = rz * dx + uz * dy - fz * dz;
    const vl = Math.hypot(vx, vy, vz) || 1;
    const dir = [vx / vl, vy / vl, vz / vl];
    const orig = [cam.x, cam.y, cam.z];

    let best = null, bestT = 260;
    for (const hb of houseBoxes) {
      let tmin = 0, tmax = bestT;
      for (let i = 0; i < 3; i++) {
        const inv = 1 / (dir[i] || 1e-9);
        let t1 = (hb.min[i] - orig[i]) * inv, t2 = (hb.max[i] - orig[i]) * inv;
        if (t1 > t2) { const tmp = t1; t1 = t2; t2 = tmp; }
        tmin = Math.max(tmin, t1);
        tmax = Math.min(tmax, t2);
      }
      if (tmax >= tmin && tmin < bestT) { bestT = tmin; best = hb.row; }
    }
    if (best) openCard(best);
  }

  function drawSolid(mesh) {
    if (!mesh || !mesh.count) return;
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh.buf);
    gl.enableVertexAttribArray(locSolid.aPos);
    gl.vertexAttribPointer(locSolid.aPos, 3, gl.FLOAT, false, 40, 0);
    gl.enableVertexAttribArray(locSolid.aNorm);
    gl.vertexAttribPointer(locSolid.aNorm, 3, gl.FLOAT, false, 40, 12);
    gl.enableVertexAttribArray(locSolid.aCol);
    gl.vertexAttribPointer(locSolid.aCol, 3, gl.FLOAT, false, 40, 24);
    gl.enableVertexAttribArray(locSolid.aNeon);
    gl.vertexAttribPointer(locSolid.aNeon, 1, gl.FLOAT, false, 40, 36);
    gl.drawArrays(gl.TRIANGLES, 0, mesh.count);
  }

  function drawSigns(list) {
    for (const q of list) {
      gl.bindTexture(gl.TEXTURE_2D, q.tex);
      gl.bindBuffer(gl.ARRAY_BUFFER, q.buf);
      gl.enableVertexAttribArray(locTex.aPos);
      gl.vertexAttribPointer(locTex.aPos, 3, gl.FLOAT, false, 20, 0);
      gl.enableVertexAttribArray(locTex.aUv);
      gl.vertexAttribPointer(locTex.aUv, 2, gl.FLOAT, false, 20, 12);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
    }
  }

  // ---------- Main Loop ----------
  let prev = performance.now();
  function frame(now) {
    const dt = Math.min(0.05, (now - prev) / 1000);
    prev = now;

    const speed = (keys.has("ShiftLeft") || keys.has("ShiftRight") ? 96 : 44) * dt;
    const fx = -Math.sin(cam.yaw), fz = -Math.cos(cam.yaw);
    const rx = Math.cos(cam.yaw), rz = -Math.sin(cam.yaw);
    if (keys.has("KeyW") || keys.has("ArrowUp"))    { cam.x += fx * speed; cam.z += fz * speed; }
    if (keys.has("KeyS") || keys.has("ArrowDown"))  { cam.x -= fx * speed; cam.z -= fz * speed; }
    if (keys.has("KeyD") || keys.has("ArrowRight")) { cam.x += rx * speed; cam.z += rz * speed; }
    if (keys.has("KeyA") || keys.has("ArrowLeft"))  { cam.x -= rx * speed; cam.z -= rz * speed; }
    if (keys.has("KeyE") || keys.has("Space"))      { cam.y = Math.min(260, cam.y + speed * 0.7); }
    if (keys.has("KeyQ"))                           { cam.y = Math.max(4, cam.y - speed * 0.7); }

    const dpr = Math.min(2, window.devicePixelRatio || 1);
    const w = Math.floor(canvas.clientWidth * dpr), h = Math.floor(canvas.clientHeight * dpr);
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
    gl.viewport(0, 0, w, h);

    const sky = isNight ? [0.06, 0.09, 0.19] : [0.55, 0.78, 0.96];
    gl.clearColor(sky[0], sky[1], sky[2], 1);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.enable(gl.DEPTH_TEST);
    gl.disable(gl.BLEND);

    const vp = mul4(
      perspective((55 * Math.PI) / 180, w / Math.max(1, h), 0.5, 2200),
      lookMat(cam.x, cam.y, cam.z, cam.yaw, cam.pitch)
    );

    gl.useProgram(progSolid);
    gl.uniformMatrix4fv(locSolid.uVP, false, vp);
    const sl = Math.hypot(0.45, 0.78, 0.35);
    gl.uniform3f(locSolid.uSun, 0.45 / sl, 0.78 / sl, 0.35 / sl);
    gl.uniform3fv(locSolid.uSky, sky);
    gl.uniform3f(locSolid.uCam, cam.x, cam.y, cam.z);
    gl.uniform1f(locSolid.uNight, isNight ? 1.0 : 0.0);

    if (meshCity) drawSolid(isNight ? meshCity.night : meshCity.day);
    if (meshDistricts) drawSolid(isNight ? meshDistricts.night : meshDistricts.day);

    gl.useProgram(progTex);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.uniformMatrix4fv(locTex.uVP, false, vp);
    gl.uniform1f(locTex.uNight, isNight ? 1.0 : 0.0);
    gl.activeTexture(gl.TEXTURE0);
    gl.uniform1i(locTex.uTex, 0);

    drawSigns(signsCity);
    drawSigns(signsDistricts);

    requestAnimationFrame(frame);
  }

  // ---------- Boot ----------
  (async function boot() {
    const cfg = getConfig();
    if (cfg) {
      await syncFromSupabase(cfg, true);
      setInterval(() => syncFromSupabase(cfg, false), POLL_MS);
    } else {
      followers = SAMPLE_FOLLOWERS;
      isLive = false;
      rebuildWorld();
    }
    $("loading").style.display = "none";
    requestAnimationFrame(frame);
  })();
})();
