// PROTOTYPE - NOT FOR PRODUCTION
// Extra pass over the shield: a honeycomb of light lines, a bright rim where it turns away from the eye and a band
// of light sweeping up through it.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.4, 0.8, 1.0, 1.0);
uniform float energy = 1.6;

float hexd(vec2 p) {
	p = abs(p);
	return max(dot(p, normalize(vec2(1.0, 1.7320508))), p.x);
}

void fragment() {
	vec2 uv = UV * vec2(28.0, 14.0);
	vec2 rr = vec2(1.0, 1.7320508);
	vec2 hh = rr * 0.5;
	vec2 a = mod(uv, rr) - hh;
	vec2 b = mod(uv - hh, rr) - hh;
	vec2 gv = (dot(a, a) < dot(b, b)) ? a : b;
	float edge = 0.5 - hexd(gv);
	float line = 1.0 - smoothstep(0.0, 0.06, edge);
	vec2 cell = uv - gv;
	float flick = 0.5 + 0.5 * sin(TIME * 2.0 + cell.x * 1.3 + cell.y * 2.1);
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	float sweep = exp(-pow((fract(UV.y - TIME * 0.35) - 0.5) * 9.0, 2.0));
	vec3 col = tint.rgb * energy * (line * (0.18 + 0.5 * rim + 0.6 * sweep) * (0.6 + 0.4 * flick) + rim * 0.5);
	ALBEDO = col;
	ALPHA = 1.0;
}
