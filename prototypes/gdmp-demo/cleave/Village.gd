# PROTOTYPE - NOT FOR PRODUCTION
## The town round the arena, to fly over and break. Made here from boxes, prisms and pyramids (no outside assets),
## laid out from a fixed seed: radial streets out of the plaza, two ring streets, a canal with bridges, rows of two-
## and three-storey timber houses, a cathedral and a clock tower, a market, the town wall with its gates, trees, and
## mountains far off.
##
## Drawing: the buildings of each 30 m cell are one mesh (two surfaces: walls/roofs, and windows that light at night),
## so a whole town is a few dozen draw calls. Every building is also a box collider.
## Breaking: a spell hands damage to the buildings it reaches (blast(), laser()). A building that has taken more than
## it can stand is taken out of its cell's mesh (left as a heap of rubble) and its parts come down as pieces, pooled
## RigidBody3Ds: the ground floor blown out first, the floors above and the roof following, each a moment later.
## Pieces lie a few seconds, sink and go back to the pool; there are never more than CAP[quality] at once.
## R (the scene reloading) puts the whole town back.
extends Node3D

const Arena := preload("res://cleave/Arena.gd")

const CENTER := Vector3(0, 0, -6)     # the middle of the plaza (the arena)
const CELL := 30.0
const LAYER := 2                      # render layer of the town (see setup)
const R_IN := 26.0                    # houses start outside the ruined ring
const R_OUT := 144.0
const WALL_R := 152.0
const ROADS := [-90.0, -30.0, 30.0, 90.0, 150.0, 210.0]   # radial streets, degrees (x = cos, z = sin)
const RINGS := [60.0, 102.0]          # ring streets
const ROAD_W := 7.0
const FLOOR_H := 3.0
const CAP := [50, 90, 140]            # pieces at once, by quality
const LIFE := 6.5                     # a piece lies this long, then sinks away

enum {PLASTER, STONE, TIMBER, ROOF, GLASS, DARK}

var root = null                        # CleaveTest (for quality, _kick, _sfx)
var rng := RandomNumberGenerator.new()
var bld: Array = []                    # see _add_building
var cells := {}                        # Vector2i -> {"mi": MeshInstance3D, "ids": Array}
var dirty := {}
var opaque: StandardMaterial3D
var glass: ShaderMaterial
var hills: ShaderMaterial
var piece_mat := {}                    # Color.to_html() -> StandardMaterial3D, made as needed
var unit_box := BoxMesh.new()
var pool: Array = []
var live: Array = []                   # {"b": RigidBody3D, "t": float, "wake": float, "imp": Vector3}
var smokes := {}                       # building index -> GPUParticles3D
var broken := 0
var trees: Array = []

# ---------------------------------------------------------------- building

## Called once, by CleaveTest._build_world.
func setup(r) -> void:
	root = r
	name = "Village"
	rng.seed = 7
	opaque = StandardMaterial3D.new()
	opaque.vertex_color_use_as_albedo = true
	opaque.vertex_color_is_srgb = true
	opaque.albedo_texture = _soft_noise()
	opaque.uv1_triplanar = true
	opaque.uv1_world_triplanar = true
	opaque.uv1_scale = Vector3(0.22, 0.22, 0.22)
	opaque.roughness = 0.92
	glass = ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = """shader_type spatial;
uniform float night = 1.0;
void fragment() {
	float lit = COLOR.a;
	float f = 0.85 + 0.15 * sin(TIME * 2.3 + COLOR.r * 40.0 + COLOR.g * 17.0);
	ALBEDO = mix(vec3(0.06, 0.07, 0.09), COLOR.rgb * 0.35, lit * 0.4);
	ROUGHNESS = 0.15;
	SPECULAR = 0.9;
	EMISSION = COLOR.rgb * lit * night * 3.2 * f;
}
"""
	glass.shader = gs
	_layout()
	for c in cells.keys():
		_rebuild(c)
	_build_ground()
	_build_trees()
	_build_hills()
	_build_smoke()
	apply_quality(_q())
	# the town on render layer 2: the small lights that go about with the mage (hands, book, jets) leave it out, so
	# a 30 m cell is not drawn over again for each of them (in this renderer every light on a mesh is another pass)
	for n in get_children():
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).layers = LAYER
	print("VILLAGE buildings=%d cells=%d" % [bld.size(), cells.size()])

func _q() -> int:
	return root.quality if root != null else 2

func _road_angle_hit(a: float, r: float, extra: float) -> bool:
	for d in ROADS:
		var da := absf(wrapf(a - deg_to_rad(d), -PI, PI))
		if da * r < ROAD_W * 0.5 + extra:
			return true
	return false

func _canal_z(x: float) -> float:
	return -46.0 + 7.0 * sin(x / 31.0)

## Rows of houses along the rings, facing the plaza; streets, the canal and the big buildings kept clear.
func _layout() -> void:
	# the landmarks first, so the rows go round them
	var cath := _add_building(_cathedral(), _place(CENTER + Vector3(0, 0, -78), Vector3(0, 0, 1)), 4.5)
	var tower := _add_building(_clock_tower(), _place(CENTER + Vector3(-46, 0, 10), Vector3(1, 0, -0.2)), 2.6)
	var keepout: Array = [[bld[cath]["xf"].origin, 28.0], [bld[tower]["xf"].origin, 8.0]]
	# market: stalls along the street to the cathedral, a well in the middle
	for i in 6:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := CENTER + Vector3(side * 6.2, 0, -24.0 - (i / 2) * 5.5)
		_add_building(_stall(i), _place(at, Vector3(-side, 0, 0)), 0.25)
	_add_building(_well(), _place(CENTER + Vector3(0, 0, -30.0), Vector3(0, 0, 1)), 0.6)
	keepout.append([CENTER + Vector3(0, 0, -30), 4.0])
	# the rows
	var r := R_IN + 4.0
	while r < R_OUT:
		var near_ring := false
		for rr in RINGS:
			if absf(r - rr) < 6.5:
				near_ring = true
		if near_ring:
			r += 4.0
			continue
		var sparse := r > 108.0
		var a := rng.randf() * TAU
		var a_end := a + TAU
		while a < a_end:
			var w := rng.randf_range(6.0, 9.5)
			var step := (w + rng.randf_range(0.6, 1.6)) / r
			var mid := a + step * 0.5
			var rr := r + 2.5 * sin(mid * 3.0 + r) + rng.randf_range(-1.2, 1.2)   # the rows wander a little
			var at := CENTER + Vector3(cos(mid) * rr, 0, sin(mid) * rr)
			var ok := not _road_angle_hit(mid, r, w * 0.5 + 0.5)
			ok = ok and absf(at.z - _canal_z(at.x)) > 9.0
			for k in keepout:
				if at.distance_to(k[0]) < k[1] + w * 0.5:
					ok = false
			if sparse and rng.randf() < 0.55:
				ok = false
			if ok:
				var floors := 1 + int(rng.randf() < 0.7) + int(rng.randf() < (0.45 if r < 70.0 else 0.15))
				var d := rng.randf_range(6.0, 8.5)
				var face := (CENTER - at).normalized()
				var xf := _place(at, face.rotated(Vector3.UP, rng.randf_range(-0.09, 0.09)))
				_add_building(_house(w, d, floors), xf, 0.25 + 0.3 * floors)
			a += step
		r += rng.randf_range(15.0, 18.0) if r < 100 else rng.randf_range(14.0, 20.0)
	# the town wall, with towers, and a gate on the streets to the cathedral and behind
	var n := int(TAU * WALL_R / 9.0)
	for i in n:
		var a := (i + 0.5) / n * TAU
		var at := CENTER + Vector3(cos(a), 0, sin(a)) * WALL_R
		var face := (CENTER - at).normalized()
		var gate := false
		for g in [-90.0, 90.0]:
			if absf(wrapf(a - deg_to_rad(g), -PI, PI)) * WALL_R < 5.0:
				gate = true
		if gate:
			_add_building(_gate(), _place(at, face), 3.0)
		elif i % 7 == 0:
			_add_building(_wall_tower(), _place(at, face), 2.2)
		else:
			_add_building(_wall_piece(TAU * WALL_R / n + 0.3), _place(at, face), 1.4)

