// PROTOTYPE - NOT FOR PRODUCTION
// play.js with a made-up pond: stirring the water long enough brings the realisation and Water is learnt; a hand only
// resting in it, or none, does not; play left alone fades.
//   node --test tests/unit
import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three';
// (spells.js reads the page's address when it loads)
globalThis.location ??= new URL('http://localhost/');
const { createPlay, PLAY } = await import('../../src/play.js');
const { SPELLS } = await import('../../src/spells.js');

const DT = 1 / 60, WATER_I = SPELLS.findIndex((s) => s.key === 'water');
function rig() {
  const camera = new THREE.PerspectiveCamera(70, 16 / 9, 0.1, 500);
  camera.position.set(19, 2, 0); camera.lookAt(19, 0, 5); camera.updateMatrixWorld(); camera.updateProjectionMatrix();
  // the whole world is water a little way below: every point of the view within reach lands on it
  const world = { water: -0.14, ground: () => -1, aim(o, d, max) { const t = (o.y - -0.14) / Math.max(1e-3, -d.y); return t > 0 && t < max ? { water: true, dist: t, point: o.clone().addScaledVector(d, t) } : { water: false, dist: 1e9, point: o.clone() }; } };
  const known = [];
  const spells = { get known() { return known; }, learn(i) { known.push(i); } };
  let realised = null;
  const play = createPlay({ scene: new THREE.Scene(), world, camera, fx: { spawn() {} }, spells, onRealize: (s) => { realised = s; } });
  return { play, known, get realised() { return realised; } };
}
const run = (r, seconds, touches) => { for (let t = 0; t < seconds; t += DT) r.play.update(DT, touches(t)); };

test('stirring the water brings the realisation, and Water is known', () => {
  const r = rig();
  run(r, 20, (t) => [{ x: 0.5 + 0.2 * Math.sin(t * 6), y: 0.6, right: true }]);
  assert.ok(r.known.includes(WATER_I), `play reached ${r.play.play.toFixed(2)}`);
  assert.equal(r.realised?.key, 'water');
});

test('the right hand on the water is told (so it does not take out the Cleave)', () => {
  const r = rig();
  r.play.update(DT, [{ x: 0.5, y: 0.6, right: true }]);
  assert.equal(r.play.wetRight, true);
  r.play.update(DT, []);
  assert.equal(r.play.wetRight, false);
});

test('a hand only resting in the water is not enough in 10 s', () => {
  const r = rig();
  run(r, 10, () => [{ x: 0.5, y: 0.6 }]);
  assert.equal(r.known.length, 0); assert.ok(r.play.play < 0.5);
});

test('left alone, play fades', () => {
  const r = rig();
  run(r, 4, (t) => [{ x: 0.5 + 0.2 * Math.sin(t * 6), y: 0.6 }]);
  const was = r.play.play;
  run(r, 10, () => []);
  assert.ok(r.play.play < was);
  assert.ok(PLAY.fade > 0);
});
