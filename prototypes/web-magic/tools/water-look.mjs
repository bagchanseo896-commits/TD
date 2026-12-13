// PROTOTYPE - NOT FOR PRODUCTION
// web-magic: Water found by playing with it (play.js). At the pond's edge with the mouse held (the no-camera way:
// the middle of the view touches the water), the view swept to and fro stirs it; stills as it answers, the
// realisation, and Water poured afterwards. No webcam.
import { mkdirSync } from 'node:fs';
import { chromium } from 'playwright-core';
import { guard } from './no-pointer-lock.mjs';
guard(chromium);
mkdirSync('shots/water', { recursive: true });
const b = await chromium.launch({ executablePath: process.env.CHROME, headless: true, args: ['--mute-audio', '--ignore-gpu-blocklist', '--use-angle=d3d11', '--enable-gpu'] });
try {
  const p = await b.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message.slice(0, 300)));
  p.on('console', (m) => { if (m.type() === 'error' && !/404|GPU stall/.test(m.text())) errors.push(m.text().slice(0, 200)); });
  await p.goto('http://127.0.0.1:5561/?sandbox&capture&nopad&nomusic');
  await p.waitForFunction(() => window.lab?.ready, null, { timeout: 180000 });
  await p.evaluate(() => { for (const id of ['title', 'note', 'reset-tip']) { const e = document.getElementById(id); if (e) e.style.display = 'none'; } window.lab.teleport(19, -4, 19, 5); window.lab.follow.pitch = 0.42; });
  const st = () => p.evaluate(() => ({ play: +window.__play.play.toFixed(2), phase: window.__play.phase, known: window.__play.known }));
  console.log('start', JSON.stringify(await st()));
  await p.evaluate(() => window.lab.step(1 / 60, 2));
  await p.mouse.move(640, 360); await p.mouse.down();
  const yaw0 = await p.evaluate(() => window.lab.follow.yaw);
  let t = 0;
  const stir = async (until) => { for (;;) { const s = await st(); if (until(s) || t > 60) return s; await p.evaluate(({ yaw0, t }) => { for (let i = 0; i < 10; i++) { const k = t + i / 60; window.lab.follow.yaw = yaw0 + 0.32 * Math.sin(k * 5); window.lab.follow.pitch = 0.42 + 0.06 * Math.sin(k * 3.3); window.lab.step(1 / 60, 1); } }, { yaw0, t }); t += 10 / 60; } };
  await stir(() => t > 1.2); await p.screenshot({ path: 'shots/water/1-first-ripples.jpg', quality: 85 }); console.log('1', t.toFixed(1), JSON.stringify(await st()));
  await stir((s) => s.play > 0.6); await p.screenshot({ path: 'shots/water/2-water-answers.jpg', quality: 85 }); console.log('2', t.toFixed(1), JSON.stringify(await st()));
  await stir((s) => s.phase !== 'play'); await p.mouse.up();
  await p.evaluate(() => window.lab.step(1 / 60, 70)); await p.screenshot({ path: 'shots/water/3-rising.jpg', quality: 85 }); console.log('3', t.toFixed(1), JSON.stringify(await st()));
  await p.evaluate(() => window.lab.step(1 / 60, 75)); await p.screenshot({ path: 'shots/water/4-sphere.jpg', quality: 85 }); console.log('4', JSON.stringify(await st()));
  await p.evaluate(() => window.lab.step(1 / 60, 60)); await p.screenshot({ path: 'shots/water/5-known.jpg', quality: 85 }); console.log('5', JSON.stringify(await st()), await p.evaluate(() => document.getElementById('wm-name')?.textContent));
  // poured: Water in an arc onto the pond
  await p.evaluate(() => { window.lab.follow.pitch = 0.12; window.lab.setInput(() => ({ move: { x: 0, y: 0 }, walk: false, sprint: false, strafe: false, jump: false, jumpHeld: false, dash: false, resetHold: 0, look: { x: 0, y: 0 }, zoom: 0, device: 'pad', cast: true, spell: 0, pause: false, any: true, view: false, duel: null })); window.lab.step(1 / 60, 90); });
  await p.screenshot({ path: 'shots/water/6-poured.jpg', quality: 85 });
  console.log('6 key', await p.evaluate(() => window.__steer && document.querySelector('#wm-name')?.textContent));
  console.log(errors.length ? `errors: ${[...new Set(errors)].join(' | ')}` : 'no errors');
} finally { await b.close(); }
