# PROTOTYPE - NOT FOR PRODUCTION
## Reads what one hand is doing from MediaPipe's 21 hand joints.
## The ideas follow Small Magic's hand casting by Patch (read, not copied: its code is under the Patch licence):
## shapes are measured on the 3D world joints (metres, the same however the hand is turned), a finger is out or
## folded by how far its tip is from its knuckle against its three bones laid end to end (with a dead band between),
## every gap is in palm lengths, and a pinch is easy to keep but strict to begin.
##   pinch : thumb tip on the first finger's tip; it can only BEGIN with that finger not curled into a fist and the
##           hand not flat (a flat hand with its thumb laid along it has the two tips close too); once begun it is
##           kept for as long as the tips stay within `keep`
##   point : first finger out, middle and ring folded, little finger not out (once pointing, kept a little more loosely)
##   two   : first and middle out, ring and little folded (a V)
##   open  : flat (first finger and two more out), or three fingers out
##   three : thumb, first and middle out, ring and little not (slows time)
##   fist  : no finger out, and three or more folded or with their tips curled in by the palm (a fist seen from the
##           front often shows its fingers half-straight; the tips by the palm still tell it); once a fist, kept while
##           no finger is out and two are still in
##   rest  : anything else, which is nothing
extends RefCounted

# first, middle, ring, little: knuckle, joint, joint, tip
const FINGERS := [[5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16], [17, 18, 19, 20]]
const OUT := 0.9             # straightness over this = finger out
const FOLDED := 0.78         # ...under this = folded (between: neither)
const PINCH_BEGIN := 0.3     # thumb-to-first-finger tips, in palm lengths, to begin a pinch
const PINCH_KEEP := 0.6      # ...and to keep one (raised per stroke by the caller, up to 0.9)
const NOT_CURLED := 0.62     # the first finger must be at least this straight to begin a pinch (a fist's is not)
const POINT_KEEP := 0.84     # a point already held stays while the first finger is this straight
const CURLED := 1.15         # a fingertip no further from the wrist than its knuckle x this is curled in
const THUMB_OUT := 0.7       # the thumb tip this many palm lengths from the ring knuckle is out (not tucked across)

static func straightness(p: PackedVector3Array, f: Array) -> float:
	var bones := p[f[0]].distance_to(p[f[1]]) + p[f[1]].distance_to(p[f[2]]) + p[f[2]].distance_to(p[f[3]])
	return p[f[0]].distance_to(p[f[3]]) / maxf(bones, 1e-6)

## points: 21 joints in the picture (x, y 0..1, mirrored). world: the same 21 in metres (may be empty: then the
## picture's joints are used, x stretched by `aspect`). was: this hand's shape last time ("pinch", "point", ...).
## keep: how far apart the tips may get before a pinch already going ends.
## Returns {doing, open, fist, pinch, point, two, loose, gap, nip, size, brush, palm, straight}.
static func classify(points: PackedVector3Array, aspect: float, was: String, keep := PINCH_KEEP, world := PackedVector3Array()) -> Dictionary:
	var p := world
	if p.size() < 21:
		p = PackedVector3Array()
		p.resize(21)
		for i in 21:
			p[i] = Vector3(points[i].x * aspect, points[i].y, points[i].z * aspect)
	var palm3 := maxf(p[0].distance_to(p[9]), 1e-6)
	var s := []
	var out := 0
	var folded := 0
	var curled := 0
	for f in FINGERS:
		var v := straightness(p, f)
		s.append(v)
		if v > OUT:
			out += 1
		elif v < FOLDED:
			folded += 1
		if p[0].distance_to(p[f[3]]) < p[0].distance_to(p[f[0]]) * CURLED:
			curled += 1
	var thumb_bones := p[2].distance_to(p[3]) + p[3].distance_to(p[4])
	var thumb_out := p[2].distance_to(p[4]) / maxf(thumb_bones, 1e-6) > 0.8 and p[4].distance_to(p[13]) / palm3 > THUMB_OUT
	var gap := p[4].distance_to(p[8]) / palm3
	var nip := clampf((0.75 - gap) / 0.45, 0.0, 1.0)   # how nearly pinched, 0..1
	var index_out: bool = s[0] > OUT
	var others_out := int(s[1] > OUT) + int(s[2] > OUT) + int(s[3] > OUT)
	var flat := index_out and others_out >= 2
	var pinch := false
	if was == "pinch":
		pinch = gap < keep
	else:
		pinch = gap < PINCH_BEGIN and s[0] > NOT_CURLED and not flat
	var point: bool = index_out and s[1] < FOLDED and s[2] < FOLDED and s[3] <= OUT
	if not point and was == "point":
		point = s[0] > POINT_KEEP and s[1] <= OUT
	var open := flat or out >= 3
	var fist := out == 0 and (folded >= 3 or curled >= 3)
	if not fist and was == "fist":
		fist = out == 0 and (folded >= 2 or curled >= 2)
	var three: bool = index_out and s[1] > OUT and s[2] <= OUT and s[3] <= OUT and thumb_out and not pinch
	var two: bool = index_out and s[1] > OUT and s[2] < FOLDED and s[3] < FOLDED and not pinch and not three
	var doing := "rest"
	if pinch:
		doing = "pinch"
	elif three:
		doing = "three"
	elif point:
		doing = "point"
	elif two:
		doing = "two"
	elif open:
		doing = "open"
	elif fist:
		doing = "fist"
	# the brush is the fingertip, sliding to between finger and thumb as they close (no jump when the pinch shuts)
	var tip := Vector2(points[8].x, points[8].y)
	var mid := Vector2((points[4].x + points[8].x) * 0.5, (points[4].y + points[8].y) * 0.5)
	var palm := Vector2.ZERO
	for i in [0, 5, 9, 13, 17]:
		palm += Vector2(points[i].x, points[i].y)
	palm /= 5.0
	return {
		"doing": doing,
		"pinch": pinch, "point": doing == "point", "two": doing == "two", "three": doing == "three", "open": doing == "open", "fist": doing == "fist",
		"loose": out >= 3 and folded == 0 and not pinch,
		"curled": curled,
		"gap": gap,
		"nip": nip,
		"size": Vector2(points[0].x * aspect, points[0].y).distance_to(Vector2(points[9].x * aspect, points[9].y)),
		"brush": tip.lerp(mid, nip),
		"palm": palm,
		"straight": s,
	}
