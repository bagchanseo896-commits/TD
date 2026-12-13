// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: walking by the shoulders with made-up poses fed in place of the webcam (no camera): shoulders swung in
// turn walk on, each step a dip of the eye and a footfall; stopped, they stand. Prints where they got to and the steps.
import { chromium } from 'playwright-core';
import { guard } from './no-pointer-lock.mjs';
guard(chromium);
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: 960, height: 540 } });
  const errors = []; p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  await p.goto('http://127.0.0.1:5561/?sandbox&capture&nopad&nomusic');
  await p.waitForFunction(() => window.lab?.ready, null, { timeout: 180000 });
  const r = await p.evaluate(() => {
    let t = 0, lift = 0;
    const pose = () => { const q = Array.from({ length: 33 }, () => ({ x: 0.5, y: 0.5, z: 0 })); q[11] = { x: 0.35, y: 0.7 - lift * 0.3, z: 0 }; q[12] = { x: 0.65, y: 0.7, z: 0 }; q[7] = { x: 0.45, y: 0.4, z: 0 }; q[8] = { x: 0.55, y: 0.4, z: 0 }; q[0] = { x: 0.5, y: 0.42, z: 0 }; return q; };
    window.__hands.use({ name: 'test', read: () => ({ left: null, right: null, pose: pose(), head: { yaw: 0, pitch: 0 } }) });
    window.lab.teleport(4, 40, 4, 60);
    const w = window.lab.walker, from = w.feet.clone(), eye = [];
    for (let i = 0; i < 180; i++) { t += 1 / 60; lift = 0.08 * Math.sin(t * Math.PI * 2 * 0.9); window.lab.step(1 / 60, 1); if (i % 10 === 0) eye.push(+(window.lab.camera.position.y - w.feet.y).toFixed(3)); }
    const walked = +w.feet.distanceTo(from).toFixed(2), steps = window.__shoulders.steps;
    lift = 0; for (let i = 0; i < 60; i++) window.lab.step(1 / 60, 1);
    return { walked, steps, after: +window.__shoulders.speed.toFixed(2), eye };
  });
  console.log(JSON.stringify(r));
  console.log(errors.length ? `errors: ${errors.join(' | ')}` : 'no errors');
} finally { await b.close(); }
