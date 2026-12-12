# PROTOTYPE - NOT FOR PRODUCTION
## Magic circles: one flat 2x2 plane (radius 1, lying in XZ) with the whole circle drawn in its shader
## (fx/spatial_fx_magic_circle.gdshader): rings, a band of runes, a star polygon, an inner ring, all turning.
## It writes itself in over DRAW_T the first time it is shown (and again whenever it comes back after being hidden).
## The idea of writing a circle first so the player sees the spell coming is from Small Magic by Patch; the drawing
## is our own.
extends RefCounted

const SHADER := preload("res://cleave/fx/spatial_fx_magic_circle.gdshader")
const DRAW_T := 0.7          # s to write a circle in
const SIDES := [6, 5, 8, 7]  # the star's points, picked from the spell's colour so each spell has its own circle

static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

static func material(c: Color, energy: float, sides: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("tint", Color(c.r, c.g, c.b, 1.0))
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("alpha", c.a)
	m.set_shader_parameter("sides", float(sides))
	m.set_shader_parameter("seed", fmod(c.h * 13.0 + c.s * 7.0, 50.0))
	m.set_shader_parameter("glyphs", 24.0 + float(sides) * 2.0)
	m.set_shader_parameter("reveal", 1.0)
	return m

## A circle node. `sides` 0 picks the star from the colour.
static func make(c: Color, energy := 2.5, sides := 0) -> Node3D:
	if sides <= 0:
		sides = SIDES[int(c.h * 7.0) % SIDES.size()]
	var root := Node3D.new()
	var q := MeshInstance3D.new()
	q.name = "Lines"
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	q.mesh = pm
	q.material_override = material(c, energy, sides)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(q)
	root.set_meta("rot", 0.0)
	root.set_meta("born", -1.0)
	root.set_meta("seen", -1.0)
	return root

static func _mat(n: Node3D) -> ShaderMaterial:
	return (n.get_node("Lines") as MeshInstance3D).material_override as ShaderMaterial

## Keep the writing-in going; starts it the first time, and again if not touched for a while (it was hidden).
static func _tick(n: Node3D) -> void:
	var now := _now()
	if n.get_meta("born", -1.0) < 0.0 or now - n.get_meta("seen", -1.0) > 0.5:
		n.set_meta("born", now)
	n.set_meta("seen", now)
	_mat(n).set_shader_parameter("reveal", clampf((now - n.get_meta("born")) / DRAW_T, 0.0, 1.0))

## Turn a circle by `a` radians (its inner ring turns back twice as fast, in the shader).
static func spin(n: Node3D, a: float) -> void:
	var r: float = n.get_meta("rot", 0.0) + a
	n.set_meta("rot", r)
	_mat(n).set_shader_parameter("rot", r)
	_tick(n)

static func set_alpha(n: Node3D, k: float) -> void:
	_mat(n).set_shader_parameter("alpha", k)
	_tick(n)

## 1 -> 0: the circle burns white for a moment (the spell going off).
static func set_flash(n: Node3D, k: float) -> void:
	_mat(n).set_shader_parameter("flash", k)

## Show it written in at once (no drawing).
static func written(n: Node3D) -> void:
	n.set_meta("born", _now() - DRAW_T)
	n.set_meta("seen", _now())
	_mat(n).set_shader_parameter("reveal", 1.0)
