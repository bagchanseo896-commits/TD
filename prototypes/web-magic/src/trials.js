// PROTOTYPE - NOT FOR PRODUCTION
// Places that ask for a spell (the "demonstration" part):
//   - a gate of brambles across the path, a little past the first page: only the Cleave opens it. Cut, it parts
//     along the cut, the two halves fall away and are gone.
//   - an old altar by the third page with three rune stones turning over it: practice. Any spell cast at one breaks
//     it into light; it comes back a little later.
// A hit is judged simply: the Cleave cuts what stands before them (near, and within the middle of the view); a thing
// thrown or poured hits the stone the view's middle is on.
import * as THREE from 'three';

const V = (x, y, z) => new THREE.Vector3(x, y, z);

function brambles(rnd) {
  // a thicket of thorny canes, woven between two posts
  const g = new THREE.Group();
  const wood = new THREE.MeshLambertMaterial({ color: 0x6a4a30 });
  const cane = new THREE.MeshLambertMaterial({ color: 0x3d6a2a });
  const thorn = new THREE.MeshLambertMaterial({ color: 0x8a7650 });
  for (const x of [-1.9, 1.9]) { const p = new THREE.Mesh(new THREE.CylinderGeometry(0.13, 0.17, 2.6, 7), wood); p.position.set(x, 1.3, 0); p.castShadow = true; g.add(p); }
  const left = new THREE.Group(), right = new THREE.Group();
  for (let i = 0; i < 34; i++) {
    const pts = [];
    const y0 = 0.2 + rnd() * 2.1, x0 = -2 + rnd() * 0.6, span = 3.2 + rnd() * 0.8;
    for (let k = 0; k <= 6; k++) { const u = k / 6; pts.push(V(x0 + span * u, y0 + Math.sin(u * Math.PI * (1 + rnd())) * 0.35 + (rnd() - 0.5) * 0.25, (rnd() - 0.5) * 0.5)); }
    const curve = new THREE.CatmullRomCurve3(pts);
    // (each cane is made as two: the part left of the middle and the part right of it, so it can come apart there)
    for (const [half, a, b] of [[left, 0, 0.5], [right, 0.5, 1]]) {
      const sub = new THREE.CatmullRomCurve3(Array.from({ length: 6 }, (_, k) => curve.getPoint(a + ((b - a) * k) / 5)));
      const m = new THREE.Mesh(new THREE.TubeGeometry(sub, 10, 0.035 + rnd() * 0.025, 5), cane); m.castShadow = true; half.add(m);
      for (let t = 0; t < 4; t++) { const at = sub.getPoint(rnd()), th = new THREE.Mesh(new THREE.ConeGeometry(0.025, 0.12, 4), thorn); th.position.copy(at); th.rotation.set(rnd() * 6, rnd() * 6, rnd() * 6); half.add(th); }
    }
  }
  g.add(left, right);
  return { g, left, right };
}

