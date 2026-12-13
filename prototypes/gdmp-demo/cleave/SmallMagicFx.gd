# PROTOTYPE - NOT FOR PRODUCTION
# Effects ported from "Small Magic" by Patch (MIT) — v2.2.1, src/fx.js, src/beam.js, src/flames.js, src/air.js.
# Licence: cleave/LICENSE-small-magic-MIT.txt. The GLSL is carried over to Godot shaders with its numbers kept;
# Small Magic drives a CPU pool of marks, here GPUParticles3D carry them (INSTANCE_CUSTOM.y is how far through life).
#
# Kinds, as in fx.js: 0 flame, 1 spark (drawn out along its way), 2 puff (smoke / mist), 3 mote (four-pointed star),
# 6 glow (light with no edge).
extends RefCounted
class_name SmallMagicFx

const NOISE := """
float aHash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float aNoise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(aHash(i), aHash(i + vec2(1, 0)), f.x), mix(aHash(i + vec2(0, 1)), aHash(i + vec2(1, 1)), f.x), f.y); }
vec3 fireCol(float hot) {
	vec3 c = mix(vec3(0.6, 0.03, 0.0), vec3(1.0, 0.24, 0.02), smoothstep(0.0, 0.32, hot));
	c = mix(c, vec3(1.0, 0.6, 0.1), smoothstep(0.28, 0.62, hot));
	c = mix(c, vec3(1.0, 0.92, 0.6), smoothstep(0.62, 0.98, hot));
	return c * (1.0 + 1.6 * hot * hot);
}
"""

# A facing quad per particle; sparks are drawn out along their velocity (passed in INSTANCE_CUSTOM.zw is not free in
# Godot, so the stretch is along the screen direction the particle moves, from its model matrix change: we use the
# particle's own Y axis, which ParticleProcessMaterial aligns to velocity when particle_flag_align_y is on).
const VERT := """
varying vec2 vC;
varying float vLife;
varying float vSeed;
varying vec4 vCol;
uniform float kind = 0.0;
void vertex() {
	vLife = INSTANCE_CUSTOM.y;
	vSeed = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	vCol = COLOR;
	vC = VERTEX.xy * 2.0;
	float s = length(MODEL_MATRIX[0].xyz);
	vec4 mv = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	vec2 c = vC;
	if (kind > 0.5 && kind < 1.5) {
		vec3 al = MODEL_MATRIX[1].xyz;
		vec2 dir = (VIEW_MATRIX * vec4(al, 0.0)).xy; float sp = length(dir); dir = sp > 1e-4 ? dir / sp : vec2(0.0, 1.0);
		float stretch = 2.6;
		mv.xy += (dir * c.y * stretch + vec2(-dir.y, dir.x) * c.x) * s;
	} else {
		float a = vSeed * 6.2831;
		mv.xy += vec2(cos(a) * c.x - sin(a) * c.y, sin(a) * c.x + cos(a) * c.y) * s * (kind < 0.5 ? vec2(0.7, 1.25) : vec2(1.0));
	}
	POSITION = PROJECTION_MATRIX * mv;
}
"""

