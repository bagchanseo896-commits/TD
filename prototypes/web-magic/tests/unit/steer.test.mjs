// PROTOTYPE - NOT FOR PRODUCTION
// steer.js with made-up points: the head turns the view, the left hand's pinch sends them walking, a fist stops.
//   node --test tests/unit
import test from 'node:test';
import assert from 'node:assert/strict';
import { createSteer, pinchOf, headOf } from '../../src/steer.js';

const DT = 1 / 60;
// a hand's 21 points: wrist at (0.3, 0.8), a hand 0.12 high; thumb tip and index tip `gap` apart
const hand = (gap, tip = { x: 0.3, y: 0.55 }) => {
  const pts = Array.from({ length: 21 }, () => ({ x: 0.3, y: 0.7 }));
  pts[0] = { x: 0.3, y: 0.8 }; pts[9] = { x: 0.3, y: 0.68 };
  pts[8] = { ...tip }; pts[4] = { x: tip.x + gap * 0.12, y: tip.y };
  return { shape: 'point', tip, pts };
};
const run = (s, frames, input) => { let out; for (let i = 0; i < frames; i++) out = s.step(DT, input()); return out; };
const base = { ground: (a) => ({ x: (a.x - 0.5) * 20, z: 10 }), feet: { x: 0, z: 0 }, yaw: 0 };

test('pinch distance is measured against the size of the hand', () => {
  assert.ok(pinchOf(hand(0.1).pts) < 0.2);
  assert.ok(pinchOf(hand(1.2).pts) > 1);
});

test('a pinch sends them to the place the left index is on, and they walk there', () => {
  const s = createSteer();
  run(s, 5, () => ({ ...base, left: hand(1.2) }));
  assert.equal(s.target, null);
  run(s, 10, () => ({ ...base, left: hand(0.1) }));
  assert.deepEqual(s.target, { x: -4, z: 10 });
  const out = s.step(DT, { ...base, left: null });
  assert.ok(out.move.y > 0.5, 'walks on (the place is ahead)');
});

test('jitter about the threshold neither lets go nor pinches again', () => {
  const s = createSteer();
  run(s, 10, () => ({ ...base, left: hand(0.1) }));
  const first = s.target;
  // (between closed and opened: a pinch is held as it is)
  let n = 0; run(s, 30, () => ({ ...base, left: hand(n++ % 2 ? 0.36 : 0.44, { x: 0.9, y: 0.55 }) }));
  assert.equal(s.pinched, true);
  assert.deepEqual(s.target, first, 'not sent anywhere new without a new pinch');
});

test('a single closed frame is not a pinch', () => {
  const s = createSteer();
  s.step(DT, { ...base, left: hand(0.1) });
  s.step(DT, { ...base, left: hand(1.2) });
  assert.equal(s.target, null);
});

test('a fist stops them', () => {
  const s = createSteer();
  run(s, 10, () => ({ ...base, left: hand(0.1) }));
  assert.ok(s.target);
  s.step(DT, { ...base, left: { ...hand(1.2), shape: 'fist' } });
  assert.equal(s.target, null);
});

test('they stop when they get there', () => {
  const s = createSteer();
  run(s, 10, () => ({ ...base, left: hand(0.1, { x: 0.5, y: 0.5 }) }));
  const out = s.step(DT, { ...base, feet: { x: 0, z: 9.5 }, left: null });
  assert.equal(s.target, null); assert.equal(out.move.y, 0);
});

const turn = (s, yaw, frames, pitch = 0) => { let x = 0, y = 0; for (let i = 0; i < frames; i++) { const o = s.step(DT, { ...base, head: { yaw, pitch } }); x += o.look.x; y += o.look.y; } return { x, y }; };

test('the head at rest turns nothing, and a little is inside the dead zone', () => {
  const s = createSteer();
  assert.equal(turn(s, 0.05, 60).x, 0, 'the rest is learnt first, where the head is');
  assert.ok(Math.abs(turn(s, 0.06, 60).x) < 1e-9, 'inside the dead zone');
});

test('a ratchet: turned left and brought back, the view stays left; the same to the right', () => {
  for (const side of [-1, 1]) {
    const s = createSteer(); turn(s, 0, 60);
    const there = turn(s, 0.2 * side, 90).x;
    assert.ok(there * side > 0.5 && there * side < 0.8, `turned ${there.toFixed(2)} rad for a head turned 0.2`);
    assert.ok(Math.abs(turn(s, 0.2 * side, 60).x) < 1e-3, 'held there, it stays (it does not keep turning)');
    assert.ok(Math.abs(turn(s, 0, 90).x) < 1e-9, 'brought back, the view stays where it was turned');
    const again = turn(s, 0.2 * side, 90).x;
    assert.ok(again * side > 0.5, 'and turned again, it goes on round the same way');
  }
});

test('a shaking head does not creep', () => {
  const s = createSteer(); turn(s, 0, 60); turn(s, 0.15, 60);
  let x = 0; for (let i = 0; i < 300; i++) x += s.step(DT, { ...base, head: { yaw: 0.15 + (i % 2 ? 0.02 : -0.02), pitch: 0 } }).look.x;
  assert.ok(Math.abs(x) < 0.08, `crept ${x.toFixed(3)} rad in 5 s`);
});

test('turned far, it keeps turning; up and down are left alone', () => {
  const s = createSteer(); turn(s, 0, 60);
  turn(s, 0.45, 60);
  assert.ok(turn(s, 0.45, 60).x > 0.2, 'past the edge it goes on round');
  assert.equal(turn(s, 0, 30, 0.4).y, 0, 'a raised head does not look up');
});

test('K: where the head rests is learnt again', () => {
  const s = createSteer(); turn(s, 0, 60); turn(s, 0.2, 60);
  s.recalibrate();
  turn(s, 0.2, 40);
  assert.ok(Math.abs(turn(s, 0.2, 30).x) < 1e-3, 'the new rest is where it is now');
});

test('head angles from face points: nose to the right of the cheeks is turned right', () => {
  const f = Array.from({ length: 478 }, () => ({ x: 0.5, y: 0.5 }));
  f[234] = { x: 0.4, y: 0.5 }; f[454] = { x: 0.6, y: 0.5 }; f[33] = { x: 0.45, y: 0.45 }; f[263] = { x: 0.55, y: 0.45 }; f[152] = { x: 0.5, y: 0.65 };
  f[1] = { x: 0.54, y: 0.45 + 0.2 * 0.42 };
  const h = headOf(f);
  assert.ok(h.yaw > 0.3 && Math.abs(h.pitch) < 0.05, JSON.stringify(h));
});
