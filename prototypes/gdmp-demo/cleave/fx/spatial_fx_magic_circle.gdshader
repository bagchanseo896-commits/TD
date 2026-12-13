// PROTOTYPE - NOT FOR PRODUCTION
// The magic circle, ported from "Small Magic" by Patch (MIT), v2.2.1 src/sigil.js (licence: cleave/LICENSE-small-magic-MIT.txt).
// From the rim inward: a broad ring and a fine one with dial marks between; a band of runes; a broken ring; a figure
// with a star through it and a roundel holding a rune at each corner; a rosette of arcs; a smaller band of runes going
// the other way; a small figure; a bright heart. Written from the rim inward, each part drawn round by a bright point.
// Small Magic reads its runes from a painted atlas; here each rune is made of strokes picked by a hash (our own).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform float energy = 3.0;
uniform float alpha = 1.0;
uniform float reveal = 1.0;
uniform float rot = 0.0;
uniform float sides = 6.0;
uniform float seed = 1.0;
uniform float glyphs = 28.0;
uniform float flash = 0.0;

float hsh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float sd_seg(vec2 p, vec2 a, vec2 b) { vec2 pa = p - a, ba = b - a; float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0); return length(pa - ba * h); }

// a rune in a unit cell: three or four strokes between the points of a 3x3 grid
float sgGlyph(float id, vec2 uv) {
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return 0.0;
	float g = mod(floor(id), 32.0) + seed * 3.0;
	vec2 lp = uv - 0.5;
	float d = 9.0;
	for (int k = 0; k < 4; k++) {
		float fk = float(k);
		if (k == 3 && hsh(vec2(g, 9.0)) < 0.5) continue;
		int i1 = int(hsh(vec2(g * 1.3, fk * 3.1)) * 8.999);
		int i2 = int(hsh(vec2(g * 1.7, fk * 5.3 + 1.0)) * 8.999);
		if (i1 == i2) i2 = (i2 + 4) % 9;
		vec2 a = vec2(float(i1 % 3) - 1.0, float(i1 / 3) - 1.0) * vec2(0.26, 0.36);
		vec2 b = vec2(float(i2 % 3) - 1.0, float(i2 / 3) - 1.0) * vec2(0.26, 0.36);
		d = min(d, sd_seg(lp, a, b));
	}
	return 1.0 - smoothstep(0.045, 0.09, d);
}
float sgLine(float d, float w, float px) { float ww = max(w, px * 0.75); return (1.0 - smoothstep(ww - px * 0.75, ww + px * 0.75, d)) * min(1.0, w / ww); }
float sigil(vec2 c, float sides_, float turn, float written, float px) {
	float r = length(c);
	if (r > 1.0 || written <= 0.0) return 0.0;
	float a = atan(c.y, c.x + 1e-7), seg = 6.2832 / sides_, I = 0.0;
	I += sgLine(abs(r - 0.972), 0.02, px) + sgLine(abs(r - 0.9), 0.006, px);
	float ta = (a + turn * 0.3) / 6.2832 * 96.0;
	I += sgLine(abs(fract(ta) - 0.5) / 96.0 * 6.2832 * r, 0.004, px) * step(0.908, r) * step(r, 0.927 + 0.022 * step(mod(floor(ta), 8.0), 0.5));
	float k1 = (a + turn) / 6.2832 * 22.0;
	I += sgGlyph(floor(k1) * 5.0 + 3.0, vec2(fract(k1) * 1.16 - 0.08, (r - 0.757) / 0.13));
	I += sgLine(abs(r - 0.742), 0.006, px);
	I += sgLine(abs(r - 0.705), 0.005, px) * step(0.36, fract((a - turn * 0.6) / 6.2832 * 30.0));
	float a2 = a - turn * 0.7, f = floor(a2 / seg + 0.5), al = a2 - f * seg, am = a2 + seg * 0.5; am -= floor(am / seg + 0.5) * seg;
	float dR = length(r * vec2(cos(al), sin(al)) - vec2(0.66, 0.0)), clear = smoothstep(0.088, 0.1, dR) * step(r, 0.672);
	I += sgLine(abs(r * cos(am) - 0.66 * cos(seg * 0.5)), 0.006, px) * clear;
	float star = 9.0, rose = 9.0;
	for (int j = -1; j <= 1; j++) {
		float aj = al + float(j) * seg; vec2 p = r * vec2(cos(aj), sin(aj));
		if (sides_ > 3.5) star = min(star, abs(p.x - 0.66 * cos(seg)) + step(seg, abs(aj)) * 9.0);
		rose = min(rose, abs(length(p - vec2(0.33, 0.0)) - 0.33));
	}
	if (sides_ < 3.5) star = abs(r * cos(al) - 0.66 * cos(seg * 0.5));
	I += sgLine(star, 0.005, px) * clear * 0.9 + sgLine(rose, 0.004, px) * clear * step(0.37, r) * 0.55;
	vec2 q = r * vec2(cos(al), sin(al)) - vec2(0.66, 0.0);
	I += sgLine(abs(dR - 0.088), 0.006, px) + sgGlyph(f * 7.0 + 11.0, vec2(q.y, q.x) / 0.125 + 0.5) * step(dR, 0.08);
	I += sgLine(abs(r - 0.36), 0.007, px) + sgLine(abs(r - 0.335), 0.004, px) + sgLine(abs(r - 0.225), 0.005, px);
	float k2 = (a - turn * 1.3) / 6.2832 * 12.0;
	I += sgGlyph(floor(k2) * 3.0 + 17.0, vec2(fract(k2) * 1.2 - 0.1, (r - 0.238) / 0.088));
	float a3 = a + turn * 1.1 + seg * 0.5; a3 -= floor(a3 / seg + 0.5) * seg;
	I += sgLine(abs(r * cos(a3) - 0.2 * cos(seg * 0.5)), 0.005, px) * step(r, 0.205);
	I += (1.0 - smoothstep(0.035, 0.05, r)) * 1.5 + sgLine(abs(r - 0.085), 0.004, px);
	float zone = r > 0.89 ? 0.0 : r > 0.69 ? 1.0 : r > 0.345 ? 2.0 : 3.0, pz = clamp(written * 4.6 - zone, 0.0, 1.0), af = fract(a / 6.2832 + 0.27 * zone + 0.5);
	return I * (step(af, pz) + (1.0 - step(1.0, pz)) * step(0.001, pz) * exp(-(af - pz) * (af - pz) * 1600.0) * 2.5);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float px = max(fwidth(c.x), 0.0008);
	float I = sigil(c, clamp(floor(sides), 3.0, 12.0), rot, reveal, px);
	if (I <= 0.0) discard;
	// crisp: white-hot lines tinted at their edge, no halo (Small Magic's look); bloom only on the brightest
	vec3 col = mix(tint.rgb, vec3(1.0), 0.45) * I * (0.12 + 0.3 * energy) * (1.0 + flash * 2.0);   // weak unless given energy: thin lines, not neon
	ALBEDO = col * alpha;
	ALPHA = 1.0;
}