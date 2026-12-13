// PROTOTYPE - NOT FOR PRODUCTION
// More of the world to play with until it answers (as play.js does with the pond's water), one place for each:
//   Fire    a campfire burnt down to embers by the path. Fanned (a hand moved quickly over it) the embers wake:
//           sparks, then small flames, then sparks that follow the hand. -> Fire is known.
//   Wind    a patch of dandelion clocks on the slope. Swept through (a hand drawn across them) the seeds blow off the
//           way the hand went, and the clocks come back; later lines of wind show and the seeds wind round the hand.
//           -> Wind is known.
//   Growth  a wilted sprout among stones. Held over quietly (a hand kept still by it), it lifts and greens, leaves
//           open, and at the last a flower. -> Growth is known.
// The same as the water each time: touched where a hand's index tip is as seen (or the middle of the view with the
// mouse held), a measure of play that only fills as it is played with in its own way and fades when left, the
// world answering more as it fills, and the realisation: it gathers into a light before the eyes and bursts.
// No text. Each place glints now and then when one is near, to be found.
import * as THREE from 'three';
import { SPELLS } from './spells.js';

/** Where each is, and how it is played with: fast (moved quickly over it) or still (held still by it). Tuning. */
export const SPOTS = [
  { key: 'fire', x: -4.5, z: 17.5, r: 1.6, way: 'fast', colour: [1, 0.55, 0.18] },
  { key: 'wind', x: 4.5, z: 12.5, r: 2.8, way: 'fast', colour: [0.88, 1, 0.94] },
  { key: 'growth', x: -7.5, z: 24, r: 1.4, way: 'still', colour: [0.55, 1, 0.35] },
];
export const NATURE = { perMetre: 0.05, perStill: 0.11, fade: 0.02, reach: 9, stillBelow: 0.35 };

/** Play gained this frame at a place played with in the given way, from how far the touch moved (m) in dt (s). Pure. */
export function gainOf(way, moved, dt, T = NATURE) {
  if (way === 'fast') return Math.min(moved, 4 * dt) * T.perMetre;
  return moved / Math.max(dt, 1e-3) < T.stillBelow ? T.perStill * dt : 0;
}

