shader_type spatial;
// Car windows: you can see in, through whatever dust has settled on them.
render_mode cull_back, depth_draw_always;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float dust = 0.5;
uniform vec3 tint : source_color = vec3(0.035, 0.05, 0.052);
uniform vec3 dust_color : source_color = vec3(0.72, 0.57, 0.41);
varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float g = texture(noise, UV * 0.9).r * 0.5 + texture(noise, UV * 4.0 + 0.3).r * 0.5;
	float wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float run = texture(noise, vec2(UV.x * 5.0, UV.y * 0.35)).r;
	float d = clamp(dust * (0.42 + 0.30 * smoothstep(0.25, 0.8, g) + 0.45 * smoothstep(0.15, 0.65, UV.y) + 0.35 * wn) * (0.72 + 0.4 * smoothstep(0.35, 0.65, run)), 0.0, 0.93);
	ALBEDO = mix(tint, dust_color * 0.85, d);
	ROUGHNESS = mix(0.06, 0.85, d);
	SPECULAR = 0.6;
	ALPHA = clamp(0.42 + d * 0.75, 0.0, 1.0);
}
