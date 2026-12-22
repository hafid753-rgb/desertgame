#[compute]
#version 450
// Sand on the move, at half size: snakes of it hugging the crest and a thin veil above them. rgb: light scattered in, a: what still comes through.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D depth_tex;
layout(set = 0, binding = 2) uniform sampler2D high_tex;
layout(set = 0, binding = 3) uniform sampler2D noise_tex;
layout(rgba16f, set = 0, binding = 4) uniform restrict writeonly image2D air;

float hgt(vec2 p) { return textureLod(high_tex, (vec2((p.x + 12.0) / 0.06, (p.y + 14.0) / 0.06) + 0.5) / vec2(401.0, 384.0), 0.0).r; }
float n0(vec2 q) { return textureLod(noise_tex, (q + 0.5) / 1024.0, 0.0).r; }
float n1(vec2 q) { return textureLod(noise_tex, (q + 0.5) / 1024.0, 0.0).g; }

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); vec2 half_ = floor(SIZE * 0.5); if (px.x >= int(half_.x) || px.y >= int(half_.y)) { return; }
	vec3 d = ray((vec2(px) + 0.5) * SIZE / half_); float len = length(d); d /= len; float z = 0.0;
	for (int i = 0; i < 4; i++) { z += min(metres(texelFetch(depth_tex, min(px * 2 + ivec2(i & 1, i >> 1), ivec2(SIZE) - 1), 0).r), 1e4) * 0.25; }
	const int N = 44; const vec2 WD = vec2(0.830455, 0.557013); const vec2 WS = vec2(-0.557013, 0.830455); float far = clamp(z * len, 0.3, 15.0); float s0 = 0.22; float lr = log(far / s0); float j = hash(uvec3(px, uint(FRAME) + 5u));
	float T = 1.0; float S = 0.0; float a_ = 2.7 * TIME;
	for (int k = 0; k < N && AIR > 0.0; k++) {
		float s = s0 * exp(lr * (float(k) + j) / float(N)); float ds = s * lr / float(N); vec3 p = CAM + d * s; float e = p.z - hgt(p.xy); if (e < -0.02 || e > 1.0) { continue; }
		float u = dot(p.xy, WD); float v = dot(p.xy, WS); float eh = clamp(e, 0.0, 0.6); u = u - eh * 7.5 - 1.2 * sqrt(eh); v = v + 0.05 * sin(u * 1.9 - TIME * 2.0) + eh * (0.9 + 0.5 * sin(u * 2.3 + TIME));
		float a = n0(vec2((u - a_) * 20.0, v * 120.0)); float b = n0(vec2((u - a_ * 1.25) * 46.0 + 311.0, v * 260.0 + 97.0)); float c = n1(vec2((u - a_ * 0.7) * 13.0 + 77.0, v * 26.0 + 500.0));
		float st = ss(0.15, 1.9, a + 0.55 * b + 0.55 * c) * ss(-1.2, 0.9, c); float vl = 0.35 + 0.65 * ss(-1.0, 1.4, c + 0.35 * a); float up = max(e, 0.0);
		float low = exp(-up / 0.024) * ss(-0.015, 0.004, e); float hi = exp(-up / (0.17 * GUST)) * ss(-0.015, 0.02, e); float al = 1.0 - exp(-(3.0 * st * low + 0.060 * vl * hi) * ds * GUST * AIR); S += T * al; T *= 1.0 - al;
	}
	vec3 L = vec3(0.010, 0.014, 0.022); float mu = dot(d, U[7].xyz); L += (0.62 * hg(mu, 0.62) + 0.38 * hg(mu, -0.15)) * U[8].xyz;
	for (int i = 0; i < NEV; i++) { if (EV(i, 3).w > 0.0) { mu = dot(d, EV(i, 3).xyz); L += (0.62 * hg(mu, 0.62) + 0.38 * hg(mu, -0.15)) * EV(i, 4).xyz; } }
	imageStore(air, px, vec4(S * L * vec3(0.80, 0.62, 0.44), T));
}
