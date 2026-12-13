# PROTOTYPE - NOT FOR PRODUCTION
## The player's mage, seen from behind over the shoulder: a hooded robe with a mantle, a cape with a sigil on its
## back, bell sleeves, and two hands of light. Each hand goes where the player's hand is on the screen (as far as
## an arm reaches) with every finger from the webcam's 21 hand joints; without the webcam the hands take a calm
## open or a clenched pose. The body leans and sways as it walks. Built from plain shapes so it needs no assets.
## Left/right are the player's own, as in a mirror: the hand on the left of the screen is the mage's left hand.
extends Node3D

const Runes := preload("res://cleave/Runes.gd")
const BONES := [[0, 1], [1, 2], [2, 3], [3, 4], [0, 5], [5, 6], [6, 7], [7, 8], [5, 9], [9, 10], [10, 11], [11, 12],
	[9, 13], [13, 14], [14, 15], [15, 16], [13, 17], [17, 18], [18, 19], [19, 20], [0, 17]]
const TIPS := [4, 8, 12, 16, 20]
const SHOULDER := Vector3(0.25, 1.47, 0.0)   # right shoulder, local (the left is mirrored)
const UPPER := 0.34
const FORE := 0.33
const HAND_K := 1.35                          # hand size against a real hand (a little heroic)
const SPECTRAL := Color(0.6, 0.8, 1.0)
const ROBE := Color(0.24, 0.15, 0.42)
const TRIM := Color(0.95, 0.76, 0.38)

## An open right hand and a fist, palm away from the eye (the webcam's hand-world axes: x right, y down, metres).
const OPEN_R := [Vector3(0, 0, 0), Vector3(-0.03, -0.02, -0.01), Vector3(-0.05, -0.04, -0.015), Vector3(-0.065, -0.06, -0.02),
	Vector3(-0.075, -0.078, -0.022), Vector3(-0.025, -0.085, 0), Vector3(-0.028, -0.122, -0.004), Vector3(-0.03, -0.146, -0.006),
	Vector3(-0.031, -0.166, -0.008), Vector3(-0.003, -0.09, 0), Vector3(-0.003, -0.133, -0.004), Vector3(-0.003, -0.16, -0.006),
	Vector3(-0.003, -0.182, -0.008), Vector3(0.018, -0.085, 0), Vector3(0.02, -0.124, -0.004), Vector3(0.021, -0.148, -0.006),
	Vector3(0.022, -0.168, -0.008), Vector3(0.036, -0.074, 0), Vector3(0.041, -0.103, -0.004), Vector3(0.044, -0.121, -0.006),
	Vector3(0.046, -0.137, -0.008)]
const FIST_R := [Vector3(0, 0, 0), Vector3(-0.03, -0.02, -0.01), Vector3(-0.038, -0.045, -0.025), Vector3(-0.028, -0.06, -0.04),
	Vector3(-0.012, -0.066, -0.045), Vector3(-0.025, -0.085, 0), Vector3(-0.026, -0.105, -0.025), Vector3(-0.026, -0.092, -0.045),
	Vector3(-0.026, -0.075, -0.04), Vector3(-0.003, -0.09, 0), Vector3(-0.003, -0.11, -0.026), Vector3(-0.003, -0.096, -0.048),
	Vector3(-0.003, -0.078, -0.042), Vector3(0.018, -0.085, 0), Vector3(0.019, -0.104, -0.025), Vector3(0.019, -0.091, -0.045),
	Vector3(0.019, -0.075, -0.04), Vector3(0.036, -0.074, 0), Vector3(0.038, -0.09, -0.022), Vector3(0.038, -0.08, -0.038),
	Vector3(0.037, -0.067, -0.034)]