## A frame at `at` whose +z looks along `face`.
func _place(at: Vector3, face: Vector3) -> Transform3D:
	var z := Vector3(face.x, 0, face.z).normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Transform3D(Basis(x, Vector3.UP, z), at)

## parts: from the shape makers below. Each building: its frame, parts, collider, hp and damage taken.
func _add_building(parts: Array, xf: Transform3D, hp: float) -> int:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for p in parts:
		if p["k"] == GLASS:
			continue
		for c in [Vector3(-0.5, -0.5, -0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5), Vector3(0.5, -0.5, -0.5),
				Vector3(-0.5, -0.5, 0.5), Vector3(0.5, 0.5, -0.5), Vector3(-0.5, 0.5, -0.5), Vector3(0.5, -0.5, 0.5)]:
			var q: Vector3 = p["xf"] * c
			lo = lo.min(q)
			hi = hi.max(q)
	var i := bld.size()
	var cell := Vector2i(floori(xf.origin.x / CELL), floori(xf.origin.z / CELL))
	var body := StaticBody3D.new()
	body.transform = xf
	body.set_meta("village", i)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = hi - lo
	cs.shape = bs
	cs.position = (hi + lo) * 0.5
	body.add_child(cs)
	add_child(body)
	bld.append({"xf": xf, "parts": parts, "hp": hp, "dmg": 0.0, "cell": cell, "body": body, "shape": cs,
		"lo": lo, "hi": hi, "down": false, "seed": rng.randi()})
	if not cells.has(cell):
		var mi := MeshInstance3D.new()
		add_child(mi)
		var fm := MeshInstance3D.new()
		add_child(fm)
		cells[cell] = {"mi": mi, "far": fm, "ids": []}
	if hp >= 1.4:
		cells[cell]["big"] = true
	cells[cell]["ids"].append(i)
	return i

func _part(t: int, c: Vector3, s: Vector3, k: int, col: Color, lvl := 0, b := Basis.IDENTITY) -> Dictionary:
	return {"t": t, "xf": Transform3D(b * Basis.from_scale(s), c), "k": k, "c": col, "l": lvl}

func _box(c: Vector3, s: Vector3, k: int, col: Color, lvl := 0, b := Basis.IDENTITY) -> Dictionary:
	return _part(0, c, s, k, col, lvl, b)

func _vary(c: Color, v := 0.06) -> Color:
	return Color(c.r + rng.randf_range(-v, v), c.g + rng.randf_range(-v, v), c.b + rng.randf_range(-v, v), 1.0)

const PLASTERS := [Color(0.78, 0.72, 0.6), Color(0.72, 0.6, 0.42), Color(0.8, 0.78, 0.74), Color(0.66, 0.5, 0.44),
	Color(0.56, 0.6, 0.62), Color(0.7, 0.66, 0.5)]
const ROOFS := [Color(0.24, 0.26, 0.32), Color(0.48, 0.22, 0.15), Color(0.36, 0.27, 0.18), Color(0.3, 0.3, 0.3)]
const STONES := [Color(0.46, 0.44, 0.42), Color(0.4, 0.38, 0.4), Color(0.5, 0.46, 0.4)]
const TIMBER_C := Color(0.2, 0.13, 0.08)
const WARM := Color(1.0, 0.6, 0.26)

func _window(c: Vector3, s: Vector3, lvl: int, b := Basis.IDENTITY) -> Dictionary:
	var lit := rng.randf() < 0.42
	var col := _vary(WARM, 0.08) if lit else Color(0.2, 0.25, 0.32)
	col.a = 1.0 if lit else 0.0
	return {"t": 0, "xf": Transform3D(b * Basis.from_scale(s), c), "k": GLASS, "c": col, "l": lvl}

## A timber-framed town house: stone ground floor, plastered floors above jutting out, a gable roof, a chimney.
## Local: x across the front, +z out of the front, ground at y 0.
func _house(w: float, d: float, floors: int) -> Array:
	var p: Array = []
	var stone := _vary(STONES[rng.randi() % STONES.size()], 0.04)
	var plaster := _vary(PLASTERS[rng.randi() % PLASTERS.size()], 0.04)
	var roof := _vary(ROOFS[rng.randi() % ROOFS.size()], 0.03)
	var top := 0.0
	for f in floors:
		var jut := 0.0 if f == 0 else 0.35
		var fw := w + jut * 2.0
		var fd := d + jut * 2.0
		var y := f * FLOOR_H
		p.append(_box(Vector3(0, y + FLOOR_H * 0.5, 0), Vector3(fw, FLOOR_H, fd), STONE if f == 0 else PLASTER, stone if f == 0 else plaster, f))
		if f > 0:   # the timbers: corner posts, the beam it sits on, posts across the front and back
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					p.append(_box(Vector3(sx * (fw * 0.5 - 0.1), y + FLOOR_H * 0.5, sz * (fd * 0.5 - 0.1)), Vector3(0.3, FLOOR_H, 0.3), TIMBER, TIMBER_C, f))
			p.append(_box(Vector3(0, y + 0.12, 0), Vector3(fw + 0.1, 0.26, fd + 0.1), TIMBER, TIMBER_C, f))
			var posts := int(fw / 2.6)
			for j in range(1, posts):
				var x := -fw * 0.5 + fw * j / posts
				for sz in [-1.0, 1.0]:
					p.append(_box(Vector3(x, y + FLOOR_H * 0.5, sz * (fd * 0.5 + 0.02)), Vector3(0.22, FLOOR_H, 0.1), TIMBER, TIMBER_C, f))
			# a brace across each side wall
			for sx in [-1.0, 1.0]:
				var br := Basis(Vector3(1, 0, 0), atan2(FLOOR_H, fd) * sx)
				p.append(_box(Vector3(sx * (fw * 0.5 + 0.03), y + FLOOR_H * 0.5, 0), Vector3(0.08, 0.2, sqrt(fd * fd + FLOOR_H * FLOOR_H) * 0.9), TIMBER, TIMBER_C, f, br))
		# windows front and back, one or two on the sides
		var nw := maxi(1, int(fw / 2.3))
		for j in nw:
			var x := -fw * 0.5 + fw * (j + 0.5) / nw
			if f == 0 and j == nw / 2:
				p.append(_box(Vector3(x, 1.1, fd * 0.5 + 0.04), Vector3(1.2, 2.2, 0.14), DARK, Color(0.16, 0.1, 0.06), 0))   # the door
				continue
			for sz in [-1.0, 1.0]:
				p.append(_window(Vector3(x, y + 1.65, sz * (fd * 0.5 + 0.05)), Vector3(0.75, 1.1, 0.1), f))
		for sx in [-1.0, 1.0]:
			if rng.randf() < 0.6:
				p.append(_window(Vector3(sx * (fw * 0.5 + 0.05), y + 1.65, rng.randf_range(-fd * 0.25, fd * 0.25)), Vector3(0.1, 1.1, 0.75), f))
		top = y + FLOOR_H
	# the roof: a gable along x (ends on the sides), steep
	var rw := w + 0.7 + 1.0
	var rd := d + 0.7
	var rh := rd * rng.randf_range(0.5, 0.75)
	p.append(_part(1, Vector3(0, top + rh * 0.5, 0), Vector3(rd - 0.2, rh, w + 0.7), PLASTER, plaster, floors, Basis(Vector3.UP, PI * 0.5)))
	var slope := sqrt(rd * rd * 0.25 + rh * rh) + 0.4
	var ang := atan2(rh, rd * 0.5)
	for sz in [-1.0, 1.0]:
		var b := Basis(Vector3(1, 0, 0), -ang * sz)
		var c := Vector3(0, top + rh * 0.5 + 0.12, sz * rd * 0.25)
		p.append(_box(c, Vector3(rw, 0.22, slope), ROOF, roof, floors, b))
	# dormer windows on big roofs
	if w > 7.5 and rng.randf() < 0.6:
		p.append(_window(Vector3(0, top + rh * 0.35, rd * 0.25 + 0.1), Vector3(0.7, 0.8, 0.1), floors))
	if rng.randf() < 0.85:
		var cx := rng.randf_range(-w * 0.32, w * 0.32)
		var ch := rh + 1.2
		p.append(_box(Vector3(cx, top + ch * 0.5, -rd * 0.18), Vector3(0.8, ch, 0.8), STONE, stone.darkened(0.15), floors))
		p.append({"t": 0, "xf": Transform3D(Basis.from_scale(Vector3(1.0, 0.18, 1.0)), Vector3(cx, top + ch, -rd * 0.18)), "k": STONE, "c": stone.darkened(0.3), "l": floors, "chimney": true})
	return p

