// PROTOTYPE - NOT FOR PRODUCTION
// A fireball turning to smoke, ray-marched through a unit sphere (the mesh is a sphere of radius 1; it is scaled and
// moved from GDScript). Density is 3D fbm noise carried up and out with time; where it is hot it glows with a
// black-body ramp (dull red, orange, yellow, white), where it has cooled it is smoke lit from above and darker below.
// Written for this prototype.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled;
#include "res://cleave/fx/noise.gdshaderinc"

uniform float age = 0.0;          // seconds since it began
uniform float life = 3.0;         // seconds to cool and thin away
uniform float heat = 1.0;         // how hot at the start (0 = only smoke)
uniform float density = 2.2;
uniform float seed = 0.0;
uniform int steps = 22;
uniform float rise = 0.9;         // how fast the billows climb through it
uniform vec3 smoke_lit : source_color = vec3(0.2, 0.19, 0.18);
uniform vec3 smoke_dark : source_color = vec3(0.035, 0.032, 0.03);
uniform float fade = 1.0;

varying vec3 v_obj;
varying vec3 v_cam;

void vertex() {
	v_obj = VERTEX;
	v_cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 ro = v_cam;
	vec3 rd = normalize(v_obj - v_cam);
	float b = dot(ro, rd);
	float c = dot(ro, ro) - 1.0;
	float h = b * b - c;
	if (h < 0.0) {
		discard;
	}
	h = sqrt(h);
	float t0 = max(-b - h, 0.0);
	float t1 = -b + h;
	float k = clamp(age / life, 0.0, 1.0);
	float dt = (t1 - t0) / float(steps);
	float tt = t0 + dt * h21(FRAGCOORD.xy + seed);   // jittered start: no banding
	vec3 col = vec3(0.0);
	float trans = 1.0;
	float cool = clamp(1.0 - age / (life * 0.32), 0.0, 1.0);   // the fire is out a third of the way through
	for (int i = 0; i < steps; i++) {
		vec3 p = ro + rd * tt;
		float r = length(p);
		vec3 q = p * 1.9 + vec3(seed, seed * 0.7 - age * rise, seed * 1.3);
		float n = fbm3(q);
		float n2 = vnoise3(q * 2.7 + 11.0);
		float edge = r + (n - 0.5) * 0.85 + (n2 - 0.5) * 0.25;
		float d = smoothstep(1.0, 0.55, edge) * density * (0.35 + n);
		if (d > 0.002) {
			// hot inside, cooling to the rim and with age
			float temp = heat * cool * smoothstep(0.95, 0.15, edge) * (0.55 + 0.9 * n2);
			vec3 fire = fire_ramp(temp * 1.25) * smoothstep(0.08, 0.5, temp) * (2.0 + 6.0 * temp);
			// smoke: lit from above, dark under and inside
			float lit = clamp(0.55 + 0.55 * (p.y - (n - 0.5)) , 0.0, 1.0) * smoothstep(1.05, 0.5, edge * 0.7 + 0.3);
			vec3 smoke = mix(smoke_dark, smoke_lit, lit);
			float a = 1.0 - exp(-d * dt * 3.5);
			col += trans * a * (smoke + fire);
			trans *= 1.0 - a;
			if (trans < 0.02) {
				break;
			}
		}
		tt += dt;
	}
	float alpha = (1.0 - trans) * fade * smoothstep(1.0, 0.7, k);
	ALBEDO = col / max(1.0 - trans, 0.001);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