export function createNature({ scene, world, camera, fx, spells, onRealize, spots = SPOTS }) {
  const rnd = (a) => (Math.random() - 0.5) * 2 * a;
  const y0 = (x, z) => world.ground(x, z);
  const lambert = (c, e = 0.45) => new THREE.MeshLambertMaterial({ color: c, emissive: c, emissiveIntensity: e });   // (lit a little from within: unlit Lambert reads black in this light)
  const places = spots.map((s) => ({ ...s, i: SPELLS.findIndex((p) => p.key === s.key), play: 0, last: null, phase: 'play', t: 0, root: new THREE.Group() }));
  for (const p of places) {
    p.root.position.set(p.x, y0(p.x, p.z), p.z); scene.add(p.root); build(p);
    // (the long grass and flowers cleared about the campfire and the sprout, so they are seen)
    if (p.key !== 'wind') world.bare?.(p.x, p.z, p.key === 'fire' ? 1.3 : 0.9);
  }

  function build(p) {
    if (p.key === 'fire') {
      // a ring of stones, crossed logs burnt black, and embers glowing in the ash
      for (let k = 0; k < 9; k++) { const a = (k / 9) * 6.283, m = new THREE.Mesh(new THREE.DodecahedronGeometry(0.16 + 0.04 * Math.random(), 0), lambert('#8d8a84')); m.position.set(Math.cos(a) * 0.62, 0.08, Math.sin(a) * 0.62); m.rotation.set(Math.random() * 3, Math.random() * 3, 0); p.root.add(m); }
      for (let k = 0; k < 4; k++) { const m = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.07, 0.9, 6), lambert('#3a2618', 0.3)); m.rotation.set(Math.PI / 2 - 0.25, (k / 4) * Math.PI, 0); m.position.y = 0.14; p.root.add(m); }
      p.embers = new THREE.Mesh(new THREE.CircleGeometry(0.42, 20).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0xff5a14, transparent: true, opacity: 0.35, toneMapped: false, blending: THREE.AdditiveBlending, depthWrite: false }));
      p.embers.position.y = 0.05; p.root.add(p.embers);
    } else if (p.key === 'wind') {
      // dandelion clocks: a thin stem and a white seed head, which blows away and comes back
      p.clocks = [];
      for (let k = 0; k < 34; k++) {
        const a = Math.random() * 6.283, r = Math.sqrt(Math.random()) * p.r, x = Math.cos(a) * r, z = Math.sin(a) * r, h = 0.35 + 0.25 * Math.random();
        const g = new THREE.Group(); g.position.set(x, y0(p.x + x, p.z + z) - p.root.position.y, z);
        const stem = new THREE.Mesh(new THREE.CylinderGeometry(0.008, 0.012, h, 4), lambert('#6f9a3a')); stem.position.y = h / 2; g.add(stem);
        const head = new THREE.Mesh(new THREE.SphereGeometry(0.075, 10, 8), new THREE.MeshLambertMaterial({ color: '#f4f6ee', emissive: '#f4f6ee', emissiveIntensity: 0.9, transparent: true, opacity: 0.9 })); head.position.y = h; g.add(head);
        g.rotation.z = rnd(0.15); p.root.add(g); p.clocks.push({ g, head, full: 1, h });
      }
    } else {
      // a wilted sprout: a bent stem, two drooping leaves, a closed bud; stones round it
      for (let k = 0; k < 5; k++) { const a = (k / 5) * 6.283 + 0.3, m = new THREE.Mesh(new THREE.DodecahedronGeometry(0.13 + 0.05 * Math.random(), 0), lambert('#9a968c')); m.position.set(Math.cos(a) * 0.5, 0.06, Math.sin(a) * 0.5); p.root.add(m); }
      p.sprout = new THREE.Group(); p.root.add(p.sprout);
      p.stemMat = lambert('#8a8a4a'); p.leafMat = lambert('#8a8a4a'); p.budMat = lambert('#b08a6a');
      const stem = new THREE.Mesh(new THREE.CylinderGeometry(0.015, 0.022, 0.5, 5), p.stemMat); stem.position.y = 0.25; p.sprout.add(stem);
      p.leaves = [-1, 1].map((s) => { const l = new THREE.Mesh(new THREE.SphereGeometry(0.09, 8, 6).scale(1, 0.25, 0.5), p.leafMat); l.position.set(0.08 * s, 0.22, 0); p.sprout.add(l); return { l, s }; });
      p.bud = new THREE.Mesh(new THREE.SphereGeometry(0.05, 8, 6).scale(0.8, 1.3, 0.8), p.budMat); p.bud.position.y = 0.52; p.sprout.add(p.bud);
      p.petals = Array.from({ length: 6 }, (_, k) => { const m = new THREE.Mesh(new THREE.SphereGeometry(0.06, 8, 6).scale(1, 0.2, 0.55), lambert('#ffd0e8', 0.25)); m.visible = false; p.sprout.add(m); return { m, a: (k / 6) * 6.283 }; });
    }
  }

  // ---- what the touch is on ----
  const ndc = new THREE.Vector3(), dir = new THREE.Vector3();
  const groundAt = (sx, sy) => {
    ndc.set(sx * 2 - 1, -(sy * 2 - 1), 0.5).unproject(camera);
    dir.copy(ndc).sub(camera.position).normalize();
    const hit = world.aim(camera.position, dir, NATURE.reach);
    return !hit.none && hit.dist < NATURE.reach ? hit.point.clone() : null;
  };
  const sphere = new THREE.Vector3(), fwd = new THREE.Vector3();
  let glintT = 0;

  const api = {
    places,
    /** the place a touch is on (its key) and whether a right hand is (then it does not take out the Cleave), this frame */
    touchRight: false,
    touchMouse: false,
    /** the middle of the view is on one of the places, not yet known (a mouse press there plays, main.js) */
    onPlace() { const g = groundAt(0.5, 0.5); return Boolean(g && places.some((p) => p.phase === 'play' && Math.hypot(g.x - p.x, g.z - p.z) < p.r + 0.4)); },
    update(dt, touches) {
      api.touchRight = false; api.touchMouse = false;
      const pts = (touches ?? []).slice(0, 2).map((s) => ({ s, g: s ? groundAt(s.x, s.y) : null }));
      for (const p of places) {
        idle(p, dt);
        if (p.phase === 'rising') { rise(p, dt); continue; }
        if (p.phase !== 'play') continue;
        if (spells.known.includes(p.i)) { p.phase = 'known'; continue; }
        // glints, when one is near, so the place is found
        const near = Math.hypot(camera.position.x - p.x, camera.position.z - p.z);
        if (near < 26 && (glintT -= dt / places.length) < 0) { glintT = 0.25; const a = Math.random() * 6.283, r = Math.random() * p.r; fx.spawn({ kind: 3, x: p.x + Math.cos(a) * r, y: p.root.position.y + 0.3 + 0.5 * Math.random(), z: p.z + Math.sin(a) * r, vy: 0.15, life: 0.6, size: [0.08, 0.03], colour: p.colour }); }
        let touched = null;
        for (const { s, g } of pts) if (g && Math.hypot(g.x - p.x, g.z - p.z) < p.r + 0.4) { touched = g; if (s.right) api.touchRight = true; if (s.mouse) api.touchMouse = true; break; }
        if (!touched) { p.last = null; p.play = Math.max(0, p.play - NATURE.fade * dt); continue; }
        const moved = p.last ? Math.hypot(touched.x - p.last.x, touched.z - p.last.z) : 0;
        const motion = p.last ? { x: (touched.x - p.last.x) / Math.max(dt, 1e-3), z: (touched.z - p.last.z) / Math.max(dt, 1e-3) } : { x: 0, z: 0 };
        p.last = touched;
        p.play = Math.min(1, p.play + gainOf(p.way, moved, dt));
        answer(p, touched, motion, dt);
        if (p.play >= 1) { p.phase = 'rising'; p.t = 0; p.at = touched.clone(); }
      }
    },
  };

  // ---- each place, left to itself and answering the hand ----
  function idle(p, dt) {
    const k = p.phase === 'play' ? p.play : 1;
    if (p.key === 'fire') {
      p.embers.material.opacity = 0.25 + 0.5 * k + 0.1 * Math.sin(performance.now() / 300 + Math.random());
      const n = (0.6 + 30 * k * k) * dt;
      for (let q = Math.floor(n) + (Math.random() < n % 1 ? 1 : 0); q > 0; q--) fx.spawn({ kind: k > 0.35 ? 0 : 1, x: p.x + rnd(0.25), y: p.root.position.y + 0.12, z: p.z + rnd(0.25), vx: rnd(0.1), vy: 0.3 + 0.8 * k * Math.random(), vz: rnd(0.1), life: 0.3 + 0.5 * k, size: k > 0.35 ? [0.05 + 0.12 * k, 0.1 + 0.25 * k] : [0.015, 0.025], colour: [1, 0.55, 0.2], alpha: 0.9 });
    } else if (p.key === 'wind') {
      for (const c of p.clocks) { c.full = Math.min(1, c.full + dt * 0.25); c.head.scale.setScalar(0.25 + 0.75 * c.full); c.g.rotation.x = 0.06 * Math.sin(performance.now() / 700 + c.h * 30); }
    } else {
      const g = p.phase === 'play' ? p.play : 1;
      p.sprout.rotation.z = (1 - g) * 0.7;   // bent over, then upright
      p.stemMat.color.setRGB(0.54 - 0.25 * g, 0.54 + 0.2 * g, 0.29 - 0.1 * g); p.stemMat.emissive.copy(p.stemMat.color).multiplyScalar(0.45);
      p.leafMat.color.copy(p.stemMat.color);
      for (const { l, s } of p.leaves) { l.rotation.z = s * (-0.9 + 1.3 * g); l.scale.setScalar(0.8 + 0.8 * g); }
      p.bud.scale.setScalar(1 + 0.6 * g);
      const open = Math.max(0, (g - 0.75) / 0.25);
      for (const { m, a } of p.petals) { m.visible = open > 0; m.position.set(Math.cos(a) * 0.07 * open, 0.53, Math.sin(a) * 0.07 * open); m.rotation.set(0, -a, -0.9 * open); m.scale.setScalar(open); }
    }
  }
  function answer(p, at, motion, dt) {
    const k = p.play, sp = Math.hypot(motion.x, motion.z);
    if (p.key === 'fire') {
      // fanned, the embers flare; later sparks run to the hand
      const n = Math.min(30, sp * 6) * dt;
      for (let q = Math.floor(n) + (Math.random() < n % 1 ? 1 : 0); q > 0; q--) fx.spawn({ kind: 1, x: p.x + rnd(0.3), y: p.root.position.y + 0.15, z: p.z + rnd(0.3), vx: rnd(0.6), vy: 1 + 2 * Math.random(), vz: rnd(0.6), life: 0.6 + 0.6 * k, size: [0.015, 0.03], colour: [1, 0.6, 0.2], wind: 0.6 });
      if (k > 0.5 && Math.random() < dt * 14 * k) { const T = 0.6; fx.spawn({ kind: 1, x: p.x, y: p.root.position.y + 0.2, z: p.z, vx: (at.x - p.x) / T, vy: (at.y + 0.6 - p.root.position.y) / T, vz: (at.z - p.z) / T, life: T, size: [0.02, 0.04], colour: [1, 0.75, 0.3] }); }
    } else if (p.key === 'wind') {
      // swept through, the clocks under the hand blow their seeds off the way the hand went
      for (const c of p.clocks) {
        const wx = p.x + c.g.position.x, wz = p.z + c.g.position.z;
        if (Math.hypot(wx - at.x, wz - at.z) > 0.8 || c.full < 0.3 || sp < 0.6) continue;
        const loss = Math.min(c.full, dt * 3); c.full -= loss;
        for (let q = 0; q < 6; q++) fx.spawn({ kind: 4, x: wx, y: p.root.position.y + c.h + 0.05, z: wz, vx: motion.x * 0.35 + rnd(0.4), vy: 0.4 + 0.6 * Math.random(), vz: motion.z * 0.35 + rnd(0.4), life: 1.6 + 1.2 * Math.random(), size: [0.03, 0.035], colour: [1, 1, 0.97], grav: -0.15, drag: 0.4, rot: Math.random() * 6.283, spin: rnd(4), wind: 1 });
      }
      // later the wind shows, in lines that follow the hand, and seeds wind round it
      if (k > 0.45 && sp > 0.5 && Math.random() < dt * 20 * k) fx.spawn({ kind: 5, x: at.x, y: at.y + 0.5, z: at.z, vx: motion.x * 0.8, vy: 0.2, vz: motion.z * 0.8, life: 0.6, size: [0.012, 0.012], colour: [0.9, 1, 0.95], alpha: 0.6, rot: 18 });
      if (k > 0.65 && Math.random() < dt * 10 * k) { const a = Math.random() * 6.283; fx.spawn({ kind: 4, x: at.x + Math.cos(a) * 0.6, y: at.y + 0.4, z: at.z + Math.sin(a) * 0.6, vx: -Math.sin(a) * 2, vy: 0.6, vz: Math.cos(a) * 2, life: 1.2, size: [0.03, 0.035], colour: [1, 1, 0.97], drag: 0.3, rot: 0, spin: 3 }); }
    } else {
      // held quietly over, green light rises out of it
      if (Math.random() < dt * (4 + 18 * k)) fx.spawn({ kind: 3, x: p.x + rnd(0.3), y: p.root.position.y + 0.1, z: p.z + rnd(0.3), vy: 0.5 + 0.8 * Math.random(), life: 0.9, size: [0.08, 0.03], colour: [0.6, 1, 0.4] });
    }
  }

  // ---- the realisation: it gathers into a light before the eyes, and bursts; the spell is known ----
  function rise(p, dt) {
    p.t += dt;
    camera.getWorldDirection(fwd); fwd.y = 0; fwd.normalize();
    sphere.copy(camera.position).addScaledVector(fwd, 1.8); sphere.y -= 0.2;
    const c = p.colour, from = { x: p.x, y: p.root.position.y + 0.3, z: p.z };
    if (p.t < 2.2) {
      const n = 120 * dt;
      for (let q = Math.floor(n) + (Math.random() < n % 1 ? 1 : 0); q > 0; q--) {
        const a = Math.random() * 6.283, r = 0.3 + p.r * 0.6 * Math.random(), x = from.x + Math.cos(a) * r, z = from.z + Math.sin(a) * r, T = 0.8 + 0.6 * Math.random();
        const o = { x, y: from.y, z, vx: (sphere.x - x) / T - Math.sin(a) * 1.5, vy: (sphere.y - from.y) / T, vz: (sphere.z - z) / T + Math.cos(a) * 1.5, life: T };
        if (p.key === 'wind') fx.spawn({ ...o, kind: 4, size: [0.03, 0.035], colour: [1, 1, 0.97], rot: 0, spin: 4 });
        else if (p.key === 'growth' && Math.random() < 0.4) fx.spawn({ ...o, kind: 4, size: [0.06, 0.09], colour: Math.random() < 0.5 ? [0.45, 0.85, 0.2] : [1, 0.7, 0.85], rot: 0, spin: 5 });
        else fx.spawn({ ...o, kind: 1, size: [0.025, 0.05], colour: c });
      }
    }
    if (p.t > 0.9 && p.t < 3.4) {
      const k = Math.min(1, (p.t - 0.9) / 1.3), n = 90 * dt;
      for (let q = Math.floor(n) + (Math.random() < n % 1 ? 1 : 0); q > 0; q--) {
        const u = Math.random() * 6.283, v = Math.acos(2 * Math.random() - 1), R = 0.22 + 0.1 * k;
        fx.spawn({ kind: 3, x: sphere.x + R * Math.sin(v) * Math.cos(u), y: sphere.y + R * Math.cos(v), z: sphere.z + R * Math.sin(v) * Math.sin(u), vx: -Math.sin(u) * 0.8, vz: Math.cos(u) * 0.8, life: 0.25, size: [0.06 + 0.06 * k, 0.03], colour: c });
      }
    }
    if (p.t >= 3.4) {
      for (let i = 0; i < 90; i++) { const a = Math.random() * 6.283, b = rnd(1), sp = 2 + 3 * Math.random(); fx.spawn({ kind: 1, x: sphere.x, y: sphere.y, z: sphere.z, vx: Math.cos(a) * sp, vy: b * sp, vz: Math.sin(a) * sp, life: 0.8 + 0.5 * Math.random(), size: [0.025, 0.045], colour: c, grav: -3 }); }
      p.phase = 'known';
      spells.learn(p.i);
      onRealize?.(SPELLS[p.i]);
    }
  }
  return api;
}