## The cathedral: a long nave, aisles, a west front with two towers and a tall spire over the crossing.
func _cathedral() -> Array:
	var p: Array = []
	var st := Color(0.52, 0.5, 0.48)
	var st2 := Color(0.44, 0.43, 0.44)
	var slate := Color(0.2, 0.22, 0.27)
	# nave, along z (front at +z)
	p.append(_box(Vector3(0, 8, -4), Vector3(14, 16, 40), STONE, st, 0))
	p.append(_part(1, Vector3(0, 21, -4), Vector3(14, 10, 40), ROOF, slate, 1))
	for sx in [-1.0, 1.0]:   # aisles with lean-to roofs, buttresses
		p.append(_box(Vector3(sx * 10, 4.5, -4), Vector3(6, 9, 38), STONE, st2, 0))
		p.append(_box(Vector3(sx * 10, 10.0, -4), Vector3(7.4, 0.5, 39), ROOF, slate, 1, Basis(Vector3(0, 0, 1), -0.45 * sx)))
		for j in 6:
			p.append(_box(Vector3(sx * 13.6, 5.0, -20 + j * 7.0), Vector3(1.6, 10, 1.6), STONE, st2, 0))
			p.append(_window(Vector3(sx * 7.05, 12.0, -20 + j * 7.0 + 3.5), Vector3(0.12, 4.5, 1.6), 0))
			p.append(_window(Vector3(sx * 13.05, 5.0, -20 + j * 7.0 + 3.5), Vector3(0.12, 3.0, 1.3), 0))
	# transept
	p.append(_box(Vector3(0, 8, -14), Vector3(34, 16, 10), STONE, st, 0))
	p.append(_part(1, Vector3(0, 21, -14), Vector3(10, 10, 34), ROOF, slate, 1, Basis(Vector3.UP, PI * 0.5)))
	# the crossing tower and its spire
	p.append(_box(Vector3(0, 22, -14), Vector3(9, 12, 9), STONE, st, 1))
	p.append(_part(2, Vector3(0, 42, -14), Vector3(9.5, 28, 9.5), ROOF, slate, 2))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			p.append(_part(2, Vector3(sx * 4.2, 30.5, -14 + sz * 4.2), Vector3(1.6, 5, 1.6), STONE, st2, 2))
	# west front: two towers, the great door, a rose window
	for sx in [-1.0, 1.0]:
		p.append(_box(Vector3(sx * 8.5, 14, 17.5), Vector3(7, 28, 7), STONE, st, 0))
		p.append(_part(2, Vector3(sx * 8.5, 32.5, 17.5), Vector3(7.4, 9, 7.4), ROOF, slate, 1))
		for k in 3:
			p.append(_window(Vector3(sx * 8.5, 9 + k * 7.0, 21.06), Vector3(1.4, 3.6, 0.12), k))
	p.append(_box(Vector3(0, 10, 16.5), Vector3(10, 20, 5), STONE, st, 0))
	p.append(_part(1, Vector3(0, 23, 16.5), Vector3(10, 6, 5), STONE, st, 1, Basis(Vector3.UP, PI * 0.5)))
	p.append(_box(Vector3(0, 3.5, 19.1), Vector3(4, 7, 0.4), DARK, Color(0.14, 0.09, 0.06), 0))
	var rose := _window(Vector3(0, 13.5, 19.06), Vector3(4.2, 4.2, 0.12), 0)
	rose["c"] = Color(0.85, 0.45, 0.95, 1.0)
	p.append(rose)
	return p

## A clock tower: a square stone shaft, a clock face each way (lit), a belfry and a pointed roof.
func _clock_tower() -> Array:
	var p: Array = []
	var st := Color(0.5, 0.45, 0.4)
	p.append(_box(Vector3(0, 11, 0), Vector3(6, 22, 6), STONE, st, 0))
	p.append(_box(Vector3(0, 22.5, 0), Vector3(7, 1, 7), STONE, st.darkened(0.2), 1))
	for k in 4:
		var b := Basis(Vector3.UP, k * PI * 0.5)
		var face := _window(b * Vector3(0, 19, 3.06), Vector3(3.2, 3.2, 0.1), 1, b)
		face["c"] = Color(1.0, 0.9, 0.65, 1.0)
		p.append(face)
		p.append(_box(b * Vector3(0, 19, 3.14), Vector3(0.18, 1.4, 0.06), DARK, Color(0.05, 0.05, 0.05), 1, b * Basis(Vector3(0, 0, 1), 0.6)))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			p.append(_box(Vector3(sx * 2.6, 25, sz * 2.6), Vector3(0.8, 4, 0.8), STONE, st, 1))
	p.append(_box(Vector3(0, 27.2, 0), Vector3(6.6, 0.6, 6.6), STONE, st.darkened(0.2), 2))
	p.append(_part(2, Vector3(0, 32, 0), Vector3(6.8, 9, 6.8), ROOF, Color(0.18, 0.3, 0.28), 2))
	return p

