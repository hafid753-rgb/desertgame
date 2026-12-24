#[compute]
#version 450
// Made once: how smoke curls (a field without sources: what flows in flows out again) and how it is torn into billows and threads. It repeats without a seam.
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image3D result;

uvec3 pcg(uvec3 v) { v = v * 1664525u + 1013904223u; v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y; v ^= v >> 16u; v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y; return v; }
vec3 rnd(ivec3 c, int per, uint s) { c = ((c % per) + per) % per; return vec3(pcg(uvec3(c) + uvec3(s * 131u, s * 57u, s * 283u)) >> 8u) / 16777216.0; }
float grad(vec3 p, int per, uint s) {                                  // Perlin's noise
	ivec3 i = ivec3(floor(p)); vec3 f = p - vec3(i); vec3 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0); float r[8];
	for (int k = 0; k < 8; k++) { ivec3 o = ivec3(k & 1, (k >> 1) & 1, k >> 2); r[k] = dot(rnd(i + o, per, s) * 2.0 - 1.0, f - vec3(o)); }
	return mix(mix(mix(r[0], r[1], w.x), mix(r[2], r[3], w.x), w.y), mix(mix(r[4], r[5], w.x), mix(r[6], r[7], w.x), w.y), w.z);
}
float cells(vec3 p, int per, uint s) {                                 // Worley's: how far to the nearest of points strewn about
	ivec3 i = ivec3(floor(p)); vec3 f = p - vec3(i); float m = 9.0;
	for (int k = 0; k < 27; k++) { ivec3 o = ivec3(k % 3, (k / 3) % 3, k / 9) - 1; vec3 d = vec3(o) + rnd(i + o, per, s) - f; m = min(m, dot(d, d)); }
	return sqrt(m);
}
vec3 swirl(vec3 p) { return vec3(grad(p * 4.0, 4, 1u) + 0.4 * grad(p * 9.0, 9, 4u), grad(p * 4.0, 4, 2u) + 0.4 * grad(p * 9.0, 9, 5u), grad(p * 4.0, 4, 3u) + 0.4 * grad(p * 9.0, 9, 6u)); }

void main() {
	ivec3 q = ivec3(gl_GlobalInvocationID); ivec3 n = imageSize(result); if (any(greaterThanEqual(q, n))) { return; }
	vec3 p = (vec3(q) + 0.5) / vec3(n); const float e = 0.012; vec3 x1 = swirl(p + vec3(e, 0, 0)); vec3 x0 = swirl(p - vec3(e, 0, 0)); vec3 y1 = swirl(p + vec3(0, e, 0)); vec3 y0 = swirl(p - vec3(0, e, 0)); vec3 z1 = swirl(p + vec3(0, 0, e)); vec3 z0 = swirl(p - vec3(0, 0, e));
	vec3 c = vec3((y1.z - y0.z) - (z1.y - z0.y), (z1.x - z0.x) - (x1.z - x0.z), (x1.y - x0.y) - (y1.x - y0.x)) / (2.0 * e * 5.5);
	float b = 0.54 * (1.0 - cells(p * 5.0, 5, 11u)) + 0.29 * (1.0 - cells(p * 11.0, 11, 12u)) + 0.17 * (1.0 - cells(p * 23.0, 23, 13u)); float g = 0.5 + 0.75 * (grad(p * 5.0, 5, 21u) + 0.5 * grad(p * 10.0, 10, 22u) + 0.25 * grad(p * 20.0, 20, 23u));
	float a = clamp((0.60 * b + 0.40 * g - 0.22) / 0.56, 0.0, 1.0); imageStore(result, q, vec4(c, a));
}