const LIGHT_FRAG := """
void fragment() {
	float life = vLife, seed = vSeed, r = length(vC), a; vec3 col;
	if (kind < 0.5) {
		float n = aNoise(vC * 2.1 + seed * 31.0 + vec2(0.0, -life * 2.2)) * 0.6 + aNoise(vC * 4.6 - seed * 13.0 + vec2(0.0, -life * 3.6)) * 0.4;
		float d = 1.0 - length(vC * vec2(1.0 + 0.6 * max(vC.y, 0.0), 1.0)) - (n - 0.3) * (0.55 + 0.8 * life) - life * 0.5;
		a = smoothstep(0.0, 0.1, d) * smoothstep(0.0, 0.08, life) * vCol.a * (1.0 - smoothstep(0.75, 0.98, max(abs(vC.x), abs(vC.y))));   // (no card edge may show)
		col = fireCol(clamp(d * 1.1 * (1.0 - 0.5 * life), 0.0, 1.0)) * vCol.rgb;
	} else if (kind < 1.5) {
		a = pow(max(1.0 - r, 0.0), 2.0) * (1.0 - life * life) * vCol.a; col = vCol.rgb * 3.5;
	} else if (kind < 3.5) {
		float star = pow(max(1.0 - r, 0.0), 3.0) + 0.7 * pow(max(max(1.0 - abs(vC.x) * 7.0 - abs(vC.y), 0.0), max(1.0 - abs(vC.y) * 7.0 - abs(vC.x), 0.0)), 2.0);
		a = star * sin(3.1416 * life) * vCol.a; col = vCol.rgb * 2.6;
	} else if (kind > 6.5) {
		// a rune adrift (fx.js kind 7); the rune is made of hashed strokes here, not read from an atlas
		vec2 lp = vC * 0.5; float g = floor(seed * 32.0), d = 9.0;
		for (int k = 0; k < 3; k++) { float fk = float(k); int i1 = int(aHash(vec2(g * 1.3, fk * 3.1)) * 8.999); int i2 = int(aHash(vec2(g * 1.7, fk * 5.3 + 1.0)) * 8.999); if (i1 == i2) i2 = (i2 + 4) % 9;
			vec2 pa = lp - vec2(float(i1 % 3) - 1.0, float(i1 / 3) - 1.0) * vec2(0.26, 0.36), ba = vec2(float(i2 % 3) - 1.0, float(i2 / 3) - 1.0) * vec2(0.26, 0.36) - vec2(float(i1 % 3) - 1.0, float(i1 / 3) - 1.0) * vec2(0.26, 0.36);
			d = min(d, length(pa - ba * clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0))); }
		a = (1.0 - smoothstep(0.03, 0.06, d)) * sin(3.1416 * clamp(life, 0.0, 1.0)) * vCol.a; col = vCol.rgb * 2.6;
	} else {
		a = pow(max(1.0 - r, 0.0), 2.2) * sin(3.1416 * clamp(life, 0.0, 1.0)) * vCol.a; col = vCol.rgb;
	}
	ALBEDO = col * a;
	ALPHA = kind < 0.5 ? min(a * 0.75, 1.0) : 0.0;
}
"""

const SOFT_FRAG := """
uniform vec3 sun_col = vec3(0.62, 0.66, 0.9);
uniform vec3 sky_col = vec3(0.16, 0.15, 0.3);
void fragment() {
	float life = vLife, seed = vSeed, r = length(vC);
	float n = aNoise(vC * 1.7 + seed * 17.0 + vec2(0.0, -life * 0.7)) * 0.6 + aNoise(vC * 4.0 + seed * 5.0) * 0.4;
	float a = (1.0 - smoothstep(0.3 - 0.25 * life, 1.0, r + (n - 0.5) * (0.6 + 0.6 * life))) * smoothstep(0.0, 0.1, life) * (1.0 - smoothstep(0.4, 1.0, life)) * vCol.a;
	vec3 col = vCol.rgb * (sun_col * (0.35 + 0.5 * smoothstep(-0.6, 0.8, vC.y + (n - 0.5))) + sky_col * 0.7);
	if (a < 0.01) discard;
	ALBEDO = col * a;
	ALPHA = a;
}
"""

# beam.js: a ribbon facing the eye from A to B, widening as it goes, with brighter streams winding inside it.
const BEAM := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 uA; uniform vec3 uB = vec3(0.0, 0.0, -1.0); uniform float uLift; uniform vec2 uWide = vec2(0.03, 0.5);
uniform vec3 uCol = vec3(1.0); uniform vec3 uCol2 = vec3(1.0); uniform float uPower; uniform float uLen = 1.0;
varying vec2 vUv;
%s
vec3 at(float t) { return mix(uA, uB, t) + vec3(0.0, uLift * 4.0 * t * (1.0 - t), 0.0); }
void vertex() {
	float t = VERTEX.x;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 p = at(t), along = normalize(at(t + 0.01) - at(t - 0.01)), across = normalize(cross(along, cam - p) + vec3(0.0, 1e-5, 0.0));
	p += across * (VERTEX.y * mix(uWide.x, uWide.y, pow(max(t, 0.0001), 0.8)) + sin(t * uLen * 1.3 - TIME * 9.0) * 0.04 * t * uLen * 0.2);
	vUv = vec2(VERTEX.y, t);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}
