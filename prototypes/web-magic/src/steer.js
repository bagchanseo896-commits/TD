// PROTOTYPE - NOT FOR PRODUCTION
// Getting about, as the owner chose: look with the head, go with the left hand.
//   Head: turned from where it rests, the view turns that way. A little past a dead zone it turns slowly; turned
//         further it turns faster; held turned it keeps turning, so one can go all the way round sitting still.
//         Where it rests is learnt at the start and again whenever the head is held still near the middle (or K).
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
  dead: 0.07,        // head: how far from rest it may be with the view still
  turn: 2.6,         // rad/s of turn per unit past the dead zone (yaw)
  tilt: 1.6,         // the same, up and down
  rest: 1.2,         // s held still near the middle to learn where the head rests again
  close: 0.32, open: 0.5,   // pinch: closed below this, opened above that (between, as it was)
  hold: 0.06,        // s a pinch has to be held before it counts
  arrive: 0.9,       // m from where it was going: there
};

export function createSteer(T = TUNING) {
  let rest = null, still = 0, last = null;
  let pinched = false, pinchT = 0;
  const s = {
    /** where it is walking to ({x, z}) or null */
    target: null,
    /** the left hand's place on the view ({x, y} 0..1) while it is showing one, else null */
    aim: null,
    get pinched() { return pinched; },
    recalibrate() { rest = null; },
    /**
     * One frame. head: {yaw, pitch} or null; left: a hand ({shape, tip, pts?, pinch?}) or null;
     * ground(aim) -> {x, z} or null (the place on the ground under a point of the view); feet {x, z}; yaw: where they face.
     * Gives back { look: {x, y} (rad this frame), move: {x, y} (as input.js: x right, y on), placed: bool }.
     */
    step(dt, { head, left, ground, feet, yaw }) {
      const out = { look: { x: 0, y: 0 }, move: { x: 0, y: 0 }, placed: false };
      // ---- the head ----
      if (head) {
        if (!rest) rest = { ...head };
        const dy = head.yaw - rest.yaw, dp = head.pitch - rest.pitch;
        const past = (v) => Math.sign(v) * Math.max(0, Math.abs(v) - T.dead);
        const px = past(dy), py = past(dp);
        // (eased in: just past the dead zone it barely turns)
        out.look.x = Math.sign(px) * px * px * 6 * T.turn * dt + px * T.turn * 0.25 * dt;
        out.look.y = -(Math.sign(py) * py * py * 6 * T.tilt * dt + py * T.tilt * 0.25 * dt);
        // held still near the middle a while: that is where it rests now (it drifts as they settle)
        const moved = last ? Math.hypot(head.yaw - last.yaw, head.pitch - last.pitch) : 1;
        still = moved < 0.01 * Math.max(1, dt * 60) && Math.abs(dy) < T.dead * 1.6 && Math.abs(dp) < T.dead * 1.6 ? still + dt : 0;
        if (still > T.rest) { rest.yaw += (head.yaw - rest.yaw) * Math.min(1, dt * 2); rest.pitch += (head.pitch - rest.pitch) * Math.min(1, dt * 2); }
        last = { ...head };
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
