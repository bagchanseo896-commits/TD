// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: a page learnt by its gesture. The scripted hands (?demo) make the Cleave's gesture by the first page:
// stills of the page waiting with its gesture shown, the gesture being made, and the page gone to the book. No webcam.
import { mkdirSync } from 'node:fs';
import { chromium } from 'playwright-core';
import { guard } from './no-pointer-lock.mjs';
guard(chromium);
mkdirSync('shots/learn', { recursive: true });
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/404|GPU stall/.test(m.text())) errors.push(m.text().slice(0, 200)); });
  await p.goto('http://127.0.0.1:5561/?sandbox&capture&nopad&nomusic&demo');
  await p.waitForFunction(() => window.lab?.ready, null, { timeout: 180000 });
  const shot = (n) => p.screenshot({ path: `shots/learn/${n}.jpg`, quality: 86 });
  const state = () => p.evaluate(() => ({ t: window.__demoT?.(), teach: window.__found.teaching?.key ?? null, found: window.__found.count, hands: window.__hands.stage, key: window.lab.spells.key }));
  await p.evaluate(() => { for (const id of ['title', 'note', 'reset-tip']) { const e = document.getElementById(id); if (e) e.style.display = 'none'; } const L = window.lab, P = window.__found.pages[0].root.position; L.teleport(P.x + 1.4, P.z + 1.4, P.x, P.z); });
  for (const [n, name] of [[8, '1-page-comes'], [28, '2-gesture-shown'], [12, '3-three-fingers'], [30, '4-drawing'], [14, '5-opened'], [30, '6-learnt'], [80, '7-after']]) {
    await p.evaluate((n) => window.lab.step(1 / 60, n), n);
    await p.waitForTimeout(250);
    await shot(name); console.log(name, JSON.stringify(await state()));
  }
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
} finally { await b.close(); }
