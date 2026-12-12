# PROTOTYPE - NOT FOR PRODUCTION
## The player in the world: their own two hands, seen as hands of light in front of the eye, following the webcam
## (every joint and bone of the 21-point hand), with robed sleeves up from the bottom of the view to the wrists and
## a gold cuff at each wrist. While a spell is being made the hands take its colour and a small magic circle turns
## in each palm.
extends Node3D

const Runes := preload("res://cleave/Runes.gd")
const BONES := [[0, 1], [1, 2], [2, 3], [3, 4], [0, 5], [5, 6], [6, 7], [7, 8], [5, 9], [9, 10], [10, 11], [11, 12],
	[9, 13], [13, 14], [14, 15], [15, 16], [13, 17], [17, 18], [18, 19], [19, 20], [0, 17]]
const TIPS := [4, 8, 12, 16, 20]
const DEPTH := 0.85          # m in front of the eye the hands are drawn at
const SPECTRAL := Color(0.55, 0.75, 1.0)

var cam: Camera3D
var hands: Array = []        # per hand: {joints, bones, cuff, rune, sleeve, mat, tip_mat}
var shown := true

func setup(c: Camera3D) -> void:
	cam = c
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 1
	for i in 2:
		var h := {}
		var m := _glow(SPECTRAL, 0.5, 1.4)
		var tip_m := _glow(Color(1.0, 1.0, 1.0), 0.9, 2.0)
		h["mat"] = m
		h["tip_mat"] = tip_m
		var joints: Array = []
		for j in 21:
			var mi := MeshInstance3D.new()
			mi.mesh = sphere
			mi.material_override = tip_m if j in TIPS else m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			joints.append(mi)
		var bones: Array = []
		for b in BONES:
			var mi := MeshInstance3D.new()
			mi.mesh = cyl
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			bones.append(mi)
		h["joints"] = joints
		h["bones"] = bones
		var cuff := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.75
		tm.outer_radius = 1.0
		cuff.mesh = tm
		var cm := StandardMaterial3D.new()
		cm.albedo_color = Color(0.95, 0.75, 0.35)
		cm.metallic = 0.9
		cm.roughness = 0.3
		cm.emission_enabled = true
		cm.emission = Color(1.0, 0.7, 0.3)
		cm.emission_energy_multiplier = 0.6
		cuff.material_override = cm
		cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cuff)
		h["cuff"] = cuff
		var sleeve := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.75
		sm.bottom_radius = 1.0
		sm.height = 1.0
		sm.radial_segments = 14
		sleeve.mesh = sm
		var robe := StandardMaterial3D.new()
		robe.albedo_color = Color(0.16, 0.09, 0.26)
		robe.roughness = 0.85
		robe.rim_enabled = true
		robe.rim = 0.6
		robe.rim_tint = 0.8
		sleeve.material_override = robe
		sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sleeve)
		h["sleeve"] = sleeve
		var rune := Runes.make(Color(1.0, 0.8, 0.4), 3.0)
		add_child(rune)
		h["rune"] = rune
		hands.append(h)
	_hide_all()

