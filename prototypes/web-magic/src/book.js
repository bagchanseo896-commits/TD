// PROTOTYPE - NOT FOR PRODUCTION
// The HUD of web-magic, kept quiet: a small open spellbook low on the left (by the left hand), its one page the
// Cleave; the page turns when the left palm sweeps; a thin ring by the right hand while the brush is out, filling as
// the line is drawn; and, while the left index points, a faint mark of the way being walked. One palette: ivory and a
// muted gold on near-black, no words but the spell's name.
import { EMBLEMS } from './hud.js';
import { pointsOf, drawHand, gestureAt } from './handdraw.js';
const NS = 'http://www.w3.org/2000/svg';
const el = (tag, attrs = {}, parent) => { const e = document.createElementNS(NS, tag); for (const k in attrs) e.setAttribute(k, attrs[k]); parent?.appendChild(e); return e; };

const CSS = `
#wm-hud { position: fixed; inset: 0; pointer-events: none; z-index: 3; font-family: 'Palatino Linotype', 'Book Antiqua', Palatino, Georgia, serif; }
#wm-book { position: absolute; left: 2.2vw; bottom: calc(3vh + 22px); width: 15vw; min-width: 150px; max-width: 240px; opacity: 0.92; filter: drop-shadow(0 6px 14px rgba(0,0,0,0.45)); transition: opacity 0.6s ease; }
#wm-book .flip { transform-origin: 50% 50%; transform-box: fill-box; }
#wm-book .flip.go { animation: wm-turn 0.55s cubic-bezier(.4,.1,.2,1) both; }
@keyframes wm-turn { 0% { transform: scaleX(1); } 50% { transform: scaleX(0.02) skewY(-6deg); } 100% { transform: scaleX(-1); opacity: 0; } }
#wm-name { position: absolute; left: 2.2vw; bottom: 3vh; width: 15vw; min-width: 150px; max-width: 240px; text-align: center; color: rgba(236,228,212,0.75); letter-spacing: 0.35em; font-size: 12px; text-transform: uppercase; }
#wm-ring { position: absolute; left: 0; top: 0; width: 100%; height: 100%; }
#wm-walk { position: absolute; left: 50%; bottom: 4.5vh; width: 64px; height: 64px; margin-left: -32px; opacity: 0; transition: opacity 0.35s ease; }
#wm-banner { position: absolute; left: 50%; width: 420px; margin-left: -210px; top: 9vh; padding: 14px 0 8px; border-radius: 24px; background: radial-gradient(ellipse at center, rgba(12,10,16,0.42), rgba(12,10,16,0) 72%); text-align: center; color: #f1e8d4; opacity: 0; transition: opacity 0.9s ease; text-shadow: 0 2px 18px rgba(0,0,0,0.55); }
#wm-banner.on { opacity: 1; }
#wm-banner .k { font-size: 22px; letter-spacing: 0.45em; color: rgba(241,232,212,0.95); }
#wm-banner .n { font-size: 46px; letter-spacing: 0.32em; margin: 6px 0 10px; text-transform: uppercase; }
#wm-banner .h { font-family: "Noto Serif KR", "Nanum Myeongjo", Batang, serif; font-size: 15px; letter-spacing: 0.08em; color: rgba(241,232,212,0.85); }
#wm-cam { position: absolute; display: none; right: 1.6vw; bottom: 2.4vh; width: 16vw; min-width: 160px; aspect-ratio: 4 / 3; border-radius: 16px; overflow: hidden; border: 1px solid rgba(236,228,212,0.22); opacity: 0.8; display: none; transform: scaleX(-1); background: rgba(0,0,0,0.35); }
#wm-cam video { width: 100%; height: 100%; object-fit: cover; }
`;

