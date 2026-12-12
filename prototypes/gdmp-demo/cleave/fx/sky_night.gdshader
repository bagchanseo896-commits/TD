// PROTOTYPE - NOT FOR PRODUCTION
// Night sky for the arena: deep blue-violet to a dim horizon, two layers of stars, a faint band of nebula and a
// moon. `danger` reddens it all (the meteor coming). No TIME here, so the radiance map is not redrawn every frame.
shader_type sky;
#include "res://cleave/fx/noise.gdshaderinc"

uniform vec3 top_color : source_color = vec3(0.012, 0.014, 0.045);
uniform vec3 horizon_color : source_color = vec3(0.09, 0.06, 0.16);
uniform vec3 ground_color : source_color = vec3(0.02, 0.018, 0.03);
uniform vec3 day_ground : source_color = vec3(0.22, 0.22, 0.26);
uniform vec3 nebula_color : source_color = vec3(0.35, 0.18, 0.55);
uniform vec3 moon_dir = vec3(-0.45, 0.42, -0.79);
uniform float danger = 0.0;
uniform float moon_k = 1.0;          // the moon in the sky: 0 when it has been taken down
uniform float day = 0.0;             // 0 night .. 1 full day
uniform float dusk = 0.0;            // warm low light at dawn and dusk
uniform vec3 sun_dir = vec3(0.3, -0.5, 0.8);
uniform vec3 day_top : source_color = vec3(0.16, 0.36, 0.78);
uniform vec3 day_horizon : source_color = vec3(0.62, 0.76, 0.94);
uniform vec3 dusk_horizon : source_color = vec3(1.0, 0.46, 0.24);
uniform vec3 dusk_top : source_color = vec3(0.2, 0.16, 0.38);

float star_layer(vec3 d, float scale, float density, float size) {
	vec3 sp = d * scale;
	vec3 cell = floor(sp);
	vec3 f = fract(sp) - 0.5;
	float h = h31(cell);
	if (h < density) {
		return 0.0;
	}
	vec3 off = vec3(h31(cell + 1.7), h31(cell + 4.1), h31(cell + 8.3)) - 0.5;
	float dist = length(f - off * 0.6);
	float bright = (h - density) / (1.0 - density);
	return smoothstep(size, 0.0, dist) * (0.4 + 0.6 * bright);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	float up = smoothstep(-0.02, 0.55, h);
	vec3 col = mix(horizon_color, top_color, up);
	vec3 sd = normalize(sun_dir);
	float toward = 0.5 + 0.5 * dot(normalize(vec3(d.x, 0.0, d.z) + 1e-5), normalize(vec3(sd.x, 0.0, sd.z) + 1e-5));
	col = mix(col, mix(dusk_horizon * (0.5 + 0.7 * toward), dusk_top, up), dusk);
	col = mix(col, mix(day_horizon, day_top, up), day);
	float night = 1.0 - max(day, dusk * 0.7);
	// a band of nebula slanting across the sky
	float band = exp(-pow(dot(d, normalize(vec3(0.35, 0.25, 0.9))) * 3.2, 2.0));
	float neb = fbm3(d * 3.5 + vec3(3.0, 1.0, 7.0));
	col += night * nebula_color * band * smoothstep(0.35, 0.85, neb) * 0.55 * smoothstep(-0.05, 0.2, h);
	col += night * vec3(0.2, 0.3, 0.6) * band * smoothstep(0.55, 0.95, fbm3(d * 9.0)) * 0.25 * smoothstep(0.0, 0.2, h);
	// stars, more and brighter up high, fewer by the horizon haze
	float stars = star_layer(d, 140.0, 0.93, 0.18) + star_layer(d, 60.0, 0.975, 0.22) * 1.6;
	col += night * night * vec3(0.85, 0.9, 1.0) * stars * 1.6 * smoothstep(0.02, 0.3, h) * (0.6 + 0.8 * band);
	// moon and its glow
	vec3 md = normalize(moon_dir);
	float mc = dot(d, md);
	float disc = smoothstep(0.9993, 0.9996, mc);
	float crater = fbm3(d * 160.0);
	col += moon_k * vec3(1.0, 0.95, 0.85) * disc * (0.8 + 0.4 * crater) * mix(2.5, 0.6, day);
	col += moon_k * night * (vec3(0.5, 0.55, 0.8) * pow(max(mc, 0.0), 220.0) * 0.6 + vec3(0.25, 0.25, 0.45) * pow(max(mc, 0.0), 18.0) * 0.12);
	// the sun and its glare
	float sc = dot(d, sd);
	col += max(day, dusk) * (vec3(1.0, 0.95, 0.85) * smoothstep(0.9990, 0.9994, sc) * 6.0 + mix(vec3(1.0, 0.55, 0.3), vec3(1.0, 0.9, 0.75), day) * (pow(max(sc, 0.0), 300.0) * 1.2 + pow(max(sc, 0.0), 8.0) * 0.25));
	// below the horizon: dark land
	col = mix(col, mix(ground_color, day_ground, max(day, dusk * 0.4)), smoothstep(0.0, -0.04, h));
	// the meteor coming: the sky burns red
	col = mix(col, col * vec3(1.6, 0.5, 0.35) + vec3(0.22, 0.03, 0.01) * smoothstep(-0.1, 0.5, h), danger);
	COLOR = col;
}
