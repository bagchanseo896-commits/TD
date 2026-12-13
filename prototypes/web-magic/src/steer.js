// PROTOTYPE - NOT FOR PRODUCTION
// Getting about, as the owner chose: look with the head, go with the left hand.
//   Head: a ratchet (the owner found keeping the head turned, sat down, hard work). Turned away from where it rests,
//         the view turns with it, as far again and more (20 degrees of head, about 50 of view); brought back, the view
//         stays where it was turned to. So small turns, one after another, go round, with the head always coming back
//         to rest. A little give (backlash) keeps a shaking head from creeping. Only turned far (past about 25 degrees) does it keep turning, slowly, so one can
//         still go all the way round. Left and right only: up and down stay with the mouse (a webcam below the face
//         made the head read as raised). Where the head rests is learnt over its first half second, and again on K;
//         it does not drift by itself. The head's angle is smoothed, more when it is still, less when it moves.
//   Left hand: where its index finger is on the view is a place on the ground, shown by a soft ring. A pinch (thumb
//         and index tips together) sets off there, walking by itself; another pinch elsewhere goes there instead; a
//         fist stops. Opened, the hand is free (the palm swept turns the book's page, hands.js).
// Pure: nothing here reads the page or the camera, so it can be tested with made-up points (tests/unit/steer.test.mjs).

/** Head angles from MediaPipe's 478 face points (mirrored as seen, 0..1): yaw (+ = turned to their right), pitch (+ = up). */
export function headOf(f) {
  if (!f || f.length < 455) return null;
  const nose = f[1], l = f[234], r = f[454], eyes = { x: (f[33].x + f[263].x) / 2, y: (f[33].y + f[263].y) / 2 }, chin = f[152];
  const w = Math.hypot(r.x - l.x, r.y - l.y) || 1e-3, mid = (l.x + r.x) / 2;
  const yaw = ((nose.x - mid) / w) * 2;                          // about -1..1 for a quarter turn either way
  const h = Math.max(1e-3, chin.y - eyes.y), pitch = -(((nose.y - eyes.y) / h) - 0.42) * 2.2;
  return { yaw, pitch };
}

/** How closed a hand's thumb and index are, as a part of its size (0 touching .. about 1.5 spread). */
export function pinchOf(pts) {
  if (!pts || pts.length < 21) return null;
  const size = Math.hypot(pts[0].x - pts[9].x, pts[0].y - pts[9].y) || 1e-3;
  return Math.hypot(pts[4].x - pts[8].x, pts[4].y - pts[8].y) / size;
}

export const TUNING = {
  dead: 0.02,        // head: how far from rest (yaw units: about 1 a quarter turn) it may be with the view still
  gain: 3.9,         // rad of view per unit of head turned (about 2.5 times the head's own turn)
  edge: 0.28,        // past this (about 25 degrees) the view also keeps turning
  spin: 3,           // rad/s per unit past the edge
  give: 0.03,        // how far the head may come back before the ratchet takes up again (a shaking head creeps not)
  settle: 0.5,       // s over which where the head rests is first learnt
  close: 0.32, open: 0.5,   // pinch: closed below this, opened above that (between, as it was)
  hold: 0.06,        // s a pinch has to be held before it counts
  arrive: 0.9,       // m from where it was going: there
};

export function createSteer(T = TUNING) {
  let rest = null, restN = 0, restT = 0, smooth = null, ref = 0;
  let pinched = false, pinchT = 0;
  const s = {
    /** where it is walking to ({x, z}) or null */
    target: null,
    /** the left hand's place on the view ({x, y} 0..1) while it is showing one, else null */
    aim: null,
    get pinched() { return pinched; },
    recalibrate() { rest = null; restN = 0; restT = 0; smooth = null; },
    /**
     * One frame. head: {yaw, pitch} or null; left: a hand ({shape, tip, pts?, pinch?}) or null;
     * ground(aim) -> {x, z} or null (the place on the ground under a point of the view); feet {x, z}; yaw: where they face.
     * Gives back { look: {x, y} (rad this frame), move: {x, y} (as input.js: x right, y on), placed: bool }.
     */
    step(dt, { head, left, ground, feet, yaw }) {
      const out = { look: { x: 0, y: 0 }, move: { x: 0, y: 0 }, placed: false };
      // ---- the head ----
      if (head) {
        // smoothed: quick when it moves, steady when it is still
        if (smooth == null) smooth = head.yaw;
        const k = Math.min(1, dt * (6 + 60 * Math.abs(head.yaw - smooth)));
        smooth += (head.yaw - smooth) * k;
        // where it rests: the mean of its first half second
        if (!rest || restT < T.settle) { restT += dt; restN++; rest = rest ? { yaw: rest.yaw + (smooth - rest.yaw) / restN } : { yaw: smooth }; ref = 0; }
        else {
          // how far out the head is (past the dead zone, and no further than the edge), with its side
          const dy = smooth - rest.yaw, a = Math.abs(dy), side = Math.sign(dy);
          const out1 = side * Math.min(Math.max(0, a - T.dead), T.edge - T.dead);
          if (Math.sign(ref) && Math.sign(ref) !== side) ref = 0;                         // crossed over: start from the middle
          if (Math.abs(out1) > Math.abs(ref)) { out.look.x = (out1 - ref) * T.gain; ref = out1; }   // further out: the view turns
          else if (Math.abs(ref) - Math.abs(out1) > T.give) ref = out1 + side * T.give;   // back in: the view stays
          if (a > T.edge) out.look.x += side * (a - T.edge) * T.spin * dt;                // past the edge, on round
        }
      }
      // ---- the left hand ----
      s.aim = null;
      if (left) {
        const p = left.pinch ?? pinchOf(left.pts);
        const was = pinched;
        if (p != null) {
          if (!pinched && p < T.close) { pinchT += dt; if (pinchT >= T.hold) pinched = true; }
          else if (pinched && p > T.open) { pinched = false; pinchT = 0; }
          else if (!pinched) pinchT = 0;
        }
        if (left.shape === 'fist') { s.target = null; pinched = false; pinchT = 0; }
        else if (left.shape !== 'open') {
          s.aim = { x: left.tip.x, y: left.tip.y };
          if (pinched && !was) { const g = ground(s.aim); if (g) { s.target = { x: g.x, z: g.z }; out.placed = true; } }
        }
      } else { pinched = false; pinchT = 0; }
      // ---- walking to where it was sent ----
      if (s.target) {
        const dx = s.target.x - feet.x, dz = s.target.z - feet.z, d = Math.hypot(dx, dz);
        if (d < T.arrive) s.target = null;
        else {
          const sy = Math.sin(yaw), cy = Math.cos(yaw), k = Math.max(0.5, Math.min(1, d / 2.5));
          out.move.y = ((dx * sy + dz * cy) / d) * k; out.move.x = ((-dx * cy + dz * sy) / d) * k;
        }
      }
      return out;
    },
  };
  return s;
}
