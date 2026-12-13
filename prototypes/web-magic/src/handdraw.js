// PROTOTYPE - NOT FOR PRODUCTION
// Hands drawn in 2D: the 21 points of a hand (MediaPipe's order) made from a pose when there are none to read (the
// scripted demo, and the gesture shown on a page), and a hand drawn from 21 points as a soft, pale, luminous shape.
//   pose: { x, y (palm, px), s (size, px), ext: [thumb, index, middle, ring, pinky] 0 curled .. 1 straight, tilt (rad) }

// Each finger: its root on the palm (as a part of the hand's size, x across, y up the hand), its bones' lengths, and
// which way it goes when straight.
const FINGERS = [
  { root: [-0.34, -0.02], len: [0.26, 0.22, 0.18], dir: -1 },   // thumb
  { root: [-0.27, 0.5], len: [0.42, 0.26, 0.22], dir: -0.12 },
  { root: [-0.08, 0.55], len: [0.46, 0.29, 0.24], dir: 0 },
  { root: [0.11, 0.52], len: [0.43, 0.27, 0.22], dir: 0.08 },
  { root: [0.3, 0.4], len: [0.34, 0.21, 0.19], dir: 0.2 },
];

/** 21 points, in px, of a hand in the given pose (palm facing the viewer, fingers up, right hand as seen). */
export function pointsOf({ x, y, s, ext, tilt = 0, mirror = false, pinch = 0 }) {
  const m = mirror ? -1 : 1, c = Math.cos(tilt), sn = Math.sin(tilt);
  const P = (u, v) => ({ x: x + (u * m * c - v * sn) * s, y: y - (u * m * sn + v * c) * s });
  const pts = [P(0.02, -0.32)];
  FINGERS.forEach((f, k) => {
    const e = ext[k];
    let [u, v] = f.root;
    pts.push(P(u, v));
    for (let j = 0; j < 3; j++) {
      let a, l = f.len[j];
      if (k === 0) {
        // the thumb: out and up when straight; curled, it lies across the palm
        a = j === 0 ? -1.05 + 0.75 * (1 - e) : -0.75 + (1 - e) * (1.9 + 0.5 * j);
        l *= j === 0 ? 1 : 0.8 + 0.2 * e;
      } else {
        // a finger: straight up; curled, its first bone is short (it leans toward us) and the rest fold down over it
        a = f.dir + (j === 0 ? 0 : (1 - e) * (j === 1 ? 2.4 : 3.0));
        l *= j === 0 ? 0.45 + 0.55 * e : 0.5 + 0.5 * e;
      }
      u += Math.sin(a) * l; v += Math.cos(a) * l;
      pts.push(P(u, v));
    }
  });
  // pinched (0..1): the thumb's tip comes over to the index finger's tip
  if (pinch > 0) {
    const lerp = (a, b, k) => ({ x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k });
    pts[4] = lerp(pts[4], pts[8], pinch * 0.92);
    pts[3] = lerp(pts[3], lerp(pts[2], pts[7], 0.6), pinch * 0.7);
  }
  return pts;
}

const BONES = [[0, 1, 2, 3, 4], [0, 5, 6, 7, 8], [5, 9, 10, 11, 12], [9, 13, 14, 15, 16], [13, 17, 18, 19, 20], [0, 17]];

