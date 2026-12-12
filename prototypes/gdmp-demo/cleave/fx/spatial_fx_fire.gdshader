// PROTOTYPE - NOT FOR PRODUCTION
// Fire on a sphere (fireball halo, explosion heart, the meteor's burning shell): noise rising through it, brightest
// where it faces the eye, coloured dark red -> orange -> yellow -> white. The surface wobbles with the noise.
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
#include "res://cleave/fx/noise.gdshaderinc"

uniform float heat = 1.0;
uniform float alpha = 1.0;
uniform float speed = 1.6;
uniform float wobble = 0.12;
uniform vec3 flow = vec3(0.0, 1.0, 0.0);

varying vec3 lp;

void vertex() {
	lp = VERTEX;
	float n = vnoise3(VERTEX * 2.5 - flow * TIME * speed);
	VERTEX += NORMAL * (n - 0.5) * wobble * 2.0;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = fbm3(lp * 2.4 - flow * TIME * speed);
	float t = clamp(pow(facing, 1.3) * (0.45 + 1.0 * n) * heat, 0.0, 1.4);
	vec3 col = fire_ramp(t);
	ALBEDO = col * 2.6 * t * alpha;
	ALPHA = 1.0;
}
