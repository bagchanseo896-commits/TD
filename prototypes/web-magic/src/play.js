// PROTOTYPE - NOT FOR PRODUCTION
// Playing with the world until it answers: the owner's "not finding pages, but playing with water until you realise".
// Water first. At the pond and the stream, a hand (its index tip as seen) or, without a camera, the middle of the view
// with the mouse held, touches the water where it points: rings spread from it, and stirred quickly it splashes.
// The more it is played with the more the water answers: the rings brighten, drops hang a while in the air, then
// rise and follow the hand. Played with enough, the realisation: the water lifts in a turning column to the hand,
// gathers into a sphere before the eyes, bursts into mist, and Water is known.
// No text: what is going on is shown, as the rest of web-magic does.
import * as THREE from 'three';
import { SPELLS } from './spells.js';

/** How much play is enough, and how quickly it fades when left alone (s). Tuning. */
export const PLAY = { need: 1, perMetre: 0.045, perSecondStill: 0.01, fade: 0.012, reach: 8 };

/** Play gained this frame from how far the touch moved over the water (m) and for how long (s). Pure, for tests. */
export function playGain(moved, dt, T = PLAY) {
  return Math.min(moved, 3 * dt) * T.perMetre + T.perSecondStill * dt;
}

export function createPlay({ scene, world, camera, fx, spells, onRealize }) {
  const WATER_I = SPELLS.findIndex((s) => s.key === 'water');
  const rnd = (a) => (Math.random() - 0.5) * 2 * a;
  // ---- rings on the water ----
  const ringGeo = new THREE.RingGeometry(0.86, 1, 48).rotateX(-Math.PI / 2);
  const rings = Array.from({ length: 28 }, () => {
    const m = new THREE.Mesh(ringGeo, new THREE.MeshBasicMaterial({ color: 0xcfeaff, transparent: true, opacity: 0, depthWrite: false, toneMapped: false, blending: THREE.AdditiveBlending }));
    m.visible = false; m.renderOrder = 4; scene.add(m); return { m, t: 9, life: 1.6, size: 2 };
  });
  let ri = 0;
  const ripple = (p, size = 2, strength = 1) => {
    const r = rings[ri++ % rings.length];
    r.m.position.set(p.x, world.water + 0.015, p.z); r.t = 0; r.life = 1.2 + 0.8 * size / 3; r.size = size; r.k = strength; r.m.visible = true;
  };
  // ---- the touch ----
  const ndc = new THREE.Vector3(), dir = new THREE.Vector3();
  const waterAt = (sx, sy) => {
    ndc.set(sx * 2 - 1, -(sy * 2 - 1), 0.5).unproject(camera);
    dir.copy(ndc).sub(camera.position).normalize();
    const hit = world.aim(camera.position, dir, PLAY.reach);
    return hit.water && hit.dist < PLAY.reach ? hit.point.clone() : null;
  };
  let play = 0, last = [null, null], sinceRing = [0, 0], phase = 'play', phaseT = 0, orbit = null, last2 = null, glintT = 0;
  const sphere = new THREE.Vector3(), up = new THREE.Vector3();

  const api = {
    /** how far the water has been played with: 0 .. 1 */
    get play() { return play; },
    /** play (playing), rising (the realisation), known */
    get phase() { return phase; },
    get known() { return spells.known.includes(WATER_I); },
    /** the right hand is on the water this frame (it plays, so it does not take out the Cleave: main.js) */
    wetRight: false,
    /** the middle of the view is on the water with the mouse held (then the press plays, it does not cast: main.js) */
    wetMouse: false,
    /** the middle of the view is on the water within reach (a press there plays with it) */
    onWater() { return Boolean(waterAt(0.5, 0.5)); },
    /** rings where poured water comes down on water (the Water spell, spells.js onSplash) */
    splash(p, onWater, dt) { if (onWater && Math.random() < dt * 9) ripple(p, 1.2 + Math.random() * 1.6, 0.8); },
    /**
     * One frame. touches: points of the view (0..1) that may be on the water (the hands' index tips, or the middle
     * of the view while the mouse is held).
     */
    update(dt, touches) {
      // rings spread and fade
      for (const r of rings) {
        if (!r.m.visible) continue;
        r.t += dt; const k = r.t / r.life;
        if (k >= 1) { r.m.visible = false; continue; }
        const s = 0.15 + r.size * (1 - (1 - k) ** 2); r.m.scale.set(s, 1, s);
        r.m.material.opacity = (1 - k) ** 1.5 * 0.55 * r.k * (0.6 + 0.8 * Math.min(1, play * 1.4));
      }
      if (phase === 'known') return;
      if (phase === 'rising') { rise(dt); return; }
      // glints on the water near the pond, now and then, to draw them to it
      glintT -= dt;
      if (glintT < 0 && Math.hypot(camera.position.x - 19, camera.position.z - 5) < 34) {
        glintT = 0.08;
        const a = Math.random() * 6.283, r = Math.sqrt(Math.random()) * 6.5, x = 19 + Math.cos(a) * r, z = 5 + Math.sin(a) * r;
        if (world.ground(x, z) < world.water) fx.spawn({ kind: 3, x, y: world.water + 0.06, z, vy: 0.05, life: 0.5 + 0.4 * Math.random(), size: [0.09, 0.03], colour: [0.85, 0.95, 1] });
      }
      let touched = false;
      api.wetRight = false; api.wetMouse = false;
      (touches ?? []).slice(0, 2).forEach((s, k) => {
        const p = s ? waterAt(s.x, s.y) : null;
        if (!p) { last[k] = null; return; }
        if (s.right) api.wetRight = true;
        if (s.mouse) api.wetMouse = true;
        touched = true;
        const was = last[k], moved = was ? Math.hypot(p.x - was.x, p.z - was.z) : 0;
        last[k] = p; last2 = p;
        sinceRing[k] += dt;
        // a ring now and then from a hand held in the water, and one for every bit of way it is drawn across it
        if (sinceRing[k] > 0.55 || moved > 0.28 || !was) { ripple(p, 1.3 + Math.min(2, moved * 6), 1); sinceRing[k] = 0; }
        // stirred quickly it splashes; the more it has been played with, the longer the drops hang and the brighter
        const speed = moved / Math.max(dt, 1e-3), n = Math.min(14, speed * 2.2) * dt * 8;
        const hang = Math.min(1, play * 1.5);
        for (let q = Math.floor(n) + (Math.random() < n % 1 ? 1 : 0); q > 0; q--) {
          fx.spawn({ kind: 1, x: p.x + rnd(0.15), y: world.water + 0.05, z: p.z + rnd(0.15), vx: rnd(1.2), vy: 1.6 + 2.4 * Math.random(), vz: rnd(1.2), life: 0.5 + 0.9 * hang, size: [0.02, 0.04 + 0.02 * hang], colour: hang > 0.5 ? [0.7, 0.92, 1] : [0.55, 0.78, 0.95], grav: -9 * (1 - 0.8 * hang), drag: 0.6 * hang });
        }
        // later on the water rises toward the hand by itself: drops lift and wind up round where it touches
        if (play > 0.55 && Math.random() < dt * 12 * play) {
          const a = Math.random() * 6.283, r = 0.6;
          fx.spawn({ kind: 1, x: p.x + Math.cos(a) * r, y: world.water + 0.05, z: p.z + Math.sin(a) * r, vx: -Math.sin(a) * 1.4, vy: 1 + 1.4 * play, vz: Math.cos(a) * 1.4, life: 1.2, size: [0.03, 0.05], colour: [0.75, 0.95, 1], grav: 0, drag: 0.4 });
        }
        play = Math.min(PLAY.need, play + playGain(moved, dt));
      });
      if (!touched) play = Math.max(0, play - PLAY.fade * dt);
      if (play >= PLAY.need && !api.known) { phase = 'rising'; phaseT = 0; orbit = last2 ?? camera.position.clone(); }
    },
  };

  // The realisation: the water lifts in a turning column from where it was touched, gathers into a sphere before
  // the eyes, and bursts into mist; then Water is known.
  function rise(dt) {
    phaseT += dt;
    camera.getWorldDirection(up);
    up.y = 0; up.normalize();
    sphere.copy(camera.position).addScaledVector(up, 1.8); sphere.y -= 0.2;   // (before the eyes, whichever way they look)
    const T1 = 2.2, T2 = 3.4;
    if (phaseT < T1) {
      if (Math.random() < dt * 3) ripple(orbit, 3 + Math.random() * 2, 1.4);
      const n = 140 * dt;
      for (let q = Math.floor(n) + (Math.random() < n % 1 ? 1 : 0); q > 0; q--) {
        const a = Math.random() * 6.283, r = 0.4 + 1.4 * Math.random(), x = orbit.x + Math.cos(a) * r, z = orbit.z + Math.sin(a) * r, y = world.water + 0.05;
        const T = 0.8 + 0.6 * Math.random();
        // (drawn up and in to the sphere, turning as it goes)
        fx.spawn({ kind: 1, x, y, z, vx: (sphere.x - x) / T - Math.sin(a) * 2, vy: (sphere.y - y) / T, vz: (sphere.z - z) / T + Math.cos(a) * 2, life: T, size: [0.03, 0.055], colour: Math.random() < 0.5 ? [0.45, 0.78, 1] : [0.85, 0.97, 1] });
      }
    }
    if (phaseT > 0.9 && phaseT < T2) {
      // the sphere: drops turning on it, brighter as it fills
      const k = Math.min(1, (phaseT - 0.9) / 1.3), n = 90 * dt;
      for (let q = Math.floor(n) + (Math.random() < n % 1 ? 1 : 0); q > 0; q--) {
        const u = Math.random() * 6.283, v = Math.acos(2 * Math.random() - 1), R = 0.22 + 0.1 * k;
        const x = sphere.x + R * Math.sin(v) * Math.cos(u), y = sphere.y + R * Math.cos(v), z = sphere.z + R * Math.sin(v) * Math.sin(u);
        fx.spawn({ kind: 3, x, y, z, vx: -Math.sin(u) * 0.8, vz: Math.cos(u) * 0.8, life: 0.25, size: [0.06 + 0.06 * k, 0.03], colour: [0.75, 0.93, 1] });
      }
    }
    if (phaseT >= T2) {
      // it bursts: a ring of drops out and a soft mist, and the water is known
      for (let i = 0; i < 90; i++) { const a = Math.random() * 6.283, b = rnd(1), sp = 2 + 3 * Math.random(); fx.spawn({ kind: 1, x: sphere.x, y: sphere.y, z: sphere.z, vx: Math.cos(a) * sp, vy: b * sp, vz: Math.sin(a) * sp, life: 0.8 + 0.5 * Math.random(), size: [0.025, 0.045], colour: [0.8, 0.95, 1], grav: -5 }); }
      for (let i = 0; i < 6; i++) fx.spawn({ kind: 2, x: sphere.x + rnd(0.3), y: sphere.y, z: sphere.z + rnd(0.3), vx: rnd(0.6), vy: 0.3, vz: rnd(0.6), life: 1.6, size: [0.5, 1.8], colour: [0.85, 0.94, 1], alpha: 0.25 });
      phase = 'known';
      spells.learn(WATER_I);
      onRealize?.(SPELLS[WATER_I]);
    }
  }
  return api;
}
