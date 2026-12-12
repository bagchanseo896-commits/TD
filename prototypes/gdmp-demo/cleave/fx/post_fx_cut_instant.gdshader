// PROTOTYPE - NOT FOR PRODUCTION
// The Cleave's instant, ported from "Small Magic" by Patch (MIT), v2.2.1 src/page.js (licence:
// cleave/LICENSE-small-magic-MIT.txt). Beats of whole thirtieths of a second (mode): 1 the day in two colours,
// indigo and gold, light spilling from the line; 2 a blink of light, what is dark kept as indigo (hatched where half
// dark); 3 the dark: the world in indigo, edged in gold, slivers of gold thrown off the line and a burst of rays.
// (Small Magic also parts the picture along the line and writes rings after; those are left out here.)
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 cut_line = vec4(0.2, 0.5, 0.8, 0.5);   // a.xy, b.xy in screen uv
uniform float mode = 0.0;
uniform float ky = 0.0;      // how far through its beat (slivers fly out with it)
uniform float frame = 0.0;   // which thirtieth: every ray and sliver new each beat
uniform vec2 size = vec2(1280.0, 720.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float luma(vec2 uv) { return dot(textureLod(screen_tex, uv, 0.0).rgb, vec3(0.3, 0.59, 0.11)); }

void fragment() {
	vec2 at = SCREEN_UV;
	vec3 c = textureLod(screen_tex, at, 0.0).rgb;
	if (mode < 0.5) {
		COLOR = vec4(c, 0.0);
	} else {
		float asp = size.x / size.y;
		vec2 asp0 = vec2(asp, 1.0);
		vec2 cA = cut_line.xy, cAB = (cut_line.zw - cut_line.xy) * asp0, cP = (at - cA) * asp0;
		vec3 kINDIGO = vec3(0.055, 0.04, 0.12), kVIOLET = vec3(0.3, 0.22, 0.5), kGOLD = vec3(0.96, 0.84, 0.56), kLIGHT = vec3(1.0, 0.97, 0.88);
		float lum = dot(c, vec3(0.299, 0.587, 0.114)), fs = frame, fo = floor(frame);
		vec2 px = 1.6 / size;
		float l1 = luma(at + vec2(px.x, 0.0)), l2 = luma(at - vec2(px.x, 0.0)), l3 = luma(at + vec2(0.0, px.y)), l4 = luma(at - vec2(0.0, px.y));
		float lines = smoothstep(0.3, 0.6, abs(l1 - l2) + abs(l3 - l4));
		vec2 ld = normalize(cAB + vec2(1e-5)), ln = vec2(-ld.y, ld.x);
		float sd = dot(cP, ln), hh = dot(cP, ld) / max(length(cAB), 1e-4), win = 1.0 - smoothstep(0.0, 0.45, max(-hh, hh - 1.0));
		float core = (1.0 - smoothstep(0.0022, 0.006, abs(sd))) * win;
		float sliver = 0.0;
		for (int i = 0; i < 22; i++) {
			float fi = float(i), re = mod(fi, 2.0) > 0.5 ? fo * 1.7 : 0.0, h1 = hash(vec2(fi, 3.3 + re)), h2 = hash(vec2(fi, 8.1 + re)), sgn = h2 < 0.5 ? -1.0 : 1.0;
			vec2 pc = cAB * (0.04 + 0.92 * h1) + ln * sgn * (0.006 + (0.02 + 0.2 * fract(h2 * 7.0) * fract(h2 * 7.0)) * ky) + ld * (hash(vec2(fi, 12.7)) - 0.5) * 0.05 * ky;
			float tilt = (hash(vec2(fi, 5.5)) - 0.5) * 1.1 + sgn * 0.3 * ky + (hash(vec2(fi, fs)) - 0.5) * 0.25;
			vec2 dr = ld * cos(tilt) + ln * sin(tilt), q = cP - pc;
			float x = dot(q, dr), y = dot(q, vec2(-dr.y, dr.x)), len = 0.02 + 0.075 * hash(vec2(fi, 6.6)), wid = 0.002 + 0.0042 * hash(vec2(fi, 7.7));
			if (mod(fi, 5.0) > 3.5) sliver = max(sliver, max(step(abs(x) / (len * 0.55) + abs(y) / (wid * 0.7), 1.0), step(abs(y) / (len * 0.55) + abs(x) / (wid * 0.7), 1.0)));
			else sliver = max(sliver, step(abs(x) / len + abs(y) / wid, 1.0));
		}
		vec2 bq = cP - cAB * 0.5; float br = length(bq), ba = atan(dot(bq, ln), dot(bq, ld) + 1e-6), bt = ba / 6.2832 * 120.0 + hash(vec2(fo, 7.0));
		float rid = floor(bt), rh = hash(vec2(rid, fo + 9.0)), rr = (0.04 + 0.62 * rh * rh) * (0.22 + 0.78 * abs(cos(ba))) * (0.75 + 0.45 * ky);
		float burst = step(0.004, br) * step(br, rr) * step(0.3, rh) * step(abs(fract(bt) - 0.5) * 2.0, (0.25 + 0.6 * hash(vec2(rid, 3.0))) * (1.0 - br / rr));
		burst = max(burst, exp(-br / 0.016));
		if (mode < 1.5) {
			float tone = smoothstep(0.2, 0.26, lum) + smoothstep(0.55, 0.62, lum);
			c = tone < 1.0 ? mix(kINDIGO, kVIOLET, tone) : mix(kVIOLET, kGOLD, tone - 1.0);
			c = mix(c, kINDIGO * 0.7, lines * 0.45);
			float ray = 0.75 + 0.25 * step(0.5, hash(vec2(floor(hh * 70.0), 2.0 + fs)));
			c = mix(c, kLIGHT, exp(-abs(sd) / ((0.012 + 0.07 * ky) * ray)) * win * 0.9);
			c = mix(c, vec3(1.0), core);
		} else if (mode < 2.5) {
			float after = step(0.6, ky), d0 = after > 0.5 ? 0.23 : 0.31, d1 = after > 0.5 ? 0.36 : 0.47;
			float fha = 0.9 + 1.4 * hash(vec2(fo, 6.0)), fhatch = step(0.5, fract((FRAGCOORD.x * cos(fha) + FRAGCOORD.y * sin(fha)) * (1080.0 / size.y) / 6.0));
			float shade = 1.0 - smoothstep(d0, d0 + 0.03, lum), half_ = (1.0 - smoothstep(d1, d1 + 0.03, lum)) * fhatch;
			c = mix(kLIGHT, kINDIGO, max(shade, half_ * 0.85));
			c = mix(c, mix(kINDIGO, kVIOLET, 0.35), lines * (after > 0.5 ? 0.35 : 0.6) * (1.0 - shade));
			c = mix(c, kINDIGO, max(max(sliver, core), after * burst * 0.9));
		} else {
			float odd = mod(fo, 2.0), edges = smoothstep(0.15, 0.4, abs(l1 - l2) + abs(l3 - l4));
			c = mix(vec3(0.02, 0.014, 0.05), kVIOLET * (0.48 + 0.26 * hash(vec2(fo, 4.0))), smoothstep(0.1, 0.8, lum));
			if (odd < 0.5) c = mix(c, kGOLD * 0.9, edges * 0.8);
			else {
				float th = 0.36 + 0.2 * hash(vec2(fo, 5.0)), ha = 0.5 + 2.2 * hash(vec2(fo, 6.0));
				float hatch = step(0.4, fract((FRAGCOORD.x * cos(ha) + FRAGCOORD.y * sin(ha)) * (1080.0 / size.y) / 5.5));
				vec2 hu = at * asp0, hv = vec2(dot(hu, vec2(cos(ha), sin(ha))), dot(hu, vec2(-sin(ha), cos(ha))));
				float srow = floor(hv.y * 30.0 + fo * 2.7), scol = floor(hv.x * 2.4 + hash(vec2(srow, fo)) * 7.0), sx = fract(hv.x * 2.4 + hash(vec2(srow, fo)) * 7.0);
				float strip = step(0.68, hash(vec2(scol, srow) + fo)) * step(abs(fract(hv.y * 30.0 + fo * 2.7) - 0.5) * 2.0, 4.0 * sx * (1.0 - sx));
				c = mix(c, kGOLD * 0.88, smoothstep(th, th + 0.03, lum) * hatch * strip * 0.85);
				c = mix(c, kGOLD * 0.9, edges * 0.3);
			}
			c += kGOLD * exp(-abs(sd) / (0.018 + 0.03 * hash(vec2(fo, 8.0)))) * win * 0.35;
			c = mix(c, kLIGHT, max(max(sliver, core), burst));
		}
		COLOR = vec4(c, 1.0);
	}
}
