// A sheet of ground fog (the oasis fog bank). Soft noise density drifting
// slowly (the wind has dropped: only convection moves it), fading toward the
// top and the sides, soft where it meets geometry (depth fade) so it never
// shows a hard line through the sand or the palms.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform vec4 tint : source_color = vec4(0.86, 0.8, 0.82, 1.0);
uniform float density = 0.0;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV * vec2(4.0, 1.5) + vec2(TIME * 0.03 + seed, -TIME * 0.015);
	float n = vnoise(uv) * 0.55 + vnoise(uv * 2.3 + 4.0) * 0.3 + vnoise(uv * 5.1 + 9.0) * 0.15;
	float shape = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x) * smoothstep(0.0, 0.65, 1.0 - UV.y) * smoothstep(0.0, 0.05, UV.y);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 wp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene_z = -wp.z / wp.w;
	float soft = clamp((scene_z - (-VERTEX.z)) / 1.5, 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = clamp(density * shape * (0.35 + n * 0.9) * soft, 0.0, 0.92);
}
