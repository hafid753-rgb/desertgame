#[compute]
#version 450
// How much of each lamp, and of the sky, comes through the smoke to every other cell.
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
#define ONE_AT 0
#include "smoke.glslinc"
layout(set = 0, binding = 1) uniform sampler3D smoke;
layout(rgba16f, set = 0, binding = 2) uniform restrict writeonly image3D result;
layout(set = 0, binding = 3) uniform sampler3D ground;

float through(vec3 q, vec3 l, float st, float more, int n) {                    // q, l: as shares of the box
	float s = 0.0; float d = st * 0.6; for (int i = 0; i < n; i++) { s += textureLod(smoke, q + l * d, 0.0).r * st; d += 0.5 * st; st *= more; d += 0.5 * st; }
	s *= THICK * THIN; return 0.72 * exp(-s) + 0.28 * exp(-0.22 * s);             // (light that was turned aside more than once goes farther)
}

void main() {
	ivec3 q = ivec3(gl_GlobalInvocationID); ivec3 n = imageSize(result); if (any(greaterThanEqual(q, n))) { return; }
	vec3 whole = vec3(CELLS) * CELL; vec3 c = (vec3(q) + 0.5) / vec3(n); vec4 t = vec4(0.0);
	for (int i = 0; i < 3; i++) { if (LAMP(i).w <= 0.0) { continue; } vec3 l = LAMP(i).xyz; if (i == 2 && BY.w > 0.0) { l = normalize(BY.xyz - BOX - c * whole); } t[i] = through(c, l / whole, CELL * 1.6, 1.32, 9); }
	t.a = 0.5 * through(c, vec3(0.0, 0.0, 1.0) / whole, CELL * 2.0, 1.5, 6) + 0.25 * through(c, normalize(vec3(0.8, 0.3, 0.55)) / whole, CELL * 2.0, 1.6, 5) + 0.25 * through(c, normalize(vec3(-0.6, -0.65, 0.5)) / whole, CELL * 2.0, 1.6, 5);
	t.rgb *= textureLod(ground, c * (7.0 / 8.0) + 0.5 / 8.0, 0.0).rgb; imageStore(result, q, t);
}
