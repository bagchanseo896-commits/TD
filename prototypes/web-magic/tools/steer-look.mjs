// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: going about by the left hand (?demo): it points at the ground (a ring), pinches (the ring it goes to),
// and they walk there by themselves. Stills and where they stood. No webcam (and no head: the face needs one).
import { mkdirSync } from 'node:fs';
import { chromium } from 'playwright-core';
import { guard } from './no-pointer-lock.mjs';
guard(chromium);
mkdirSync('shots/steer', { recursive: true });
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/404|GPU stall/.test(m.text())) errors.push(m.text().slice(0, 200)); });
  await p.goto('http://127.0.0.1:5561/?sandbox&capture&nopad&nomusic&demo&allpages');
  await p.waitForFunction(() => window.lab?.ready, null, { timeout: 180000 });
  await p.evaluate(() => { for (const id of ['title', 'note', 'reset-tip']) { const e = document.getElementById(id); if (e) e.style.display = 'none'; } window.lab.teleport(4, 40, 4, 60); });
  const st = () => p.evaluate(() => ({ t: window.__demoT(), feet: window.lab.walker.feet.toArray().map((v) => +v.toFixed(1)), target: window.__steer.target && [+window.__steer.target.x.toFixed(1), +window.__steer.target.z.toFixed(1)], aim: Boolean(window.__steer.aim) }));
  for (const [until, name] of [[4.8, '1-pointing'], [5.2, '2-pinched'], [6.6, '3-walking'], [9.0, '4-there'], [9.6, '5-second-pinch'], [12, '6-there-again']]) {
    await p.evaluate((u) => { while (window.__demoT() < u) window.lab.step(1 / 60, 1); }, until);
    await p.screenshot({ path: `shots/steer/${name}.jpg`, quality: 85 }); console.log(name, JSON.stringify(await st()));
  }
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
} finally { await b.close(); }
