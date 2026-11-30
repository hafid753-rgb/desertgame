// Streaming ink ribbons off the shadow figures: a dry brush dragged along the
// path. UV.x across (0..1), UV.y along (0 = head, 1 = tail), COLOR.a = life.
// Bristle fibres run along the stroke; the edges and the tail break up.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.045, 0.043, 0.05, 1.0);
uniform vec4 wash : source_color = vec4(0.24, 0.24, 0.26, 1.0);
uniform float form = 1.0;

float hash(float x) { return fract(sin(x * 91.7) * 43758.5453); }
float vn(float x) { float i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float fib = floor(UV.x * 18.0);
	// each bristle runs out of ink at its own length
	float run = 0.55 + 0.45 * hash(fib + 1.3);
	float bristle = step(UV.y, run * COLOR.a + 0.05) * step(0.18, hash(fib + 7.1) + 0.3 * (1.0 - UV.y));
	float edge = 1.0 - smoothstep(0.7, 1.0, x + (vn(UV.y * 12.0 + fib) - 0.5) * 0.4);
	vec3 col = mix(ink.rgb, wash.rgb, (1.0 - bristle) * 0.6 + vn(UV.y * 30.0 + fib * 3.0) * 0.15);
	ALBEDO = col;
	ALPHA = edge * max(bristle, 0.35 * (1.0 - UV.y));
	ALPHA *= step(1.0 - form, hash(fib + 3.3) * 0.9 + 0.05);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
