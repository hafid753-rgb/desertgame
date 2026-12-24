#[compute]
#version 450
// Sand on the move, at half size: snakes of it hugging the crest and a thin veil above them. rgb: light scattered in, a: what still comes through.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#define HORIZON_AT 6
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D depth_tex;
layout(set = 0, binding = 2) uniform sampler2D high_tex;
layout(set = 0, binding = 3) uniform sampler2D noise_tex;
layout(rgba16f, set = 0, binding = 4) uniform restrict writeonly image2D air;
layout(set = 0, binding = 5, std430) restrict readonly buffer Puffs { vec4 PUFF[]; };      // clouds of dust: how many; for each its middle, half as wide | how thick by the metre, which one, how old | which way and how far it is drawn out

// (read smoothly by hand: not every card can do that with pictures of 32 bits)
float hgt(vec2 p) {
	vec2 q = clamp((p - HIGH_AT) / 0.08, vec2(0.0), vec2(510.999)); ivec2 i = ivec2(q); vec2 f = q - vec2(i);
	float a = texelFetch(high_tex, i, 0).r; float b = texelFetch(high_tex, i + ivec2(1, 0), 0).r; float c = texelFetch(high_tex, i + ivec2(0, 1), 0).r; float d = texelFetch(high_tex, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float n0(vec2 q) { return textureLod(noise_tex, (q + 0.5) / 1024.0, 0.0).r; }
float n1(vec2 q) { return textureLod(noise_tex, (q + 0.5) / 1024.0, 0.0).g; }

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); vec2 half_ = floor(SIZE * 0.5); if (px.x >= int(half_.x) || px.y >= int(half_.y)) { return; }
	vec3 d = ray((vec2(px) + 0.5) * SIZE / half_); float len = length(d); d /= len; float z = 0.0;
	for (int i = 0; i < 4; i++) { z += min(metres(texelFetch(depth_tex, min(px * 2 + ivec2(i & 1, i >> 1), ivec2(SIZE) - 1), 0).r), 1e4) * 0.25; }
	const int N = 44; const vec2 WD = vec2(0.830455, 0.557013); const vec2 WS = vec2(-0.557013, 0.830455); float far = clamp(z * len, 0.3, 15.0); float s0 = 0.22; float lr = log(far / s0); float j = hash(uvec3(px, uint(FRAME) + 5u));
	float T = 1.0; float S = 0.0; float a_ = 2.7 * TIME;
	// (the layer that hugs the ground is two centimetres thick, a step may be a metre long: what lies in it is worked out over the whole step, and looked at where most of it lies)
	float sa = s0; vec3 pa = CAM + d * s0; float ea = pa.z - hgt(pa.xy); const float HL = 0.024; float hh = 0.17 * GUST;
	for (int k = 0; k < N && AIR > 0.0; k++) {
		float sb = s0 * exp(lr * float(k + 1) / float(N)); vec3 pb = CAM + d * sb; float eb = pb.z - hgt(pb.xy); float s1 = sa; float e1 = ea; float ds = sb - sa; sa = sb; ea = eb; float up = max(e1, eb); if (up < 0.0 || min(e1, eb) > 1.0) { continue; }
		float a0 = max(min(e1, eb), 0.0); float dh = abs(eb - e1); float low; float hi; float f = fract(j + float(k) * 0.618034);
		if (dh < 0.003) { low = exp(-a0 / HL); hi = exp(-a0 / hh); } else { float x0 = exp(-a0 / HL); float x1 = exp(-up / HL); low = HL / dh * (x0 - x1); hi = hh / dh * (exp(-a0 / hh) - exp(-up / hh)); if (a0 < 0.12) { f = clamp((-HL * log(max(mix(x0, x1, f), 1e-20)) - e1) / (eb - e1), 0.0, 1.0); } }
		vec3 p = CAM + d * (s1 + ds * f); float g_ = hgt(p.xy); float e = p.z - g_; float dry = POND.w > 0.0 ? 1.0 - ss(-0.03, 0.05, POND.z - g_) * (1.0 - ss(POND.w, POND.w + 2.0, length(p.xy - POND.xy))) : 1.0;      /* (no sand runs over water) */
		float u = dot(p.xy, WD); float v = dot(p.xy, WS); float eh = clamp(e, 0.0, 0.6); u = u - eh * 7.5 - 1.2 * sqrt(eh); v = v + 0.05 * sin(u * 1.9 - TIME * 2.0) + eh * (0.9 + 0.5 * sin(u * 2.3 + TIME));
		float a = n0(vec2((u - a_) * 20.0, v * 120.0)); float b = n0(vec2((u - a_ * 1.25) * 46.0 + 311.0, v * 260.0 + 97.0)); float c = n1(vec2((u - a_ * 0.7) * 13.0 + 77.0, v * 26.0 + 500.0));
		float st = ss(0.15, 1.9, a + 0.55 * b + 0.55 * c) * ss(-1.2, 0.9, c); float vl = 0.35 + 0.65 * ss(-1.0, 1.4, c + 0.35 * a);
		float al = 1.0 - exp(-(3.0 * st * low + 0.060 * vl * hi) * ds * GUST * AIR * dry * mix(0.22, 1.0, ss(-13.0, -4.0, p.z)) * (1.0 - ss(17.5, 19.8, max(abs(p.x - HIGH_AT.x - 20.48), abs(p.y - HIGH_AT.y - 20.48)))));      /* (down between the dunes the wind lifts little; past the map of the ground nothing is known) */  S += T * al; T *= 1.0 - al;
	}
	vec3 L = vec3(0.010, 0.014, 0.022); float mu = dot(d, U[7].xyz); L += (0.62 * hg(mu, 0.62) + 0.38 * hg(mu, -0.15)) * U[8].xyz;
	for (int i = 0; i < NEV; i++) { if (EV(i, 3).w > 0.0) { mu = dot(d, EV(i, 3).xyz); L += (0.62 * hg(mu, 0.62) + 0.38 * hg(mu, -0.15)) * EV(i, 4).xyz; } }
	// what flies up from the sword, from feet and blows: soft clouds, flat and drawn out: along the wind, along the way they went, and by as much as they pass the lens
	// while a picture is taken. Each is looked into at four places; brighter where it faces a lamp, dark where a dune stands before it.
	int np = int(PUFF[0].x); float through = 0.0; vec3 W = vec3(0.0); float reach = z * len;
	for (int i = 0; i < np; i++) {
		vec4 a = PUFF[1 + i * 3]; vec4 b = PUFF[2 + i * 3]; vec3 c = PUFF[3 + i * 3].xyz; vec3 m = CAM - a.xyz; const vec3 SQ = vec3(0.64, 1.05, 1.45);
		vec3 D = vec3(dot(d.xy, WD), dot(d.xy, WS), d.z) * SQ / a.w; vec3 O = vec3(dot(m.xy, WD), dot(m.xy, WS), m.z) * SQ / a.w; vec3 C = vec3(dot(c.xy, WD), dot(c.xy, WS), c.z) * SQ / a.w; float cc = 1.0 / (1.0 + dot(C, C));
		float dc = dot(D, C); float oc = dot(O, C); float al = dot(D, D) - dc * dc * cc; float be = dot(O, D) - oc * dc * cc; float ga = dot(O, O) - oc * oc * cc; float s = -be / al; float le = ga - be * be / al; if (le > 8.0) { continue; }
		float h = sqrt((8.0 - le) / al); float from = max(s - h, 0.12); float to = min(s + h, reach); if (to <= from) { continue; }
		vec3 moon_ = U[8].xyz * clear_of(a.xy, U[7].xyz); vec3 lamp_[NEV]; for (int e = 0; e < NEV; e++) { lamp_[e] = EV(e, 3).w > 0.0 ? EV(e, 4).xyz * clear_of(a.xy, EV(e, 3).xyz) : vec3(0.0); }
		float lc = length(c); vec3 cu = lc > 1e-4 ? c / lc : vec3(0.0); float sq = lc / (lc + 1.2 * a.w); float thin = sqrt(cc);
		for (int k = 0; k < 4; k++) {
			float t = mix(from, to, (float(k) + fract(j + float(i) * 0.618034 + float(k) * 0.37)) / 4.0); float g = exp(-0.5 * (al * (t - s) * (t - s) + le)); if (g < 0.02) { continue; } vec3 p = CAM + d * t; vec3 o = (p - a.xyz) / a.w;
			vec3 q = (p - cu * (dot(p - a.xyz, cu) * sq) - vec3(0.0, 0.0, 0.35 * b.z)) * (9.0 / (a.w + 0.10)) + b.y; float n = n1(q.xy + vec2(q.z * 0.8, -q.z * 0.6)) + 0.75 * n0(q.yz * 0.8 + vec2(q.x * 0.7, 31.0 + q.x * 0.4)) + 0.45 * n0(q.zx * 1.9 + q.y * 0.9);
			float od = g * (0.22 + 0.78 * ss(0.15, 2.0, n + 1.5 * (g - 0.40))) * 1.25 * b.x * thin * (to - from) / 4.0 * ss(1.3, 3.1, dot(p - CAM, d));      /* (what flies past the lens itself is not seen) */  through += od; float th = b.x * thin * a.w * 0.9;
			vec3 l = vec3(0.010, 0.014, 0.022); mu = dot(d, U[7].xyz); l += (0.55 * hg(mu, 0.55) + 0.45 * hg(mu, -0.10)) * moon_ * exp(-th * clamp(0.75 - dot(o, U[7].xyz) * 0.6, 0.0, 2.0));
			for (int e = 0; e < NEV; e++) { if (EV(e, 3).w > 0.0) { mu = dot(d, EV(e, 3).xyz); l += (0.55 * hg(mu, 0.55) + 0.45 * hg(mu, -0.10)) * lamp_[e] * exp(-th * clamp(0.75 - dot(o, EV(e, 3).xyz) * 0.6, 0.0, 2.0)); } }
			W += od * l;
		}
	}
	if (through > 0.0) { float t = exp(-through); W = W / through * (1.0 - t) * 1.9; imageStore(air, px, vec4((S * L * t + W) * vec3(0.80, 0.62, 0.44), T * t)); return; }
	imageStore(air, px, vec4(S * L * vec3(0.80, 0.62, 0.44), T));
}
