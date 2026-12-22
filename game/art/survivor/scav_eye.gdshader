shader_type spatial;
render_mode blend_premul_alpha, depth_draw_always, cull_back, specular_schlick_ggx;
// The white of the eye, and over the iris a clear cornea that only shines.

uniform sampler2D colour : source_color, repeat_disable, filter_linear_mipmap_anisotropic;

void fragment() {
	vec4 c = texture(colour, UV);
	float lid = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = c.rgb * c.a;
	ALPHA = clamp(c.a, 0.02, 1.0);
	PREMUL_ALPHA_FACTOR = 1.0;
	ROUGHNESS = mix(0.04, 0.16, c.a);
	SPECULAR = 0.55;
	METALLIC = 0.0;
}
