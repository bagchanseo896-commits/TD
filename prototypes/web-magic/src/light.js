// PROTOTYPE - NOT FOR PRODUCTION
// The light at the fingertip, drawn over the view (a 2D canvas, added on): what makes the hand feel like it is the
// one casting. While the brush is out: motes drawn in to the fingertip from round it (the light gathering), a soft
// point of light there, and a ribbon behind it that brightens the longer the line, shedding sparks. When the hand
// opens: a ring and rays thrown out from where the fingertip let go. Cream and gold, the Cleave's own colours.
import { pointsOf, drawHand, EXT } from './handdraw.js';

export function createLight(root) {
  const cv = document.createElement('canvas');
  Object.assign(cv.style, { position: 'fixed', inset: '0', width: '100%', height: '100%', pointerEvents: 'none', zIndex: 2, mixBlendMode: 'screen' });
  root.appendChild(cv);
  const g = cv.getContext('2d');
  let W = 0, H = 0;
  const fit = () => { const k = Math.min(devicePixelRatio, 1.5); W = cv.width = Math.round(innerWidth * k); H = cv.height = Math.round(innerHeight * k); };
  fit(); addEventListener('resize', fit);
  const trail = [], motes = [], sparks = [], bursts = [];
  let was = 'idle', glow = 0, gatherT = 9, len = 0, lastTip = null, showHands = true;
  const smooth = { left: null, right: null };
  addEventListener('keydown', (e) => { if (e.code === 'KeyL') showHands = !showHands; });   // L: the drawn hands on or off
  const rnd = (a) => (Math.random() * 2 - 1) * a;
  return {
    update(dt, hands) {
      if (!hands) return;
      const st = hands.stage, r = hands.frame.right, out = (st === 'aim' || st === 'draw' || st === 'hold') && r;
      const x = r ? r.tip.x * W : 0, y = r ? r.tip.y * H : 0, S = H / 720;
      if (r) lastTip = { x, y };
      if (out && was !== 'aim' && was !== 'draw' && was !== 'hold') { gatherT = 0; trail.length = 0; len = 0; for (let i = 0; i < 46; i++) { const a = Math.random() * 6.283, d = (90 + Math.random() * 140) * S; motes.push({ a, d, w: (Math.random() < 0.5 ? -1 : 1) * (1.5 + Math.random() * 2.5), life: 0, t: 0.35 + Math.random() * 0.35 }); } }
      if (st === 'cut' && (was === 'draw' || was === 'aim' || was === 'hold') && (trail.length || lastTip)) { const p = trail[trail.length - 1] ?? lastTip; bursts.push({ x: p.x, y: p.y, t: 0 }); for (let i = 0; i < 40; i++) { const a = Math.random() * 6.283, v = (300 + Math.random() * 900) * S; sparks.push({ x: p.x, y: p.y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, life: 0.5 + Math.random() * 0.4, t: 0 }); } trail.length = 0; }
      was = st;
      gatherT += dt;
      glow += ((out ? 1 : 0) - glow) * Math.min(1, dt * (out ? 10 : 4));
      if (out) {
        const last = trail[trail.length - 1];
        if (st === 'draw') { if (last) len += Math.hypot(x - last.x, y - last.y); trail.push({ x, y, t: 0 }); }
        if (st === 'draw' && last && Math.random() < 0.9) for (let i = 0; i < 2; i++) sparks.push({ x, y, vx: rnd(120) * S + (x - last.x) * -4, vy: rnd(120) * S - 40 * S, life: 0.35 + Math.random() * 0.4, t: 0 });
      }
      for (const p of trail) p.t += dt;
      while (trail.length && (trail[0].t > 0.55 || trail.length > 90)) trail.shift();
      g.clearRect(0, 0, W, H);
      // their own hands, where the camera sees them: pale and see-through, brighter while one is casting
      for (const side of ['left', 'right']) {
        const h = hands.frame[side]; if (!h) { smooth[side] = null; continue; }
        let pts;
        if (h.pts) pts = h.pts.map((p) => ({ x: p.x * W, y: p.y * H }));
        else {
          pts = pointsOf({ x: h.palm.x * W, y: h.palm.y * H, s: H * 0.13, ext: EXT[h.shape] ?? EXT.other, pinch: h.pinch != null && h.pinch < 0.32 ? 1 : 0, mirror: side === 'left', tilt: side === 'left' ? 0.25 : -0.25 });
          const dx = h.tip.x * W - pts[8].x, dy = h.tip.y * H - pts[8].y; for (const p of pts) { p.x += dx; p.y += dy; }
        }
        // (smoothed a little, so the drawn hand does not shake with the tracking)
        const prev = smooth[side];
        if (prev && prev.length === pts.length) { const k = Math.min(1, dt * 22); pts = pts.map((p, i) => ({ x: prev[i].x + (p.x - prev[i].x) * k, y: prev[i].y + (p.y - prev[i].y) * k })); }
        smooth[side] = pts;
        if (!showHands) continue;
        const span = Math.hypot(pts[0].x - pts[9].x, pts[0].y - pts[9].y);
        drawHand(g, pts, { alpha: 0.5, size: span * 0.55, glow: side === 'right' ? glow : 0 });
      }
      g.globalCompositeOperation = 'lighter';
      // the gathering: motes spiralling in
      for (let i = motes.length - 1; i >= 0; i--) {
        const m = motes[i]; m.life += dt; const k = Math.min(1, m.life / m.t); if (k >= 1 || !r) { motes.splice(i, 1); continue; }
        const e = k * k * (3 - 2 * k), d = m.d * (1 - e), a = m.a + m.w * e;
        const mx = x + Math.cos(a) * d, my = y + Math.sin(a) * d, s = (1.2 + 2.2 * e) * S;
        g.fillStyle = `rgba(255,236,190,${0.25 + 0.7 * e})`; g.beginPath(); g.arc(mx, my, s, 0, 6.283); g.fill();
      }
      // the ribbon: older is thinner and dimmer; brighter the longer the line already is
      if (trail.length > 1) {
        const bright = Math.min(1, 0.45 + len / (W * 0.6));
        for (const [w, c] of [[26, 'rgba(255,190,110,0.07)'], [12, 'rgba(255,214,150,0.18)'], [4.5, 'rgba(255,246,222,0.75)']]) {
          for (let i = 1; i < trail.length; i++) {
            const a = trail[i - 1], b = trail[i], f = 1 - b.t / 0.55;
            g.strokeStyle = c.replace(/[\d.]+\)$/, (v) => `${(Number(v.slice(0, -1)) * f * bright).toFixed(3)})`); g.lineWidth = w * S * (0.35 + 0.65 * f); g.lineCap = 'round';
            g.beginPath(); g.moveTo(a.x, a.y); g.lineTo(b.x, b.y); g.stroke();
          }
        }
      }
      // the point of light at the fingertip
      if (glow > 0.01 && r) {
        const pulse = 1 + 0.12 * Math.sin(performance.now() / 70), gr = Math.min(1, gatherT / 0.6), R = (48 + 40 * gr) * S * pulse;
        const rg = g.createRadialGradient(x, y, 0, x, y, R);
        rg.addColorStop(0, `rgba(255,250,235,${0.95 * glow})`); rg.addColorStop(0.18, `rgba(255,226,170,${0.55 * glow})`); rg.addColorStop(0.5, `rgba(255,170,90,${0.14 * glow})`); rg.addColorStop(1, 'rgba(255,150,80,0)');
        g.fillStyle = rg; g.beginPath(); g.arc(x, y, R, 0, 6.283); g.fill();
        g.fillStyle = `rgba(255,253,245,${glow})`; g.beginPath(); g.arc(x, y, (3.5 + 2 * gr) * S, 0, 6.283); g.fill();
        // (four thin rays, turning slowly: a star at the fingertip)
        g.strokeStyle = `rgba(255,240,210,${0.5 * glow * gr})`; g.lineWidth = 1.2 * S;
        for (let k = 0; k < 4; k++) { const a = performance.now() / 900 + (k * Math.PI) / 2, l = (k % 2 ? 34 : 56) * S * gr; g.beginPath(); g.moveTo(x - Math.cos(a) * l, y - Math.sin(a) * l); g.lineTo(x + Math.cos(a) * l, y + Math.sin(a) * l); g.stroke(); }
        // (a thin ring that closes in as the light is gathered)
        if (gatherT < 0.6) { const k = gatherT / 0.6; g.strokeStyle = `rgba(255,236,196,${0.6 * (1 - k)})`; g.lineWidth = 1.5 * S; g.beginPath(); g.arc(x, y, (70 - 52 * k) * S, 0, 6.283); g.stroke(); }
      }
      // sparks
      for (let i = sparks.length - 1; i >= 0; i--) {
        const s = sparks[i]; s.t += dt; if (s.t > s.life) { sparks.splice(i, 1); continue; }
        const px = s.x, py = s.y; s.vx *= Math.exp(-dt * 3); s.vy = s.vy * Math.exp(-dt * 3) + 260 * S * dt; s.x += s.vx * dt; s.y += s.vy * dt;
        const f = 1 - s.t / s.life; g.strokeStyle = `rgba(255,${200 + 40 * f | 0},${130 + 90 * f | 0},${0.9 * f})`; g.lineWidth = 1.6 * S;
        g.beginPath(); g.moveTo(px, py); g.lineTo(s.x + (s.x - px) * 1.5, s.y + (s.y - py) * 1.5); g.stroke();
      }
      // the release: a ring thrown out, and a flash
      for (let i = bursts.length - 1; i >= 0; i--) {
        const b = bursts[i]; b.t += dt; if (b.t > 0.6) { bursts.splice(i, 1); continue; }
        const k = b.t / 0.6, e = 1 - (1 - k) ** 3;
        g.strokeStyle = `rgba(255,240,205,${0.85 * (1 - k)})`; g.lineWidth = (6 - 5 * k) * S; g.beginPath(); g.arc(b.x, b.y, (20 + 240 * e) * S, 0, 6.283); g.stroke();
        const rg = g.createRadialGradient(b.x, b.y, 0, b.x, b.y, 120 * S); rg.addColorStop(0, `rgba(255,250,235,${0.9 * (1 - k) ** 2})`); rg.addColorStop(1, 'rgba(255,200,120,0)');
        g.fillStyle = rg; g.beginPath(); g.arc(b.x, b.y, 120 * S, 0, 6.283); g.fill();
      }
      g.globalCompositeOperation = 'source-over';
    },
  };
}