var cam: Camera3D
var shown := true
var lean := Vector2.ZERO      # eased: x to the side, y forward (-1..1)
var _walk := 0.0
var _body: Node3D              # everything that leans (all but the arms and hands)
var _hood: Node3D
var _cape: MeshInstance3D
var _sigil: Node3D
var _robe: MeshInstance3D
var hands: Array = []          # per side (0 left, 1 right): {joints, bones, mat, tip_mat, upper, fore, cuff, rune, wrist}
# the spellbook, floating open by the left hand: the spell on its open page is the one loaded
var _book: Node3D
var _book_rune: Node3D
var _book_label: Label3D
var _book_move: Label3D
var _book_light: OmniLight3D
var _flip_page: Node3D
var _flip_mat: StandardMaterial3D
var _flip_t := 9.0
var _flip_dir := 1.0
var _book_t := 0.0
var _jets: Array = []           # flames: [left palm, right palm, left foot, right foot]
var _jet_light: OmniLight3D

func setup(c: Camera3D) -> void:
	cam = c
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = ROBE
	cloth.roughness = 0.85
	cloth.rim_enabled = true
	cloth.rim = 1.0
	cloth.rim_tint = 0.35
	var dark := StandardMaterial3D.new()
	dark.albedo_color = ROBE.darkened(0.3)
	dark.roughness = 0.9
	dark.rim_enabled = true
	dark.rim = 0.5
	var gold := StandardMaterial3D.new()
	gold.albedo_color = TRIM
	gold.metallic = 0.9
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = TRIM
	gold.emission_energy_multiplier = 0.35
	_body = Node3D.new()
	add_child(_body)
	_robe = _cyl(0.2, 0.44, 1.3, 20, cloth, Vector3(0, 0.65, 0))
	_cyl(0.41, 0.44, 0.06, 20, gold, Vector3(0, 0.04, 0))             # the hem
	_cyl(0.215, 0.235, 0.07, 16, gold, Vector3(0, 1.0, 0))            # the belt
	var chest := _mesh(_capsule(0.21, 0.62), cloth, Vector3(0, 1.28, 0))
	chest.scale = Vector3(1.15, 1.0, 0.8)
	var mantle := _mesh(_sphere(0.27), dark, Vector3(0, 1.47, 0.01))
	mantle.scale = Vector3(1.35, 0.5, 1.0)
	_cyl(0.3, 0.34, 0.035, 20, gold, Vector3(0, 1.43, 0.01)).scale = Vector3(1.0, 1.0, 0.78)   # mantle edge
	_cape = MeshInstance3D.new()   # the cape: a half-cone of cloth falling from the shoulders, wider at the hem
	var cb := CylinderMesh.new()
	cb.top_radius = 0.27
	cb.bottom_radius = 0.5
	cb.height = 1.38
	cb.radial_segments = 18
	_cape.mesh = cb
	_cape.material_override = dark
	_cape.scale = Vector3(1.0, 1.0, 0.42)
	_cape.position = Vector3(0, 0.78, 0.1)
	var hem := MeshInstance3D.new()   # its gold hem
	var hm := TorusMesh.new()
	hm.inner_radius = 0.48
	hm.outer_radius = 0.51
	hem.mesh = hm
	hem.material_override = gold
	hem.position = Vector3(0, -0.68, 0)
	_cape.add_child(hem)
	var fill := OmniLight3D.new()   # a soft light from behind the eye, so the mage reads against the dark
	fill.light_color = Color(0.7, 0.65, 1.0)
	fill.light_energy = 1.2
	fill.omni_range = 4.5
	fill.position = Vector3(-0.8, 2.3, 1.8)
	add_child(fill)
	_cape.rotation.x = -0.08
	_body.add_child(_cape)
	_sigil = Runes.make(TRIM * 0.7, 0.22, 6)   # the mark on the back of the cape: thread, not light
	_sigil.position = Vector3(0, 0.98, 0.32)
	_sigil.rotation.x = PI * 0.5
	_sigil.scale = Vector3.ONE * 0.2
	_body.add_child(_sigil)
	_sigil.visible = false   # (a plain cape)
	_hood = Node3D.new()
	_hood.position = Vector3(0, 1.72, 0.0)
	_body.add_child(_hood)
	var hd := MeshInstance3D.new()
	hd.mesh = _sphere(0.16)
	hd.material_override = cloth
	hd.scale = Vector3(1.0, 1.12, 1.12)
	_hood.add_child(hd)
	var tip := MeshInstance3D.new()   # the hood's point, falling back
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0
	tm.bottom_radius = 0.12
	tm.height = 0.3
	tip.mesh = tm
	tip.material_override = cloth
	tip.position = Vector3(0, 0.12, 0.09)
	tip.rotation.x = 0.75
	_hood.add_child(tip)
	var band := MeshInstance3D.new()   # gold band round the hood's opening
	var bt := TorusMesh.new()
	bt.inner_radius = 0.135
	bt.outer_radius = 0.16
	band.mesh = bt
	band.material_override = gold
	band.position = Vector3(0, 0.0, -0.1)
	band.rotation.x = PI * 0.5
	_hood.add_child(band)
	_build_book(gold)
	_build_jets()
	# arms and hands
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 1
	var sph := _sphere(1.0)
	var bell := CylinderMesh.new()   # the forearm sleeve, wide at the wrist
	bell.top_radius = 1.0
	bell.bottom_radius = 0.6
	bell.height = 1.0
	bell.radial_segments = 14
	for i in 2:
		var h := {}
		var m := _glow(SPECTRAL, 0.55, 1.5)
		var tip_m := _glow(Color(1.0, 1.0, 1.0), 0.9, 2.2)
		h["mat"] = m
		h["tip_mat"] = tip_m
		var joints: Array = []
		for j in 21:
			joints.append(_top(sph, tip_m if j in TIPS else m))
		var bones: Array = []
		for b in BONES:
			bones.append(_top(cyl, m))
		h["joints"] = joints
		h["bones"] = bones
		h["upper"] = _top(cyl, cloth)
		h["fore"] = _top(bell, cloth)
		h["elbow"] = _top(sph, cloth)
		var cuff_m := TorusMesh.new()
		cuff_m.inner_radius = 0.8
		cuff_m.outer_radius = 1.0
		h["cuff"] = _top(cuff_m, gold)
		var rune := Runes.make(TRIM, 0.7)   # thin, weak: a faint ring at the hand
		rune.top_level = true
		add_child(rune)
		h["rune"] = rune
		h["wrist"] = Vector3.ZERO
		hands.append(h)

