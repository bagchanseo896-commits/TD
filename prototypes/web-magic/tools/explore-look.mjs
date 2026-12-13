// PROTOTYPE - NOT FOR PRODUCTION
// web-magic, discovery: stills of the start (the pages' lights over the meadow), a page found (flying in, the banner),
// a wide view from above with every light, and fire cast once the page is had. No webcam. Serve dist on 5561 first.
import { mkdirSync } from 'node:fs';
import { chromium } from 'playwright-core';
import { guard } from './no-pointer-lock.mjs';
guard(chromium);
mkdirSync('shots/explore', { recursive: true });
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/404|GPU stall/.test(m.text())) errors.push(m.text().slice(0, 200)); });
  await p.goto('http://127.0.0.1:5561/?sandbox&capture&nopad&nomusic');
  await p.waitForFunction(() => window.lab?.ready, null, { timeout: 180000 });
  const shot = (n) => p.screenshot({ path: `shots/explore/${n}.jpg`, quality: 86 });
  const say = async (n) => console.log(n, JSON.stringify(await p.evaluate(() => ({ found: window.__found.count, key: window.lab.spells.key, feet: window.lab.walker.feet.toArray().map((v) => +v.toFixed(1)) }))));
  await p.evaluate(() => { for (const id of ['title', 'note', 'reset-tip']) { const e = document.getElementById(id); if (e) e.style.display = 'none'; } window.lab.step(1 / 60, 30); });
  await shot('1-start'); await say('start');
  // walk to the first page (as the left hand would: forward), and stand by it
  await p.evaluate(() => { const L = window.lab, P = window.__found.pages[0].root.position, f = L.walker.feet; L.teleport(P.x + 3.2, P.z + 3.2, P.x, P.z); L.step(1 / 60, 20); });
  await shot('2-near'); await say('near');
  await p.evaluate(() => { const L = window.lab, P = window.__found.pages[0].root.position; L.teleport(P.x + 1.2, P.z + 1.2, P.x, P.z); L.step(1 / 60, 22); });
  await shot('3-flying');
  await p.evaluate(() => window.lab.step(1 / 60, 50));
  await p.waitForTimeout(1200); await shot("4-found"); await say("found");
  // from above: every light still to find
  await p.evaluate(() => { const L = window.lab; L.view([12, 40, 62], [0, 0, 5]); L.step(1 / 60, 2); });
  await shot('5-from-above');
  await p.evaluate(() => { const L = window.lab; L.view(); });
  // the fire page found, and cast at the cottage
  await p.evaluate(() => { const L = window.lab, P = window.__found.pages[1].root.position; L.teleport(P.x + 1, P.z + 1, -10, 30); L.step(1 / 60, 80); });
  await shot('6-fire-found'); await say('fire');
  await p.evaluate(() => { const L = window.lab; L.teleport(-4, 20, -10, 30); L.step(1 / 60, 10); L.spells.press(); L.step(1 / 60, 40); });
  await shot('7-fire-held');
  await p.evaluate(() => { const L = window.lab; L.spells.release(); L.step(1 / 60, 30); });
  await shot('8-fire-thrown');
  await p.evaluate(() => window.lab.step(1 / 60, 60));
  await shot('9-burning'); await say('end');
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
} finally { await b.close(); }
