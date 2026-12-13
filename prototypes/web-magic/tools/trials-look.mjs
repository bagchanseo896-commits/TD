// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: the bramble gate cut by the Cleave, and a practice stone hit by fire. No webcam. Serve dist on 5561.
import { mkdirSync } from 'node:fs';
import { chromium } from 'playwright-core';
import { guard } from './no-pointer-lock.mjs';
guard(chromium);
mkdirSync('shots/trials', { recursive: true });
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/404|GPU stall/.test(m.text())) errors.push(m.text().slice(0, 200)); });
  await p.goto('http://127.0.0.1:5561/?sandbox&capture&nopad&nomusic&allpages');
  await p.waitForFunction(() => window.lab?.ready, null, { timeout: 180000 });
  const shot = (n) => p.screenshot({ path: `shots/trials/${n}.jpg`, quality: 86 });
  const st = () => p.evaluate(() => ({ gate: window.__trials.gateOpen, broken: window.__trials.broken, key: window.lab.spells.key }));
  await p.evaluate(() => { for (const id of ['title', 'note', 'reset-tip']) { const e = document.getElementById(id); if (e) e.style.display = 'none'; } const L = window.lab; L.teleport(-1.2, 31, -2.6, 24.5); L.spells.select(8); L.step(1 / 60, 30); });
  await shot('1-gate'); console.log('gate', JSON.stringify(await st()));
  // the Cleave across it (as cleave-look does: out, carried left, drawn right, let go)
  await p.evaluate(() => { const L = window.lab, C = L.spells.cleave; L.spells.press(); L.step(1 / 60, 2); L.spells.release(); L.step(1 / 60, 10); C.steer(-0.3, 0.05); L.step(1 / 60, 4); L.spells.press(); L.step(1 / 60, 1); for (let i = 0; i < 30; i++) { C.steer(0.02, -0.003); L.step(1 / 60, 1); } L.spells.release(); L.step(1 / 60, 6); });
  await shot('2-cut'); 
  await p.evaluate(() => window.lab.step(1 / 60, 90));
  await shot('3-opened'); console.log('cut', JSON.stringify(await st()));
  // fire at the middle stone
  await p.evaluate(() => { const L = window.lab, S = window.__trials; L.teleport(7.5, 9, 7.5, -3); L.spells.select(0); L.step(1 / 60, 20); });
  await shot('4-altar');
  await p.evaluate(() => { const L = window.lab, T = L.THREE, d = new T.Vector3(); for (let k = 0; k < 20; k++) { L.camera.getWorldDirection(d); const want = new T.Vector3(7.5, L.ground(7.5, 0.5) + 2.4, -3).sub(L.camera.position).normalize(); L.walker.pitch += (d.y - want.y) * 0.8; L.step(1 / 60, 1); } L.spells.press(); L.step(1 / 60, 20); L.spells.release(); L.step(1 / 60, 8); });
  await shot('5-stone-hit'); console.log('fire', JSON.stringify(await st()));
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
} finally { await b.close(); }