export function createTrials({ scene, world, camera, fx }) {
  let seed = 7; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
  // ---- the gate: across the path between the first page and the second, square to it ----
  const gx = -2.6, gz = 24.5, gate = brambles(rnd);
  gate.g.position.set(gx, world.ground(gx, gz), gz);
  gate.g.rotation.y = Math.atan2(-1.3, -6.5);   // (the path runs about from (-1, 26) to (-3, 16))
  scene.add(gate.g);
  const gateState = { open: false, t: 0 };
  // ---- the altar and its stones ----
  const ax = 7.5, az = 0.5, ay = world.ground(ax, az);
  const stoneMat = new THREE.MeshLambertMaterial({ color: 0xa8a498 });
  const altar = new THREE.Group(); altar.position.set(ax, ay, az);
  const base = new THREE.Mesh(new THREE.BoxGeometry(2.2, 0.9, 1.2), stoneMat); base.position.y = 0.45; base.castShadow = base.receiveShadow = true; altar.add(base);
  const top = new THREE.Mesh(new THREE.BoxGeometry(2.5, 0.2, 1.5), stoneMat); top.position.y = 1.0; top.castShadow = true; altar.add(top);
  scene.add(altar);
  const runeMat = (c) => new THREE.MeshBasicMaterial({ color: c, toneMapped: false, transparent: true });
  const stones = [-2.6, 0, 2.6].map((dx, i) => {
    const s = new THREE.Group();
    const body = new THREE.Mesh(new THREE.IcosahedronGeometry(0.42, 0), new THREE.MeshLambertMaterial({ color: 0x6c6a78, emissive: new THREE.Color(0x5a4a98), emissiveIntensity: 0.6, flatShading: true }));
    const ring = new THREE.Mesh(new THREE.TorusGeometry(0.62, 0.02, 6, 40), runeMat(0xe8d6a8));
    s.add(body, ring);
    s.position.set(ax + dx, ay + 2.4 + (i % 2) * 0.5, az - 3.5);
    scene.add(s);
    return { s, body, ring, home: s.position.clone(), down: 0, seed: i * 2.1 };
  });
  let t = 0;
  const dir = new THREE.Vector3(), to = new THREE.Vector3();
  const inFront = (p, far, cone) => { camera.getWorldDirection(dir); to.copy(p).sub(camera.position); const d = to.length(); return d < far && dir.angleTo(to) < cone; };
  const burst = (p, colour) => { if (!fx) return; for (let i = 0; i < 26; i++) { const a = Math.random() * 6.283, b = Math.random() * 3.1; fx.spawn({ kind: 7, x: p.x, y: p.y, z: p.z, vx: Math.cos(a) * Math.sin(b) * 5, vy: Math.cos(b) * 5, vz: Math.sin(a) * Math.sin(b) * 5, life: 0.6 + Math.random() * 0.5, size: [0.16, 0.24], colour }); } };
  const api = {
    get gateOpen() { return gateState.open; },
    get broken() { return stones.filter((s) => s.down > 0).length; },
    /** the Cleave was let go: what it cut */
    cleaved() {
      const mid = gate.g.position.clone().setY(gate.g.position.y + 1.2);
      if (!gateState.open && inFront(mid, 16, 0.6)) { gateState.open = true; gateState.t = 0; burst(mid, [1, 0.94, 0.78]); }
      for (const s of stones) if (!s.down && inFront(s.s.position, 22, 0.5)) { s.down = 3; burst(s.s.position, [1, 0.94, 0.78]); }
    },
    /** a spell was thrown or poured (its colour): the stone the view's middle is on */
    cast(colour) {
      for (const s of stones) {
        if (s.down) continue;
        to.copy(s.s.position).sub(camera.position); const d = to.length(); camera.getWorldDirection(dir);
        if (d < 40 && dir.angleTo(to) < Math.atan(1.1 / d) + 0.03) { s.down = 3; burst(s.s.position, colour); }
      }
    },
    update(dt) {
      t += dt;
      if (gateState.open && gate.g.visible) {
        // the halves part along the cut and fall away, then are gone
        gateState.t += dt; const k = Math.min(1, gateState.t / 1.6), e = k * k;
        gate.left.position.set(-0.6 * e, -0.9 * e, 0.3 * e); gate.left.rotation.z = 0.5 * e;
        gate.right.position.set(0.6 * e, -0.9 * e, -0.3 * e); gate.right.rotation.z = -0.5 * e;
        if (gateState.t > 2.6) { gate.left.visible = gate.right.visible = false; }
      }
      for (const s of stones) {
        if (s.down > 0) {
          s.down = Math.max(0, s.down - dt);
          const k = s.down / 3; s.body.visible = s.ring.visible = s.down < 0.5; s.s.scale.setScalar(s.down < 0.5 ? 1 - s.down * 2 : 1);
        } else { s.body.visible = s.ring.visible = true; s.s.scale.setScalar(1); }
        s.s.position.y = s.home.y + Math.sin(t * 1.1 + s.seed) * 0.15;
        s.body.rotation.y = t * 0.6 + s.seed; s.body.rotation.x = t * 0.35;
        s.ring.rotation.x = Math.PI / 2 + Math.sin(t * 0.8 + s.seed) * 0.4; s.ring.rotation.y = t * 0.5;
      }
    },
  };
  return api;
}