func _glow(c: Color, a: float, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(c.r * e, c.g * e, c.b * e, a)
	return m

func _hide_all() -> void:
	for h in hands:
		_show_hand(h, false)

func _show_hand(h: Dictionary, on: bool) -> void:
	for mi in h["joints"]:
		mi.visible = on
	for mi in h["bones"]:
		mi.visible = on
	h["cuff"].visible = on
	h["sleeve"].visible = on
	h["rune"].visible = on

## A cylinder (height 1 along Y) stretched from a to b with radius r (r_a at a when given, for a taper).
static func place(mi: Node3D, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.0001:
		mi.visible = false
		return
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	mi.global_transform = Transform3D(Basis(x * r, y * l, z * r), (a + b) * 0.5)

## cam_hands: [{points: PackedVector3Array (image 0..1, z relative depth)}]; body: {ok, pts}; to_screen maps an image
## point to the screen; tint/casting: the spell being made (if any). `rdt` turns the palm circles.
func update(cam_hands: Array, body: Dictionary, to_screen: Callable, tint: Color, casting: bool, rdt: float) -> void:
	if cam == null:
		return
	var body_ok: bool = shown and body.get("ok", false) and body.has("pts")
	var bp: PackedVector2Array = body["pts"] if body_ok else PackedVector2Array()
	for i in 2:
		var h: Dictionary = hands[i]
		if not shown or i >= cam_hands.size():
			_show_hand(h, false)
			continue
		_show_hand(h, true)
		var pts: PackedVector3Array = cam_hands[i]["points"]
		var w := []
		for j in 21:
			var s: Vector2 = to_screen.call(Vector2(pts[j].x, pts[j].y))
			w.append(cam.project_position(s, DEPTH - pts[j].z * 1.2))
		var size: float = (w[0] as Vector3).distance_to(w[9])
		var col := SPECTRAL.lerp(tint, 0.75) if casting else SPECTRAL
		var m: StandardMaterial3D = h["mat"]
		var e := 1.9 if casting else 1.3
		m.albedo_color = Color(col.r * e, col.g * e, col.b * e, 0.55 if casting else 0.42)
		for j in 21:
			var mi: MeshInstance3D = h["joints"][j]
			mi.global_position = w[j]
			mi.scale = Vector3.ONE * size * (0.075 if j in TIPS else 0.06)
		for k in BONES.size():
			place(h["bones"][k], w[BONES[k][0]], w[BONES[k][1]], size * 0.038)
		# the cuff at the wrist, turned along the forearm (wrist -> middle knuckle as its axis)
		var axis := ((w[9] as Vector3) - (w[0] as Vector3)).normalized()
		var cuff: MeshInstance3D = h["cuff"]
		var cx := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
		var cz := cx.cross(axis).normalized()
		var cr := size * 0.32
		cuff.global_transform = Transform3D(Basis(cx * cr, axis * cr * 0.5, cz * cr), (w[0] as Vector3) - axis * size * 0.12)
		# the sleeve: from the elbow (or straight below the wrist, off the bottom of the view) up to the wrist
		var wrist: Vector3 = (w[0] as Vector3) - axis * size * 0.15
		var elbow: Vector3
		var near := -1
		if body_ok:
			var wr2 := Vector2(pts[0].x, pts[0].y)
			near = 3 if wr2.distance_to(bp[3]) < wr2.distance_to(bp[6]) else 6
		if near > 0 and bp[near].distance_to(Vector2(pts[0].x, pts[0].y)) < 0.25:
			elbow = cam.project_position(to_screen.call(bp[near - 1]), DEPTH + 0.15)
		else:
			elbow = wrist - axis * size * 3.0 + cam.global_basis.y * -size * 1.5
		var sleeve: MeshInstance3D = h["sleeve"]
		place(sleeve, elbow, wrist, size * 0.42)
		# the palm circle while a spell is being made
		var rune: Node3D = h["rune"]
		rune.visible = casting
		if casting:
			var palm: Vector3 = ((w[0] as Vector3) + (w[5] as Vector3) + (w[17] as Vector3)) / 3.0
			var to_eye := (cam.global_position - palm).normalized()
			var rx := to_eye.cross(Vector3.UP if absf(to_eye.y) < 0.95 else Vector3.RIGHT).normalized()
			var rz := rx.cross(to_eye).normalized()
			rune.global_transform = Transform3D(Basis(rx, to_eye, rz) * Basis.from_scale(Vector3.ONE * size * 0.9), palm + to_eye * 0.02)
			(rune.get_node("Lines").material_override as ShaderMaterial).set_shader_parameter("tint", Color(tint.r, tint.g, tint.b, 1.0))
			Runes.spin(rune, rdt * 2.5)
