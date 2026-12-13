// PROTOTYPE - NOT FOR PRODUCTION
// The Cleave by hand (hands.js) with made-up hands: the index up takes the brush out, a pinch draws, letting go cuts,
// a fist before the pinch puts it away; a pinch that shakes about its threshold does not cut.
//   node --test tests/unit
import test from 'node:test';
import assert from 'node:assert/strict';
import { createHands } from '../../src/hands.js';

const DT = 1 / 60;
const camera = { fov: 70, aspect: 16 / 9 };
const point = (pinch, x = 0.6, y = 0.45) => ({ shape: 'point', palm: { x, y: y + 0.1 }, tip: { x, y }, pinch });
const fist = () => ({ shape: 'fist', palm: { x: 0.6, y: 0.55 }, tip: { x: 0.6, y: 0.5 }, pinch: 1.2 });

function rig(key = 'cleave') {
  let right = null;
  const h = createHands({ camera, spellKey: () => key });
  h.use({ name: 'test', read: () => ({ left: null, right }) });
  const inp = () => ({ look: { x: 0, y: 0 }, move: { x: 0, y: 0 }, cast: false });
  const run = (hand, frames) => { right = hand; const seen = []; let i; for (let k = 0; k < frames; k++) { i = inp(); h.apply(i, DT); seen.push(h.stage); } return { seen, inp: i }; };
  return { h, run };
}

test('index up: the brush comes out and waits (not drawing)', () => {
  const { h, run } = rig();
  run(point(1.2), 20);
  assert.equal(h.stage, 'ready');
});

test('pinched it draws; let go it cuts', () => {
  const { h, run } = rig();
  run(point(1.2), 20);
  const d = run(point(0.1, 0.7, 0.45), 20);
  assert.equal(h.stage, 'draw'); assert.equal(d.inp.cast, true, 'the press is held while drawing');
  const c = run(point(1.2, 0.8, 0.45), 3);
  assert.ok(c.seen.includes('cut'), c.seen.join(','));
});

test('a pinch shaking between the thresholds keeps drawing', () => {
  const { h, run } = rig();
  run(point(1.2), 20); run(point(0.1), 10);
  for (let k = 0; k < 30; k++) run(point(k % 2 ? 0.35 : 0.46), 1);
  assert.equal(h.stage, 'draw');
});

test('a fist before the pinch puts the brush away', () => {
  const { h, run } = rig();
  run(point(1.2), 20);
  run(fist(), 20);
  assert.equal(h.stage, 'idle');
});

test('a pinch already closed does not take the brush out', () => {
  const { h, run } = rig();
  run(point(0.1), 30);
  assert.equal(h.stage, 'idle');
});

test('no spell known: the hand does nothing', () => {
  const { h, run } = rig(null);
  run(point(1.2), 20); run(point(0.1), 20);
  assert.equal(h.stage, 'idle');
});