export function createBook(root) {
  const style = document.createElement('style'); style.textContent = CSS; document.head.appendChild(style);
  const hud = document.createElement('div'); hud.id = 'wm-hud'; root.appendChild(hud);
  // ---- the book: a worn leather cover, two pages of old paper, the Cleave's mark in ink ----
  const svg = el('svg', { id: 'wm-book', viewBox: '0 0 240 160' }, hud);
  const defs = el('defs', {}, svg);
  const paper = el('linearGradient', { id: 'wm-paper', x1: 0, x2: 1 }, defs);
  el('stop', { offset: 0, 'stop-color': '#c9b892' }, paper); el('stop', { offset: 0.45, 'stop-color': '#e2d4b0' }, paper); el('stop', { offset: 0.5, 'stop-color': '#b9a67e' }, paper); el('stop', { offset: 0.55, 'stop-color': '#e2d4b0' }, paper); el('stop', { offset: 1, 'stop-color': '#cbb994' }, paper);
  el('path', { d: 'M6 22 Q120 6 234 22 L234 150 Q120 136 6 150 Z', fill: '#3a2216', stroke: '#8a6a3c', 'stroke-width': 1.5 }, svg);   // cover
  el('path', { d: 'M14 24 Q66 12 118 24 L118 140 Q66 128 14 140 Z', fill: 'url(#wm-paper)' }, svg);
  el('path', { d: 'M122 24 Q174 12 226 24 L226 140 Q174 128 122 140 Z', fill: 'url(#wm-paper)' }, svg);
  el('path', { d: 'M120 22 L120 142', stroke: 'rgba(60,40,20,0.35)', 'stroke-width': 2 }, svg);
  const ink = 'rgba(48,30,18,0.82)';
  // left page: a few lines of writing (rules, not words)
  for (let i = 0; i < 7; i++) el('path', { d: `M28 ${44 + i * 12} Q66 ${38 + i * 12} ${100 - (i % 3) * 8} ${44 + i * 12}`, stroke: 'rgba(48,30,18,0.28)', 'stroke-width': 1.2, fill: 'none' }, svg);
  // right page: the mark of the spell in hand (EMBLEMS, hud.js), in a ring; empty while none has been found
  const mark = el('g', { transform: 'translate(174 80)' }, svg);
  el('circle', { r: 30, fill: 'none', stroke: ink, 'stroke-width': 1.4 }, mark);
  el('circle', { r: 25, fill: 'none', stroke: ink, 'stroke-width': 0.8, 'stroke-dasharray': '3 3' }, mark);
  const emblem = el('g', { transform: 'scale(1.9)' }, mark);
  // left page: how many of the book's pages are found
  const tally = el('text', { x: 66, y: 132, 'text-anchor': 'middle', fill: 'rgba(48,30,18,0.7)', 'font-size': 11, 'font-family': 'Palatino Linotype, Georgia, serif' }, svg);
  const flip = el('path', { class: 'flip', d: 'M122 24 Q174 12 226 24 L226 140 Q174 128 122 140 Z', fill: 'url(#wm-paper)', opacity: 0 }, svg);
  const name = document.createElement('div'); name.id = 'wm-name'; name.textContent = ''; hud.appendChild(name);
  // the banner when a page is found: the spell's name, large and spaced, and under it how it is cast
  const banner = document.createElement('div'); banner.id = 'wm-banner'; hud.appendChild(banner);
  // ---- the ring by the right hand, and the walk's mark ----
  const ring = el('svg', { id: 'wm-ring' }, hud);
  const rc = el('circle', { r: 22, fill: 'none', stroke: 'rgba(236,228,212,0.55)', 'stroke-width': 1.2 }, ring);
  const ra = el('circle', { r: 22, fill: 'none', stroke: 'rgba(214,186,128,0.95)', 'stroke-width': 2, 'stroke-dasharray': '0 999', transform: 'rotate(-90)' }, ring);
  const walk = el('svg', { id: 'wm-walk', viewBox: '-32 -32 64 64' }, hud);
  el('circle', { r: 26, fill: 'none', stroke: 'rgba(236,228,212,0.22)', 'stroke-width': 1 }, walk);
  const wd = el('circle', { r: 3, fill: 'rgba(236,228,212,0.9)' }, walk);
  const cam = document.createElement('div'); cam.id = 'wm-cam'; hud.appendChild(cam);
  // the 21 points of each hand and their bones, over the webcam's picture (that box is mirrored, as the picture is)
  const camBones = document.createElement('canvas'); camBones.width = 320; camBones.height = 240; camBones.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;';
  const cb = camBones.getContext('2d');
  const BONES = [[0, 1, 2, 3, 4], [0, 5, 6, 7, 8], [5, 9, 10, 11, 12], [9, 13, 14, 15, 16], [13, 17, 18, 19, 20], [0, 17]];
  const camDraw = (frame) => {
    cb.clearRect(0, 0, 320, 240);
    for (const [side, c] of [['left', '170,200,235'], ['right', '235,205,140']]) {
      const h = frame[side]; if (!h?.pts) continue;
      const P = (i) => [(1 - h.pts[i].x) * 320, h.pts[i].y * 240];
      cb.strokeStyle = `rgba(${c},0.9)`; cb.lineWidth = 1.6; cb.lineCap = 'round';
      for (const ch of BONES) { cb.beginPath(); ch.forEach((i, k) => { const [x, y] = P(i); if (k) cb.lineTo(x, y); else cb.moveTo(x, y); }); cb.stroke(); }
      cb.fillStyle = `rgba(${c},1)`;
      for (let i = 0; i < 21; i++) { const [x, y] = P(i); cb.beginPath(); cb.arc(x, y, i === 8 ? 3.6 : 2.2, 0, 6.283); cb.fill(); }
    }
  };
  // the game's own row of medallions and its key hints are not used here
  for (const id of ['spells', 'hint']) { const e = document.getElementById(id); if (e) e.style.display = 'none'; }
  let drawn = 0, shown = null, bannerT = 0, teaching = null, teachT = 0;
  // the gesture's picture: a pale hand on a little canvas under the spell's name
  const ghost = document.createElement('canvas'); ghost.width = 540; ghost.height = 330; ghost.style.cssText = 'width:270px;height:165px;display:block;margin:6px auto 0;';
  const gg = ghost.getContext('2d');
  const drawGhost = () => {
    const k = teaching.key === 'cleave' ? 'cleave' : 'point', p = gestureAt(k, teachT), W = ghost.width, H = ghost.height;
    gg.clearRect(0, 0, W, H);
    const cx = W / 2 + p.dx * 165, cy = H * 0.7 + p.dy * 90;
    const pts = pointsOf({ x: cx, y: cy, s: 100, ext: p.ext, pinch: p.pinch ?? 0 });
    if (p.trail) { gg.strokeStyle = 'rgba(255,214,150,0.55)'; gg.lineWidth = 3; gg.lineCap = 'round'; gg.beginPath(); const x0 = W / 2 - 150, tip = pts[8]; gg.moveTo(x0, tip.y + 6); gg.quadraticCurveTo((x0 + tip.x) / 2, tip.y - 20 * p.trail, tip.x, tip.y); gg.stroke(); }
    if (p.charge) { const t = pts[8]; const rg = gg.createRadialGradient(t.x, t.y, 0, t.x, t.y, 26); rg.addColorStop(0, `rgba(255,240,200,${0.8 * p.charge})`); rg.addColorStop(1, 'rgba(255,200,120,0)'); gg.fillStyle = rg; gg.beginPath(); gg.arc(t.x, t.y, 26, 0, 6.283); gg.fill(); }
    if (p.burst > 0 && p.burst < 1) { const t = pts[8]; gg.strokeStyle = `rgba(255,236,196,${1 - p.burst})`; gg.lineWidth = 2; gg.beginPath(); gg.arc(t.x, t.y, 8 + 60 * p.burst, 0, 6.283); gg.stroke(); }
    drawHand(gg, pts, { alpha: p.a, size: 76 });
  };
  return {
    /** the spell in hand (or null), and how many pages are found of how many */
    show(spell, n, of) {
      tally.textContent = `${n} / ${of}`;
      if (spell?.key === shown) return;
      shown = spell?.key ?? null; name.textContent = spell ? spell.name : '';
      while (emblem.firstChild) emblem.removeChild(emblem.firstChild);
      for (const p of (spell ? EMBLEMS[spell.key] : null) ?? []) el('path', { d: p.d, fill: p.fill ? ink : 'none', stroke: p.fill ? 'none' : ink, 'stroke-width': p.thin ? 0.5 : 1, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' }, emblem);
      flip.classList.remove('go'); void flip.getBBox(); flip.setAttribute('opacity', 1); flip.classList.add('go');
    },
    /** a page found: its name, and how it is cast, for a few seconds */
    /** a page is come to: its name, and its gesture shown by a pale hand, over and over, until it is made */
    teach(spell) {
      teaching = spell; teachT = 0; bannerT = 0;
      banner.innerHTML = `<div class="k">${spell.name.toUpperCase()}</div>`; banner.appendChild(ghost); banner.classList.add('on');
    },
    /** the gesture was made: the page is the book's */
    learned(spell) {
      teaching = null; bannerT = 2.2;
      banner.innerHTML = `<div class="n">${spell.name}</div>`; banner.classList.add('on');
    },
    /** they walked off: the page is left where it was */
    untaught() { teaching = null; banner.classList.remove('on'); },
    /** the webcam's picture, small and see-through, bottom right (C hides it) */
    showCamera(video) { cam.appendChild(video); cam.appendChild(camBones); cam.style.display = 'block'; addEventListener('keydown', (e) => { if (e.code === 'KeyC') cam.style.display = cam.style.display === 'none' ? 'block' : 'none'; }); },
    update(dt, hands) {
      if (bannerT > 0) { bannerT -= dt; if (bannerT <= 0) banner.classList.remove('on'); }
      if (teaching) { teachT += dt; drawGhost(); }
      if (hands && cam.style.display !== 'none' && cam.firstChild) camDraw(hands.frame);
      if (!hands) return;

      const r = hands.frame.right, st = hands.stage;
      const out = (st === 'aim' || st === 'draw') && r;
      ring.style.opacity = 0;
      if (out) {
        const x = r.tip.x * innerWidth, y = r.tip.y * innerHeight;
        rc.setAttribute('cx', x); rc.setAttribute('cy', y);
        drawn = st === 'draw' ? Math.min(1, drawn + dt * 0.9) : 0;
        ra.setAttribute('transform', `rotate(-90 ${x} ${y})`); ra.setAttribute('cx', x); ra.setAttribute('cy', y);
        ra.setAttribute('stroke-dasharray', `${(drawn * 138).toFixed(1)} 999`);
      } else drawn = 0;
      const w = hands.walk, k = Math.min(1, Math.hypot(w.x, w.y));
      walk.style.opacity = w.on ? 1 : 0;
      if (k > 0.05) { wd.setAttribute('cx', (w.x / k) * 26); wd.setAttribute('cy', (-w.y / k) * 26); }
    },
  };
}
