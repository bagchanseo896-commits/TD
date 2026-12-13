// PROTOTYPE - NOT FOR PRODUCTION
// Walking by the shoulders, as the owner asked: sat before the webcam, the shoulders moved in turn (one up and on,
// then the other, as they go when walking) walk them forward the way they look. Each swing from one side to the
// other is a step; a quicker rhythm walks faster; stopped, they slow and stand within about half a second. A single
// shrug or a slow shift of how one sits is not walking: it takes two swings, one each way, close together.
// From MediaPipe's pose (33 points, mirrored as seen, 0..1; 11 and 12 the shoulders). Pure: tested with made-up
// poses (tests/unit/walk.test.mjs).
// Also the head's turn from the same pose (nose against the ears), so no second model is run for it.

export const WALK = {
  swing: 0.035,     // how far (a part of the shoulders' width) one side must go past the other to be a step
  slow: 1.6,        // s: the slow part (how they sit) that is taken away, so only the swinging is left
  within: 0.9,      // s: two steps this close together and they are walking
  stop: 0.45,       // s after the last step: stood still again
  pace: 2.2,        // steps a second at full speed
};

/** The shoulders' swing in a pose: how much higher (and nearer) the left is than the right, as a part of their width. */
export function swingOf(pose) {
  if (!pose || pose.length < 13) return null;
  const l = pose[11], r = pose[12], w = Math.hypot(l.x - r.x, l.y - r.y) || 1e-3;
  return ((r.y - l.y) + 0.5 * ((r.z ?? 0) - (l.z ?? 0))) / w;
}

/** The head's turn from a pose (+ = to their right, about 1 for a quarter turn), as headOf in steer.js gives it from a face. */
export function headOfPose(pose) {
  if (!pose || pose.length < 9) return null;
  const nose = pose[0], le = pose[7], re = pose[8], w = Math.hypot(re.x - le.x, re.y - le.y);
  if (w < 1e-3) return null;
  return { yaw: ((nose.x - (le.x + re.x) / 2) / w) * 2.2, pitch: 0 };
}

export function createShoulderWalk(T = WALK) {
  let base = null, side = 0, lastStep = -9, prevStep = -9, t = 0, speed = 0, steps = 0;
  const api = {
    /** 0..1: how fast they walk now */
    get speed() { return speed; },
    /** steps taken (for the sound of feet and the bob of the view) */
    get steps() { return steps; },
    get walking() { return t - lastStep < T.stop && lastStep - prevStep < T.within; },
    /** One frame: the pose (or null). Gives back how far forward to go (0..1) and whether a step fell this frame. */
    step(dt, pose) {
      t += dt;
      let stepped = false;
      const s = swingOf(pose);
      if (s != null) {
        base = base == null ? s : base + (s - base) * Math.min(1, dt / T.slow);
        const d = s - base;
        // a step: the swing crosses well over to the other side
        const now = d > T.swing ? 1 : d < -T.swing ? -1 : 0;
        if (now && now !== side) {
          if (side !== 0) { prevStep = lastStep; lastStep = t; steps++; stepped = true; }
          side = now;
        }
      }
      // how fast: from the time between the last two steps; easing on and off
      const walking = api.walking;
      const want = walking ? Math.min(1, 1 / Math.max(0.15, lastStep - prevStep) / T.pace) : 0;
      speed += (want - speed) * Math.min(1, dt * (want > speed ? 5 : 7));
      if (speed < 0.02 && !walking) speed = 0;
      return { forward: speed, stepped };
    },
  };
  return api;
}
