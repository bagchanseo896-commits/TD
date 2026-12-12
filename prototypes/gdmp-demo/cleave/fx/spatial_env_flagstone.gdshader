// PROTOTYPE - NOT FOR PRODUCTION
// Arena floor: old flagstones in staggered rows (world space, so the 80 m plane needs no UVs), dark grout,
// colour and roughness varied by noise, patches of moss.
shader_type spatial;
#include "res://cleave/fx/noise.gdshaderinc"

uniform vec3 stone_color : source_color = vec3(0.2, 0.19, 0.21);
uniform vec3 moss_color : source_color = vec3(0.07, 0.1, 0.055);
uniform float tile = 1.6;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = wpos.xz;
	vec2 q = w / tile;
	q.x += step(1.0, mod(floor(q.y), 2.0)) * 0.5;   // every other row shifted half a stone
	vec2 f = fract(q);
	vec2 id = floor(q);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float wobble = (vnoise2(w * 6.0) - 0.5) * 0.03;
	float grout = smoothstep(0.018, 0.045, edge + wobble);
	float n = fbm2(w * 1.4);
	float tv = h21(id);
	vec3 c = stone_color * (0.7 + 0.55 * tv) * (0.75 + 0.5 * n);
	c *= 0.85 + 0.3 * smoothstep(0.0, 0.25, edge);   // stone edges worn darker
	c = mix(c * 0.25, c, grout);
	float moss = smoothstep(0.58, 0.78, fbm2(w * 0.22 + 7.0));
	c = mix(c, moss_color * (0.7 + 0.6 * n), moss * 0.7);
	float cracks = smoothstep(0.02, 0.0, abs(fbm2(w * 0.9 + id * 3.1) - 0.5));
	c *= 1.0 - cracks * 0.5;
	ALBEDO = c;
	ROUGHNESS = mix(0.98, 0.72, grout * (1.0 - moss) * n);
	SPECULAR = 0.3;
}
