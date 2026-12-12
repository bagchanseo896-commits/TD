// PROTOTYPE - NOT FOR PRODUCTION
// The moon as a thing that can be taken: a pale disc with dark seas and craters, its edge dimmed, in a halo that grows
// when a raised palm calls it. Drawn on a camera-facing quad (UV 0..1); the disc is radius 0.3 of it.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://cleave/fx/noise.gdshaderinc"
uniform float energy = 1.6;
uniform float halo = 0.0;
uniform float burn = 0.0;   // 0 pale, 1 burning (falling)
uniform float spin = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, length(MODEL_MATRIX[2].xyz), 0), vec4(0, 0, 0, 1));
}
void fragment() {
	vec2 c = (UV - 0.5) / 0.3;
	float r = length(c);
	float cs = cos(spin), sn = sin(spin);
	vec2 p = mat2(vec2(cs, -sn), vec2(sn, cs)) * c;
	float z = sqrt(max(1.0 - r * r, 0.0));
	vec3 n = vec3(p, z);
	float seas = smoothstep(0.45, 0.62, fbm3(n * 2.2 + vec3(4.0)));
	float craters = fbm3(n * 9.0);
	vec3 surf = vec3(1.0, 0.97, 0.9) * (0.72 + 0.28 * craters) * mix(1.0, 0.68, seas) * (0.55 + 0.45 * z);
	vec3 hot = mix(vec3(1.0, 0.45, 0.12), vec3(1.0, 0.85, 0.5), craters) * (0.8 + 0.6 * (1.0 - z));
	surf = mix(surf, hot, burn);
	float disc = smoothstep(1.0, 0.97, r);
	float glow = exp(-max(r - 1.0, 0.0) * (5.0 - 3.0 * halo)) * (1.0 - disc) * (0.35 + 0.9 * halo);
	float ring = exp(-pow((r - 1.45 - 0.2 * halo) * 6.0, 2.0)) * 0.25 * halo;
	vec3 gc = mix(vec3(0.55, 0.65, 1.0), vec3(1.0, 0.5, 0.2), burn);
	vec3 col = surf * disc * energy + gc * (glow + ring) * energy * 0.6;
	ALBEDO = col * smoothstep(1.66, 1.3, r);
}