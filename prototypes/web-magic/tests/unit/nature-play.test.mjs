// PROTOTYPE - NOT FOR PRODUCTION
// nature.js with made-up ground: each place is learnt only by being played with in its own way (the campfire and the
// dandelions fanned or swept quickly, the sprout held over quietly), not the other way, and play fades when left.
//   node --test tests/unit
import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three';
// (spells.js reads the page's address when it loads)
globalThis.location ??= new URL('http://localhost/');
const { createNature, gainOf, NATURE } = await import('../../src/nature.js');
const { SPELLS } = await import('../../src/spells.js');

const DT = 1 / 60;
const idx = (k) => SPELLS.findIndex((s) => s.key === k);
// one place at a time, at (0, 3) on flat ground; the camera above it looks straight down, so a touch at (sx, sy)
// of the view lands at a known spot near it
function rig(spot) {
  const camera = new THREE.PerspectiveCamera(70, 1, 0.1, 100);
  camera.position.set(0, 3, 3); camera.lookAt(0, 0, 3.0001); camera.updateMatrixWorld(); camera.updateProjectionMatrix();
  const world = { ground: () => 0, aim(o, d, max) { const t = o.y / Math.max(1e-3, -d.y); return t > 0 && t < max ? { none: false, dist: t, point: o.clone().addScaledVector(d, t) } : { none: true, dist: 1e9 }; } };
  const known = [];
  const spells = { get known() { return known; }, learn(i) { known.push(i); } };
  const nature = createNature({ scene: new THREE.Scene(), world, camera, fx: { spawn() {} }, spells, spots: [{ ...spot, x: 0, z: 3 }] });
  return { nature, known };
}
const run = (r, s, f) => { for (let t = 0; t < s; t += DT) r.nature.update(DT, f(t)); };
const wave = (t) => [{ x: 0.5 + 0.12 * Math.sin(t * 9), y: 0.5, right: true }];
const still = () => [{ x: 0.5, y: 0.5 }];

for (const key of ['fire', 'wind']) {
  test(`${key}: played with quickly it is learnt; a still hand is not enough`, () => {
    const spot = { key, r: 1.6, way: 'fast', colour: [1, 1, 1] };
    const a = rig(spot); run(a, 25, wave); assert.ok(a.known.includes(idx(key)), `play ${a.nature.places[0].play.toFixed(2)}`);
    const b = rig(spot); run(b, 25, still); assert.equal(b.known.length, 0);
  });
}

test('growth: held over quietly it is learnt; waving at it is not', () => {
  const spot = { key: 'growth', r: 1.4, way: 'still', colour: [1, 1, 1] };
  const a = rig(spot); run(a, 15, still); assert.ok(a.known.includes(idx('growth')), `play ${a.nature.places[0].play.toFixed(2)}`);
  const b = rig(spot); run(b, 15, wave); assert.equal(b.known.length, 0);
});

test('a right hand on a place is told (so it does not take out the Cleave)', () => {
  const r = rig({ key: 'fire', r: 1.6, way: 'fast', colour: [1, 1, 1] });
  r.nature.update(DT, wave(0)); assert.equal(r.nature.touchRight, true);
  r.nature.update(DT, []); assert.equal(r.nature.touchRight, false);
});

test('play fades when left; gain by the way of the place', () => {
  const r = rig({ key: 'fire', r: 1.6, way: 'fast', colour: [1, 1, 1] });
  run(r, 3, wave); const was = r.nature.places[0].play;
  run(r, 5, () => []); assert.ok(r.nature.places[0].play < was);
  assert.equal(gainOf('still', 1, DT), 0); assert.ok(gainOf('still', 0, DT) > 0); assert.equal(gainOf('fast', 0, DT), 0);
  assert.ok(NATURE.fade > 0);
});
