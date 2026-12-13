// PROTOTYPE - NOT FOR PRODUCTION
// Discovery: the spells are not had at the start. They lie about the meadow as loose pages of an old spellbook,
// each turning slowly in the air over a place, with a thin column of light over it that is seen from far off
// (the next one to find is the brightest: a reason to walk on). Come near one and it flies to you: the spell is
// learnt, its page is in the book, and its name is shown with how it is cast.
// The first page lies a few steps from where one starts, on the path: the Cleave.
import * as THREE from 'three';
import { SPELLS } from './spells.js';
import { EMBLEMS } from './hud.js';

// [spell key, x, z]: along the path from the start, then out to the buildings and the hills
const PLACES = [
  ['cleave', -2.2, 30.5],
  ['fire', -4.5, 18],
  ['wind', 3.5, 6],
  ['growth', -14, 26],
  ['frost', 6, -8],
  ['explosion', -17, 10],
  ['tornado', 17, 15],
  ['singularity', 22, 34],
  ['time', 6.5, -27],
];
const HOW = {
  cleave: '오른손 세 손가락 · 그어서 · 손을 펴면 벤다',
  pour: '오른손 검지로 가리키는 동안 쏟아진다',
  throw: '오른손 검지로 겨누고 · 손을 펴면 던진다',
};

function pageTexture(spell) {
  const c = document.createElement('canvas'); c.width = 256; c.height = 340;
  const g = c.getContext('2d');
  // old paper, darker at the edge
  const pg = g.createRadialGradient(128, 170, 30, 128, 170, 220); pg.addColorStop(0, '#efe2bf'); pg.addColorStop(1, '#b89c68');
  g.fillStyle = pg; g.beginPath(); g.moveTo(10, 14); g.lineTo(246, 6); g.lineTo(250, 330); g.lineTo(6, 334); g.closePath(); g.fill();
  g.strokeStyle = 'rgba(70,44,22,0.5)'; g.lineWidth = 2; g.strokeRect(24, 24, 208, 292);
  // the emblem, in the spell's colour over ink
  g.save(); g.translate(128, 150); g.scale(6.2, 6.2); g.lineCap = 'round'; g.lineJoin = 'round';
  for (const p of EMBLEMS[spell.key] ?? []) {
    const path = new Path2D(p.d);
    if (p.fill) { g.fillStyle = 'rgba(48,28,14,0.9)'; g.fill(path); } else { g.strokeStyle = 'rgba(48,28,14,0.9)'; g.lineWidth = p.thin ? 0.7 : 1.4; g.stroke(path); }
  }
  g.restore();
  g.strokeStyle = 'rgba(48,28,14,0.55)'; g.lineWidth = 1.2; g.beginPath(); g.arc(128, 150, 82, 0, 6.283); g.stroke();
  // a few lines of writing under it
  g.strokeStyle = 'rgba(48,28,14,0.3)'; g.lineWidth = 2;
  for (let i = 0; i < 4; i++) { g.beginPath(); g.moveTo(52, 258 + i * 14); g.lineTo(204 - (i % 2) * 30, 258 + i * 14); g.stroke(); }
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}

function glowTexture() {
  const c = document.createElement('canvas'); c.width = c.height = 128;
  const g = c.getContext('2d'), rg = g.createRadialGradient(64, 64, 0, 64, 64, 64);
  rg.addColorStop(0, 'rgba(255,255,255,1)'); rg.addColorStop(0.25, 'rgba(255,255,255,0.45)'); rg.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = rg; g.fillRect(0, 0, 128, 128);
  return new THREE.CanvasTexture(c);
}

export function createDiscovery({ scene, world, camera, spells, walker, onFound, onTeach, onLeave, places = PLACES }) {
  let teaching = null;   // the page being learnt: it hangs before them, and its gesture is shown, until it is made
  const glow = glowTexture();
  const pages = places.map(([key, x, z]) => {
    const i = SPELLS.findIndex((s) => s.key === key);
    if (i < 0) return null;
    const spell = SPELLS[i], col = new THREE.Color(spell.colour);
    const y = world.ground(x, z) + 1.35;
    const root = new THREE.Group(); root.position.set(x, y, z);
    const page = new THREE.Mesh(new THREE.PlaneGeometry(0.5, 0.66), new THREE.MeshBasicMaterial({ map: pageTexture(spell), side: THREE.DoubleSide, toneMapped: false, transparent: true }));
    root.add(page);
    const halo = new THREE.Sprite(new THREE.SpriteMaterial({ map: glow, color: col.clone().lerp(new THREE.Color(1, 1, 1), 0.4), blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, opacity: 0.8, toneMapped: false }));
    halo.scale.setScalar(1.6); root.add(halo);
    // the column of light: tall, thin, fading upward; seen from across the meadow
    const beamGeo = new THREE.CylinderGeometry(0.03, 0.09, 40, 8, 1, true); beamGeo.translate(0, 20 - 1.2, 0);
    const beam = new THREE.Mesh(beamGeo, new THREE.ShaderMaterial({
      uniforms: { uCol: { value: col.clone().lerp(new THREE.Color(1, 0.95, 0.85), 0.5) }, uA: { value: 0.3 } },
      vertexShader: 'varying float vY; void main(){ vY = position.y; gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); }',
      fragmentShader: 'uniform vec3 uCol; uniform float uA; varying float vY; void main(){ float k = clamp((vY + 1.2) / 40.0, 0.0, 1.0); gl_FragColor = vec4(uCol, uA * (1.0 - k) * (1.0 - k)); }',
      transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
    }));
    root.add(beam);
    // motes going up round it
    const motes = new THREE.Points(new THREE.BufferGeometry().setAttribute('position', new THREE.Float32BufferAttribute(new Float32Array(24 * 3), 3)), new THREE.PointsMaterial({ map: glow, color: col.clone().lerp(new THREE.Color(1, 1, 1), 0.5), size: 0.12, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, toneMapped: false }));
    root.add(motes);
    scene.add(root);
    return { key, i, spell, root, page, halo, beam, motes, seed: Math.random() * 10, found: false, fly: -1, from: new THREE.Vector3(), home: root.position.clone(), back: 0 };
  }).filter(Boolean);
  let t = 0;
  const to = new THREE.Vector3(), fwd = new THREE.Vector3(), side = new THREE.Vector3();
  const api = {
    pages,
    get count() { return pages.filter((p) => p.found).length; },
    total: pages.length,
    /** the nearest page not yet found (the one whose light is brightest) */
    get next() {
      const f = walker.feet; let best = null, bd = 1e9;
      for (const p of pages) if (!p.found && p.fly < 0) { const d = Math.hypot(p.root.position.x - f.x, p.root.position.z - f.z); if (d < bd) { bd = d; best = p; } }
      return best ? { page: best, dist: bd } : null;
    },
    update(dt) {
      t += dt;
      const f = walker.feet, nxt = api.next?.page;
      for (const p of pages) {
        if (p.found) continue;
        const R = p.root;
        if (p === teaching) {
          // before them, a little above the middle of the view, turned to them, bobbing
          camera.getWorldDirection(fwd); fwd.y = 0; fwd.normalize();
          to.copy(camera.position).addScaledVector(fwd, 1.9); to.y = camera.position.y - 0.28 + Math.sin(t * 1.6) * 0.03;
          R.position.lerp(to, Math.min(1, dt * 4));
          p.page.lookAt(camera.position); p.page.rotation.z = 0; p.page.position.y = 0; p.halo.position.y = 0;
          p.beam.material.uniforms.uA.value = 0;
          // walked away from where it lay: it goes back
          if (Math.hypot(p.home.x - f.x, p.home.z - f.z) > 6) { teaching = null; p.back = 1; onLeave?.(p.spell); }
          continue;
        }
        if (p.back > 0) { p.back = Math.max(0, p.back - dt * 1.5); R.position.lerp(p.home, Math.min(1, dt * 5)); }
        if (p.fly >= 0) {
          // flying to them: to low on the left of the view, where the book is, turning over, smaller
          p.fly += dt / 0.75;
          camera.getWorldDirection(fwd); side.crossVectors(fwd, camera.up).normalize();
          to.copy(camera.position).addScaledVector(fwd, 0.9).addScaledVector(side, -0.55).addScaledVector(camera.up, -0.38);
          const k = Math.min(1, p.fly), e = k * k * (3 - 2 * k);
          R.position.lerpVectors(p.from, to, e);
          R.scale.setScalar(1 - 0.75 * e);
          p.page.rotation.y += dt * 9;
          p.beam.material.uniforms.uA.value = 0.3 * (1 - e);
          p.halo.material.opacity = 0.9 * (1 - e * 0.5);
          if (k >= 1) { p.found = true; R.visible = false; scene.remove(R); spells.learn(p.i); onFound?.(p.spell, api.count, pages.length); }
          continue;
        }
        // turning slowly, rising and falling a little; its motes going up
        const bob = Math.sin(t * 1.3 + p.seed) * 0.12;
        p.page.position.y = bob; p.page.rotation.y = t * 0.7 + p.seed; p.page.rotation.z = Math.sin(t * 0.9 + p.seed) * 0.12;
        p.halo.position.y = bob; p.halo.material.opacity = 0.55 + 0.25 * Math.sin(t * 2.1 + p.seed);
        const pos = p.motes.geometry.attributes.position;
        for (let m = 0; m < pos.count; m++) { const u = ((t * 0.25 + m / pos.count + p.seed) % 1), a = m * 2.4 + t * 0.6; pos.setXYZ(m, Math.cos(a) * (0.35 + 0.25 * u), -1.1 + u * 2.6, Math.sin(a) * (0.35 + 0.25 * u)); }
        pos.needsUpdate = true;
        // (faint close to, where the page itself is seen; strong far off, where only the light is)
        const far = Math.hypot(R.position.x - f.x, R.position.z - f.z), near = Math.min(1, Math.max(0.15, (far - 4) / 14));
        p.beam.material.uniforms.uA.value = (p === nxt ? 0.55 + 0.1 * Math.sin(t * 2) : 0.16) * near;
        // near enough: it comes to them
        if (!teaching && !(p.back > 0) && Math.hypot(R.position.x - f.x, R.position.z - f.z) < 2.6 && Math.abs(R.position.y - (f.y + 1.35)) < 3) { teaching = p; onTeach?.(p.spell); }
      }
    },
    /** the page being learnt (its spell), if one is */
    get teaching() { return teaching?.spell ?? null; },
    /** its gesture was made: it flies to the book */
    made() { if (!teaching) return; const p = teaching; teaching = null; p.fly = 0; p.from.copy(p.root.position); },
    how(spell) { return spell.key === 'cleave' ? HOW.cleave : spell.pour ? HOW.pour : HOW.throw; },
    /** (for stills) find them all at once */
    learnAll() { for (const p of pages) if (!p.found) { p.found = true; scene.remove(p.root); spells.learn(p.i); } },
  };
  return api;
}
