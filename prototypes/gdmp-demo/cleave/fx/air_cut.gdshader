// PROTOTYPE - NOT FOR PRODUCTION
// The cut through the air: a thin sheet along the blade's path that shears what is behind it (the picture on one
// side shifted against the other), with a hair-thin bright edge at the leading line and a faint pressure haze.
// UV.x runs along the cut, UV.y across it (0.5 = the line). Written for this prototype.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://cleave/fx/noise.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float k = 0.0;          // 0 just cut .. 1 healed
uniform float head = 1.0;       // how far along the cut has run (0..1)

void fragment() {
	float across = UV.y - 0.5;
	float w = abs(across) * 2.0;
	if (UV.x > head) {
		discard;
	}
	float life = 1.0 - k;
	float shear = sign(across) * (1.0 - w) * 0.012 * life;
	float haze = (fbm2(vec2(UV.x * 30.0, TIME * 3.0)) - 0.5) * 0.01 * (1.0 - w) * life;

	vec3 bg = textureLod(screen_tex, SCREEN_UV + vec2(shear, -shear * 0.4) + haze, 0.0).rgb;
	float edge = exp(-w * w * 900.0) * life * smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.9, UV.x);
	vec3 col = bg * (1.0 + 0.15 * (1.0 - w) * life) + vec3(1.0, 0.97, 0.92) * edge * 1.6;
	ALBEDO = col;
	ALPHA = clamp((1.0 - w) * 1.5, 0.0, 1.0) * life;
}
