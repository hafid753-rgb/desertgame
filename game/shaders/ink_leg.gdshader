// The crawler's legs: solid ink strokes (a loaded brush, not a dry one), the
// edge broken a little by the bristles, the tips slightly translucent wash.
// UV.x across the stroke, UV.y along it.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.045, 0.043, 0.05, 1.0);
uniform vec4 wash : source_color = vec4(0.16, 0.16, 0.18, 1.0);
uniform float form = 1.0;

float hash(float x) { return fract(sin(x * 91.7) * 43758.5453); }
float vn(float x) { float i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float edge = 1.0 - smoothstep(0.78, 1.0, x + (vn(UV.y * 22.0 + UV.x * 3.0) - 0.5) * 0.25);
	ALBEDO = mix(ink.rgb, wash.rgb, smoothstep(0.55, 1.0, x) * 0.5);
	ALPHA = edge * step(1.0 - form, hash(floor(UV.y * 9.0) + 1.7) * 0.9 + 0.05);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