func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 14
	s.rings = 7
	return s

func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c

func _mesh(m: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	_body.add_child(mi)
	return mi

func _cyl(top: float, bottom: float, h: float, seg: int, mat: Material, at: Vector3) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _mesh(c, mat, at)

func _top(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _glow(c: Color, a: float, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(c.r * e, c.g * e, c.b * e, a)
	return m

## The book: a leather cover, two cream pages bowed open, the loaded spell's circle on the left page and its name and
## move on the right; a page that swings over when it is turned.
func _build_book(gold: Material) -> void:
	_book = Node3D.new()
	_book.top_level = true
	add_child(_book)
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.17, 0.09, 0.06)   # old brown leather, worn
	leather.roughness = 0.82
	leather.albedo_texture = _grain()
	leather.uv1_triplanar = true
	leather.uv1_scale = Vector3.ONE * 6.0
	leather.rim_enabled = false
	leather.rim = 1.0
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.78, 0.71, 0.56)   # aged paper, matte, not a white card
	paper.albedo_texture = _grain()
	paper.uv1_triplanar = true
	paper.uv1_scale = Vector3.ONE * 4.0
	paper.roughness = 0.95
	paper.emission_enabled = true   # lit a little from within by the spell
	paper.emission = Color(1.0, 0.85, 0.55)
	paper.emission_energy_multiplier = 0.04
	var cover := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.6, 0.02, 0.42)
	cover.mesh = cb
	cover.material_override = leather
	_book.add_child(cover)
	var rim := MeshInstance3D.new()   # gold edging round the cover
	var rb := BoxMesh.new()
	rb.size = Vector3(0.62, 0.012, 0.44)
	rim.mesh = rb
	rim.material_override = gold
	rim.position.y = -0.008
	_book.add_child(rim)
	for s in [-1.0, 1.0]:
		var pg := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.27, 0.03, 0.38)
		pg.mesh = pb
		pg.material_override = paper
		pg.position = Vector3(s * 0.145, 0.03, 0)
		pg.rotation.z = -s * 0.16
		_book.add_child(pg)
	_book_rune = Runes.make(Color(1, 0.8, 0.4), 3.2)
	_book_rune.position = Vector3(-0.145, 0.055, 0)
	_book_rune.rotation.z = 0.16
	_book_rune.scale = Vector3.ONE * 0.11
	_book.add_child(_book_rune)
	_book_label = _page_text(120, Vector3(0.145, 0.052, 0.0))
	_book_move = _page_text(24, Vector3(0.145, 0.052, 0.08))
	_flip_page = Node3D.new()   # pivots at the spine
	_flip_page.position.y = 0.04
	_book.add_child(_flip_page)
	var fp := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(0.27, 0.006, 0.38)
	fp.mesh = fb
	_flip_mat = paper.duplicate()
	_flip_mat.emission = Color(1.0, 0.9, 0.6)
	fp.material_override = _flip_mat
	fp.position.x = 0.14
	_flip_page.add_child(fp)
	_flip_page.visible = false
	_book_light = OmniLight3D.new()
	_book_light.light_energy = 0.35
	_book_light.omni_range = 2.4
	_book_light.position = Vector3(0, 0.3, 0)
	_book.add_child(_book_light)

