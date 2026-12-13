// PROTOTYPE - NOT FOR PRODUCTION
// The beam as a column of hot plasma: a white-hot core, a thin blue-violet sheath falling off sharply, flickering
// along its length like an arc, and the air round it bending in the heat (refraction of what is behind).
// The mesh is a unit cylinder (radius 1, height 1 along Y) stretched from the hand to the hit. Written for this prototype.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://cleave/fx/noise.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float power = 1.0;
uniform float length_m = 10.0;
uniform vec3 sheath : source_color = vec3(0.55, 0.65, 1.0);

void fragment() {
	// how near the middle of the beam this pixel looks (from the side the cylinder is seen as a band)
	float facing = abs(dot(NORMAL, VIEW));
	float x = 1.0 - facing;                  // 0 at the axis, 1 at the silhouette
	float along = UV.y * length_m;
	float t = TIME;
	float flick = 0.75 + 0.25 * fbm2(vec2(along * 1.7 - t * 30.0, t * 7.0));
	float wob = (fbm2(vec2(along * 0.8 - t * 12.0, 3.0)) - 0.5) * 0.25;
	float xx = clamp(x + wob * x, 0.0, 1.0);
	float core = smoothstep(0.35, 0.0, xx) * flick;
	float glow = exp(-xx * 5.0) * 0.7 * flick;
	vec2 bend = vec2(fbm2(vec2(along * 2.0 - t * 4.0, UV.x * 6.0)) - 0.5, 0.0) * 0.03 * xx;
	vec3 bg = textureLod(screen_tex, SCREEN_UV + bend, 0.0).rgb;
	vec3 col = bg + (vec3(1.0, 0.98, 0.95) * core * 9.0 + sheath * glow * 2.5) * power;
	ALBEDO = col;
	ALPHA = clamp(0.35 + core + glow, 0.0, 1.0) * smoothstep(1.0, 0.85, xx);
}
