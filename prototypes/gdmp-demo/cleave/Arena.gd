# PROTOTYPE - NOT FOR PRODUCTION
## The ruined arena: a ring of broken columns and walls far round the edge (scenery, not breakable), braziers with
## flickering fire, a great dim magic circle inlaid in the floor, and a lot to break in the middle: two brick walls
## (every brick its own body), fluted pillars with their capitals, two statues, crystal clusters, stacks of crates,
## barrels and floating rune-stones. Things stacked on each other carry meta "stack" so the ones above fall when the
## one under them goes (see CleaveTest._loosen).
extends RefCounted

const Runes := preload("res://cleave/Runes.gd")

static var _detail: NoiseTexture2D

static func _noise() -> NoiseTexture2D:
	if _detail == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.02
		n.fractal_octaves = 4
		_detail = NoiseTexture2D.new()
		_detail.width = 256
		_detail.height = 256
		_detail.seamless = true
		_detail.noise = n
	return _detail

## A lit material with noise worked into its colour (triplanar, so any shape takes it). Must stay a
## StandardMaterial3D: the laser heats things by turning on its emission.
static func mat(c: Color, rough := 0.85, metal := 0.0, glow := Color.BLACK, glow_e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.albedo_texture = _noise()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	m.roughness = rough
	m.metallic = metal
	m.rim_enabled = true
	m.rim = 0.25
	if glow_e > 0.0:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = glow_e
	return m

## `add` is CleaveTest._add_target(mesh, material, position, rotation, floating) -> RigidBody3D.
static func build(root: Node3D, add: Callable) -> void:
	var stone := mat(Color(0.5, 0.48, 0.47))
	var dark_stone := mat(Color(0.32, 0.3, 0.33))
	var marble := mat(Color(0.82, 0.8, 0.78), 0.45)
	var brick := mat(Color(0.52, 0.3, 0.24), 0.95)
	var brick2 := mat(Color(0.44, 0.26, 0.21), 0.95)
	var wood := mat(Color(0.45, 0.3, 0.18), 0.9)
	var iron := mat(Color(0.25, 0.24, 0.26), 0.5, 0.7)
	var crystal_b := mat(Color(0.35, 0.5, 1.0), 0.15, 0.0, Color(0.3, 0.5, 1.0), 1.6)
	var crystal_p := mat(Color(0.7, 0.35, 1.0), 0.15, 0.0, Color(0.7, 0.3, 1.0), 1.6)
	var rune_stone := mat(Color(0.3, 0.28, 0.36), 0.6, 0.0, Color(0.6, 0.4, 1.0), 0.8)
	var stack := 0

	# --- two brick walls, every brick a body ---
	for wall in [[Vector3(-4.2, 0, -6.5), 0.25], [Vector3(4.3, 0, -7.5), -0.3]]:
		stack += 1
		var origin: Vector3 = wall[0]
		var yaw: float = wall[1]
		var along := Vector3(cos(yaw), 0, -sin(yaw))
		for row in 5:
			for col in 6:
				var bm := BoxMesh.new()
				bm.size = Vector3(0.58, 0.32, 0.36)
				var x := (col - 2.5 + (0.5 if row % 2 == 1 else 0.0)) * 0.6
				if row % 2 == 1 and col == 5:
					continue
				var at := origin + along * x + Vector3.UP * (0.16 + row * 0.33)
				var b: RigidBody3D = add.call(bm, brick if (row + col) % 3 else brick2, at, Vector3(0, yaw, 0), false)
				b.set_meta("stack", stack)

	# --- fluted pillars, a capital on each ---
	for i in 4:
		stack += 1
		var at := Vector3(-3.6 + i * 2.4, 0, -3.6 - (i % 2) * 1.2)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.3
		cm.bottom_radius = 0.36
		cm.height = 3.0
		cm.radial_segments = 10
		var p: RigidBody3D = add.call(cm, stone if i % 2 == 0 else dark_stone, at + Vector3.UP * 1.5, Vector3(0, i * 0.4, 0), false)
		p.set_meta("stack", stack)
		var cap := BoxMesh.new()
		cap.size = Vector3(0.9, 0.3, 0.9)
		var c: RigidBody3D = add.call(cap, stone, at + Vector3.UP * 3.15, Vector3(0, i * 0.4, 0), false)
		c.set_meta("stack", stack)

	# --- two statues: plinth, robed body, head ---
	for sx in [-1.6, 1.6]:
		stack += 1
		var at := Vector3(sx, 0, -9.5)
		var plinth := BoxMesh.new()
		plinth.size = Vector3(1.1, 0.7, 1.1)
		var b1: RigidBody3D = add.call(plinth, dark_stone, at + Vector3.UP * 0.35, Vector3.ZERO, false)
		var body := CylinderMesh.new()
		body.top_radius = 0.22
		body.bottom_radius = 0.42
		body.height = 1.6
		var b2: RigidBody3D = add.call(body, marble, at + Vector3.UP * 1.5, Vector3.ZERO, false)
		var head := SphereMesh.new()
		head.radius = 0.24
		head.height = 0.5
		var b3: RigidBody3D = add.call(head, marble, at + Vector3.UP * 2.55, Vector3.ZERO, false)
		var halo := TorusMesh.new()   # a stone halo behind the head
		halo.inner_radius = 0.3
		halo.outer_radius = 0.38
		var b4: RigidBody3D = add.call(halo, marble, at + Vector3(0, 2.6, -0.15), Vector3(PI * 0.5, 0, 0), false)
		for b in [b1, b2, b3, b4]:
			b.set_meta("stack", stack)

	# --- crystal clusters ---
	for k in (0 if true else 3):   # (no glowing crystals: the slash-only town keeps to stone and wood)
		var base := Vector3(-3.8 + k * 3.8, 0, -1.6 + (k % 2) * 0.5)
		for s in 4:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.02
			cm.bottom_radius = 0.16 + 0.05 * (s % 2)
			cm.height = 0.9 + 0.45 * ((s + k) % 3)
			cm.radial_segments = 6
			cm.rings = 1
			var tilt := Vector3(0.35 * sin(s * 1.9 + k), s * 1.3, 0.35 * cos(s * 1.7 + k))
			if s == 0:
				tilt = Vector3(0, 0, 0)
			var off := Vector3(0.22 * sin(s * 2.1), 0, 0.22 * cos(s * 2.1)) if s > 0 else Vector3.ZERO
			add.call(cm, crystal_b if k != 1 else crystal_p, base + off + Vector3.UP * cm.height * 0.45, tilt, false)
		var light := OmniLight3D.new()
		light.light_color = Color(0.4, 0.5, 1.0) if k != 1 else Color(0.7, 0.35, 1.0)
		light.light_energy = 1.2
		light.omni_range = 3.5
		light.position = base + Vector3.UP * 0.8
		root.add_child(light)

	# --- crates (stacked) and barrels ---
	for i in 3:
		stack += 1
		var at := Vector3(5.2 + (i % 2) * 0.2, 0, -2.0 - i * 1.3)
		for h in 2 - (i % 2):
			var bm := BoxMesh.new()
			bm.size = Vector3(0.75, 0.75, 0.75)
			var b: RigidBody3D = add.call(bm, wood, at + Vector3.UP * (0.375 + h * 0.76), Vector3(0, 0.3 * i + h * 0.5, 0), false)
			b.set_meta("stack", stack)
	for i in 4:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.3
		cm.bottom_radius = 0.3
		cm.height = 0.95
		add.call(cm, wood if i % 2 == 0 else iron, Vector3(-5.4 + (i % 2) * 0.7, 0.475, -2.4 - (i / 2) * 0.8), Vector3.ZERO, false)

	# --- floating rune-stones (easy to see time slow down) ---
	for i in (0 if true else 5):   # (the floating rune-stones are gone)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.45, 0.7, 0.3)
		add.call(bm, rune_stone, Vector3(-4.0 + i * 2.0, 2.4 + (i % 2) * 0.6, -1.0 - (i % 3) * 0.6), Vector3(0.2, i * 0.7, 0.1), true)

	_scenery(root)

## Not breakable, far out: broken columns and walls in a ring, braziers, the floor circle.
static func _scenery(root: Node3D) -> void:
	var stone := mat(Color(0.36, 0.34, 0.38))
	var center := Vector3(0, 0, -6)
	for i in 14:
		var a := PI * 0.95 + (i / 13.0) * PI * 1.1 - PI * 0.5
		var at := center + Vector3(cos(a) * 17.0, 0, sin(a) * 15.0)
		if at.z > 4.0:
			continue
		var h := 4.0 + 5.0 * absf(sin(i * 2.3))   # broken off at different heights
		var sb := StaticBody3D.new()
		root.add_child(sb)
		sb.position = at
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.75
		cm.bottom_radius = 0.9
		cm.height = h
		cm.radial_segments = 12
		mi.mesh = cm
		mi.material_override = stone
		mi.position.y = h * 0.5
		sb.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.9
		sh.height = h
		cs.shape = sh
		cs.position.y = h * 0.5
		sb.add_child(cs)
		if i % 3 == 0:   # a fallen drum beside it
			var drum := MeshInstance3D.new()
			var dm := CylinderMesh.new()
			dm.top_radius = 0.8
			dm.bottom_radius = 0.8
			dm.height = 1.4
			drum.mesh = dm
			drum.material_override = stone
			drum.position = Vector3(1.4, 0.8, 0.6)
			drum.rotation = Vector3(PI * 0.5, i * 0.7, 0)
			sb.add_child(drum)
		if i % 4 == 1:   # a stretch of ruined wall to the next one
			var wall := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(5.0, 2.5 + (i % 3), 0.8)
			wall.mesh = wm
			wall.material_override = stone
			wall.position = Vector3(0, wm.size.y * 0.5, 0)
			wall.rotation.y = -a + PI * 0.5
			wall.position += Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5)) * 2.8
			sb.add_child(wall)
	# braziers: stone bowl, fire, a light that flickers
	for at in [Vector3(-7.5, 0, -2.0), Vector3(7.5, 0, -2.5), Vector3(-6.0, 0, -12.0), Vector3(6.0, 0, -12.5)]:
		_brazier(root, at, stone)
	# the great circle in the floor, dim, turning slowly (spun by CleaveTest)
	var floor_rune := Runes.make(Color(0.5, 0.46, 0.6, 0.22), 0.3, 8)   # carved faintly into the stone, barely lit
	floor_rune.name = "FloorRune"
	root.add_child(floor_rune)
	floor_rune.position = Vector3(0, 0.02, -5.5)
	floor_rune.scale = Vector3.ONE * 7.5
	Runes.written(floor_rune)

