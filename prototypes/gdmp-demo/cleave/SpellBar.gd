# PROTOTYPE - NOT FOR PRODUCTION
## The row of spell medallions, top-left. Laid out after Small Magic's spell bar by Patch (an idea, not its code):
## round medallions, the one being cast bigger and glowing in its colour with a ring round its rim that fills as it
## charges, and under each one the move that begins it. A spell cooling down is dimmed and its ring shows the wait.
extends Control

const INK := Color(0.067, 0.047, 0.133, 0.82)     # #110c22
const GOLD := Color(0.945, 0.851, 0.643)           # #f1d9a4
const CREAM := Color(0.965, 0.918, 0.816)          # #f6ead0
const BRIGHT := Color(1.0, 0.965, 0.863)           # #fff6dc

var order: Array = []         # spell keys, left to right
var icons := {}
var names := {}
var moves := {}               # the move under each medallion
var colors := {}
var active := ""              # the spell being cast now ("" = none)
var words := false            # names and moves only while help / debug is up
var loaded := ""              # the spell on the spellbook's open page
var progress := {}            # 0..1 per spell: how far its charge / hold has got
var cooling := {}             # 0..1 per spell: how much of its cooldown is left
var _grow := {}               # eased 0..1 per spell: how far it has grown toward "being cast"
var _shown := ""              # the name under the row, and when it changed
var _shown_t := 9.0

func unit() -> float:
	return clampf(get_viewport_rect().size.y * 0.062, 40.0, 80.0)

func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.0001)
	for k in order:
		var want := 1.0 if k == active else 0.0
		_grow[k] = move_toward(_grow.get(k, 0.0), want, real / 0.22)
	if active != "" and active != _shown:
		_shown = active
		_shown_t = 0.0
	_shown_t += real
	queue_redraw()

## A medallion: dark enamel in a double gold rim with four studs; the spell's colour glows in its middle.
func _medal(center: Vector2, r: float, c: Color, a: float, e: float) -> void:
	if e > 0.01:   # the glow behind the medallion being cast
		for i in 5:
			draw_circle(center, r * (1.12 + i * 0.1), Color(c.r, c.g, c.b, 0.1 * e))
	draw_circle(center + Vector2(0, r * 0.08), r * 1.02, Color(0, 0, 0, 0.45 * a))   # drop shadow
	draw_circle(center, r, Color(INK.r, INK.g, INK.b, 0.95 * a))
	for i in 4:   # the enamel lightens toward the middle, in the spell's colour
		var k := float(i + 1) / 4.0
		draw_circle(center, r * (0.92 - k * 0.5), Color(c.r, c.g, c.b, (0.06 + 0.1 * e) * a))
	draw_arc(center, r, 0.0, TAU, 56, Color(GOLD.r, GOLD.g, GOLD.b, 0.95 * a), maxf(2.0, r * 0.08), true)
	draw_arc(center, r * 0.82, 0.0, TAU, 48, Color(GOLD.r, GOLD.g, GOLD.b, 0.4 * a), maxf(1.0, r * 0.03), true)
	for i in 4:   # studs on the rim
		var p := center + Vector2.from_angle(PI * 0.25 + i * PI * 0.5) * r
		var s := r * 0.12
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]),
			Color(BRIGHT.r, BRIGHT.g, BRIGHT.b, 0.9 * a))

