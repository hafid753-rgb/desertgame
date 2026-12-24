shader_type spatial;
// Smoke over a burnt window: UV.x -1..1 across, UV.y 0 at the opening's head,
// 1 where the tongue ends.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, shadows_disabled;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec4 mark;
varying vec3 wpos;

void vertex() {
	mark = CUSTOM0;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise, vec2(wpos.x + wpos.z, wpos.y * 0.45) * 0.23 + mark.g).r;
	float f = texture(noise, vec2(wpos.x - wpos.z, wpos.y) * 0.9).r;
	float x = abs(UV.x) / (0.62 + 0.30 * n - 0.20 * UV.y);
	float a = (1.0 - smoothstep(0.35, 1.05, x)) * (1.0 - smoothstep(0.15, 1.0, UV.y + (n - 0.5) * 0.7)) * smoothstep(-0.30, -0.02, UV.y);
	ALBEDO = vec3(0.022, 0.019, 0.017);
	ALPHA = clamp(a * (0.75 + 0.5 * f) * COLOR.r, 0.0, 0.93);
	ROUGHNESS = 0.97;
	SPECULAR = 0.1;
}
