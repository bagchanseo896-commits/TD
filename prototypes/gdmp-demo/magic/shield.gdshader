shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Fresnel bubble with moving hex-ish bands.
uniform vec3 tint : source_color = vec3(0.35, 0.7, 1.0);

void fragment() {
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	float bands = 0.5 + 0.5 * sin(UV.y * 60.0 - TIME * 4.0);
	ALBEDO = tint * (f * 2.5 + bands * 0.08);
	ALPHA = clamp(f + 0.05, 0.0, 1.0);
}
