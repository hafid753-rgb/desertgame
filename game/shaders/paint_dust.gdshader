// Painterly sand cloud (owner's reference painting): the dust behind the
// board is a heap of knife-stroke dabs - ragged rectangles with dry-brush
// streaks - glowing cream-yellow when seen against the sun (forward
// scattering) and falling to warm ochre on the shaded side.
// Particle billboard: roll and seed from the instance id; COLOR from the
// particle colour ramp (alpha = life fade).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

global uniform vec3 paint_sun_dir;
global uniform vec4 paint_sun_col;
uniform vec4 lit_col : source_color = vec4(1.0, 0.9, 0.66, 1.0);
uniform vec4 shade_col : source_color = vec4(0.78, 0.52, 0.34, 1.0);
uniform float aspect = 1.7;
uniform float glow = 0.55;
uniform float near_fade = 2.5;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying float v_seed;
varying vec3 v_wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	v_seed = hash(vec2(float(INSTANCE_ID), 1.7));
	float s = length(MODEL_MATRIX[0].xyz);
	float roll = (v_seed - 0.5) * 0.9;
	vec2 v = VERTEX.xy * vec2(aspect, 1.0) * s;
	v = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll))) * v;
	vec3 c = MODEL_MATRIX[3].xyz;
	v_wpos = c;
	vec3 w = c + INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	vec2 uv = UV;
	float ex = abs(uv.x - 0.5) * 2.0 + (vnoise(vec2(uv.y * 5.0, v_seed * 31.0)) - 0.5) * 0.3;
	float ey = abs(uv.y - 0.5) * 2.0 + (vnoise(vec2(uv.x * 6.0, v_seed * 17.0)) - 0.5) * 0.25;
	float shape = 1.0 - smoothstep(0.82, 0.96, max(ex, ey));
	float streak = vnoise(vec2(uv.x * 2.5, uv.y * 16.0 + v_seed * 40.0));
	shape *= mix(0.7, 1.0, streak);
	// forward scattering: looking toward the sun the dust glows
	vec3 to_p = normalize(v_wpos - CAMERA_POSITION_WORLD);
	float fwd = pow(max(0.0, dot(to_p, normalize(paint_sun_dir))), 3.0);
	// upper part of each dab catches the light, the lower part is in shade
	float top = smoothstep(0.85, 0.2, uv.y) * 0.6 + 0.4 * v_seed;
	vec3 col = mix(shade_col.rgb, lit_col.rgb, clamp(top + fwd * 0.6, 0.0, 1.0));
	col *= COLOR.rgb;
	col += paint_sun_col.rgb * fwd * glow;
	col *= 0.94 + 0.12 * streak;
	ALBEDO = col;
	// soft against the sand, gone near the lens
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 wp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene_z = -wp.z / wp.w;
	float soft = clamp((scene_z - (-VERTEX.z)) / 0.6, 0.0, 1.0);
	ALPHA = clamp(shape * COLOR.a * soft * smoothstep(1.0, near_fade, -VERTEX.z), 0.0, 1.0);
}