func _stall(i: int) -> Array:
	var cloth: Color = [Color(0.6, 0.15, 0.12), Color(0.2, 0.32, 0.55), Color(0.7, 0.6, 0.3)][i % 3]
	var p: Array = []
	p.append(_box(Vector3(0, 0.5, 0), Vector3(3.2, 1.0, 1.6), TIMBER, Color(0.35, 0.24, 0.14), 0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			p.append(_box(Vector3(sx * 1.5, 1.3, sz * 0.8), Vector3(0.12, 2.6, 0.12), TIMBER, TIMBER_C, 0))
	p.append(_box(Vector3(0, 2.7, 0.1), Vector3(3.6, 0.1, 2.3), ROOF, cloth, 1, Basis(Vector3(1, 0, 0), 0.25)))
	for j in 3:   # goods: crates, a basket
		p.append(_box(Vector3(-1.0 + j, 1.2, 0), Vector3(0.5, 0.4, 0.5), TIMBER, _vary(Color(0.5, 0.35, 0.2)), 0))
	var lamp := _window(Vector3(1.4, 2.2, 0.9), Vector3(0.25, 0.3, 0.25), 0)
	lamp["c"] = Color(1.0, 0.6, 0.25, 1.0)
	p.append(lamp)
	return p

func _well() -> Array:
	var p: Array = []
	var st := Color(0.45, 0.43, 0.42)
	for k in 8:
		var b := Basis(Vector3.UP, k * TAU / 8.0)
		p.append(_box(b * Vector3(0, 0.5, 1.1), Vector3(0.95, 1.0, 0.35), STONE, st, 0, b))
	for sx in [-1.0, 1.0]:
		p.append(_box(Vector3(sx * 1.1, 1.6, 0), Vector3(0.2, 2.2, 0.2), TIMBER, TIMBER_C, 0))
	p.append(_part(1, Vector3(0, 3.0, 0), Vector3(2.8, 0.8, 2.8), ROOF, Color(0.36, 0.2, 0.14), 1, Basis(Vector3.UP, PI * 0.5)))
	return p

func _wall_piece(ln: float) -> Array:
	var p: Array = []
	var st := _vary(Color(0.42, 0.4, 0.4), 0.03)
	p.append(_box(Vector3(0, 4.5, 0), Vector3(ln, 9, 2.6), STONE, st, 0))
	for j in 4:   # battlements
		p.append(_box(Vector3(-ln * 0.5 + ln * (j + 0.5) / 4.0, 9.6, 1.0), Vector3(1.1, 1.2, 0.6), STONE, st, 1))
	return p

func _wall_tower() -> Array:
	var p: Array = []
	var st := Color(0.4, 0.38, 0.38)
	p.append(_box(Vector3(0, 7, -1), Vector3(6, 14, 6), STONE, st, 0))
	p.append(_part(2, Vector3(0, 17, -1), Vector3(7, 6, 7), ROOF, Color(0.26, 0.2, 0.16), 1))
	var w := _window(Vector3(0, 10, 2.06), Vector3(0.5, 1.4, 0.1), 0)
	p.append(w)
	return p

func _gate() -> Array:
	var p: Array = []
	var st := Color(0.42, 0.4, 0.38)
	for sx in [-1.0, 1.0]:
		p.append(_box(Vector3(sx * 5.5, 8, -0.5), Vector3(5, 16, 6), STONE, st, 0))
		p.append(_part(2, Vector3(sx * 5.5, 19, -0.5), Vector3(5.6, 6, 6.6), ROOF, Color(0.22, 0.24, 0.3), 1))
		var t := _window(Vector3(sx * 5.5, 11, 2.56), Vector3(0.5, 1.2, 0.1), 0)
		p.append(t)
	p.append(_box(Vector3(0, 12, 0), Vector3(6, 4, 2.6), STONE, st, 1))
	for sx in [-1.0, 1.0]:   # torches either side of the arch
		var tc := _window(Vector3(sx * 2.7, 5.5, 2.6), Vector3(0.3, 0.45, 0.3), 0)
		tc["c"] = Color(1.0, 0.5, 0.15, 1.0)
		p.append(tc)
	return p

## What is left of a building: a heap of its stone, plaster and roof.
func _rubble(i: int) -> Array:
	var b: Dictionary = bld[i]
	var r := RandomNumberGenerator.new()
	r.seed = b["seed"]
	var lo: Vector3 = b["lo"]
	var hi: Vector3 = b["hi"]
	var size := hi - lo
	var cols: Array = []
	for p in b["parts"]:
		if p["k"] != GLASS:
			cols.append(p["c"])
	var p: Array = []
	var n := clampi(int(size.x * size.z / 6.0), 4, 22)
	for k in n:
		var s := Vector3(r.randf_range(0.8, 2.4), r.randf_range(0.4, 1.0), r.randf_range(0.8, 2.2)) * clampf(size.y / 8.0, 0.8, 1.6)
		var c := Vector3(r.randf_range(lo.x, hi.x) * 0.8, s.y * 0.35, r.randf_range(lo.z, hi.z) * 0.8)
		var bb := Basis.from_euler(Vector3(r.randf_range(-0.4, 0.4), r.randf() * TAU, r.randf_range(-0.4, 0.4)))
		p.append(_box(c, s, STONE, (cols[r.randi() % cols.size()] as Color).darkened(0.25), 0, bb))
	return p

# ---------------------------------------------------------------- meshes

## Two meshes per cell: everything, for near by; and a plain one for far off (no timbers, doors or chimneys, only the
## lit windows), which also casts no shadow. Which shows where is set in apply_quality.
func _rebuild(cell: Vector2i) -> void:
	cells[cell]["mi"].mesh = _cell_mesh(cell, false)
	cells[cell]["far"].mesh = _cell_mesh(cell, true)

func _cell_mesh(cell: Vector2i, far: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	var sg := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	sg.begin(Mesh.PRIMITIVE_TRIANGLES)
	var no := 0
	var ng := 0
	for i in cells[cell]["ids"]:
		var b: Dictionary = bld[i]
		var parts: Array = [] if b.get("gone", false) else (_rubble(i) if b["down"] else b["parts"])   # a cut one has left the town mesh
		for p in parts:
			if far and not _keep_far(p):
				continue
			var xf: Transform3D = b["xf"] * p["xf"]
			if p["k"] == GLASS:
				_shape(sg, p["t"], xf, p["c"])
				ng += 1
			else:
				_shape(st, p["t"], xf, p["c"])
				no += 1
	var m := ArrayMesh.new()
	if no > 0:
		st.commit(m)
		m.surface_set_material(m.get_surface_count() - 1, opaque)
	if ng > 0:
		sg.commit(m)
		m.surface_set_material(m.get_surface_count() - 1, glass)
	return m

func _keep_far(p: Dictionary) -> bool:
	if p["k"] == GLASS:
		return (p["c"] as Color).a > 0.5   # a lit window still shows from afar; a dark one does not
	if p["k"] == TIMBER or p["k"] == DARK or p.get("chimney", false):
		return false
	var s := _size(p["xf"])
	return s.x * s.y * s.z >= 1.0

const NEAR := [40.0, 55.0, 70.0]      # full detail out to here, by quality
const FAR := [120.0, 170.0, 240.0]    # the plain meshes out to here (cells with the wall or a landmark: always)

## The quality (K, or dropped by itself when the frame rate falls) taken at once by the town.
func apply_quality(q: int) -> void:
	for c in cells.keys():
		var near_mi: MeshInstance3D = cells[c]["mi"]
		var far_mi: MeshInstance3D = cells[c]["far"]
		near_mi.visibility_range_end = NEAR[q]
		near_mi.visibility_range_end_margin = 4.0
		near_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far_mi.visibility_range_begin = NEAR[q]
		far_mi.visibility_range_begin_margin = 4.0
		far_mi.visibility_range_end = 0.0 if cells[c].get("big", false) else FAR[q]
		far_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for t in trees:
		(t as GeometryInstance3D).visibility_range_end = FAR[q] + 40.0 if q < 2 else 0.0
	for k in smokes.keys():
		(smokes[k] as GPUParticles3D).emitting = q >= 1 or k == smokes.keys()[0]
const BOX_FACES := [
	[Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
	[Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)],
	[Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)],
	[Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)],
	[Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1)],
	[Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)],
]

