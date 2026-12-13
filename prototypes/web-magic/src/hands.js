// PROTOTYPE - NOT FOR PRODUCTION
import { pinchOf } from './steer.js';
// Hand casting for the Cleave, after our Godot prototype (TD/prototypes/gdmp-demo/cleave):
//   right hand: the index alone held up       -> the brush is out, under the fingertip (the Cleave's aim)
//               thumb and index pinched, moved -> the line is drawn along the pinch
//               the pinch let go            -> the cut
//               a fist (before the pinch)   -> put away, nothing comes of it
//   left hand:  the index pointing at the ground, pinched -> walk there (steer.js); a fist stops
//               the palm swept sideways      -> the book's page turns
// The hands come from a source that can be swapped: `demo` (a script, no camera) or `mediapipe` (the webcam, through
// MediaPipe's hand landmarker in the browser; see camera.js). Each frame a source gives
//   { left: hand | null, right: hand | null }, hand = { shape, palm: {x, y}, tip: {x, y} } in 0..1 of the view
// (x to the right, y down, as seen: the picture is mirrored, so the right hand is on the right).
// `apply(inp, dt)` writes what the hands mean into the game's input for the frame (input.js's shape), so the game
// itself does not know whether keys or hands are casting.

// The shape of a hand from MediaPipe's 21 points (0 wrist; 4 thumb tip; 8, 12, 16, 20 finger tips; 6, 10, 14, 18 their middle joints).
export function shapeOf(pts) {
  const d = (a, b) => Math.hypot(pts[a].x - pts[b].x, pts[a].y - pts[b].y);
  const size = d(0, 9) || 1e-3;
  const up = (tip, pip) => d(0, tip) > d(0, pip) * 1.12;
  const thumb = d(4, 17) > size * 0.95 && d(4, 5) > size * 0.45;
  const index = up(8, 6), middle = up(12, 10), ring = up(16, 14), pinky = up(20, 18);
  const n = (index ? 1 : 0) + (middle ? 1 : 0) + (ring ? 1 : 0) + (pinky ? 1 : 0);
  if (n === 4 && thumb) return 'open';
  if (index && middle && !ring && !pinky) return 'three';   // (thumb up or not: the two fingers are what is held up)
  if (index && !middle && !ring && !pinky) return 'point';
  if (n === 0) return 'fist';
  if (n >= 3) return 'open';
  return 'other';
}

export const PINCH = { close: 0.32, open: 0.5, hold: 0.06 };   // closed below, opened above, held this long (as steer.js)
const HOLD = 0.12;          // s a shape has to be held before it counts (a passing hand is nothing)
const LOST = 0.35;          // s without the right hand: the brush is put away
const COOLDOWN = 0.6;       // s after a cut before the next can start
const SNAP = Math.PI / 4;   // walking: 8 ways
const KEEP = Math.PI / 8 + 0.14;   // ...and a way is kept until the finger is this far off it