static func _brazier(root: Node3D, at: Vector3, stone: Material) -> void:
	var sb := StaticBody3D.new()
	root.add_child(sb)
	sb.position = at
	var leg := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.18
	lm.bottom_radius = 0.3
	lm.height = 1.2
	leg.mesh = lm
	leg.material_override = stone
	leg.position.y = 0.6
	sb.add_child(leg)
	var bowl := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.55
	bm.bottom_radius = 0.25
	bm.height = 0.35
	bowl.mesh = bm
	bowl.material_override = stone
	bowl.position.y = 1.35
	sb.add_child(bowl)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.5
	sh.height = 1.5
	cs.shape = sh
	cs.position.y = 0.75
	sb.add_child(cs)
	var fire := GPUParticles3D.new()
	fire.amount = 60
	fire.lifetime = 0.8
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, 1.0, 0)
	pm.scale_min = 1.0
	pm.scale_max = 2.2
	var curve := CurveTexture.new()
	var cv := Curve.new()
	cv.add_point(Vector2(0, 1))
	cv.add_point(Vector2(1, 0))
	curve.curve = cv
	pm.scale_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.4))
	grad.set_color(1, Color(0.6, 0.08, 0.0, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	fire.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.28)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = _soft_dot()
	qm.albedo_color = Color(2.5, 2.0, 1.6)
	q.material = qm
	fire.draw_pass_1 = q
	fire.position.y = 1.55
	sb.add_child(fire)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 2.2
	light.omni_range = 7.0
	light.shadow_enabled = false
	light.position.y = 2.0
	sb.add_child(light)
	var tw := root.create_tween().set_loops()
	tw.tween_property(light, "light_energy", 1.6, 0.13)
	tw.tween_property(light, "light_energy", 2.6, 0.09)
	tw.tween_property(light, "light_energy", 2.0, 0.17)

static var _dot: GradientTexture2D

## A soft round dot (bright centre fading out), for fire and smoke particles.
static func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot
