extends Node3D
## Webcam magic prototype: move with your body, cast with your hands, hit the boss.
##   Fist -> open palm : Fireball (charge longer = bigger)
##   Point up          : Lightning
##   Both palms open   : Shield (blocks the boss orb)
##   Lean left/right   : strafe, step toward/away from camera : forward/back
## All input comes through MotionInput, so the camera source can be swapped (keyboard, GDMP, web JS).

const ARENA_X := 6.0
const ARENA_Z_MIN := -1.0
const ARENA_Z_MAX := 8.0
const MOVE_SPEED := 8.0
const BOSS_POS := Vector3(0, 0, -8)
const BOSS_MAX_HP := 300.0
const PLAYER_MAX_HP := 100.0
const FIRE_DAMAGE := Vector2(10, 40)   # min / max by charge
const LIGHTNING_DAMAGE := 25.0
const LIGHTNING_COOLDOWN := 1.5
const BOSS_ATTACK_EVERY := 3.5
const BOSS_ORB_DAMAGE := 12.0

var input: MotionInput
var cam: Camera3D
var player := Node3D.new()
var avatar: MageAvatar
var boss: Node3D
var boss_anim: AnimationPlayer
var boss_hp := BOSS_MAX_HP
var player_hp := PLAYER_MAX_HP
var trauma := 0.0
var lightning_cd := 0.0
var boss_timer := 2.0
var shield: MeshInstance3D
var shield_on := false
var shield_hold := 0.0
var charges := {}  # side -> {t, level, orb, was_fist}
var point_hold := 0.0
var hud_label: Label
var spell_label: Label
var move_vel := Vector2.ZERO
var boss_bar: ProgressBar
var player_bar: ProgressBar
var preview_rect: TextureRect
var vignette: ColorRect
var glow_tex: GradientTexture2D

func _ready() -> void:
	_build_world()
	_build_player()
	_build_boss()
	_build_hud()
	_build_input()

# ================= setup =================
func _build_input() -> void:
	input = MotionInput.new()
	add_child(input)
	var autoplay := "--autoplay" in OS.get_cmdline_user_args()
	var use_cam := ClassDB.class_exists("MediaPipeGestureRecognizer") and not autoplay and not "--keyboard" in OS.get_cmdline_user_args()
	var src: Node
	if use_cam:
		src = load("res://magic/input/GdmpSource.gd").new()
	else:
		src = KeyboardSource.new()
		src.autoplay = autoplay
	src.input = input
	add_child(src)
	avatar.input = input

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.25, 0.4)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.08, 0.07, 0.12)
	env.fog_density = 0.035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.6, 0.9)
	moon.light_energy = 0.35
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-50, 30, 0)
	add_child(moon)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.09, 0.085, 0.1)
	gm.roughness = 0.85
	ground.material_override = gm
	add_child(ground)
	# Ring of broken pillars with dim violet braziers.
	for i in 10:
		var a := TAU * i / 10.0
		var pos := Vector3(cos(a) * 11.0, 0, sin(a) * 11.0 - 2.0)
		var pillar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.6
		cm.height = 3.0 + fmod(i * 1.7, 3.0)
		pillar.mesh = cm
		pillar.material_override = gm
		pillar.position = pos + Vector3(0, cm.height * 0.5, 0)
		add_child(pillar)
		var l := OmniLight3D.new()
		l.light_color = Color(0.6, 0.35, 1.0)
		l.light_energy = 1.2
		l.omni_range = 5.0
		l.position = pos + Vector3(0, cm.height + 0.4, 0)
		add_child(l)
		l.add_child(_glow_sprite(Color(0.7, 0.45, 1.0), 0.6))
	glow_tex = _make_glow_texture()