export function createHands({ camera, spellKey = () => 'cleave' }) {
  let src = null;
  const right = { shape: 'none', held: 0, lost: 9, last: null };
  const left = { shape: 'none', held: 0, palmX: [], ang: -10, ref: 0 };
  let stage = 'idle', stageT = 0, cool = 0, flips = 0;
  let cast = false;
  const api = {
    /** what the hands are doing, for the HUD: idle, aim, draw, cut */
    get stage() { return stage; },
    /** s since the stage began */
    get since() { return stageT; },
    get source() { return src?.name ?? 'none'; },
    /** the last frame's hands, for the HUD (the little picture of them) */
    frame: { left: null, right: null },
    walk: { x: 0, y: 0, on: false },
    /** a page turned this frame: 1 on, -1 back, 0 none */
    flip: 0,
    use(source) { src = source; source.init?.(); },
    apply(inp, dt) {
      api.flip = 0;
      if (!src) return;
      const f = src.read(dt) ?? { left: null, right: null };
      api.frame = f;
      cool = Math.max(0, cool - dt);
      stageT += dt;
      // ---- the right hand: the Cleave ----
      const r = f.right;
      if (r) {
        right.lost = 0;
        if (r.shape === right.shape) right.held += dt; else { right.shape = r.shape; right.held = 0; }
      } else right.lost += dt;
      // the pinch (thumb and index tips together), with two thresholds so a shaking hand neither lets go nor closes by accident
      const pv = r ? (r.pinch ?? pinchOf(r.pts)) : null;
      if (pv == null) { right.pinched = false; right.pinchT = 0; }
      else if (!right.pinched && pv < PINCH.close) { right.pinchT = (right.pinchT ?? 0) + dt; if (right.pinchT >= PINCH.hold) right.pinched = true; }
      else if (right.pinched && pv > PINCH.open) { right.pinched = false; right.pinchT = 0; }
      else if (!right.pinched) right.pinchT = 0;
      // where the hand draws: between thumb and index while pinched, else the index tip
      const at = !r ? null : right.pinched && r.pts ? { x: (r.pts[4].x + r.pts[8].x) / 2, y: (r.pts[4].y + r.pts[8].y) / 2 } : r.tip;
      api.point = at;
      // the brush is put exactly under that point: its angle from the middle of the view, as the view is drawn
      const half = (camera.fov * Math.PI) / 360, look = { x: 0, y: 0 };
      const aimAt = at ? { x: Math.atan((2 * at.x - 1) * Math.tan(half) * camera.aspect), y: Math.atan((2 * at.y - 1) * Math.tan(half)) } : null;
      if (aimAt && right.brush) { look.x = aimAt.x - right.brush.x; look.y = aimAt.y - right.brush.y; }

      const steady = (s) => right.shape === s && right.held >= HOLD;
      const key = spellKey();
      let want = cast;
      if (stage === 'idle') {
        want = false;
        if (!key) { /* nothing found yet: the hand does nothing */ }
        // (the Cleave: the index alone held up takes the brush out; pinched, it draws; let go, it cuts)
        else if (key === 'cleave') { if (cool <= 0 && steady('point') && !right.pinched) { stage = 'aim'; stageT = 0; want = true; } }
        else if (cool <= 0 && steady('point')) { stage = 'hold'; stageT = 0; want = true; }   // any other spell: pointed, it is gathered (or poured)
      } else if (stage === 'hold') {
        // the view turns, slowly, toward where the finger points: it is aimed by pointing
        want = true;
        if (r) { const ox = r.tip.x - 0.5, oy = r.tip.y - 0.45, dz = (v) => Math.sign(v) * Math.max(0, Math.abs(v) - 0.06); inp.look.x += dz(ox) * 2.2 * dt; inp.look.y += dz(oy) * 1.6 * dt; }
        if (steady('open') || right.lost > LOST || (r && r.shape !== 'point' && right.held >= HOLD)) { stage = 'cut'; stageT = 0; want = false; cool = 0.35; }   // opened: thrown
      } else if (stage === 'aim') {
        // one frame down to take the brush out, one up; then down and held: it draws, from where the fingers are
        // (frame 1 takes the brush out; frame 2 carries it under the finger; frame 3 presses again: it draws from there)
        right.frames = (right.frames ?? 0) + 1;
        if (right.frames === 1) { want = true; right.brush = null; }
        else if (right.frames === 2) { want = false; if (aimAt) { inp.look.x = aimAt.x; inp.look.y = aimAt.y; right.brush = aimAt; } }
        else { stage = 'ready'; stageT = 0; want = false; right.frames = 0; }
      } else if (stage === 'ready') {
        // the brush out under the index tip: waiting for the pinch
        want = false;
        if (right.brush && aimAt) { inp.look.x = look.x; inp.look.y = look.y; right.brush = aimAt; }
        if (right.pinched) { stage = 'draw'; stageT = 0; want = true; }
        else if (steady('fist') || right.lost > LOST) { stage = 'idle'; inp.strafe = true; cool = 0.3; }   // put away
      } else if (stage === 'draw') {
        want = true;
        if (right.brush && aimAt) { inp.look.x = look.x; inp.look.y = look.y; right.brush = aimAt; }
        if (right.lost > LOST) { stage = 'idle'; want = false; inp.strafe = true; cool = 0.3; }   // the hand gone: put away
        else if (!right.pinched) { stage = 'cut'; stageT = 0; want = false; cool = COOLDOWN; }   // the pinch let go: the cut
      } else if (stage === 'cut') {
        want = false;
        if (stageT > 0.4) stage = 'idle';
      }
      cast = want;
      inp.cast = cast;
      // ---- the left hand: walking, and the page ----
      const l = f.left;
      api.walk.on = false;
      // (walking is steer.js now: the left hand points at a place and pinches to go there)
      // a page: the open left palm swept sideways fast (and not while pointing)
      if (l && l.shape === 'open') {
        left.palmX.push([performance.now(), l.palm.x]);
        while (left.palmX.length && performance.now() - left.palmX[0][0] > 250) left.palmX.shift();
        const sweep = left.palmX.length > 1 ? l.palm.x - left.palmX[0][1] : 0;
        if (Math.abs(sweep) > 0.16 && flips <= 0) { api.flip = sweep < 0 ? 1 : -1; flips = 0.6; left.palmX.length = 0; }
      } else left.palmX.length = 0;
      flips = Math.max(0, flips - dt);
    },
  };
  return api;
}

