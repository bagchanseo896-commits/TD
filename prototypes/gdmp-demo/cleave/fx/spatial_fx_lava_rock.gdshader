// PROTOTYPE - NOT FOR PRODUCTION
// The meteor: a lumpy dark rock (noise pushes its surface in and out) split by glowing lava cracks, with a burning
// rim where it turns away from the eye.
shader_type spatial;
#include "res://cleave/fx/noise.gdshaderinc"

uniform float heat = 1.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
	float n = fbm3(VERTEX * 1.6);
	VERTEX += NORMAL * (n - 0.5) * 0.45;
}

void fragment() {
	float n = fbm3(lp * 3.2);
	float cracks = smoothstep(0.07, 0.0, abs(n - 0.5));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = vec3(0.08, 0.065, 0.06) * (0.6 + n);
	ROUGHNESS = 0.92;
	EMISSION = (fire_ramp(0.7 + cracks * 0.5) * cracks * 7.0 + vec3(1.0, 0.35, 0.06) * rim * 3.5) * heat;
}