/** A hand drawn from 21 points: a soft body (the palm filled, the fingers thick and round), a brighter line inside. */
export function drawHand(g, pts, { alpha = 1, size = 40, tint = [255, 244, 222], glow = 0 } = {}) {
  if (!pts || pts.length < 21) return;
  const [r, gg, b] = tint, col = (a) => `rgba(${r},${gg},${b},${(a * alpha).toFixed(3)})`;
  g.save(); g.lineCap = 'round'; g.lineJoin = 'round';
  const palm = [0, 1, 5, 9, 13, 17];
  const body = (w, a) => {
    g.fillStyle = col(a); g.strokeStyle = col(a); g.lineWidth = w;
    g.beginPath(); palm.forEach((i, k) => (k ? g.lineTo(pts[i].x, pts[i].y) : g.moveTo(pts[i].x, pts[i].y))); g.closePath(); g.fill(); g.stroke();
    for (const ch of BONES) { g.beginPath(); ch.forEach((i, k) => (k ? g.lineTo(pts[i].x, pts[i].y) : g.moveTo(pts[i].x, pts[i].y))); g.stroke(); }
  };
  body(size * 0.62, 0.07 + glow * 0.08);
  body(size * 0.38, 0.12 + glow * 0.1);
  body(size * 0.2, 0.22);
  g.strokeStyle = col(0.75); g.lineWidth = Math.max(1, size * 0.045);
  for (const ch of BONES) { g.beginPath(); ch.forEach((i, k) => (k ? g.lineTo(pts[i].x, pts[i].y) : g.moveTo(pts[i].x, pts[i].y))); g.stroke(); }
  // every one of the 21 points: the joints small, the tips larger, and the index tip (what draws and points) ringed in gold
  g.fillStyle = col(0.95);
  pts.forEach((p, i) => { g.beginPath(); g.arc(p.x, p.y, Math.max(1, size * (i % 4 === 0 && i ? 0.055 : 0.032)), 0, 6.283); g.fill(); });
  g.strokeStyle = `rgba(232,196,120,${(0.9 * alpha).toFixed(3)})`; g.lineWidth = Math.max(1.2, size * 0.04);
  g.beginPath(); g.arc(pts[8].x, pts[8].y, Math.max(4, size * 0.13), 0, 6.283); g.stroke();
  g.restore();
}

/** The extension of each finger for a shape name (hands.js's shapes). */
export const EXT = {
  fist: [0.1, 0, 0, 0, 0], three: [1, 1, 1, 0, 0], point: [0.15, 1, 0, 0, 0], open: [1, 1, 1, 1, 1], other: [0.5, 0.5, 0.5, 0.5, 0.5],
};
const mix = (a, b, k) => a.map((v, i) => v + (b[i] - v) * k);
const ease = (k) => k * k * (3 - 2 * k);

/** The gesture that casts a spell, as a loop of poses: (kind, t in s) -> { ext, dx, dy, a } (a: how visible). */
export function gestureAt(kind, t) {
  const L = kind === 'cleave' ? 3.2 : 2.6, u = t % L;
  if (kind === 'cleave') {
    // the index alone held up, thumb and index pinched, drawn across, the pinch let go: the cut
    if (u < 0.5) return { ext: mix(EXT.fist, EXT.point, ease(u / 0.5)), dx: -0.9, dy: 0, a: Math.min(1, u / 0.25) };
    if (u < 0.85) return { ext: EXT.point, pinch: ease((u - 0.5) / 0.35), dx: -0.9, dy: 0, a: 1 };
    if (u < 2.0) { const k = ease((u - 0.85) / 1.15); return { ext: EXT.point, pinch: 1, dx: -0.9 + 1.8 * k, dy: -0.25 * Math.sin(k * Math.PI), a: 1, trail: k }; }
    if (u < 2.3) return { ext: EXT.point, pinch: 1 - ease((u - 2.0) / 0.3), dx: 0.9, dy: 0, a: 1, trail: 1, burst: (u - 2.0) / 0.3 };
    return { ext: EXT.point, dx: 0.9, dy: 0, a: Math.max(0, 1 - (u - 2.3) / 0.6), trail: 1 };
  }
  if (u < 0.6) return { ext: mix(EXT.fist, EXT.point, ease(u / 0.6)), dx: 0, dy: 0, a: Math.min(1, u / 0.25) };
  if (u < 1.5) return { ext: EXT.point, dx: 0.12 * Math.sin((u - 0.6) * 9), dy: 0, a: 1, charge: (u - 0.6) / 0.9 };
  if (u < 1.9) return { ext: mix(EXT.point, EXT.open, ease((u - 1.5) / 0.4)), dx: 0, dy: -0.1, a: 1, burst: (u - 1.5) / 0.4 };
  return { ext: EXT.open, dx: 0, dy: -0.1, a: Math.max(0, 1 - (u - 1.9) / 0.6) };
}
