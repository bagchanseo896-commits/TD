// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: Fire, Wind and Growth found by playing with the world (nature.js), the no-camera way: the middle of the
// view, with the mouse held, touches. The campfire and the dandelions are fanned and swept (the view swung to and
// fro), the sprout is held over still. Stills before, while it answers, and as it is realised. No webcam.
import { mkdirSync } from 'node:fs';
import { chromium } from 'playwright-core';
import { guard } from './no-pointer-lock.mjs';
guard(chromium);
mkdirSync('shots/nature', { recursive: true });
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/404|GPU stall/.test(m.text())) errors.push(m.text().slice(0, 200)); });
  await p.goto('http://127.0.0.1:5561/?sandbox&capture&nopad&nomusic');
  await p.waitForFunction(() => window.lab?.ready, null, { timeout: 180000 });
  await p.evaluate(() => { for (const id of ['title', 'note', 'reset-tip']) { const e = document.getElementById(id); if (e) e.style.display = 'none'; } });
  const st = (k) => p.evaluate((k) => { const q = window.__nature.places.find((x) => x.key === k); return { play: +q.play.toFixed(2), phase: q.phase }; }, k);
  for (const [k, n] of [['fire', 1], ['wind', 2], ['growth', 3]]) {
    const at = await p.evaluate((k) => { const q = window.__nature.places.find((x) => x.key === k); return [q.x, q.z]; }, k);
    // stand 3 m off, toward the start, looking down at it
    await p.evaluate(([x, z]) => { window.lab.teleport(x, z + 3, x, z); window.lab.follow.pitch = 0.62; window.lab.step(1 / 60, 3); }, at);
    await p.screenshot({ path: `shots/nature/${n}a-${k}-before.jpg`, quality: 85 });
    const yaw0 = await p.evaluate(() => window.lab.follow.yaw);
    await p.mouse.move(640, 360); await p.mouse.down();
    let t = 0, shot = false;
    for (;;) {
      const s = await st(k);
      if (!shot && s.play > 0.6) { await p.screenshot({ path: `shots/nature/${n}b-${k}-answers.jpg`, quality: 85 }); shot = true; console.log(k, 'answers at', t.toFixed(1), 's'); }
      if (s.phase !== 'play' || t > 40) { console.log(k, 'realised at', t.toFixed(1), 's', JSON.stringify(s)); break; }
      await p.evaluate(({ yaw0, t, still }) => { for (let i = 0; i < 10; i++) { const u = t + i / 60; window.lab.follow.yaw = yaw0 + (still ? 0 : 0.2 * Math.sin(u * 7)); window.lab.step(1 / 60, 1); } }, { yaw0, t, still: k === 'growth' });
      t += 10 / 60;
    }
    await p.mouse.up();
    await p.evaluate(() => window.lab.step(1 / 60, 80)); await p.screenshot({ path: `shots/nature/${n}c-${k}-gathering.jpg`, quality: 85 }); await p.evaluate(() => window.lab.step(1 / 60, 150)); await p.screenshot({ path: `shots/nature/${n}d-${k}-realised.jpg`, quality: 85 });
    console.log(k, JSON.stringify(await st(k)), await p.evaluate(() => document.getElementById('wm-name')?.textContent));
  }
  console.log('known', await p.evaluate(() => window.__play && JSON.stringify(window.__nature.places.map((q) => q.phase))));
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
} finally { await b.close(); }