// The demo: a scripted pair of hands, no camera. A slash across the view (index up, pinched, drawn, let go), a turn of the
// page, a walk forward and to the right, another slash, and again.
export function demoSource() {
  let t = 0;
  const H = (shape, x, y, tx = x, ty = y - 0.08) => ({ shape, palm: { x, y }, tip: { x: tx, y: ty } });
  const slash = (lt, a, b, wave) => {
    if (lt < 0) return null;
    const P = (x, y, pinch) => ({ ...H('point', x, y + 0.1, x, y), pinch });
    if (lt < 0.45) return P(a[0], a[1], 1.1);   // the index up: ready
    if (lt < 0.6) return P(a[0], a[1], 0.1);    // pinched: it starts to draw
    if (lt < 1.5) {
      const k = (lt - 0.6) / 0.9, x = a[0] + (b[0] - a[0]) * k, y = a[1] + (b[1] - a[1]) * k + Math.sin(k * Math.PI * 2) * wave;
      return P(x, y, 0.1);
    }
    if (lt < 1.9) return P(b[0], b[1], 1.1);    // let go: the cut
    return null;
  };
  const SLASHES = [[1.0, [0.2, 0.42], [0.82, 0.5], 0.03], [6.5, [0.15, 0.55], [0.85, 0.35], 0.02], [11.5, [0.75, 0.3], [0.25, 0.62], 0.0]];
  return {
    name: 'demo',
    get t() { return t; },
    init() { window.__demoT = () => +t.toFixed(2); },
    read(dt) {
      t += dt;
      let right = null, left = null;
      for (const [at, a, b, w] of SLASHES) { const r = slash(t - at, a, b, w); if (r) right = r; }
      if (t > 3.6 && t < 4.0) { const k = (t - 3.6) / 0.4; left = H('open', 0.35 - 0.25 * k, 0.6); }            // the page
      if (t > 4.4 && t < 6.0) left = { ...H('point', 0.3, 0.7, 0.36, 0.58), pinch: t > 5.0 && t < 5.4 ? 0.1 : 1.1 };   // points ahead, pinches: walk there
      if (t > 9.0 && t < 10.0) left = { ...H('point', 0.3, 0.7, 0.62, 0.6), pinch: t > 9.5 && t < 9.8 ? 0.1 : 1.1 };    // and off to the right
      return { left, right };
    },
  };
}