void fragment() {
	float u = vUv.x, v = vUv.y * uLen;
	float wind = (aNoise(vec2(v * 0.45 - TIME * 2.2, 3.0)) - 0.5) * 2.4;
	float s1 = aNoise(vec2(u * 3.2 + wind, v * 0.6 - TIME * 8.0)), s2 = aNoise(vec2(u * 7.5 - wind, v * 1.5 - TIME * 13.0));
	float core = pow(max(1.0 - u * u, 0.0), 1.5);
	float body = core * (0.22 + 1.2 * s1 * s1 + 0.6 * s2 * s2 * core);
	float ends = smoothstep(0.0, 0.04, vUv.y) * (1.0 - smoothstep(0.82, 1.0, vUv.y));
	ALBEDO = mix(uCol, uCol2, smoothstep(0.3, 0.75, s1)) * body * ends * uPower;
}
"""

static var _mats := {}
static var _quad: QuadMesh

static func _mat(kind: int) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var s := Shader.new()
	var soft := kind == 2
	var head := "shader_type spatial;\nrender_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;\n"
	s.code = head + NOISE + VERT + (SOFT_FRAG if soft else LIGHT_FRAG)
	var m := ShaderMaterial.new()
	m.shader = s
	m.set_shader_parameter("kind", float(kind))
	m.render_priority = 1 if not soft else 0
	_mats[kind] = m
	return m

static func _quad_mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(1, 1)
	return _quad

## A one-shot spray of marks at `at` (world), freed when done. o: amount, life, size (start, end), colour, alpha,
## speed (min, max), dir, spread, grav (y), drag, box (emission half-size), stream (seconds of steady flow, 0 = burst).
static func emit(parent: Node, at: Vector3, kind: int, o: Dictionary) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(1, int(o.get("amount", 20)))
	p.lifetime = o.get("life", 0.8)
	var stream: float = o.get("stream", 0.0)
	p.one_shot = stream <= 0.0
	p.explosiveness = 0.0 if stream > 0.0 else o.get("explode", 0.9)
	p.randomness = 0.5
	p.local_coords = false
	p.fixed_fps = 0
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	var pm := ParticleProcessMaterial.new()
	pm.direction = o.get("dir", Vector3.UP)
	pm.spread = o.get("spread", 180.0)
	var sp: Vector2 = o.get("speed", Vector2(1, 4))
	pm.initial_velocity_min = sp.x
	pm.initial_velocity_max = sp.y
	pm.gravity = Vector3(0, o.get("grav", 0.0), 0)
	pm.damping_min = o.get("drag", 0.0)
	pm.damping_max = o.get("drag", 0.0) * 1.5
	var box: float = o.get("box", 0.0)
	if o.has("extents"):
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = o["extents"]
	elif box > 0.0:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = box
	var sz: Vector2 = o.get("size", Vector2(0.3, 0.3))
	pm.scale_min = sz.x * 0.8
	pm.scale_max = sz.x * 1.2
	var curve := Curve.new()   # start size to end size over life
	curve.max_value = maxf(1.0, sz.y / maxf(sz.x, 0.001))
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, sz.y / maxf(sz.x, 0.001)))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var c: Color = o.get("colour", Color(1, 1, 1))
	c.a = o.get("alpha", 1.0)
	pm.color = c
	if kind == 1:
		pm.particle_flag_align_y = true
	p.process_material = pm
	p.draw_pass_1 = _quad_mesh()
	p.material_override = _mat(kind)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	if stream <= 0.0:
		p.finished.connect(p.queue_free)
	return p

## The fire of a blast (after blast.js's look): white-hot tongues swelling up, embers flung out, smoke rising after.
static func fire_blast(parent: Node, at: Vector3, radius: float, k := 1.0) -> void:
	emit(parent, at, 0, {"amount": 60 * k, "life": 0.9, "size": Vector2(radius * 0.32, radius * 0.6), "speed": Vector2(radius * 0.8, radius * 2.4), "grav": 2.5, "drag": 3.0, "box": radius * 0.25, "explode": 0.95})
	emit(parent, at, 1, {"amount": 90 * k, "life": 1.1, "size": Vector2(0.06, 0.02), "colour": Color(1.0, 0.62, 0.25), "speed": Vector2(radius * 2.0, radius * 5.0), "grav": -9.0, "drag": 0.6, "explode": 1.0})
	emit(parent, at, 6, {"amount": 4, "life": 0.5, "size": Vector2(radius * 1.2, radius * 2.2), "colour": Color(1.0, 0.55, 0.2), "alpha": 1.4, "speed": Vector2(0, 0.2)})
	emit(parent, at + Vector3.UP * radius * 0.2, 2, {"amount": 26 * k, "life": 2.8, "size": Vector2(radius * 0.35, radius * 0.9), "colour": Color(0.32, 0.29, 0.3), "alpha": 0.85, "speed": Vector2(radius * 0.4, radius * 1.1), "grav": 1.4, "drag": 1.6, "box": radius * 0.4, "explode": 0.6})

## A ring of fire burning on the ground round `at` for `secs` (the look of Small Magic's ground fire, as cards).
static func fire_ring(parent: Node, at: Vector3, radius: float, secs: float, k := 1.0) -> void:
	tongues(parent, ring_spots(at, radius, radius * 0.85, int(48 * k * clampf(radius / 3.0, 0.6, 2.0))), 1.1, secs, 1.25)
	var p := emit(parent, at, 0, {"amount": int(50 * k * clampf(radius / 3.0, 0.6, 2.0)), "life": 0.45, "size": Vector2(0.24, 0.08), "speed": Vector2(1.0, 2.6), "dir": Vector3.UP, "spread": 10.0, "grav": 1.5, "stream": secs})
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = radius
	pm.emission_ring_inner_radius = radius * 0.92
	pm.emission_ring_height = 0.05
	_stop_after(p, secs)

## Runes rising from the ground like embers, in a spell's colour, for `secs`.
static func rune_embers(parent: Node, at: Vector3, radius: float, c: Color, secs: float, k := 1.0) -> void:
	var p := emit(parent, at, 7, {"amount": int(26 * k), "life": 1.6, "size": Vector2(0.085, 0.06), "colour": c, "speed": Vector2(0.6, 1.4), "dir": Vector3.UP, "spread": 12.0, "drag": 0.4, "extents": Vector3(radius, 0.05, radius), "stream": secs})
	_stop_after(p, secs)

static func _stop_after(p: GPUParticles3D, secs: float) -> void:
	var tw := p.create_tween()
	tw.tween_interval(secs)
	tw.tween_callback(func(): p.emitting = false)
	tw.tween_interval(p.lifetime + 0.2)
	tw.tween_callback(p.queue_free)

## Sparks and a flash of motes in a spell's colour (a light hit).
static func spark_burst(parent: Node, at: Vector3, c: Color, size: float, amount: int, speed: float) -> void:
	emit(parent, at, 1, {"amount": amount, "life": 0.7, "size": Vector2(0.05 * size, 0.015 * size), "colour": c, "speed": Vector2(speed * 0.4, speed * 1.2), "grav": -6.0, "drag": 1.0, "explode": 1.0})
	emit(parent, at, 3, {"amount": maxi(4, amount / 4), "life": 0.6, "size": Vector2(0.18 * size, 0.08 * size), "colour": c, "speed": Vector2(speed * 0.2, speed * 0.6), "drag": 2.0, "explode": 1.0})

## The beam (beam.js): a ribbon mesh of 32 segments; place it with set_beam.
static func make_beam() -> MeshInstance3D:
	var seg := 32
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a := float(i) / seg
		var b := float(i + 1) / seg
		for v in [Vector3(a, -1, 0), Vector3(a, 1, 0), Vector3(b, -1, 0), Vector3(a, 1, 0), Vector3(b, 1, 0), Vector3(b, -1, 0)]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var s := Shader.new()
	s.code = BEAM % NOISE
	var m := ShaderMaterial.new()
	m.shader = s
	mi.material_override = m
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi

static func set_beam(mi: MeshInstance3D, a: Vector3, b: Vector3, lift: float, w0: float, w1: float, col: Color, col2: Color, power: float) -> void:
	mi.visible = power > 0.005
	if not mi.visible:
		return
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("uA", a)
	m.set_shader_parameter("uB", b)
	m.set_shader_parameter("uLift", lift)
	m.set_shader_parameter("uWide", Vector2(w0, w1))
	m.set_shader_parameter("uCol", Vector3(col.r, col.g, col.b))
	m.set_shader_parameter("uCol2", Vector3(col2.r, col2.g, col2.b))
	m.set_shader_parameter("uPower", power)
	m.set_shader_parameter("uLen", a.distance_to(b))

# blast.js "the fire itself": one great ball worked out through its depth (ray-marched in a card that faces the eye),
# white at first, climbing, flattening and rolling under at its rim on a stem, cooling to a crust with fire in its
# cracks, and at last to smoke. Numbers as in Small Magic; `s` scales its size, `speed` its clock.
const BALL := """
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 uC; uniform vec4 uBall = vec4(1.0, 1.0, 0.0, 0.0); uniform float uNear;
uniform int steps = 36;
uniform vec3 uSunCol = vec3(0.62, 0.66, 0.9); uniform vec3 uSkyCol = vec3(0.16, 0.15, 0.3);
varying vec3 vW;
float aHash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float aNoise3(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(aHash3(i), aHash3(i + vec3(1, 0, 0)), f.x), mix(aHash3(i + vec3(0, 1, 0)), aHash3(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(aHash3(i + vec3(0, 0, 1)), aHash3(i + vec3(1, 0, 1)), f.x), mix(aHash3(i + vec3(0, 1, 1)), aHash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec2 f = normalize(cam.xz - uC.xz + vec2(1e-4, 0.0)), r = vec2(-f.y, f.x);
	float top = uBall.y + uBall.x * 1.25, Rb = max(uBall.x * 1.75, top * 0.5 + 0.5);
	vec3 w = uC + vec3(f.x, 0.0, f.y) * uNear + vec3(r.x, 0.0, r.y) * VERTEX.x * (Rb * 1.2 + 1.0) + vec3(0.0, -1.0 + VERTEX.y * (top * 0.5 + Rb * 1.2 + 2.0), 0.0);
	vW = w;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	float R = uBall.x, H = uBall.y, age = uBall.z;
	vec3 ro = INV_VIEW_MATRIX[3].xyz, rd = normalize(vW - ro);
	float top = H + R * 1.25, Rb = max(R * 1.75, top * 0.5 + 0.5);
	vec3 oc = ro - (uC + vec3(0.0, top * 0.5, 0.0));
	float b = dot(oc, rd), h = b * b - (dot(oc, oc) - Rb * Rb);
	if (h < 0.0) discard;
	h = sqrt(h);
	float t0 = max(-b - h, 0.0), t1 = -b + h;
	if (t1 <= t0) discard;
	float dt = (t1 - t0) / float(steps), j = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	float m = smoothstep(0.5, 2.6, age), hot = exp(-age * 0.33), calm = smoothstep(0.0, 0.4, age);
	vec3 cc = uC + vec3(0.0, H, 0.0), col = vec3(0.0); float A = 0.0;
	for (int i = 0; i < 48; i++) {
		if (i >= steps) break;
		vec3 p = ro + rd * (t0 + (float(i) + j) * dt);
		if (p.y < uC.y - 0.3) continue;
		vec3 q = (p - cc) / R; float rad = length(q.xz);
		float cap = 1.0 - length(q * vec3(1.0, 1.0 + 0.45 * m, 1.0));
		cap -= m * 0.9 * smoothstep(-0.05, -0.6, q.y) * (1.0 - smoothstep(0.25, 0.85, rad));
		vec3 s = p - uC; float sr = R * (0.2 + 0.3 * exp(-s.y / (R * 0.35)));
		float d = max(cap, (1.0 - length(s.xz) / sr) * step(s.y, H) * m * 0.7);
		if (d < -0.5) continue;
		float n1 = aNoise3(q * 2.1 + vec3(0.0, -age * 0.45, 0.0)), n2 = aNoise3(q * 5.2 + vec3(1.7, -age * 0.8, 4.1));
		float dd = d + ((n1 - 0.5) * 0.6 + (n2 - 0.5) * 0.25) * calm;
		if (dd <= 0.0) continue;
		float facing = dot(normalize(q + vec3(0.0, 0.3, 0.0)), -rd);
		float temp = clamp(0.5 + dd * 1.3 + ((n2 - 0.5) * 1.5 + (n1 - 0.5) * 0.8 + (aNoise3(q * 11.0 + vec3(3.1, -age * 1.3, 0.7)) - 0.5) * 0.7) * calm + 0.3 * (facing - 0.55) + 0.12 * q.y, 0.0, 1.3) * hot + (1.0 - calm);
		vec3 c = mix(vec3(0.045, 0.03, 0.04), vec3(0.34, 0.29, 0.31), clamp(0.45 + 0.4 * q.y + (n1 - 0.5) * 0.8, 0.0, 1.0)) * (uSunCol * 0.8 + uSkyCol * 0.4);
		c += vec3(1.0, 0.32, 0.05) * hot * 0.5 * smoothstep(0.3, -0.9, q.y);
		c = mix(c, vec3(0.5, 0.035, 0.01), smoothstep(0.1, 0.13, temp));
		c = mix(c, vec3(1.6, 0.22, 0.03), smoothstep(0.25, 0.29, temp));
		c = mix(c, vec3(2.2, 1.0, 0.12), smoothstep(0.45, 0.5, temp));
		c = mix(c, vec3(3.4, 2.8, 1.5), smoothstep(0.7, 0.76, temp));
		float a = smoothstep(0.0, 0.1, dd) * min(1.0, dt / (0.2 * R));
		col += (1.0 - A) * a * c; A += (1.0 - A) * a;
		if (A > 0.985) break;
	}
	if (A < 0.004) discard;
	float k = uBall.w;
	ALBEDO = col * k;
	ALPHA = A * k;
}
"""
static var _ball_shader: Shader

static func fireball(parent: Node, at: Vector3, s: float, speed := 2.5, steps := 36) -> void:
	if _ball_shader == null:
		_ball_shader = Shader.new()
		_ball_shader.code = BALL
	var mi := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(-1, 0, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)]:
		st.add_vertex(v)
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = _ball_shader
	m.set_shader_parameter("uC", at)
	m.set_shader_parameter("steps", steps)
	mi.material_override = m
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var cam := parent.get_viewport().get_camera_3d()
	var tw := mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_method(func(age: float):
		var R := (2.0 + 12.0 * (1.0 - exp(-age * 3.5)) + 0.9 * age) * s
		var H := R * 0.45 + 3.6 * s * pow(maxf(age - 0.35, 0.0), 1.15)
		m.set_shader_parameter("uBall", Vector4(R, H, age, 1.0 if age < 6.0 else maxf(0.0, 1.0 - (age - 6.0) / 4.0)))
		if cam != null:
			m.set_shader_parameter("uNear", clampf(Vector2(at.x - cam.global_position.x, at.z - cam.global_position.z).length() - 3.0, 0.0, R * 0.9))
		, 0.0, 10.0, 10.0 / speed)
	tw.tween_callback(mi.queue_free)
# flames.js "seen from near: flames with body": each flame a round body (a ring of points at each of 14 heights),
# full low down, drawn in to a point; swellings and bends climb it, its top is eaten ragged, closes at a neck, comes
# away and rises; then it stands up again, never the same height twice. Painted flat in three tones by which way its
# skin faces. Drawn solid (flames hide one another). Per flame (INSTANCE_CUSTOM): seed, height, girth, heat.
const TONGUE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled, shadows_disabled;
uniform float heat_k = 1.0;
varying vec3 vW; varying vec3 vN; varying vec3 vK;
%s
float aHash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float aNoise3(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(aHash3(i), aHash3(i + vec3(1, 0, 0)), f.x), mix(aHash3(i + vec3(0, 1, 0)), aHash3(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(aHash3(i + vec3(0, 0, 1)), aHash3(i + vec3(1, 0, 1)), f.x), mix(aHash3(i + vec3(0, 1, 1)), aHash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	vec3 iP = MODEL_MATRIX[3].xyz;
	float seed = INSTANCE_CUSTOM.x, v = VERTEX.y, uNow = TIME;
	float heat = INSTANCE_CUSTOM.w * heat_k;
	float rise = pow(clamp(heat, 0.0, 1.0), 0.6) * smoothstep(0.0, 0.1, heat);
	float T = 0.75 + 0.85 * fract(seed * 7.13), tt = uNow / T + seed * 13.7, ph = fract(tt);
	float r1 = aHash(vec2(floor(tt), seed * 91.0)), r2 = aHash(vec2(seed * 17.0, floor(tt) + 3.0));
	float H = INSTANCE_CUSTOM.y * rise * (0.45 + 0.75 * r1);
	float grow = smoothstep(0.0, 0.25, ph) * (1.0 - smoothstep(0.82, 1.0, ph));
	float neck = 0.5 + 0.2 * r2, parted = smoothstep(0.5, 0.72, ph), above = smoothstep(neck - 0.04, neck + 0.04, v);
	float girth = (0.62 + 0.38 * smoothstep(0.0, 0.2, v)) * pow(max(1.0 - v, 0.0), 0.9);
	girth *= 1.0 + 0.32 * v * sin(v * 8.0 - uNow * (6.0 + 3.0 * r1) + seed * 9.0);
	girth *= 1.0 - parted * exp(-pow((v - neck) / 0.11, 2.0));
	girth *= mix(1.0, 1.0 - smoothstep(0.68, 1.0, ph), above);
	float R = INSTANCE_CUSTOM.z * (0.8 + 0.35 * H) * girth * sqrt(grow) * step(0.02, rise);
	float y = (v * grow + above * parted * (ph - 0.5) * 0.8) * H;
	float up = pow(v, 1.4) * H;
	vec2 bend = (vec2(aNoise(vec2(seed * 40.0, v * 2.2 - uNow * 2.4)), aNoise(vec2(seed * 23.0 + 9.0, v * 2.2 - uNow * 2.4))) - 0.5) * 0.9 * up;
	vec3 w = iP + vec3(bend.x, y, bend.y);
	w.xz += VERTEX.xz * R;
	vN = normalize(vec3(VERTEX.x, 0.4 + 0.5 * v, VERTEX.z));
	vW = w; vK = vec3(seed, above * parted, v);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	float v = vK.z;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float eat = aNoise3(vec3(vW.x * 6.0 + 3.0, vW.y * 4.5 - TIME * 6.0, vW.z * 6.0));
	if (eat * smoothstep(0.5, 1.0, v) > 0.58) discard;
	float a = smoothstep(0.4, 1.5, distance(cam, vW));
	if (a < 0.5) discard;
	float flow = aNoise3(vec3(vW.x * 4.0, vW.y * 3.2 - TIME * 4.2, vW.z * 4.0));
	float facing = abs(dot(normalize(vN), normalize(cam - vW)));
	float hot = clamp(pow(facing, 1.25) * 1.35 * (1.0 - 0.8 * pow(v, 0.85)) + (flow - 0.5) * 0.45 - 0.3 * vK.y, 0.0, 1.0);
	float aa = fwidth(hot) * 1.2 + 0.008;
	float tone = 0.17 + 0.33 * smoothstep(0.32 - aa, 0.32 + aa, hot) + 0.36 * smoothstep(0.62 - aa, 0.62 + aa, hot);
	ALBEDO = fireCol(tone);
}
"""
static var _tongue_mesh: ArrayMesh
static var _tongue_shader: Shader

static func _tube() -> ArrayMesh:
	if _tongue_mesh != null:
		return _tongue_mesh
	var RINGS := 10
	var SIDES := 8
	var pts := PackedVector3Array()
	for i in RINGS + 1:
		for s in SIDES:
			var a := float(s) / SIDES * TAU
			pts.append(Vector3(cos(a), float(i) / RINGS, sin(a)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RINGS:
		for s in SIDES:
			var a := i * SIDES + s
			var b := i * SIDES + (s + 1) % SIDES
			for k in [a, b, b + SIDES, a, b + SIDES, a + SIDES]:
				st.add_vertex(pts[k])
	_tongue_mesh = st.commit()
	_tongue_mesh.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 8, 8))
	return _tongue_mesh

## Flames with body at `spots` (world points on the ground), each `tall` metres or so, burning for `secs` then dying
## down over a second. Small Magic gives each patch of fire 4-5 of these, scattered a little.
static func tongues(parent: Node, spots: PackedVector3Array, tall: float, secs: float, girth := 1.0) -> MultiMeshInstance3D:
	if _tongue_shader == null:
		_tongue_shader = Shader.new()
		_tongue_shader.code = TONGUE % NOISE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _tube()
	mm.instance_count = spots.size()
	for i in spots.size():
		var h1 := randf()
		var h3 := randf()
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
		mm.set_instance_custom_data(i, Color(h1 * 7.3 + i, tall * (0.7 + 0.6 * randf()), (0.11 + 0.15 * h3 * h3) * girth, 1.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = _tongue_shader
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var tw := mi.create_tween()
	tw.tween_interval(secs)
	tw.tween_method(func(k: float): m.set_shader_parameter("heat_k", k), 1.0, 0.0, 1.2)
	tw.tween_callback(mi.queue_free)
	return mi

## Spots for tongues: n points scattered round a ring (or a disc when inner is 0).
static func ring_spots(at: Vector3, radius: float, inner: float, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n:
		var a := randf() * TAU
		var r := lerpf(inner, radius, sqrt(randf()))
		out.append(at + Vector3(cos(a) * r, 0.0, sin(a) * r))
	return out
# ---- wall.js (Small Magic by Patch, MIT): stone pulled up out of the ground ----
const STONE := [Color("#6f675d"), Color("#5e574f"), Color("#7a7166"), Color("#544d46"), Color("#685f55")]   # weathered grey-brown stone (was pale, read as paper)
const SOIL := Color("#4b3927")
static var _rock_m: StandardMaterial3D
static var _chip_mesh: ArrayMesh

## The rock's paint: its own colours on the vertices, flat faces (broad planes of colour).
static func rock_mat() -> StandardMaterial3D:
	if _rock_m == null:
		_rock_m = StandardMaterial3D.new()
		_rock_m.vertex_color_use_as_albedo = true
		_rock_m.roughness = 0.95
		# real stone: grain in the colour, a bumpy normal and patchy roughness from noise, laid on from all sides
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.035
		n.fractal_octaves = 5
		var nt := NoiseTexture2D.new()
		nt.width = 256
		nt.height = 256
		nt.seamless = true
		nt.as_normal_map = true
		nt.bump_strength = 6.0
		nt.noise = n
		_rock_m.normal_enabled = true
		_rock_m.normal_texture = nt
		_rock_m.normal_scale = 1.2
		var g := NoiseTexture2D.new()
		g.width = 256
		g.height = 256
		g.seamless = true
		g.noise = n
		var grad := Gradient.new()
		grad.set_color(0, Color(0.62, 0.6, 0.58))
		grad.set_color(1, Color(1.0, 0.98, 0.95))
		g.color_ramp = grad
		_rock_m.albedo_texture = g
		_rock_m.roughness_texture = g
		_rock_m.uv1_triplanar = true
		_rock_m.uv1_world_triplanar = true
		_rock_m.uv1_scale = Vector3.ONE * 0.6
	return _rock_m

## (thrown up past where it will stand, and back)
static func thrown(p: float) -> float:
	var q := p - 1.0
	return 1.0 + 2.9 * q * q * q + 1.9 * q * q

## A slab of rock, rough-hewn: narrower toward its top, which is broken off at a slant, kneaded by noise, the earth it
## came up through still dark on its foot. Its foot is at y = 0.
static func rock_slab(w: float, H: float, d: float, slant: float, seed: int, colour: Color) -> ArrayMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3(w, H, d)
	bm.subdivide_width = 2
	bm.subdivide_height = 4
	bm.subdivide_depth = 1
	var src := bm.get_mesh_arrays()
	var p: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = 1.1
	var cols := PackedColorArray()
	cols.resize(p.size())
	for k in p.size():
		var v := p[k]
		var t := (v.y + H * 0.5) / H
		var q := Vector3(v.x * (1.0 - 0.16 * t * t), v.y + t * t * t * (v.x / w) * slant, v.z * (1.0 - 0.2 * t * t))
		q += q.normalized() * n.get_noise_3dv(q * 1.1) * 0.12 * minf(w, 1.0)
		p[k] = q + Vector3(0, H * 0.5, 0)
		var shade := 0.85 + 0.3 * n.get_noise_3dv(q * 3.0 + Vector3(9, 0, 0))
		cols[k] = SOIL.lerp(colour * shade, smoothstep(0.08, 0.3, t))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()

static func _chip() -> ArrayMesh:
	if _chip_mesh == null:
		_chip_mesh = rock_slab(1.0, 0.8, 0.9, 0.3, 77, STONE[1])
	return _chip_mesh

## Lumps of stone thrown from a place: they fly, tumble, land and lie a moment, then sink away.
static func chips(parent: Node, at: Vector3, n: int, dir := Vector3.ZERO, size := 1.0) -> void:
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = _chip()
		mi.material_override = rock_mat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mi.top_level = true
		var s := (0.06 + 0.13 * randf()) * size
		var sc := Vector3(s * (0.7 + 0.6 * randf()), s * (0.5 + 0.5 * randf()), s * (0.7 + 0.6 * randf()))
		var p0 := at + Vector3(randf_range(-0.3, 0.3), 0.2 + 0.4 * randf(), randf_range(-0.3, 0.3))
		var v0 := Vector3(dir.x * 2.5 + randf_range(-2.6, 2.6), 3.0 + 3.5 * randf(), dir.z * 2.5 + randf_range(-2.6, 2.6))
		var ax := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized()
		var spin := randf_range(-9.0, 9.0)
		var life := 1.1 + 0.9 * randf()
		var floor_y := at.y + s * 0.3
		var tw := mi.create_tween()
		tw.tween_method(func(tt: float):
			var q := p0 + v0 * tt + Vector3(0, -4.5 * tt * tt, 0)
			if q.y <= floor_y:
				q.y = floor_y
			else:
				mi.basis = Basis(ax, spin * tt) * Basis.from_scale(sc)
			mi.global_position = q, 0.0, life, life)
		tw.tween_property(mi, "global_position:y", floor_y - 0.35, 0.6)
		tw.tween_callback(mi.queue_free)

## Earth thrown from a place: dust, clods in the air, and lumps of stone.
static func spray(parent: Node, at: Vector3, much: float, dir := Vector3.ZERO, k := 1.0) -> void:
	var d := emit(parent, at + Vector3.UP * 0.25, 2, {"amount": int(maxf(3.0, 3.4 * much * 2.0 * k)), "life": 1.1, "size": Vector2(0.5, 1.6),
		"colour": Color(0.56, 0.48, 0.36), "alpha": 0.55, "speed": Vector2(0.6, 1.8), "dir": (Vector3.UP + dir * 0.6).normalized(), "spread": 70.0, "drag": 1.8, "explode": 1.0})
	_stop_after(d, 1.2)
	chips(parent, at, int(2.2 * much * k), dir)