func _build_player() -> void:
	player.position = Vector3(0, 0, 5)
	add_child(player)
	avatar = MageAvatar.new()
	player.add_child(avatar)
	cam = Camera3D.new()   # third-person, over the shoulder
	cam.fov = 65
	add_child(cam)
	var fill := OmniLight3D.new()   # soft light so the mage reads against the dark arena
	fill.light_color = Color(0.6, 0.6, 0.9)
	fill.light_energy = 0.9
	fill.omni_range = 6.0
	cam.add_child(fill)
	shield = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.3
	sm.height = 2.6
	shield.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://magic/shield.gdshader")
	shield.material_override = mat
	shield.position = Vector3(0, 1.35, -0.7)
	shield.scale = Vector3(1.0, 1.0, 0.3)
	shield.visible = false
	player.add_child(shield)

func _build_boss() -> void:
	boss = (load("res://magic/assets/3DGodotRobot.glb") as PackedScene).instantiate()
	boss.scale = Vector3.ONE * 3.0
	boss.position = BOSS_POS
	add_child(boss)
	boss_anim = boss.find_child("AnimationPlayer", true, false)
	_boss_play("Idle")
	var eye := OmniLight3D.new()
	eye.light_color = Color(1.0, 0.15, 0.1)
	eye.light_energy = 3.0
	eye.omni_range = 6.0
	eye.position = BOSS_POS + Vector3(0, 4.5, 1.5)
	add_child(eye)

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)
	vignette = ColorRect.new()
	vignette.color = Color(0.8, 0, 0, 0)
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(vignette)
	boss_bar = _bar(hud, Color(0.85, 0.15, 0.15), Vector2(0.25, 0.03), 0.5)
	player_bar = _bar(hud, Color(0.3, 0.7, 1.0), Vector2(0.03, 0.92), 0.25)
	hud_label = Label.new()
	hud_label.position = Vector2(20, 60)
	hud_label.add_theme_font_size_override("font_size", 16)
	hud.add_child(hud_label)
	spell_label = Label.new()
	spell_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	spell_label.offset_left = -400
	spell_label.offset_right = 400
	spell_label.offset_top = 110
	spell_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spell_label.add_theme_font_size_override("font_size", 72)
	spell_label.add_theme_constant_override("outline_size", 14)
	spell_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	spell_label.modulate.a = 0.0
	hud.add_child(spell_label)
	preview_rect = TextureRect.new()
	preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	# Webcam view in the top-right corner.
	var frame := Panel.new()
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color(0, 0, 0, 0.7)
	fs.border_color = Color(0.5, 0.4, 0.8)
	fs.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", fs)
	frame.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	frame.offset_left = -340
	frame.offset_top = 40
	frame.offset_right = -16
	frame.offset_bottom = 40 + 184
	hud.add_child(frame)
	var cam_label := Label.new()
	cam_label.text = "CAMERA OFF (keyboard)"
	cam_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	cam_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cam_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	frame.add_child(cam_label)
	preview_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_rect.offset_left = 2
	preview_rect.offset_top = 2
	preview_rect.offset_right = -2
	preview_rect.offset_bottom = -2
	frame.add_child(preview_rect)

