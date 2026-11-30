// Zawba'a funnel shell: a translucent sheet of streaming sand. It turns at
// the core's solid-body angular speed omega = Gamma / (2 pi R^2) and its
// streaks climb at the helix angle atan(updraft / v_max), so what you see
// rotates and rises exactly like the particle field inside it. Painterly:
// streaks are knife strokes, alpha thins toward the edges (seen edge-on the
// sheet is denser, like a real dust column).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform float omega = 7.9;          // rad/s, set from gamma / (2 pi R^2)
uniform float helix = 0.66;         // rad, atan(updraft / v_max)
uniform vec4 sand_lit : source_color = vec4(0.98, 0.84, 0.62, 1.0);
uniform vec4 sand_shade : source_color = vec4(0.70, 0.48, 0.34, 1.0);
uniform float opacity = 0.75;
global uniform vec3 paint_sun_dir;

varying vec3 v_n;
varying float v_h;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_h = UV.y;
}

void fragment() {
	// UV.x = angle round the funnel (0..1), UV.y = height (0 ground .. 1 top)
	float ang = UV.x * 6.2831853 - TIME * omega;
	float hgt = UV.y * 7.0;
	// helix coordinate: streaks climb at the helix angle
	float u = ang * 1.2 + hgt * tan(helix);
	float streak = vnoise(vec2(u * 3.0, hgt * 0.8 - TIME * 0.6));
	float knife = step(0.45, vnoise(vec2(floor(u * 5.0), floor(hgt * 2.0))));
	float a = mix(0.35, 1.0, streak) * mix(0.75, 1.0, knife);
	// thicker toward the ground and the rim of the silhouette
	float rim = 1.0 - abs(dot(normalize(v_n), normalize(VIEW)));
	a *= mix(0.45, 1.0, rim) * mix(1.0, 0.55, UV.y) * smoothstep(0.0, 0.08, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y));
	float lit = clamp(dot(normalize(v_n), normalize(paint_sun_dir)) * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = mix(sand_shade.rgb, sand_lit.rgb, lit * 0.8 + streak * 0.2);
	ALPHA = clamp(a * opacity, 0.0, 1.0);
}
