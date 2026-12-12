// PROTOTYPE - NOT FOR PRODUCTION
// A star as a camera-facing flare: white-hot core, soft halo, four long spikes and four short ones turning slowly,
// twinkling. Used on a 1x1 quad; the node's scale sets its size.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.75, 0.85, 1.0, 1.0);
uniform float energy = 4.0;
uniform float alpha = 1.0;

void vertex() {
	// face the camera, keep the node's scale
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = TIME * 0.4;
	vec2 q = vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y);
	float core = exp(-r * r * 90.0);
	float halo = exp(-r * 4.5) * 0.35 + exp(-r * 14.0) * 0.5;
	float spikes = exp(-abs(q.x) * 70.0) * exp(-abs(q.y) * 2.6) + exp(-abs(q.y) * 70.0) * exp(-abs(q.x) * 2.6);
	vec2 dq = vec2(q.x + q.y, q.x - q.y) * 0.7071;
	spikes += (exp(-abs(dq.x) * 90.0) * exp(-abs(dq.y) * 7.0) + exp(-abs(dq.y) * 90.0) * exp(-abs(dq.x) * 7.0)) * 0.5;
	float twinkle = 0.85 + 0.15 * sin(TIME * 9.0) + 0.08 * sin(TIME * 23.0);
	vec3 col = tint.rgb * (halo + spikes * 0.9) + vec3(1.0) * core * 2.5;
	float edge = 1.0 - smoothstep(0.8, 1.0, r);
	ALBEDO = col * energy * twinkle * alpha * edge;
	ALPHA = 1.0;
}
