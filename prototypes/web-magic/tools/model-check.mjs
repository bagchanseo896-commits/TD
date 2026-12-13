// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: MediaPipe's hand landmarker loaded and run once on a blank picture, no webcam (?modelcheck).
import { chromium } from 'playwright-core';
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: 960, height: 540 } });
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/GPU stall/.test(m.text())) errors.push(m.text().slice(0, 200)); });
  p.on('response', (r) => { if (r.status() >= 400) errors.push(`${r.status()} ${r.url()}`); });
  await p.goto('http://127.0.0.1:5561/?sandbox&nopad&nomusic&modelcheck&patch-test=1');
  await p.waitForFunction(() => window.__model, null, { timeout: 180000 });
  console.log('model:', JSON.stringify(await p.evaluate(() => window.__model)));
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
} finally { await b.close(); }
