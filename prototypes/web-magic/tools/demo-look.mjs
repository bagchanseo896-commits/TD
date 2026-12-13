// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: the scripted hands (?demo) played through, with stills at chosen moments (shots/demo-*.jpg), and then a
// real-time run measuring frames a second. No webcam. Runs dist/ as served at http://127.0.0.1:5561/ (tools/serve.mjs dist 5561).
//   node tools/demo-look.mjs [width]
// (after Small Magic's tools/cleave-look.mjs, MIT)
import { mkdirSync } from 'node:fs';
import { chromium } from 'playwright-core';
import { guard } from './no-pointer-lock.mjs';

guard(chromium);
mkdirSync('shots', { recursive: true });
const W = Number(process.argv[2] ?? 1280), H = Math.round(W * 9 / 16);
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: W, height: H } });
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/404|GPU stall/.test(m.text())) errors.push(m.text().slice(0, 200)); });
  await p.goto('http://127.0.0.1:5561/?sandbox&capture&nopad&nomusic&demo');
  await p.waitForFunction(() => window.lab?.ready, null, { timeout: 180000 });
  await p.evaluate(() => {
    const L = window.lab;
    for (const id of ['title', 'note', 'reset-tip']) { const e = document.getElementById(id); if (e) e.style.display = 'none'; }
    L.teleport(-10 + 18, 30 - 22, -10, 30);   // stood off from the cottage, looking at it
    L.step(1 / 60, 10);
  });
  const moments = [[0.9, 'a-ready'], [1.3, 'b-aim'], [1.9, 'c-drawing'], [2.3, 'd-drawn'], [2.48, 'e-release'], [2.56, 'f-instant'], [2.66, 'g-dark'], [2.78, 'h-back'], [3.2, 'i-thrown'], [3.85, 'j-page'], [5.0, 'k-walk'], [5.9, 'l-walk-right'], [7.6, 'm-second-draw'], [8.6, 'n-second-cut'], [10.0, 'o-after']];
  let t = 0;
  for (const [at, name] of moments) {
    const n = Math.max(0, Math.round((at - t) * 60)); t += n / 60;
    await p.evaluate((n) => window.lab.step(1 / 60, n), n);
    const s = await p.evaluate(() => ({ stage: window.__hands?.stage, phase: window.lab.spells.cleave.phase }));
    await p.screenshot({ path: `shots/demo-${name}.jpg`, quality: 88 });
    console.log(`t ${t.toFixed(2)} ${name}: hands ${s.stage}, cleave ${s.phase}`);
  }
  console.log('cut:', JSON.stringify(await p.evaluate(() => window.lab.spells.cleave.stats)));
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
  // frames a second, in real time, the demo playing (no capture clock)
  const q = await b.newPage({ viewport: { width: W, height: H } });
  await q.goto('http://127.0.0.1:5561/?sandbox&nopad&nomusic&demo&patch-test=1');
  await q.waitForFunction(() => window.__hands, null, { timeout: 180000 });
  await q.waitForTimeout(4000);
  const fps = await q.evaluate(() => new Promise((res) => { const out = []; let n = 0, t0 = performance.now(), sec = t0; const f = (now) => { n++; if (now - sec >= 1000) { out.push(Math.round((n * 1000) / (now - sec))); n = 0; sec = now; } if (now - t0 < 12000) requestAnimationFrame(f); else res(out); }; requestAnimationFrame(f); }));
  console.log('fps (headless Edge, real time):', fps.join(' '));
} finally { await b.close(); }