func _page_text(size: int, at: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = 0.0011
	l.outline_size = 0
	l.modulate = Color(0.16, 0.1, 0.07, 0.85)   # ink
	l.position = at
	l.rotation = Vector3(-PI * 0.5, 0, 0.16)
	l.double_sided = false
	_book.add_child(l)
	return l

## Four jets of flame (palms and feet) for flight: soft additive dots streaming away, hot white to orange to red.
func _build_jets() -> void:
	var dot := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = gr
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 64
	dot.height = 64
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = dot
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	q.material = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(2.2, 2.0, 1.6, 1.0))
	ramp.add_point(0.25, Color(2.0, 1.0, 0.3, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.8, 0.15, 0.05, 0.0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	for i in 4:
		var p := GPUParticles3D.new()
		p.amount = 48
		p.lifetime = 0.28
		p.local_coords = false
		p.emitting = false
		p.top_level = true
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, -1, 0)
		pm.spread = 12.0
		pm.initial_velocity_min = 4.0
		pm.initial_velocity_max = 7.0
		pm.gravity = Vector3.ZERO
		pm.scale_min = 0.6
		pm.scale_max = 1.3
		pm.color_ramp = rt
		p.process_material = pm
		p.draw_pass_1 = q
		add_child(p)
		_jets.append(p)
	_jet_light = OmniLight3D.new()
	_jet_light.light_color = Color(1.0, 0.6, 0.25)
	_jet_light.light_energy = 0.0
	_jet_light.omni_range = 3.5
	_jet_light.position = Vector3(0, 0.4, 0)
	add_child(_jet_light)

## Flight flames this frame: hands[i] 0..1 per palm; feet while in the air; speed 0..1 tips the body.
func set_thrust(hands_k: Array, feet: bool, speed: float) -> void:
	for i in 4:
		var p: GPUParticles3D = _jets[i]
		var on: bool = (hands_k[i] > 0.0) if i < 2 else feet
		p.emitting = on and shown
		var at: Vector3
		if i < 2:
			at = hand_pos(i)
		else:
			at = global_transform * Vector3(-0.12 if i == 2 else 0.12, -0.02, 0.0)
		p.global_position = at
	_jet_light.light_energy = lerpf(_jet_light.light_energy, (2.5 if feet else 0.0) + (1.5 if hands_k[0] + hands_k[1] > 0.0 else 0.0), 0.2)

## Show a spell on the open pages (dir: 1 the page turns to the left, -1 back; 0 no turn).
func set_page(icon: String, title: String, move: String, c: Color, dir: float) -> void:
	_book_label.text = icon   # a picture, not words
	_book_move.text = ""
	(_book_rune.get_node("Lines").material_override as ShaderMaterial).set_shader_parameter("tint", Color(c.r, c.g, c.b, 1.0))
	Runes.written(_book_rune)
	_book_rune.visible = false   # (no glowing circle on the page: ink only)
	_book_light.light_color = Color(1.0, 0.85, 0.65)
	pass
	if dir != 0.0:
		_flip_t = 0.0
		_flip_dir = dir

var _sigil_mi: MeshInstance3D

## The sigil to draw, inked large on the left page (in place of the old circle). pts: the sigil in a unit box, y down.
func set_sigil(pts: PackedVector2Array) -> void:
	if _sigil_mi == null:
		_sigil_mi = MeshInstance3D.new()
		_sigil_mi.mesh = ImmediateMesh.new()
		var ink := StandardMaterial3D.new()
		ink.albedo_color = Color(0.16, 0.06, 0.05)
		ink.roughness = 0.55
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		_sigil_mi.material_override = ink
		_sigil_mi.position = Vector3(-0.145, 0.0465, 0)
		_sigil_mi.rotation.z = 0.16
		_sigil_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_book.add_child(_sigil_mi)
		_book_rune.visible = false
	var im := _sigil_mi.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.0045
	var dense := PackedVector2Array()
	for i in pts.size():   # more points along straight runs, so the ink has round joins
		if i > 0:
			for s in range(1, 6):
				dense.append(pts[i - 1].lerp(pts[i], s / 5.0))
		else:
			dense.append(pts[i])
	for i in range(1, dense.size()):
		var a := Vector3((dense[i - 1].x - 0.5) * 0.21, 0.0, (dense[i - 1].y - 0.5) * 0.21)
		var b := Vector3((dense[i].x - 0.5) * 0.21, 0.0, (dense[i].y - 0.5) * 0.21)
		var d := b - a
		if d.length() < 1e-5:
			continue
		var side := Vector3(-d.z, 0, d.x).normalized() * w
		var ext := d.normalized() * w * 0.5
		for q in [a - ext - side, a - ext + side, b + ext + side, a - ext - side, b + ext + side, b + ext - side]:
			im.surface_set_normal(Vector3.UP)
			im.surface_add_vertex(q)
	im.surface_end()

## A cylinder (height 1 along Y) stretched from a to b with radius r.
static func place(mi: Node3D, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.0001:
		return
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	mi.global_transform = Transform3D(Basis(x * r, y * l, z * r), (a + b) * 0.5)

func shoulder(i: int) -> Vector3:
	return global_transform * Vector3(SHOULDER.x * (1.0 if i == 1 else -1.0), SHOULDER.y, SHOULDER.z)

## World position of a hand's palm (0 left, 1 right).
func hand_pos(i: int) -> Vector3:
	return hands[i]["palm"] if hands[i].has("palm") else shoulder(i)

## The hand nearest a point on the screen.
func nearest_hand(screen: Vector2) -> int:
	var d0 := cam.unproject_position(hand_pos(0)).distance_to(screen)
	var d1 := cam.unproject_position(hand_pos(1)).distance_to(screen)
	return 0 if d0 <= d1 else 1

## How far in front of the eye the mage's chest is (to put a hand's screen point at the mage's depth).
func depth() -> float:
	var chest := global_transform * Vector3(0, 1.3, 0)
	return (chest - cam.global_position).dot(-cam.global_basis.z)

## Each frame. targets[i]: where hand i should reach (world point, or null to rest); pts[i]: its 21 hand-world joints
## from the webcam (empty: a made pose, fist when fists[i]); move: how the body is walking (-1..1, x side, y forward).
func update(rdt: float, targets: Array, pts: Array, fists: Array, tint: Color, casting: bool, move: Vector2) -> void:
	if cam == null:
		return
	visible = shown
	lean = lean.lerp(move, clampf(rdt * 6.0, 0.0, 1.0))
	var speed := move.length()
	_walk += rdt * (2.0 + 7.0 * speed)
	_body.rotation = Vector3(-lean.y * 0.14, 0.0, -lean.x * 0.12)
	_body.position.y = absf(sin(_walk)) * 0.04 * speed
	_robe.rotation.z = sin(_walk) * 0.05 * speed
	# the cape streams back with speed and flutters
	_cape.rotation.x = -0.08 - 0.55 * maxf(lean.y, 0.0) - 0.1 * speed + sin(_walk * (0.5 + 2.5 * speed)) * (0.03 + 0.08 * speed)
	_cape.rotation.z = sin(_walk * 1.7) * 0.06 * speed
	Runes.spin(_sigil, rdt * 0.4)
	var bx := cam.global_basis.x
	var by := cam.global_basis.y
	var bz := cam.global_basis.z
	for i in 2:
		var h: Dictionary = hands[i]
		var side := 1.0 if i == 1 else -1.0
		var s := shoulder(i)
		var rest := global_transform * Vector3(side * 0.3, 0.92, -0.12)
		var want: Vector3 = targets[i] if i < targets.size() and targets[i] != null else rest
		var reach := UPPER + FORE - 0.02
		if want.distance_to(s) > reach:
			want = s + (want - s).normalized() * reach
		var w: Vector3 = h["wrist"] if h["wrist"] != Vector3.ZERO else want
		w = w.lerp(want, clampf(rdt * 16.0, 0.0, 1.0))
		h["wrist"] = w
		# the elbow: two-bone reach, bent down and out
		var d := w - s
		var dl := maxf(d.length(), 0.05)
		var dir := d / dl
		var cos_a := clampf((UPPER * UPPER + dl * dl - FORE * FORE) / (2.0 * UPPER * dl), -1.0, 1.0)
		var pole := global_transform.basis * Vector3(side * 0.7, -1.0, 0.25)
		pole = (pole - dir * pole.dot(dir)).normalized()
		var elbow := s + dir * UPPER * cos_a + pole * UPPER * sqrt(1.0 - cos_a * cos_a)
		place(h["upper"], s, elbow, 0.075)
		place(h["fore"], elbow, w, 0.095)
		(h["elbow"] as Node3D).global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.08), elbow)
		# the fingers: the webcam's joints in metres, or a made pose
		var src: Array = []
		var p: PackedVector3Array = pts[i] if i < pts.size() else PackedVector3Array()
		if p.size() == 21:
			for j in 21:
				src.append(p[j] - p[0])
		else:
			var tpl: Array = FIST_R if (i < fists.size() and fists[i]) else OPEN_R
			for j in 21:
				var v: Vector3 = tpl[j]
				src.append(Vector3(v.x * side, v.y, v.z))   # the left hand is the right one mirrored
		var jw := []
		for j in 21:
			var o: Vector3 = src[j] * HAND_K
			jw.append(w + bx * o.x - by * o.y + bz * o.z)
		var size: float = (jw[0] as Vector3).distance_to(jw[9])
		var col := SPECTRAL.lerp(tint, 0.75) if casting else SPECTRAL
		var e := 2.0 if casting else 1.4
		(h["mat"] as StandardMaterial3D).albedo_color = Color(col.r * e, col.g * e, col.b * e, 0.6 if casting else 0.48)
		for j in 21:
			(h["joints"][j] as Node3D).global_transform = Transform3D(Basis.from_scale(Vector3.ONE * size * (0.085 if j in TIPS else 0.07)), jw[j])
		for k in BONES.size():
			place(h["bones"][k], jw[BONES[k][0]], jw[BONES[k][1]], size * 0.045)
		var axis := ((jw[9] as Vector3) - (jw[0] as Vector3)).normalized()
		var cx := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
		var cz := cx.cross(axis).normalized()
		var cr := size * 0.42
		(h["cuff"] as Node3D).global_transform = Transform3D(Basis(cx * cr, axis * cr * 0.6, cz * cr), w - axis * size * 0.1)
		var palm: Vector3 = ((jw[0] as Vector3) + (jw[5] as Vector3) + (jw[17] as Vector3)) / 3.0
		h["palm"] = palm
		var rune: Node3D = h["rune"]
		rune.visible = false   # (no glowing ring at the hands: it read as cheap; the hands themselves say enough)
		if rune.visible:
			var to_eye := (cam.global_position - palm).normalized()
			var rx := to_eye.cross(Vector3.UP if absf(to_eye.y) < 0.95 else Vector3.RIGHT).normalized()
			var rz := rx.cross(to_eye).normalized()
			rune.global_transform = Transform3D(Basis(rx, to_eye, rz) * Basis.from_scale(Vector3.ONE * size * 1.5), palm - to_eye * 0.06)
			(rune.get_node("Lines").material_override as ShaderMaterial).set_shader_parameter("tint", Color(tint.r, tint.g, tint.b, 1.0))
			Runes.spin(rune, rdt * 2.5)
	# the book floats open by the left side, tipped toward the eye, bobbing; a turned page swings over the spine
	_book.visible = shown
	_book_t += rdt
	var bp := global_transform * Vector3(-1.25, 1.25 + sin(_book_t * 1.6) * 0.03, -0.1)
	var up := ((cam.global_position - bp).normalized() * 0.95 + Vector3.UP * 0.22).normalized()
	var bxv := cam.global_basis.x
	var bzv := bxv.cross(up).normalized()
	bxv = up.cross(bzv).normalized()
	_book.global_transform = Transform3D(Basis(bxv, up, bzv) * Basis.from_scale(Vector3.ONE * 1.35), bp)
	Runes.spin(_book_rune, rdt * 0.8)
	_flip_t += rdt
	_flip_page.visible = _flip_t < 0.4
	if _flip_page.visible:
		var k := clampf(_flip_t / 0.4, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		_flip_page.rotation.z = (k * PI) if _flip_dir > 0.0 else (PI - k * PI)
	_book_light.light_energy = 1.2 + (7.0 * (1.0 - _flip_t / 0.6) if _flip_t < 0.6 else 0.0)
	_flip_mat.emission_energy_multiplier = 0.35 + (4.0 * (1.0 - _flip_t / 0.5) if _flip_t < 0.5 else 0.0)
	# the hood turns a little toward the hands
	var mid := ((hands[0]["wrist"] as Vector3) + (hands[1]["wrist"] as Vector3)) * 0.5
	var local_mid := global_transform.affine_inverse() * mid
	_hood.rotation.y = clampf(-local_mid.x * 0.6, -0.4, 0.4)
	_hood.rotation.x = clampf((local_mid.y - 1.2) * 0.4, -0.3, 0.3)

## A soft grain for leather and paper (the same kind the town uses).
static var _grain_tex: NoiseTexture2D
static func _grain() -> NoiseTexture2D:
	if _grain_tex == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.05
		n.fractal_octaves = 4
		_grain_tex = NoiseTexture2D.new()
		_grain_tex.noise = n
		_grain_tex.width = 256
		_grain_tex.height = 256
		_grain_tex.seamless = true
		var g := Gradient.new()
		g.set_color(0, Color(0.82, 0.82, 0.82))
		g.set_color(1, Color(1, 1, 1))
		_grain_tex.color_ramp = g
	return _grain_tex
