// PROTOTYPE - NOT FOR PRODUCTION
// The ward as a membrane of force: the world behind it bent (refraction through a moving noise), a thin bright
// Fresnel rim, a faint cold tint, and a ripple that runs out from where it is struck. No runes, little glow.
// Written for this prototype.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://cleave/fx/noise.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float reveal = 1.0;       // 0 gone, 1 up
uniform float hit = 0.0;          // 1 just struck, falling to 0
uniform vec2 hit_uv = vec2(0.5, 0.5);
uniform vec3 tint : source_color = vec3(0.78, 0.9, 1.0);

void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	vec2 uv = UV;
	float t = TIME;
	vec2 warp = vec2(fbm3(vec3(uv * 5.0, t * 0.35)), fbm3(vec3(uv * 5.0 + 9.1, t * 0.35))) - 0.5;
	float d = distance(uv, hit_uv);
	float ring = hit * sin(d * 60.0 - (1.0 - hit) * 25.0) * exp(-d * 6.0);
	// it rises from the bottom edge up as it comes
	float up = smoothstep(reveal * 1.2 - 0.15, reveal * 1.2, uv.y * 2.0);
	if (up > 0.99) {
		discard;
	}
	vec2 suv = SCREEN_UV + warp * 0.025 + NORMAL.xy * 0.03 * fres + vec2(ring) * 0.02;
	vec3 bg = textureLod(screen_tex, suv, 1.0).rgb;
	float rim = fres * 1.4 + 0.08 + abs(ring) * 0.6;
	float shimmer = smoothstep(0.62, 0.7, fbm3(vec3(uv * 14.0, t * 0.8))) * 0.25;
	vec3 col = bg * mix(vec3(1.0), tint, 0.35) + tint * (rim + shimmer) * 0.55;
	col += vec3(1.0) * smoothstep(0.02, 0.0, abs(uv.y * 2.0 - reveal * 1.2 + 0.15)) * (1.0 - reveal) * 2.0;   // the edge of it climbing
	ALBEDO = col;
	ALPHA = (1.0 - up) * clamp(0.92 + fres, 0.0, 1.0);
}
