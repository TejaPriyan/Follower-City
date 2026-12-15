// Draws the dumped districts with the same tiny software renderer and saves PNG sheets.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const DIR = __dirname;
const data = JSON.parse(fs.readFileSync(path.join(DIR, 'plaza.json'), 'utf8'));
const PAGE = `<!doctype html><meta charset="utf-8"><body style="margin:0;background:#111"><canvas id="c"></canvas>
<script>
const SS = 2;                       // supersampling
const VW = 460, VH = 360;           // one view, in output pixels

function v3(x, y, z) { return [x, y, z]; }
const sub = (a, b) => [a[0]-b[0], a[1]-b[1], a[2]-b[2]];
const add = (a, b) => [a[0]+b[0], a[1]+b[1], a[2]+b[2]];
const mul = (a, k) => [a[0]*k, a[1]*k, a[2]*k];
const dot = (a, b) => a[0]*b[0] + a[1]*b[1] + a[2]*b[2];
const cross = (a, b) => [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]];
const norm = a => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0]/l, a[1]/l, a[2]/l]; };

// rotate a local vector by the part's 3x3 (row-major m: m[i*3+j])
function rot(m, v) { return [m[0]*v[0]+m[1]*v[1]+m[2]*v[2], m[3]*v[0]+m[4]*v[1]+m[5]*v[2], m[6]*v[0]+m[7]*v[1]+m[8]*v[2]]; }

function meshFor(part) {
  const s = part.s, m = part.m, p = part.p;
  const tf = v => add(rot(m, v), p);
  const nf = v => norm(rot(m, v));
  const tris = [];
  const quad = (a, b, c, d, n) => { tris.push([a, b, c, n]); tris.push([a, c, d, n]); };
  if (part.shape === 'Ball') {
    const A = 16, B = 10;
    const pt = (i, j) => { const th = Math.PI * j / B, ph = 2 * Math.PI * i / A; return [Math.sin(th)*Math.cos(ph), Math.cos(th), Math.sin(th)*Math.sin(ph)]; };
    for (let j = 0; j < B; j++) for (let i = 0; i < A; i++) {
      const q = [pt(i,j), pt(i+1,j), pt(i+1,j+1), pt(i,j+1)];
      const w = q.map(u => tf([u[0]*s[0]/2, u[1]*s[1]/2, u[2]*s[2]/2]));
      const n = nf([ (q[0][0]+q[2][0])/2, (q[0][1]+q[2][1])/2, (q[0][2]+q[2][2])/2 ]);
      quad(w[0], w[1], w[2], w[3], n);
    }
  } else if (part.shape === 'Cylinder') {
    const N = 20, hx = s[0]/2, ry = s[1]/2, rz = s[2]/2;
    for (let i = 0; i < N; i++) {
      const a0 = 2*Math.PI*i/N, a1 = 2*Math.PI*(i+1)/N;
      const c0 = [Math.cos(a0), Math.sin(a0)], c1 = [Math.cos(a1), Math.sin(a1)];
      const q = [tf([-hx, c0[0]*ry, c0[1]*rz]), tf([hx, c0[0]*ry, c0[1]*rz]), tf([hx, c1[0]*ry, c1[1]*rz]), tf([-hx, c1[0]*ry, c1[1]*rz])];
      const am = (a0 + a1) / 2;
      quad(q[0], q[1], q[2], q[3], nf([0, Math.cos(am), Math.sin(am)]));
      tris.push([tf([hx,0,0]), tf([hx, c0[0]*ry, c0[1]*rz]), tf([hx, c1[0]*ry, c1[1]*rz]), nf([1,0,0])]);
      tris.push([tf([-hx,0,0]), tf([-hx, c1[0]*ry, c1[1]*rz]), tf([-hx, c0[0]*ry, c0[1]*rz]), nf([-1,0,0])]);
    }
  } else {
    const h = [s[0]/2, s[1]/2, s[2]/2];
    const C = (x, y, z) => tf([x*h[0], y*h[1], z*h[2]]);
    quad(C( 1,-1,-1), C( 1, 1,-1), C( 1, 1, 1), C( 1,-1, 1), nf([ 1,0,0]));
    quad(C(-1,-1, 1), C(-1, 1, 1), C(-1, 1,-1), C(-1,-1,-1), nf([-1,0,0]));
    quad(C(-1, 1,-1), C(-1, 1, 1), C( 1, 1, 1), C( 1, 1,-1), nf([0, 1,0]));
    quad(C(-1,-1, 1), C(-1,-1,-1), C( 1,-1,-1), C( 1,-1, 1), nf([0,-1,0]));
    quad(C( 1,-1, 1), C( 1, 1, 1), C(-1, 1, 1), C(-1,-1, 1), nf([0,0, 1]));
    quad(C(-1,-1,-1), C(-1, 1,-1), C( 1, 1,-1), C( 1,-1,-1), nf([0,0,-1]));
  }
  return tris;
}

function renderView(parts, cam, W, H, night) {
  const w = W * SS, h = H * SS;
  const img = new ImageData(w, h);
  const zb = new Float32Array(w * h).fill(Infinity);
  // sky/background
  for (let y = 0; y < h; y++) {
    const t = y / h, r = night ? 14 + 26*t : 150 + 70*t, g = night ? 22 + 30*t : 190 + 45*t, b = night ? 52 + 40*t : 235 + 15*t;
    for (let x = 0; x < w; x++) { const i = (y*w + x) * 4; img.data[i] = r; img.data[i+1] = g; img.data[i+2] = b; img.data[i+3] = 255; }
  }
  const f = norm(sub(cam.target, cam.pos));
  const r = norm(cross(f, cam.up));
  const u = cross(r, f);
  const focal = (h / 2) / Math.tan(cam.fov * Math.PI / 360);
  const toCam = p => { const d = sub(p, cam.pos); return [dot(d, r), dot(d, u), dot(d, f)]; };
  const proj = c => [w/2 + focal * c[0] / c[2], h/2 - focal * c[1] / c[2], c[2]];
  const sun = norm([0.35, 0.8, -0.45]);

  function drawTri(A, B, C, color, alpha, writeZ) {
    const NEAR = 0.2;
    let poly = [A, B, C];
    // clip against the near plane
    const out = [];
    for (let i = 0; i < poly.length; i++) {
      const a = poly[i], b = poly[(i+1) % poly.length];
      const ina = a[2] > NEAR, inb = b[2] > NEAR;
      if (ina) out.push(a);
      if (ina !== inb) { const t = (NEAR - a[2]) / (b[2] - a[2]); out.push([a[0]+(b[0]-a[0])*t, a[1]+(b[1]-a[1])*t, NEAR]); }
    }
    if (out.length < 3) return;
    const P = out.map(proj);
    for (let k = 1; k < P.length - 1; k++) raster(P[0], P[k], P[k+1], color, alpha, writeZ);
  }
  function raster(a, b, c, color, alpha, writeZ) {
    const minX = Math.max(0, Math.floor(Math.min(a[0], b[0], c[0]))), maxX = Math.min(w - 1, Math.ceil(Math.max(a[0], b[0], c[0])));
    const minY = Math.max(0, Math.floor(Math.min(a[1], b[1], c[1]))), maxY = Math.min(h - 1, Math.ceil(Math.max(a[1], b[1], c[1])));
    const den = (b[1]-c[1])*(a[0]-c[0]) + (c[0]-b[0])*(a[1]-c[1]);
    if (Math.abs(den) < 1e-9) return;
    const ia = 1/a[2], ib = 1/b[2], ic = 1/c[2];
    for (let y = minY; y <= maxY; y++) for (let x = minX; x <= maxX; x++) {
      const px = x + 0.5, py = y + 0.5;
      const l1 = ((b[1]-c[1])*(px-c[0]) + (c[0]-b[0])*(py-c[1])) / den;
      const l2 = ((c[1]-a[1])*(px-c[0]) + (a[0]-c[0])*(py-c[1])) / den;
      const l3 = 1 - l1 - l2;
      if (l1 < -1e-6 || l2 < -1e-6 || l3 < -1e-6) continue;
      const z = 1 / (l1*ia + l2*ib + l3*ic);
      const idx = y*w + x;
      if (z >= zb[idx] - 1e-4) continue;
      const o = idx*4;
      if (alpha >= 1) { img.data[o] = color[0]; img.data[o+1] = color[1]; img.data[o+2] = color[2]; }
      else { img.data[o] = img.data[o]*(1-alpha) + color[0]*alpha; img.data[o+1] = img.data[o+1]*(1-alpha) + color[1]*alpha; img.data[o+2] = img.data[o+2]*(1-alpha) + color[2]*alpha; }
      if (writeZ) zb[idx] = z;
    }
  }

  const opaque = [], glassy = [];
  for (const part of parts) {
    if (part.t >= 0.95) continue;
    (part.t > 0 || part.mat === 'Glass' ? glassy : opaque).push(part);
  }
  const drawPart = (part, alpha, writeZ) => {
    const base = part.c;
    for (const tri of meshFor(part)) {
      const n = tri[3];
      let k = (0.5 + 0.62 * Math.max(0, dot(n, sun))) * (night ? 0.34 : 1);
      if (n[1] < -0.5) k *= 0.7;
      let col;
      if (part.mat === 'Neon') col = [Math.min(255, base[0]*1.15 + 40), Math.min(255, base[1]*1.15 + 40), Math.min(255, base[2]*1.1 + 10)];
      else if (part.mat === 'Glass') col = [base[0]*0.55*k + 60, base[1]*0.6*k + 80, base[2]*0.8*k + 95];
      else col = [Math.min(255, base[0]*k), Math.min(255, base[1]*k), Math.min(255, base[2]*k)];
      drawTri(toCam(tri[0]), toCam(tri[1]), toCam(tri[2]), col, alpha, writeZ);
    }
  };
  for (const part of opaque) drawPart(part, 1, true);
  for (const part of glassy) drawPart(part, part.mat === 'Glass' ? 0.85 : 1 - part.t, true);

  const cv = document.createElement('canvas'); cv.width = w; cv.height = h;
  const ctx = cv.getContext('2d');
  ctx.putImageData(img, 0, 0);

  // text boards (the big board and the signs): map the canvas rectangle onto the projected corners of the face
  for (const part of parts) {
    if (!part.guis || !part.guis.length) continue;
    const s = part.s;
    const tf = v => add(rot(part.m, v), part.p);
    for (const sg of part.guis) {
      let TL, TR, BL, nLocal, cLocal;
      if (sg.face === 'Front') { TL = [ s[0]/2,  s[1]/2, -s[2]/2]; TR = [-s[0]/2,  s[1]/2, -s[2]/2]; BL = [ s[0]/2, -s[1]/2, -s[2]/2]; nLocal = [0, 0, -1]; cLocal = [0, 0, -s[2]/2]; }
      else { TL = [-s[0]/2,  s[1]/2,  s[2]/2]; TR = [ s[0]/2,  s[1]/2,  s[2]/2]; BL = [-s[0]/2, -s[1]/2,  s[2]/2]; nLocal = [0, 0, 1]; cLocal = [0, 0, s[2]/2]; }
      const centre = tf(cLocal);
      if (dot(rot(part.m, nLocal), sub(cam.pos, centre)) <= 0) continue; // the face looks away from the camera
      const pts = [TL, TR, BL].map(v => toCam(tf(v)));
      if (pts.some(q => q[2] < 0.3)) continue;
      // hidden behind something nearer? look at the depth buffer in the middle of the face
      const cc = proj(toCam(centre));
      const cx = Math.round(cc[0] - 0.5), cy = Math.round(cc[1] - 0.5);
      if (cx >= 0 && cx < w && cy >= 0 && cy < h && zb[cy * w + cx] < cc[2] - 0.6) continue;
      const S = pts.map(proj);
      const W2 = sg.cw, H2 = sg.ch;
      ctx.save();
      ctx.setTransform((S[1][0]-S[0][0])/W2, (S[1][1]-S[0][1])/W2, (S[2][0]-S[0][0])/H2, (S[2][1]-S[0][1])/H2, S[0][0], S[0][1]);
      for (const it of sg.items) {
        if (it.t === 'stroke') {
          ctx.lineWidth = it.thick; ctx.strokeStyle = 'rgb(' + it.c.join(',') + ')';
          ctx.strokeRect(it.x * W2 + it.thick / 2, it.y * H2 + it.thick / 2, it.w * W2 - it.thick, it.h * H2 - it.thick);
        } else if (it.t === 'rect') {
          ctx.fillStyle = 'rgb(' + it.c.join(',') + ')';
          const x = it.x * W2, y = it.y * H2, rw = it.w * W2, rh = it.h * H2;
          if (rw <= 0.5) continue;
          ctx.beginPath();
          if (it.round && ctx.roundRect) ctx.roundRect(x, y, rw, rh, Math.min(rw, rh) / 2); else ctx.rect(x, y, rw, rh);
          ctx.fill();
        } else {
          if (!it.text) continue;
          let size = Math.min(100, it.h * H2 * 0.9);
          const weight = (it.font === 'GothamBlack' || it.font === 'GothamBold') ? '900 ' : '500 ';
          ctx.font = weight + size + 'px Arial';
          const maxW = it.w * W2;
          const wTxt = ctx.measureText(it.text).width * 1.12; // Gotham is a little wider than Arial
          if (wTxt > maxW) { size *= maxW / wTxt; ctx.font = weight + size + 'px Arial'; }
          ctx.fillStyle = 'rgb(' + it.c.join(',') + ')';
          ctx.textBaseline = 'middle'; ctx.textAlign = 'center';
          ctx.fillText(it.text, (it.x + it.w/2) * W2, (it.y + it.h/2) * H2);
        }
      }
      ctx.restore();
    }
  }
  return cv;
}

function viewCam(v) {
  return { pos: v.from, target: v.to, up: v.plan ? [0, 0, -1] : [0, 1, 0], fov: v.fov || 50 };
}
const VIEWS = [
  { name: 'from the spawn, facing the board', from: [0, 4, 20], to: [0, 14, 0], fov: 62 },
  { name: 'the back of the board', from: [0, 4, -20], to: [0, 14, 0], fov: 62 },
  { name: 'from the side', from: [70, 15, 2], to: [0, 13, 0], fov: 42 },
  { name: 'plan (top = north, -Z)', from: [0, 170, 0], to: [0, 0, 0], plan: true, fov: 38 },
  { name: 'diagonal and high', from: [-58, 32, 58], to: [0, 12, 0], fov: 55 },
  { name: 'face, straight on', from: [0, 17.5, 44], to: [0, 17.5, 0], fov: 30 },
];
window.renderScene = function(scene) {
  const COLS = 3, W = 640, H = 420, head = 26;
  const rows = Math.ceil(VIEWS.length / COLS);
  const sheet = document.createElement('canvas');
  sheet.width = W * COLS; sheet.height = (H + head) * rows;
  const sx = sheet.getContext('2d');
  sx.fillStyle = '#111'; sx.fillRect(0, 0, sheet.width, sheet.height);
  VIEWS.forEach((v, i) => {
    const cv = renderView(scene.parts, viewCam(v), W, H, scene.night);
    const cx = (i % COLS) * W, cy = Math.floor(i / COLS) * (H + head);
    sx.drawImage(cv, cx, cy + head, W, H);
    sx.fillStyle = '#fff'; sx.font = 'bold 15px Arial';
    sx.fillText(scene.name + ' (' + (scene.night ? 'night' : 'day') + ') - ' + v.name, cx + 8, cy + 18);
  });
  return sheet.toDataURL('image/png');
};
</script>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.setContent(PAGE);
  const only = process.argv[2] ? process.argv[2].split(',') : data.scenes.map(s => s.name);
  for (const scene of data.scenes) {
    if (!only.includes(scene.name)) continue;
    const url = await page.evaluate(s => window.renderScene(s), scene);
    const file = path.join(DIR, `plaza-${scene.name}.png`);
    fs.writeFileSync(file, Buffer.from(url.split(',')[1], 'base64'));
    console.log('wrote', file);
  }
  await browser.close();
})();
