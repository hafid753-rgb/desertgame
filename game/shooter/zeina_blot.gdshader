shader_type spatial;
// The soft shade under a piece of furniture (its real shadow is not drawn
// indoors): darkest in the middle, gone at the rim. COLOR.a: how dark.
render_mode unshaded, shadows_disabled, depth_draw_never, fog_disabled;

void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	float r = pow(pow(q.x, 3.2) + pow(q.y, 3.2), 1.0 / 3.2);
	ALBEDO = vec3(0.035, 0.028, 0.022);
	ALPHA = (1.0 - smoothstep(0.55, 1.0, r)) * COLOR.a;
}
