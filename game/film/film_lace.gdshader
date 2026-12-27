shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, blend_mix, depth_test_disabled, depth_draw_never, shadows_disabled;
// Leaves and twigs as the moon sees them: how much of its light each spot stops | how high that hangs
uniform bool u_card = false;                       // the journey's thorn trees: a card is a handful of twigs
varying float near_; varying float dry;
void vertex() { near_ = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; dry = INSTANCE_CUSTOM.y; }
void fragment() {
	float a = 1.0;
	if (u_card) { vec2 q = vec2(UV.x - 0.5, 1.0 - UV.y); float r = length(q); float th = abs(atan(q.x, max(q.y, 1e-4))); a = (1.0 - smoothstep(0.62, 0.98, r)) * smoothstep(0.0, 0.16, r) * (1.0 - smoothstep(0.62, 0.95, th)) * mix(0.55, 0.30, dry); }
	ALBEDO = vec3(1.0, near_, 0.0); ALPHA = a;
}
