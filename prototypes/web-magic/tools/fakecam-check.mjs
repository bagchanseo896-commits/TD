// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: the whole webcam path (?cam) run against the browser's own fake camera (a test pattern), never the real
// webcam: the stream opens, MediaPipe runs on every frame, the game keeps going. Prints frames a second.
import { chromium } from 'playwright-core';
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'] });
try {
  const ctx = await b.newContext({ viewport: { width: 1280, height: 720 }, permissions: ['camera'] });
  const p = await ctx.newPage();
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/GPU stall|wizard\.glb|404/.test(m.text())) errors.push(m.text().slice(0, 200)); if (/no webcam/.test(m.text())) errors.push(m.text()); });
  await p.goto('http://127.0.0.1:5561/?sandbox&nopad&nomusic&cam&patch-test=1');
  await p.waitForFunction(() => window.__hands?.source === 'mediapipe', null, { timeout: 180000 });
  const devices = await p.evaluate(async () => (await navigator.mediaDevices.enumerateDevices()).filter((d) => d.kind === 'videoinput').map((d) => d.label));
  console.log('camera in use:', JSON.stringify(devices));
  await p.waitForTimeout(3000);
  const fps = await p.evaluate(() => new Promise((res) => { const out = []; let n = 0, t0 = performance.now(), sec = t0; const f = (now) => { n++; if (now - sec >= 1000) { out.push(Math.round((n * 1000) / (now - sec))); n = 0; sec = now; } if (now - t0 < 8000) requestAnimationFrame(f); else res(out); }; requestAnimationFrame(f); }));
  console.log('fps with tracking (headless):', fps.join(' '));
  console.log('hands seen in the test pattern:', JSON.stringify(await p.evaluate(() => window.__hands.frame)));
  await p.screenshot({ path: 'shots/fakecam.jpg', quality: 80 });
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
} finally { await b.close(); }