## t: 0 box, 1 gable (a triangle in xy, ridge at the top, run along z), 2 pyramid; all filling -0.5..0.5.
func _shape(st: SurfaceTool, t: int, xf: Transform3D, c: Color) -> void:
	var mid := xf.origin
	if t == 0:
		for f in BOX_FACES:
			_quad(st, xf * (f[0] * 0.5), xf * (f[1] * 0.5), xf * (f[2] * 0.5), xf * (f[3] * 0.5), mid, c)
	elif t == 1:
		var a := xf * Vector3(-0.5, -0.5, 0.5)
		var b := xf * Vector3(0.5, -0.5, 0.5)
		var top := xf * Vector3(0, 0.5, 0.5)
		var a2 := xf * Vector3(-0.5, -0.5, -0.5)
		var b2 := xf * Vector3(0.5, -0.5, -0.5)
		var top2 := xf * Vector3(0, 0.5, -0.5)
		_tri(st, a, b, top, mid, c)
		_tri(st, a2, b2, top2, mid, c)
		_quad(st, a, top, top2, a2, mid, c)
		_quad(st, b, top, top2, b2, mid, c)
		_quad(st, a, b, b2, a2, mid, c)
	else:
		var apex := xf * Vector3(0, 0.5, 0)
		var q := [xf * Vector3(-0.5, -0.5, -0.5), xf * Vector3(0.5, -0.5, -0.5), xf * Vector3(0.5, -0.5, 0.5), xf * Vector3(-0.5, -0.5, 0.5)]
		for k in 4:
			_tri(st, q[k], q[(k + 1) % 4], apex, mid, c)

## A triangle facing away from `mid` (Godot draws the clockwise side), flat-shaded.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, mid: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	var out := (a + b + c) / 3.0 - mid
	if n.dot(out) > 0.0:   # right-handed normal points out: that is anticlockwise from outside, so turn it round
		var t := b
		b = c
		c = t
		n = -n
	n = -n.normalized()
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, mid: Vector3, col: Color) -> void:
	_tri(st, a, b, c, mid, col)
	_tri(st, a, c, d, mid, col)

## Streets (cobbles a little proud of the flagstones), the canal with its stone banks and bridges, lamp posts.
func _build_ground() -> void:
	var st := SurfaceTool.new()
	var sg := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	sg.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cob := Color(0.3, 0.29, 0.3)
	for d in ROADS:
		var a := deg_to_rad(d)
		var dir := Vector3(cos(a), 0, sin(a))
		var ln := WALL_R + 10.0 - R_IN
		var mid := CENTER + dir * (R_IN + ln * 0.5)
		var b := _place(Vector3.ZERO, dir).basis
		_shape(st, 0, Transform3D(b * Basis.from_scale(Vector3(ROAD_W, 0.06, ln)), mid + Vector3.UP * 0.02), cob)
		var k := R_IN + 6.0
		while k < WALL_R - 4.0:   # lamp posts down both sides
			for s in [-1.0, 1.0]:
				var at: Vector3 = CENTER + dir * k + b.x * s * (ROAD_W * 0.5 + 0.4)
				if absf(at.z - _canal_z(at.x)) > 6.0:
					_shape(st, 0, Transform3D(Basis.from_scale(Vector3(0.14, 3.6, 0.14)), at + Vector3.UP * 1.8), Color(0.1, 0.1, 0.11))
					_shape(sg, 0, Transform3D(Basis.from_scale(Vector3(0.34, 0.44, 0.34)), at + Vector3.UP * 3.75), Color(1.0, 0.66, 0.3, 1.0))
			k += 14.0
	for rr in RINGS:
		var n := int(TAU * rr / 6.0)
		for i in n:
			var a := (i + 0.5) / n * TAU
			var at: Vector3 = CENTER + Vector3(cos(a), 0, sin(a)) * rr
			var b := _place(Vector3.ZERO, Vector3(-sin(a), 0, cos(a))).basis
			_shape(st, 0, Transform3D(b * Basis.from_scale(Vector3(ROAD_W - 1.0, 0.06, TAU * rr / n + 0.2)), at + Vector3.UP * 0.021), cob)
	# the canal: water between stone banks, running right across the town
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := -WALL_R - 20.0
	while x < WALL_R + 20.0:
		var x2 := x + 4.0
		var z1 := _canal_z(x)
		var z2 := _canal_z(x2)
		_quad(water, Vector3(x, 0.08, z1 - 3.5), Vector3(x2, 0.08, z2 - 3.5), Vector3(x2, 0.08, z2 + 3.5), Vector3(x, 0.08, z1 + 3.5), Vector3((x + x2) * 0.5, -5, (z1 + z2) * 0.5), Color(1, 1, 1))
		for s in [-1.0, 1.0]:
			var ang := atan2(z2 - z1, x2 - x)
			var bb := Basis(Vector3.UP, -ang)
			_shape(st, 0, Transform3D(bb * Basis.from_scale(Vector3(4.3, 0.7, 0.9)), Vector3((x + x2) * 0.5, 0.35, (z1 + z2) * 0.5 + s * 3.9)), Color(0.38, 0.36, 0.36))
		x = x2
	for d in ROADS:   # a bridge where each street crosses it
		var a := deg_to_rad(d)
		var dir := Vector3(cos(a), 0, sin(a))
		if dir.z > -0.2:
			continue
		var t := (_canal_z(CENTER.x) - CENTER.z) / dir.z
		for it in 4:
			var pt := CENTER + dir * t
			t = (_canal_z(pt.x) - CENTER.z) / dir.z
		var at := CENTER + dir * t
		var b := Basis(Vector3.UP, 0.0)
		_shape(st, 0, Transform3D(b * Basis.from_scale(Vector3(ROAD_W, 0.5, 10.0)), at + Vector3.UP * 0.75), Color(0.45, 0.42, 0.4))
		_shape(st, 0, Transform3D(Basis.from_scale(Vector3(ROAD_W * 0.6, 0.8, 1.6)), at + Vector3.UP * 0.2), Color(0.35, 0.33, 0.33))
		for s in [-1.0, 1.0]:
			_shape(st, 0, Transform3D(Basis.from_scale(Vector3(0.4, 0.9, 10.0)), at + Vector3(s * ROAD_W * 0.5, 1.4, 0)), Color(0.42, 0.4, 0.38))
			for e in [-1.0, 1.0]:
				_shape(st, 0, Transform3D(Basis(Vector3(1, 0, 0), 0.18 * e) * Basis.from_scale(Vector3(ROAD_W, 0.4, 3.0)), at + Vector3(0, 0.45, e * 6.2)), Color(0.45, 0.42, 0.4))
	var m := ArrayMesh.new()
	st.commit(m)
	m.surface_set_material(0, opaque)
	sg.commit(m)
	m.surface_set_material(1, glass)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var wm := ArrayMesh.new()
	water.commit(wm)
	var wmat := ShaderMaterial.new()
	var ws := Shader.new()
	ws.code = """shader_type spatial;
render_mode specular_schlick_ggx;
uniform float night = 1.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	float r = sin(p.x * 1.3 + TIME * 1.1) * 0.5 + sin(p.y * 1.7 - TIME * 0.8 + p.x * 0.4) * 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.08 * r, 0.0, 0.06 * r, 0.0)).xyz);
	ALBEDO = mix(vec3(0.05, 0.12, 0.14), vec3(0.02, 0.03, 0.06), night);
	ROUGHNESS = 0.06;
	METALLIC = 0.2;
	SPECULAR = 1.0;
}
"""
	wmat.shader = ws
	wm.surface_set_material(0, wmat)
	var wmi := MeshInstance3D.new()
	wmi.mesh = wm
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wmi)
	# outside the wall: fields
	var field := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	field.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.17, 0.2, 0.12)
	fm.albedo_texture = Arena._noise()
	fm.uv1_triplanar = true
	fm.uv1_world_triplanar = true
	fm.uv1_scale = Vector3(0.05, 0.05, 0.05)
	fm.roughness = 1.0
	field.material_override = fm
	field.position = Vector3(0, -0.03, 0)
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)

