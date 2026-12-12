// PROTOTYPE - NOT FOR PRODUCTION
// The outer sheath of the ki beam, on a cylinder (height 1 along Y, scaled to the beam's length): energy streaks
// running down it, a hot centre line where the cylinder faces the eye, soft edges.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://cleave/fx/noise.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.45, 1.0);
uniform float energy = 2.5;
uniform float len = 20.0;     // the beam's length in m (set every frame)
uniform float speed = 14.0;

void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	float along = UV.y * len;
	float streak = vnoise2(vec2(UV.x * 10.0, along * 0.7 - TIME * speed));
	streak = smoothstep(0.45, 1.0, streak);
	float swirl = vnoise2(vec2(UV.x * 4.0 + along * 0.25 - TIME * 3.0, along * 0.15));
	float body = pow(facing, 1.5);
	float core = pow(facing, 10.0);
	vec3 col = tint.rgb * energy * (body * (0.35 + 0.5 * swirl) + streak * body * 1.3) + vec3(1.0, 0.95, 0.9) * core * 1.5;
	ALBEDO = col;
	ALPHA = 1.0;
}