func _bar(parent: Node, c: Color, anchor: Vector2, width: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.anchor_left = anchor.x
	b.anchor_right = anchor.x + width
	b.anchor_top = anchor.y
	b.anchor_bottom = anchor.y
	b.offset_bottom = 18
	var fill := StyleBoxFlat.new()
	fill.bg_color = c
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	b.add_theme_stylebox_override("fill", fill)
	b.add_theme_stylebox_override("background", bg)
	b.value = 100
	parent.add_child(b)
	return b

# ================= frame =================
func _process(delta: float) -> void:
	_move(delta)
	_update_spells(delta)
	_update_boss(delta)
	_update_feel(delta)
	_update_hud()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_C:
		input.calibrate()

func _move(delta: float) -> void:
	# Snappy acceleration toward the body-lean target speed.
	move_vel = move_vel.lerp(input.move_vector() * MOVE_SPEED, clampf(delta * 14.0, 0, 1))
	player.position.x = clampf(player.position.x + move_vel.x * delta, -ARENA_X, ARENA_X)
	player.position.z = clampf(player.position.z - move_vel.y * delta, ARENA_Z_MIN, ARENA_Z_MAX)
	player.look_at(Vector3(BOSS_POS.x, 0, BOSS_POS.z))
	var back := player.global_transform.basis.z
	var right := player.global_transform.basis.x
	var want := player.position + back * 3.0 + right * 1.0 + Vector3.UP * 2.2
	cam.position = cam.position.lerp(want, clampf(delta * 12.0, 0, 1)) if cam.position != Vector3.ZERO else want
	cam.look_at(player.position + Vector3.UP * 1.5 - back * 5.0)

func _hand_world(h: MagicHand) -> Vector3:
	return avatar.hand_position(h.wrist) - player.global_transform.basis.z * 0.15

func _boss_target() -> Vector3:
	return BOSS_POS + Vector3(0, 3.2, 0)

# ================= spells =================
func _update_spells(delta: float) -> void:
	lightning_cd = maxf(0.0, lightning_cd - delta)
	var hands := input.all_hands()
	var open_count := 0
	var pointing := false
	var seen := {}
	for h: MagicHand in hands:
		seen[h.side] = true
		if h.gesture == "Open_Palm":
			open_count += 1
		if h.gesture == "Pointing_Up":
			pointing = true
		var st: Dictionary = charges.get(h.side, {"t": 0.0, "level": 0.0, "orb": null})
		charges[h.side] = st
		if h.gesture == "Closed_Fist":
			st.t += delta
			if st.t > 0.2:
				st.level = minf(1.0, st.level + delta / 1.2)
				if st.orb == null:
					st.orb = _make_fire_orb()
					add_child(st.orb)
				st.orb.global_position = _hand_world(h)
				st.orb.scale = Vector3.ONE * (0.6 + st.level * 1.0)
				if st.t < 0.2 + delta * 1.5:
					_show_spell("충전 중...", Color(1.0, 0.6, 0.2))
		else:
			if st.orb != null:
				if h.gesture == "Open_Palm" and st.level > 0.1:
					_launch_fireball(st.orb, st.level)
				else:
					st.orb.queue_free()
			st.orb = null
			st.t = 0.0
			st.level = 0.0
	for side in charges.keys():
		if not seen.has(side):
			var st: Dictionary = charges[side]
			if st.orb != null:
				st.orb.queue_free()
			charges.erase(side)
	# Lightning
	point_hold = point_hold + delta if pointing else 0.0
	if point_hold > 0.25 and lightning_cd <= 0.0:
		lightning_cd = LIGHTNING_COOLDOWN
		_cast_lightning()
	# Shield
	shield_hold = shield_hold + delta if open_count >= 2 else maxf(0.0, shield_hold - delta * 2.0)
	var was_on := shield_on
	shield_on = shield_hold > 0.3
	shield.visible = shield_on
	if shield_on and not was_on:
		_show_spell("SHIELD!", Color(0.4, 0.8, 1.0))

func _make_fire_orb() -> Node3D:
	var root := Node3D.new()
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	core.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.5)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.5, 0.1)
	m.emission_energy_multiplier = 4.0
	core.material_override = m
	root.add_child(core)
	root.add_child(_glow_sprite(Color(1.0, 0.45, 0.1), 1.0))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.2)
	l.light_energy = 4.0
	l.omni_range = 6.0
	root.add_child(l)
	root.add_child(_fire_particles())
	return root

func _launch_fireball(orb: Node3D, level: float) -> void:
	var start := orb.global_position
	var target := _boss_target()
	_show_spell("FIREBALL!", Color(1.0, 0.55, 0.15))
	trauma = minf(1.0, trauma + 0.2)
	var dur := start.distance_to(target) / 12.0
	var tw := create_tween()
	tw.tween_property(orb, "global_position", target, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_explode(target, Color(1.0, 0.5, 0.15), 0.6 + level)
		_damage_boss(lerpf(FIRE_DAMAGE.x, FIRE_DAMAGE.y, level))
		orb.queue_free())