func _draw() -> void:
	var u := unit()
	var step := u * 2.25
	var font := ThemeDB.fallback_font
	var ms := int(u * 0.24)
	# the plate behind the row: dark, a thin gold line round it, the ends cut like a scroll
	var w := step * order.size() + u * 0.1
	var h := u * (1.72 if words else 1.32)
	var plate := PackedVector2Array([Vector2(u * 0.25, 0), Vector2(w - u * 0.25, 0), Vector2(w, u * 0.3), Vector2(w, h - u * 0.3),
		Vector2(w - u * 0.25, h), Vector2(u * 0.25, h), Vector2(0, h - u * 0.3), Vector2(0, u * 0.3)])
	draw_colored_polygon(plate, Color(INK.r, INK.g, INK.b, 0.66))
	var edge := plate.duplicate()
	edge.append(plate[0])
	draw_polyline(edge, Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 1.5, true)
	var x := step * 0.5 + u * 0.05
	for k in order:
		var g: float = _grow.get(k, 0.0)
		var e := 1.0 - pow(1.0 - g, 3.0)                 # ease out
		var r := u * 0.48 * lerpf(1.0, 1.18, e)
		var c: Color = colors[k]
		var cool: float = cooling.get(k, 0.0)
		var a := lerpf(0.82, 1.0, e) * (0.55 if cool > 0.0 else 1.0)
		var center := Vector2(x, u * 0.66)
		if k == loaded:   # the loaded spell: a bookmark ribbon hangs from its medallion
			var rx := center.x
			var top := center.y + r * 0.9
			draw_colored_polygon(PackedVector2Array([Vector2(rx - u * 0.12, top), Vector2(rx + u * 0.12, top), Vector2(rx + u * 0.12, top + u * 0.42),
				Vector2(rx, top + u * 0.32), Vector2(rx - u * 0.12, top + u * 0.42)]), Color(0.75, 0.16, 0.2, 0.95))
			draw_arc(center, r * 1.12, 0.0, TAU, 48, Color(GOLD.r, GOLD.g, GOLD.b, 0.9), 2.0, true)
			a = maxf(a, 0.95)
		_medal(center, r, c, a, e)
		var fs := int(u * 0.44)
		var icon: String = icons[k]
		var isz := font.get_string_size(icon, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, center + Vector2(-isz.x * 0.5, fs * 0.36), icon, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
		var p: float = progress.get(k, 0.0)
		if cool > 0.0:   # what is left of the wait: a dark sweep over the face
			var pts := PackedVector2Array([center])
			for i in 33:
				pts.append(center + Vector2.from_angle(-PI * 0.5 + TAU * cool * i / 32.0) * r * 0.9)
			draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
		elif p > 0.01:   # the charge: a bright ring filling round the rim
			draw_arc(center, r + u * 0.07, -PI * 0.5, -PI * 0.5 + TAU * clampf(p, 0.0, 1.0), 48,
				Color(minf(c.r * 1.3, 1.0), minf(c.g * 1.3, 1.0), minf(c.b * 1.3, 1.0), 1.0), u * 0.07, true)
		var move: String = moves.get(k, "") if words else ""
		var mw := font.get_string_size(move, HORIZONTAL_ALIGNMENT_LEFT, -1, ms).x
		var at := Vector2(x - mw * 0.5, u * 1.5)
		var mc := BRIGHT if e > 0.5 else CREAM
		draw_string_outline(font, at, move, HORIZONTAL_ALIGNMENT_LEFT, -1, ms, 4, Color(0.03, 0.02, 0.08, 0.9))
		draw_string(font, at, move, HORIZONTAL_ALIGNMENT_LEFT, -1, ms, Color(mc.r, mc.g, mc.b, 0.95 if cool <= 0.0 else 0.5))
		x += step
	# the name of the spell being cast, under the plate: slides in, fades 2 s after
	if _shown != "" and words:
		var fade := clampf(_shown_t / 0.4, 0.0, 1.0)
		if active == "":
			fade *= clampf(1.0 - (_shown_t - 2.0) / 0.5, 0.0, 1.0)
		if fade > 0.0:
			var ns := int(u * 0.42)
			var c2: Color = colors[_shown]
			var at := Vector2(u * 0.3 - u * 0.15 * (1.0 - fade), h + ns * 1.25)
			draw_string_outline(font, at, names[_shown], HORIZONTAL_ALIGNMENT_LEFT, -1, ns, 8, Color(0.03, 0.02, 0.08, 0.9 * fade))
			draw_string(font, at, names[_shown], HORIZONTAL_ALIGNMENT_LEFT, -1, ns, Color(c2.r, c2.g, c2.b, fade))