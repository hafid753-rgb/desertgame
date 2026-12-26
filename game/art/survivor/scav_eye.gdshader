shader_type spatial;
render_mode blend_premul_alpha, depth_draw_always, cull_back, specular_schlick_ggx;
// The white of the eye, and over the iris a clear cornea that only shines.

uniform sampler2D colour : source_color, repeat_disable, filter_linear_mipmap_anisotropic;

void fragment() {
	vec4 c = texture(colour, UV);
	float lid = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// (the white of an eye is no paper: grey, and in the lids' shade above and at the corners)
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float shade = mix(0.42, 0.78, smoothstep(0.55, -0.35, up)) * mix(0.55, 1.0, smoothstep(0.25, 0.80, lid));
	ALBEDO = c.rgb * c.a * shade;
	ALPHA = clamp(c.a, 0.02, 1.0);
	PREMUL_ALPHA_FACTOR = 1.0;
	ROUGHNESS = mix(0.04, 0.16, c.a);
	SPECULAR = 0.55;
	METALLIC = 0.0;
}