func _cast_lightning() -> void:
	var top := _boss_target() + Vector3(randf_range(-1, 1), 14, 0)
	var bottom := _boss_target()
	var bolt := Node3D.new()
	add_child(bolt)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.7, 0.85, 1.0)
	flash.light_energy = 12.0
	flash.omni_range = 18.0
	flash.position = bottom + Vector3(0, 2, 2)
	bolt.add_child(flash)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.85, 0.92, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.6, 0.8, 1.0)
	m.emission_energy_multiplier = 8.0
	for branch in 3:
		var pts: Array[Vector3] = [top]
		var n := 9
		for i in range(1, n):
			var p := top.lerp(bottom, float(i) / n)
			pts.append(p + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.5, 0.5)) * (1.0 if branch == 0 else 1.8))
		pts.append(bottom)
		for i in pts.size() - 1:
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var seg_len := pts[i].distance_to(pts[i + 1])
			bm.size = Vector3(0.28 if branch == 0 else 0.12, 0.28 if branch == 0 else 0.12, seg_len)
			seg.mesh = bm
			seg.material_override = m
			bolt.add_child(seg)
			seg.look_at_from_position((pts[i] + pts[i + 1]) * 0.5, pts[i + 1], Vector3.RIGHT)
	_explode(bottom, Color(0.6, 0.8, 1.0), 1.6)
	_show_spell("LIGHTNING!", Color(0.7, 0.85, 1.0))
	vignette.color = Color(0.8, 0.9, 1.0, 0.35)
	_damage_boss(LIGHTNING_DAMAGE)
	var tw := create_tween()
	tw.tween_interval(0.15)
	tw.tween_property(flash, "light_energy", 0.0, 0.5)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tw.tween_callback(bolt.queue_free)

func _explode(at: Vector3, c: Color, size: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = at
	var p := GPUParticles3D.new()
	p.amount = int(90 * size)
	p.lifetime = 1.0
	p.one_shot = true
	p.explosiveness = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 3.0 * size
	pm.initial_velocity_max = 7.0 * size
	pm.gravity = Vector3(0, -3, 0)
	pm.damping_min = 4.0
	pm.damping_max = 6.0
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.color_ramp = _ramp(c)
	p.process_material = pm
	p.draw_pass_1 = _particle_quad(0.9)
	root.add_child(p)
	p.emitting = true
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 10.0 * size
	l.omni_range = 8.0
	root.add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.4)
	tw.tween_interval(0.5)
	tw.tween_callback(root.queue_free)

## Big centre-screen spell name that pops and fades.
func _show_spell(text: String, c: Color) -> void:
	spell_label.text = text
	spell_label.add_theme_color_override("font_color", c)
	spell_label.modulate.a = 1.0
	spell_label.pivot_offset = Vector2(400, 40)
	spell_label.scale = Vector2.ONE * 1.4
	var tw := spell_label.create_tween()
	tw.tween_property(spell_label, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.5)
	tw.tween_property(spell_label, "modulate:a", 0.0, 0.4)

# ================= boss =================
func _update_boss(delta: float) -> void:
	if boss_hp <= 0.0:
		return
	boss.look_at(Vector3(player.position.x, 0, player.position.z), Vector3.UP, true)
	boss_timer -= delta
	if boss_timer <= 0.0:
		boss_timer = BOSS_ATTACK_EVERY
		_boss_attack()

func _boss_attack() -> void:
	var orb := Node3D.new()
	add_child(orb)
	orb.global_position = _boss_target() + Vector3(0, 1.5, 0)
	orb.add_child(_glow_sprite(Color(1.0, 0.1, 0.15), 1.4))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.1, 0.1)
	l.light_energy = 3.0
	l.omni_range = 5.0
	orb.add_child(l)
	orb.scale = Vector3.ONE * 0.1
	var aim := avatar.chest_position()
	var tw := create_tween()
	tw.tween_property(orb, "scale", Vector3.ONE, 0.9)  # telegraph: dodge or shield now
	tw.tween_property(orb, "global_position", aim, orb.global_position.distance_to(aim) / 9.0)
	tw.tween_callback(func():
		var hit := orb.global_position.distance_to(avatar.chest_position()) < 1.3
		if hit and shield_on:
			_explode(orb.global_position, Color(0.4, 0.8, 1.0), 0.8)
		elif hit:
			_explode(orb.global_position, Color(1.0, 0.15, 0.1), 0.8)
			player_hp = maxf(0.0, player_hp - BOSS_ORB_DAMAGE)
			trauma = minf(1.0, trauma + 0.6)
			vignette.color = Color(0.8, 0, 0, 0.45)
		orb.queue_free())

