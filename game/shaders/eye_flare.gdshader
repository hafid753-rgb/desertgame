// Flare of a jinn's eyes through the fog (owner: "a subtle flare like the
// sword's but a bit different"). The sword's flare is a diffraction grating
// (spectral spokes); this one is an anamorphic lens: a cylindrical element
// squeezes the image horizontally, so a point light spreads into a thin
// horizontal streak that falls off exponentially, plus a faint chromatic
// ring (lateral dispersion: red images a little wider than blue). Ember
// colour from a blackbody at ~1700 K. Two sources (the eyes).
shader_type canvas_item;
render_mode blend_add, unshaded;

uniform vec2 eye_a = vec2(0.5);
uniform vec2 eye_b = vec2(0.5);
uniform float aspect = 1.777;
uniform float intensity = 0.0;
uniform vec3 tint = vec3(1.0, 0.45, 0.15);
uniform float streak_len = 0.16;    // e-folding length, screen heights
uniform float core = 0.006;

vec3 one(vec2 uv, vec2 src) {
	vec2 p = (uv - src) * vec2(aspect, 1.0);
	float r = length(p);
	vec3 c = tint * exp(-r * r / (2.0 * core * core)) * 1.6;
	c += tint * (core * core * 3.0) / (r * r + core * core * 3.0) * 0.35;
	float streak = exp(-abs(p.x) / streak_len) * exp(-p.y * p.y / (2.0 * 0.0016 * 0.0016));
	c += mix(tint, vec3(0.9, 0.7, 0.6), 0.3) * streak * 0.55;
	// faint ring with dispersion
	float rr = 0.045;
	c.r += exp(-pow((r - rr * 1.04) / 0.003, 2.0)) * 0.08;
	c.g += exp(-pow((r - rr) / 0.003, 2.0)) * 0.05;
	c.b += exp(-pow((r - rr * 0.96) / 0.003, 2.0)) * 0.04;
	return c;
}

void fragment() {
	vec3 col = vec3(0.0);
	if (intensity > 0.001) {
		col = one(SCREEN_UV, eye_a) + one(SCREEN_UV, eye_b);
	}
	COLOR = vec4(col * intensity, 1.0);
}
