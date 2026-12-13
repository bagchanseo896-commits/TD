# PROTOTYPE - NOT FOR PRODUCTION
## The six sigils of the spellbook, and telling which one a drawn line is.
## The way of matching follows the published idea of the $1 unistroke recognizer (Wobbrock, Wilson & Li, 2007):
## resample the line to N evenly spaced points, scale it into a unit box, move it to the middle, then take the mean
## distance to each template, point by point. Written here from that description; no code of theirs.
## Two changes for drawing in the air: no turning to a common angle (a Z and an N must stay apart), and for the closed
## sigils (circle, triangle, figure eight) any starting point and either way round are tried.
extends RefCounted

const N := 48
const ORDER := ["shield", "laser", "slash", "meteor", "bind", "earth"]
const CLOSED := {"shield": true, "meteor": true, "bind": true}
const NAME := {"shield": "원", "laser": "가로 한 획", "slash": "Z", "meteor": "삼각형", "bind": "누운 8 (∞)", "earth": "M"}

static var _cache := {}

## Each template in a unit box, y down (as on the screen), drawn the way a hand would.
static func shape(k: String) -> PackedVector2Array:
	var p := PackedVector2Array()
	match k:
		"shield":   # a circle, from the top, clockwise
			for i in 33:
				var a := -PI * 0.5 + TAU * i / 32.0
				p.append(Vector2(0.5 + 0.5 * cos(a), 0.5 + 0.5 * sin(a)))
		"laser":    # one stroke straight across
			p = PackedVector2Array([Vector2(0, 0.5), Vector2(1, 0.5)])
		"slash":    # Z
			p = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
		"meteor":   # a triangle, point up
			p = PackedVector2Array([Vector2(0.5, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0.5, 0)])
		"bind":     # a figure eight lying down (lemniscate)
			for i in 49:
				var t := TAU * i / 48.0
				var d := 1.0 + sin(t) * sin(t)
				p.append(Vector2(0.5 + 0.5 * cos(t) / d, 0.5 + 0.62 * sin(t) * cos(t) / d))
		"earth":    # M
			p = PackedVector2Array([Vector2(0, 1), Vector2(0.2, 0), Vector2(0.5, 0.7), Vector2(0.8, 0), Vector2(1, 1)])
	return p

static func _length(p: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, p.size()):
		l += p[i - 1].distance_to(p[i])
	return l

## N points evenly spaced along the line.
static func resample(src: PackedVector2Array, n := N) -> PackedVector2Array:
	var out := PackedVector2Array()
	if src.size() == 0:
		return out
	var total := _length(src)
	if total <= 0.0:
		for i in n:
			out.append(src[0])
		return out
	var step := total / (n - 1)
	out.append(src[0])
	var acc := 0.0
	var prev := src[0]
	var i := 1
	while i < src.size() and out.size() < n:
		var cur := src[i]
		var d := prev.distance_to(cur)
		if acc + d >= step and d > 0.0:
			var q := prev + (cur - prev) * ((step - acc) / d)
			out.append(q)
			prev = q
			acc = 0.0
		else:
			acc += d
			prev = cur
			i += 1
	while out.size() < n:
		out.append(src[src.size() - 1])
	return out

## Into a unit box (the same scale both ways, so a line stays a line), its middle at 0.
static func normalise(p: PackedVector2Array) -> PackedVector2Array:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for q in p:
		lo = lo.min(q)
		hi = hi.max(q)
	var s := maxf(hi.x - lo.x, hi.y - lo.y)
	if s <= 0.0:
		s = 1.0
	var mid := (lo + hi) * 0.5
	var out := PackedVector2Array()
	for q in p:
		out.append((q - mid) / s)
	return out

static func _template(k: String) -> PackedVector2Array:
	if not _cache.has(k):
		_cache[k] = normalise(resample(shape(k)))
	return _cache[k]

static func _mean_dist(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var d := 0.0
	for i in a.size():
		d += a[i].distance_to(b[i])
	return d / a.size()

## How well a drawn line matches sigil k, 0..1 (1 = the same). Any start and either way for the closed ones.
static func score(line: PackedVector2Array, k: String) -> float:
	if line.size() < 2:
		return 0.0
	var t := _template(k)
	var best := INF
	var tries: Array = []
	if CLOSED.has(k):
		# a closed line: start it anywhere (its end joined back to its start), both ways round
		var ring := resample(line, N)
		for shift in range(0, N, 3):
			var s := PackedVector2Array()
			for i in N:
				s.append(ring[(i + shift) % N])
			tries.append(s)
			var r := s.duplicate()
			r.reverse()
			tries.append(r)
	else:
		var s := resample(line, N)
		tries.append(s)
		var r := s.duplicate()
		r.reverse()
		tries.append(r)
	for s in tries:
		best = minf(best, _mean_dist(normalise(s), t))
	return clampf(1.0 - best / 0.32, 0.0, 1.0)

## {"best": the sigil it is most like, "score": how like, "scores": all}.
static func recognise(line: PackedVector2Array) -> Dictionary:
	var scores := {}
	var best := ""
	var bs := -1.0
	for k in ORDER:
		var s := score(line, k)
		scores[k] = s
		if s > bs:
			bs = s
			best = k
	return {"best": best, "score": bs, "scores": scores}

## The template laid out on the screen, centred at c, `size` px across (for the guide and the tests).
static func on_screen(k: String, c: Vector2, size: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in shape(k):
		out.append(c + (q - Vector2(0.5, 0.5)) * size)
	return out