## Trees: in the yards here and there, along the canal, and a wood round the outside of the wall.
func _build_trees() -> void:
	var n: int = [140, 260, 420][_q()]
	var spots: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var tries := 0
	while spots.size() < n and tries < n * 20:
		tries += 1
		var p: Vector3
		var roll := r.randf()
		if roll < 0.25:   # along the canal
			var x := r.randf_range(-WALL_R, WALL_R)
			p = Vector3(x, 0, _canal_z(x) + (5.6 if r.randf() < 0.5 else -5.6))
		elif roll < 0.4:
			var a := r.randf() * TAU
			p = CENTER + Vector3(cos(a), 0, sin(a)) * r.randf_range(R_IN, WALL_R - 6.0)
		else:
			var a := r.randf() * TAU
			p = CENTER + Vector3(cos(a), 0, sin(a)) * r.randf_range(WALL_R + 8.0, WALL_R + 120.0)
		if _road_angle_hit(atan2(p.z - CENTER.z, p.x - CENTER.x), Vector2(p.x - CENTER.x, p.z - CENTER.z).length(), 1.0):
			continue
		if _inside_any(p, 1.5):
			continue
		spots.append(p)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.3
	trunk.height = 1.0
	trunk.radial_segments = 4
	trunk.rings = 1
	var crown := SphereMesh.new()
	crown.radius = 0.5
	crown.height = 1.0
	crown.radial_segments = 6
	crown.rings = 3
	var pine := CylinderMesh.new()
	pine.top_radius = 0.0
	pine.bottom_radius = 0.5
	pine.height = 1.0
	pine.radial_segments = 5
	pine.rings = 1
	var tm := Arena.mat(Color(0.25, 0.17, 0.1))
	var cm := Arena.mat(Color(0.16, 0.26, 0.12))
	var pmat := Arena.mat(Color(0.1, 0.2, 0.13))
	var mms: Array = []
	for mesh in [trunk, crown, pine]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = spots.size()
		mm.visible_instance_count = 0
		mms.append(mm)
	var counts := [0, 0, 0]
	for p in spots:
		var h := r.randf_range(4.0, 9.0)
		var yaw := Basis(Vector3.UP, r.randf() * TAU)
		mms[0].set_instance_transform(counts[0], Transform3D(yaw * Basis.from_scale(Vector3(1, h * 0.45, 1)), p + Vector3.UP * h * 0.22))
		counts[0] += 1
		var is_pine := r.randf() < (0.6 if (p - CENTER).length() > WALL_R else 0.2)
		var k := 1 if not is_pine else 2
		var s := Vector3(h * 0.55, h * 0.6, h * 0.55) if not is_pine else Vector3(h * 0.42, h * 0.85, h * 0.42)
		mms[k].set_instance_transform(counts[k], Transform3D(yaw * Basis.from_scale(s), p + Vector3.UP * (h * 0.62 if not is_pine else h * 0.55)))
		counts[k] += 1
	for j in 3:
		mms[j].visible_instance_count = counts[j]
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mms[j]
		mmi.material_override = [tm, cm, pmat][j]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if j == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mmi)
		trees.append(mmi)

func _inside_any(p: Vector3, pad: float) -> bool:
	var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var c := cell + Vector2i(dx, dz)
			if not cells.has(c):
				continue
			for i in cells[c]["ids"]:
				var b: Dictionary = bld[i]
				if b["down"]:
					continue
				var q: Vector3 = (b["xf"] as Transform3D).affine_inverse() * p
				var lo: Vector3 = b["lo"]
				var hi: Vector3 = b["hi"]
				if q.x > lo.x - pad and q.x < hi.x + pad and q.z > lo.z - pad and q.z < hi.z + pad and q.y < hi.y + pad:
					return true
	return false

## Mountains far off, past the woods: dark, drawn without fog so they stand against the sky.
func _build_hills() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 23
	for i in 46:
		var a := i / 30.0 * TAU + r.randf_range(-0.08, 0.08)
		var d := r.randf_range(480.0, 640.0)
		var h := r.randf_range(45.0, 120.0) * (1.6 if i % 5 == 0 else 1.0)
		var w := r.randf_range(260.0, 420.0)
		var at := CENTER + Vector3(cos(a), 0, sin(a)) * d
		_shape(st, 2, Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(w, h * 2.0, w * 0.8)), at), Color(1, 1, 1))
	var m := ArrayMesh.new()
	st.commit(m)
	hills = ShaderMaterial.new()
	var hs := Shader.new()
	hs.code = """shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform float day = 0.0;
varying float hy;
void vertex() { hy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	float k = clamp(hy / 150.0, 0.0, 1.0);
	vec3 night_c = mix(vec3(0.035, 0.04, 0.07), vec3(0.07, 0.08, 0.13), k);
	vec3 day_c = mix(vec3(0.26, 0.32, 0.4), vec3(0.5, 0.56, 0.66), k);
	ALBEDO = mix(night_c, day_c, day);
}
"""
	hills.shader = hs
	m.surface_set_material(0, hills)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Smoke from the chimneys nearest the plaza.
func _build_smoke() -> void:
	var have: Array = []
	for i in bld.size():
		for p in bld[i]["parts"]:
			if p.get("chimney", false):
				have.append([((bld[i]["xf"] as Transform3D).origin - CENTER).length(), i, p])
	have.sort_custom(func(x, y): return x[0] < y[0])
	var n: int = [3, 6, 10][_q()]
	var k := 0
	for h in have:
		if k >= n:
			break
		if k > 0 and h[1] % 3 != 0:   # spread out
			continue
		var top: Vector3 = (bld[h[1]]["xf"] as Transform3D) * (h[2]["xf"] as Transform3D).origin
		var s := SmallMagicFx.emit(self, top + Vector3.UP * 0.3, 2, {"amount": 14, "life": 6.0, "size": Vector2(0.9, 3.2),
			"colour": Color(0.42, 0.4, 0.4), "alpha": 0.32, "speed": Vector2(0.5, 1.0), "dir": Vector3(0.15, 1, 0.05).normalized(),
			"spread": 10.0, "drag": 0.1, "stream": 1e9})
		smokes[h[1]] = s
		k += 1

# ---------------------------------------------------------------- the day

## 1 at night, 0 by day: windows and lamps light up, the hills go dark.
func set_night(k: float) -> void:
	glass.set_shader_parameter("night", k)
	if hills != null:
		hills.set_shader_parameter("day", 1.0 - k)

# ---------------------------------------------------------------- breaking