func _damage_boss(amount: float) -> void:
	if boss_hp <= 0.0:
		return
	boss_hp = maxf(0.0, boss_hp - amount)
	trauma = minf(1.0, trauma + 0.25 + amount / 100.0)
	_hitstop(0.06)
	_boss_play("Hurt")
	if boss_hp <= 0.0:
		_boss_play("Death")
		var t := create_tween()
		t.tween_property(boss, "scale", Vector3(3.0, 0.05, 3.0), 1.2)

func _boss_play(contains: String) -> void:
	if boss_anim == null:
		return
	for a in boss_anim.get_animation_list():
		if contains.to_lower() in a.to_lower():
			boss_anim.play(a)
			if contains != "Idle" and boss_hp > 0.0:
				boss_anim.animation_finished.connect(func(_n): _boss_play("Idle"), CONNECT_ONE_SHOT)
			return

# ================= feel (game-feel skill: trauma shake + hit-stop) =================
func _hitstop(sec: float) -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(sec, true, false, true).timeout
	Engine.time_scale = 1.0

func _update_feel(delta: float) -> void:
	trauma = maxf(0.0, trauma - delta * 1.5)
	var s := trauma * trauma
	cam.h_offset = randf_range(-1, 1) * 0.25 * s
	cam.v_offset = randf_range(-1, 1) * 0.25 * s
	vignette.color.a = maxf(0.0, vignette.color.a - delta * 1.2)

func _update_hud() -> void:
	boss_bar.value = boss_hp / BOSS_MAX_HP * 100.0
	player_bar.value = player_hp / PLAYER_MAX_HP * 100.0
	if input.preview != null and preview_rect.texture != input.preview:
		preview_rect.texture = input.preview
	var src_status := ""
	for c in get_children():
		if "status" in c:
			src_status = c.status
	var mv := input.move_vector()
	hud_label.text = "Input: %s %s\nBody: %s  move %.1f, %.1f  (C = recalibrate)\nFIST -> OPEN: Fireball   POINT UP: Lightning   BOTH PALMS: Shield\nLEAN: strafe   STEP IN/OUT: forward/back%s" % [
		input.source_name, src_status,
		("calibrated" if input.calibrated else ("hold still..." if input.body_present else "not visible")),
		mv.x, mv.y,
		("\nBOSS DEFEATED" if boss_hp <= 0.0 else ("\nYOU DIED" if player_hp <= 0.0 else ""))]

# ================= VFX helpers =================
func _make_glow_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.6))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t

func _glow_material(c: Color) -> StandardMaterial3D:
	if glow_tex == null:
		glow_tex = _make_glow_texture()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = glow_tex
	m.albedo_color = Color(c.r * 2.0, c.g * 2.0, c.b * 2.0, 1.0)
	return m

func _glow_sprite(c: Color, size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var m := _glow_material(c)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = false
	mi.material_override = m
	return mi

func _particle_quad(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _glow_material(Color.WHITE)
	return q

func _ramp(c: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 0.9, 1))
	g.set_color(1, Color(c.r * 0.3, c.g * 0.3, c.b * 0.3, 0))
	g.add_point(0.3, Color(c.r, c.g, c.b, 0.9))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

func _fire_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 80
	p.lifetime = 0.6
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 30.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, 1.5, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	pm.color_ramp = _ramp(Color(1.0, 0.4, 0.05))
	p.process_material = pm
	p.draw_pass_1 = _particle_quad(0.6)
	return p
