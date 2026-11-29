// Smooth stylized foliage for the journey (no textures, no pixel art): leaf
// geometry coloured by vertex colour, soft wrap lighting, warm backlight
// translucency when the sun is behind the leaves, and sway from the shared
// wind field (autoload Wind -> global wind_* uniforms). COLOR.a carries the
// sway weight (0 at the trunk, 1 at leaf tips).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform float wind_gust;
global uniform float wind_gust_freq;
global uniform float wind_time;

uniform float sway = 0.18;
uniform float flutter = 0.05;
uniform vec4 backlight : source_color = vec4(0.95, 0.85, 0.35, 1.0);

varying float v_tip;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = COLOR.a;
	v_tip = w;
	float phase = dot(wp.xz, wind_dir) * 0.12 - wind_time * 1.3;
	float gust = 0.6 + 0.4 * sin(wind_time * wind_gust_freq * 6.2831 + wp.x * 0.05) * wind_gust;
	vec2 bend = wind_dir * (sin(phase) * 0.5 + 0.7) * gust * wind_strength * sway * w * w;
	float fl = sin(wind_time * 9.0 + wp.x * 3.1 + wp.z * 2.7) * flutter * w;
	vec3 local_bend = (inverse(MODEL_MATRIX) * vec4(bend.x, -0.25 * length(bend), bend.y, 0.0)).xyz;
	VERTEX += local_bend + NORMAL * fl;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	BACKLIGHT = backlight.rgb * 0.35 * v_tip;
}