## Damage from a blast at `at`: falls off over `radius`; `power` is how hard (punch 0.6, blast up to 1, meteor 1.6,
## the great sword 2). Returns how many buildings came down.
func blast(at: Vector3, radius: float, power: float) -> int:
	var hits: Array = []
	var reach := radius + 12.0
	var cell := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	var span := int(ceil(reach / CELL))
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var c := cell + Vector2i(dx, dz)
			if not cells.has(c):
				continue
			for i in cells[c]["ids"]:
				var b: Dictionary = bld[i]
				if b["down"]:
					continue
				var dist := _dist_to(i, at)
				if dist > radius:
					continue
				var f := 1.0 - (dist / radius) * (dist / radius)
				b["dmg"] += power * 1.4 * f
				if b["dmg"] >= b["hp"]:
					hits.append(i)
				elif power * f > 0.15:
					_scuff(i, at)
	var share := maxi(6, int(CAP[_q()] / maxf(1.0, hits.size())))
	for i in hits:
		_collapse(i, at, power, share)
	return hits.size()

## The beam held on a building: it burns through in a second or two.
func laser(collider: Object, at: Vector3, dir: Vector3, delta: float, power: float) -> bool:
	if collider == null or not (collider as Node).has_meta("village"):
		return false
	var i: int = (collider as Node).get_meta("village")
	var b: Dictionary = bld[i]
	if b["down"]:
		return true
	b["dmg"] += delta * (0.45 + 0.6 * power)
	if b["dmg"] >= b["hp"]:
		_collapse(i, at - dir * 1.5, 0.8, CAP[_q()] / 2)
	return true

## How far `at` is from the building's box (0 inside).
func _dist_to(i: int, at: Vector3) -> float:
	var b: Dictionary = bld[i]
	var q: Vector3 = (b["xf"] as Transform3D).affine_inverse() * at
	var lo: Vector3 = b["lo"]
	var hi: Vector3 = b["hi"]
	return (q - q.clamp(lo, hi)).length()

## Hit but still standing: dust and stones off it where it was struck.
func _scuff(i: int, at: Vector3) -> void:
	var b: Dictionary = bld[i]
	var q: Vector3 = (b["xf"] as Transform3D).affine_inverse() * at
	var on: Vector3 = (b["xf"] as Transform3D) * q.clamp(b["lo"], b["hi"])
	SmallMagicFx.spray(root, on, 1.0, (on - at).normalized() * -1.0, 0.6)

func _collapse(i: int, at: Vector3, power: float, budget: int) -> void:
	var b: Dictionary = bld[i]
	b["down"] = true
	broken += 1
	var xf: Transform3D = b["xf"]
	# the collider shrinks to the heap
	var bs := (b["shape"] as CollisionShape3D).shape as BoxShape3D
	bs.size = Vector3(bs.size.x, 0.6, bs.size.z)
	(b["shape"] as CollisionShape3D).position.y = 0.3
	(b["shape"] as CollisionShape3D).disabled = true   # out of the way while it comes down; the heap's box after
	get_tree().create_timer(3.0).timeout.connect(func(): (b["shape"] as CollisionShape3D).disabled = false)
	dirty[b["cell"]] = true
	if smokes.has(i):
		(smokes[i] as Node).queue_free()
		smokes.erase(i)
	# pieces: every part cut into blocks of about `piece` metres; bigger blocks if that would be too many
	var solid: Array = []
	var vol := 0.0
	for p in b["parts"]:
		if p["k"] == GLASS:
			continue
		var s := _size(p["xf"])
		if s.x * s.y * s.z < 0.02 and p["k"] == TIMBER:
			continue
		solid.append(p)
		vol += s.x * s.y * s.z
	var piece := 1.8
	for tries in 8:
		var n := 0
		for p in solid:
			var s := _size(p["xf"])
			n += _cuts(s.x, piece) * _cuts(s.y, piece) * _cuts(s.z, piece)
		if n <= budget:
			break
		piece *= 1.35
	var made := 0
	var centre: Vector3 = xf * ((b["hi"] + b["lo"]) * 0.5)
	for p in solid:
		var pxf: Transform3D = p["xf"]
		var s := _size(pxf)
		var rot := pxf.basis.orthonormalized()
		var nx := _cuts(s.x, piece)
		var ny := _cuts(s.y, piece)
		var nz := _cuts(s.z, piece)
		if nx * ny * nz > budget - made:   # out of pieces: the rest goes into the dust
			continue
		for ix in nx:
			for iy in ny:
				for iz in nz:
					var cs := Vector3(s.x / nx, s.y / ny, s.z / nz)
					var local := Vector3((ix + 0.5) / nx - 0.5, (iy + 0.5) / ny - 0.5, (iz + 0.5) / nz - 0.5)
					var c := xf * (pxf * local)
					var lvl: int = p["l"]
					var wake := lvl * 0.16 + (iy * 0.04) + randf() * 0.06
					var away := c - at
					away.y = 0.0
					var dist := away.length()
					away = away.normalized() if dist > 0.01 else Vector3.ZERO
					var k := clampf(1.0 - dist / (5.0 + power * 6.0), 0.1, 1.0)
					# blown away from the blast near it; and every wall falls outward, off the house's middle, toppling
					var out := c - centre
					out.y = 0.0
					out = out.normalized() if out.length() > 0.05 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
					var imp := (away * (2.5 + 7.0 * power) * k + Vector3.UP * (1.5 + 4.0 * power) * k * (1.0 if lvl == 0 else 0.4)
						+ out * randf_range(1.5, 3.5) + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.8)
					_spawn(c, xf.basis.orthonormalized() * rot, cs, p["c"], wake, imp, Vector3.UP.cross(out) * randf_range(1.0, 2.5))
					made += 1
	# dust over all of it, and stones thrown
	var size: Vector3 = b["hi"] - b["lo"]
	var mid: Vector3 = xf * ((b["hi"] + b["lo"]) * 0.5)
	var d := SmallMagicFx.emit(root, Vector3(mid.x, 0.5, mid.z), 2, {"amount": [10, 18, 28][_q()], "life": 2.6, "size": Vector2(2.0, 5.5),
		"colour": Color(0.5, 0.46, 0.4), "alpha": 0.5, "speed": Vector2(1.0, 3.5), "dir": Vector3.UP, "spread": 75.0, "drag": 1.4,
		"explode": 0.9, "extents": Vector3(size.x * 0.5, size.y * 0.25, size.z * 0.5)})
	SmallMagicFx._stop_after(d, 2.8)
	var d2 := SmallMagicFx.emit(root, Vector3(mid.x, 0.3, mid.z), 2, {"amount": [6, 10, 16][_q()], "life": 3.6, "size": Vector2(3.0, 7.0),
		"colour": Color(0.42, 0.4, 0.37), "alpha": 0.4, "speed": Vector2(0.8, 2.0), "dir": Vector3.UP, "spread": 90.0, "drag": 1.0,
		"explode": 0.4, "extents": Vector3(size.x * 0.6, 0.3, size.z * 0.6)})
	SmallMagicFx._stop_after(d2, 4.0)
	SmallMagicFx.chips(root, Vector3(mid.x, 0.2, mid.z), [4, 7, 10][_q()], Vector3.ZERO, 2.0)
	if root.has_method("_sfx"):
		root._sfx("crumble")   # a hook: plays res://cleave/sfx/crumble.ogg if it is there
	if root.has_method("_kick"):
		root._kick(clampf(0.15 + size.y * 0.02, 0.15, 0.45) / maxf(1.0, (root.cam.global_position - mid).length() / 25.0))
	print("VILLAGE_DOWN i=%d pieces=%d live=%d" % [i, made, live.size()])

func _size(xf: Transform3D) -> Vector3:
	return Vector3(xf.basis.x.length(), xf.basis.y.length(), xf.basis.z.length())

func _cuts(ln: float, piece: float) -> int:
	return clampi(int(round(ln / piece)), 1, 6)

