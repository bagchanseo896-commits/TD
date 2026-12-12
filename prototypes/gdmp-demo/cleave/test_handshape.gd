# PROTOTYPE - NOT FOR PRODUCTION
## Headless check of HandShape on made-up hands (no camera). Run:
##   godot --headless --path . --script res://cleave/test_handshape.gd
extends SceneTree

const HandShape := preload("res://cleave/HandShape.gd")
const MCP := [Vector3(-0.025, -0.08, 0), Vector3(0, -0.085, 0), Vector3(0.022, -0.08, 0), Vector3(0.04, -0.07, 0)]

## A finger from its knuckle: "out" straight up, "fold" curled into the palm, "half" bent at the middle joint.
func finger(base: Vector3, how: String) -> Array:
	var up := Vector3(0, -1, 0)
	var into := Vector3(0, 0, -1)   # toward the camera is -z; folding goes away from it
	match how:
		"out":
			return [base, base + up * 0.04, base + up * 0.065, base + up * 0.085]
		"fold":
			var a := base + up * 0.035
			var b := a + (-up * 0.012 + -into * 0.02)
			return [base, a, b, b + (-up * 0.018 + into * 0.004)]
		_:   # half: bent at the middle joint, tip forward
			var a := base + up * 0.04
			var b := a + (up * 0.012 + into * 0.02)
			return [base, a, b, b + (up * 0.004 + into * 0.02)]

## 21 world joints (metres, wrist at the origin, fingers up = -y).
func hand(index: String, middle: String, ring: String, little: String, thumb_to: Variant = null) -> PackedVector3Array:
	var p := PackedVector3Array()
	p.resize(21)
	p[0] = Vector3.ZERO
	var fs := [index, middle, ring, little]
	for i in 4:
		var f := finger(MCP[i], fs[i])
		for j in 4:
			p[5 + i * 4 + j] = f[j]
	p[1] = Vector3(-0.025, -0.02, 0)
	p[2] = Vector3(-0.045, -0.04, 0)
	p[3] = Vector3(-0.06, -0.055, 0)
	p[4] = Vector3(-0.07, -0.07, 0)   # thumb out to the side
	if thumb_to != null:
		var tip: Vector3 = p[thumb_to]
		p[4] = tip + Vector3(-0.004, 0.002, 0)
		p[3] = (p[2] + p[4]) * 0.5 + Vector3(-0.01, 0, 0)
	return p

## The same joints as a picture (x, y 0..1), for the screen positions.
func picture(w: PackedVector3Array) -> PackedVector3Array:
	var p := PackedVector3Array()
	for v in w:
		p.append(Vector3(0.5 + v.x * 2.0, 0.7 + v.y * 2.0, v.z))
	return p

var fails := 0

func check(name: String, w: PackedVector3Array, was: String, want: String) -> void:
	var r := HandShape.classify(picture(w), 4.0 / 3.0, was, 0.6, w)
	var ok: bool = r["doing"] == want
	if not ok:
		fails += 1
	print("%s %-28s want %-6s got %-6s gap %.2f straight %s" % ["OK  " if ok else "FAIL", name, want, r["doing"], r["gap"],
		str((r["straight"] as Array).map(func(x): return snappedf(x, 0.01)))])

func _init() -> void:
	check("open hand", hand("out", "out", "out", "out"), "rest", "open")
	check("fist", hand("fold", "fold", "fold", "fold"), "rest", "fist")
	check("point", hand("out", "fold", "fold", "fold"), "rest", "point")
	check("point, little half out", hand("out", "fold", "fold", "half"), "rest", "point")
	check("V, thumb tucked", hand("out", "out", "fold", "fold", 14), "rest", "two")
	check("three (thumb, index, middle)", hand("out", "out", "fold", "fold"), "rest", "three")
	check("three, ring half out", hand("out", "out", "half", "fold"), "rest", "three")
	check("fist, little half open", hand("fold", "fold", "fold", "half"), "rest", "fist")
	check("fist held, two half open", hand("fold", "fold", "half", "half"), "fist", "fist")
	check("OK sign (index bent to thumb)", hand("half", "out", "out", "out", 8), "rest", "pinch")
	check("pinch, others relaxed", hand("half", "half", "fold", "fold", 8), "rest", "pinch")
	check("flat hand, thumb along it", hand("out", "out", "out", "out", 7), "rest", "open")
	check("fist with thumb on index", hand("fold", "fold", "fold", "fold", 8), "rest", "fist")
	# a pinch already going is kept while the tips part a little (keep 0.6)
	var w := hand("half", "out", "out", "out", 8)
	w[4] += Vector3(-0.025, 0, 0)
	check("pinch held, tips 0.4 apart", w, "pinch", "pinch")
	check("...same, not yet pinching", w, "rest", "open" if HandShape.classify(picture(w), 1.333, "rest", 0.6, w)["open"] else "rest")
	print("HANDSHAPE_TEST fails=%d" % fails)
	quit(1 if fails > 0 else 0)