func _mat_for(c: Color) -> StandardMaterial3D:
	var key := Color(snappedf(c.r, 0.05), snappedf(c.g, 0.05), snappedf(c.b, 0.05)).to_html(false)
	if not piece_mat.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(snappedf(c.r, 0.05), snappedf(c.g, 0.05), snappedf(c.b, 0.05))
		m.albedo_texture = _soft_noise()
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.5, 0.5, 0.5)
		m.roughness = 0.92
		piece_mat[key] = m
	return piece_mat[key]

func _spawn(at: Vector3, bs: Basis, size: Vector3, c: Color, wake: float, imp: Vector3, tq := Vector3.ZERO) -> void:
	var rb: RigidBody3D
	if not pool.is_empty():
		rb = pool.pop_back()
	elif live.size() < CAP[_q()]:
		rb = RigidBody3D.new()
		var mi := MeshInstance3D.new()
		mi.name = "M"
		mi.mesh = unit_box
		rb.add_child(mi)
		var cs := CollisionShape3D.new()
		cs.name = "C"
		cs.shape = BoxShape3D.new()
		rb.add_child(cs)
		rb.add_to_group("debris")
		add_child(rb)
	else:   # all in use: the oldest goes
		var old: Dictionary = live.pop_front()
		rb = old["b"]
	var mi := rb.get_node("M") as MeshInstance3D
	mi.scale = size
	mi.material_override = _mat_for(c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _q() == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cs := rb.get_node("C") as CollisionShape3D
	(cs.shape as BoxShape3D).size = (size * 0.82).max(Vector3(0.15, 0.15, 0.15))   # a little smaller: blocks cut flush jam into a stack
	cs.disabled = false
	rb.visible = true
	rb.global_transform = Transform3D(bs, at)
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.mass = clampf(size.x * size.y * size.z * 0.6, 0.3, 20.0)
	rb.freeze = true
	rb.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	rb.sleeping = false
	live.append({"b": rb, "t": 0.0, "wake": wake, "imp": imp, "tq": tq})

## Each frame (CleaveTest._process): wake pieces in turn, sink the old ones, remake the meshes of changed cells.
func step(delta: float) -> void:
	var i := 0
	while i < live.size():
		var e: Dictionary = live[i]
		var rb: RigidBody3D = e["b"]
		e["t"] += delta
		if e["wake"] >= 0.0 and e["t"] >= e["wake"]:
			e["wake"] = -1.0
			rb.freeze = false
			rb.apply_central_impulse(e["imp"] * rb.mass)
			rb.apply_torque_impulse((e["tq"] + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.6) * rb.mass)
		if e["t"] > LIFE:   # sink into the ground and go back to the pool
			if not rb.freeze:
				rb.freeze = true
				(rb.get_node("C") as CollisionShape3D).disabled = true
			rb.global_position.y -= delta * 0.9
			if e["t"] > LIFE + 1.4:
				rb.visible = false
				live.remove_at(i)
				pool.append(rb)
				continue
		i += 1
	if not dirty.is_empty():
		for c in dirty.keys():
			_rebuild(c)
		dirty.clear()

## Keep the mage out of standing buildings: back out through the nearest side.
func push_out(p: Vector3, pad := 0.6) -> Vector3:
	var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var c := cell + Vector2i(dx, dz)
			if not cells.has(c):
				continue
			for i in cells[c]["ids"]:
				var b: Dictionary = bld[i]
				if b["down"]:
					continue
				var xf: Transform3D = b["xf"]
				var q := xf.affine_inverse() * p
				var lo: Vector3 = b["lo"] - Vector3(pad, 0, pad)
				var hi: Vector3 = b["hi"] + Vector3(pad, pad, pad)
				if q.x <= lo.x or q.x >= hi.x or q.z <= lo.z or q.z >= hi.z or q.y >= hi.y:
					continue
				var outs := [q.x - lo.x, hi.x - q.x, q.z - lo.z, hi.z - q.z, hi.y - q.y]
				var m := 0
				for k in 5:
					if outs[k] < outs[m]:
						m = k
				match m:
					0: q.x = lo.x
					1: q.x = hi.x
					2: q.z = lo.z
					3: q.z = hi.z
					4: q.y = hi.y
				p = xf * q
	return p

## Somewhere to point at in a test: the middle of the nearest standing building to `at`, and its index.
func nearest(at: Vector3, min_floors_h := 0.0) -> int:
	var best := -1
	var bd := INF
	for i in bld.size():
		var b: Dictionary = bld[i]
		if b["down"] or (b["hi"] as Vector3).y < min_floors_h:
			continue
		var d := ((b["xf"] as Transform3D).origin - at).length()
		if d < bd:
			bd = d
			best = i
	return best

func center_of(i: int) -> Vector3:
	var b: Dictionary = bld[i]
	return (b["xf"] as Transform3D) * (((b["hi"] as Vector3) + (b["lo"] as Vector3)) * 0.5)

static var _soft: NoiseTexture2D

## Noise for walls and roofs, kept close to white (0.72-1.0) so it reads as weathering, not camouflage.
static func _soft_noise() -> NoiseTexture2D:
	if _soft == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.03
		n.fractal_octaves = 4
		var g := Gradient.new()
		g.set_color(0, Color(0.72, 0.71, 0.7))
		g.set_color(1, Color(1.0, 1.0, 1.0))
		_soft = NoiseTexture2D.new()
		_soft.width = 256
		_soft.height = 256
		_soft.seamless = true
		_soft.noise = n
		_soft.color_ramp = g
	return _soft

## Take building i out of the town mesh to be cut through: its own mesh (in the building's frame, walls and glass as
## two surfaces), its transform and box. It is no longer part of the town; the cut pieces carry on as bodies.
func take(i: int) -> Dictionary:
	var b: Dictionary = bld[i]
	if b["down"]:
		return {}
	b["down"] = true
	b["gone"] = true
	broken += 1
	(b["shape"] as CollisionShape3D).disabled = true
	dirty[b["cell"]] = true
	if smokes.has(i):
		(smokes[i] as Node).queue_free()
		smokes.erase(i)
	var st := SurfaceTool.new()
	var sg := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	sg.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ng := 0
	for p in b["parts"]:
		if p["k"] == GLASS:
			_shape(sg, p["t"], p["xf"], p["c"])
			ng += 1
		else:
			_shape(st, p["t"], p["xf"], p["c"])
	var m := ArrayMesh.new()
	st.commit(m)
	m.surface_set_material(0, opaque)
	if ng > 0:
		sg.commit(m)
		m.surface_set_material(1, glass)
	var col := Color(0, 0, 0)
	var wsum := 0.0
	for p in b["parts"]:   # its walls' colour, weighted by size (the cut pieces lose the per-part colours)
		if p["k"] == GLASS or p["k"] == DARK:
			continue
		var sz: Vector3 = (p["xf"] as Transform3D).basis.get_scale()
		var w := sz.x * sz.y + sz.y * sz.z
		col += (p["c"] as Color) * w
		wsum += w
	col = col / maxf(wsum, 0.001)
	return {"mesh": m, "xf": b["xf"], "lo": b["lo"], "hi": b["hi"], "color": col}

## The buildings standing whose box (world space) the caller may test: [index, box].
func standing_boxes(near: Vector3, reach: float) -> Array:
	var out := []
	for i in bld.size():
		var b: Dictionary = bld[i]
		if b["down"]:
			continue
		var xf: Transform3D = b["xf"]
		if xf.origin.distance_to(near) > reach + 20.0:
			continue
		out.append([i, xf * AABB(b["lo"], b["hi"] - b["lo"])])
	return out
