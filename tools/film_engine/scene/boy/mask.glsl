#[compute]
#version 450
// For every pixel: which lamps reach what it shows. A ray towards each lamp through his clothes, his hair and past the sword, each time a
// little off the lamp's middle, so that the edges of shadows are as soft as the lamp is wide. Hair lets some light through.
layout(local_size_x = 8, local_size_y = 8) in;
#include "boy.glslinc"
#include "walk.glslinc"
layout(set = 1, binding = 0) uniform sampler2D depth_tex;
layout(set = 1, binding = 1, rgba16f) uniform restrict writeonly image2D mask_img;            // moon, first meteor, second meteor; metres from the lens
layout(set = 1, binding = 2) uniform sampler3D thick;                                           // hair and head | hair alone
layout(set = 1, binding = 3, std430) restrict readonly buffer Lens { vec4 M[]; };             // size, stretch | shift, depth | right, up, back, place | world -> centimetres of the head | corner, size of the hair

layout(set = 1, binding = 4, rgba16f) uniform restrict writeonly image2D glow_img;            // red light through thin skin, by lamp

// (p: the skin itself, not a little way off it, for hair is thickest at its roots)
float past_hair(vec3 p, vec3 d) {
	vec3 a = vec3(dot(M[6].xyz, p) + M[6].w, dot(M[7].xyz, p) + M[7].w, dot(M[8].xyz, p) + M[8].w); vec3 b = vec3(dot(M[6].xyz, d), dot(M[7].xyz, d), dot(M[8].xyz, d)); b /= length(b);
	vec3 id = 1.0 / vec3(abs(b.x) < 1e-6 ? 1e-6 : b.x, abs(b.y) < 1e-6 ? 1e-6 : b.y, abs(b.z) < 1e-6 ? 1e-6 : b.z); vec3 u = (M[9].xyz - a) * id; vec3 v = (M[9].xyz + M[10].xyz - a) * id; vec3 lo = min(u, v); vec3 up = max(u, v);
	float t0 = max(max(lo.x, lo.y), max(lo.z, 0.05)); float t1 = min(up.x, min(up.y, up.z)); if (t1 <= t0) { return 1.0; }
	float w = (t1 - t0) / 18.0; float s = 0.0; float j = rnd();
	for (int i = 0; i < 18; i++) { s += textureLod(thick, (a + b * (t0 + w * (float(i) + j)) - M[9].xyz) / M[10].xyz, 0.0).g * w; if (s > 8.0) { return 0.0; } }
	return exp(-s);
}

// light that goes into an ear on its far side and comes out on this one: how much of the red (Burley's fit for skin, with the film's 3.1 mm)
float through(vec3 p, vec3 d) {
	float t = 0.014; uint h = walk(p + d * 0.0004, d, t, false, 1u); if (h == NONE || (tri[h].w >> 8u) != 2u) { return 0.0; }
	uvec4 q = tri[h]; vec3 a = P[q.x].xyz; float c = dot(normalize(cross(P[q.y].xyz - a, P[q.z].xyz - a)), d); if (c <= 0.0) { return 0.0; }       // (it was outside)
	vec3 o = p + d * (t + 0.0016); if (!open_sharp(o, d)) { return 0.0; } t += 0.0004;
	return c * past_hair(o, d) * (0.25 * exp(-t / 0.00125) + 0.75 * exp(-t / 0.00376));
}

bool past_sword(vec3 p, vec3 d) {                                  // the sword as four plain shapes, in its own axes
	vec3 z = K[132].xyz; vec3 x = K[133].xyz; vec3 y = cross(z, x); vec3 q = p - K[131].xyz; vec3 o = vec3(dot(q, x), dot(q, y), dot(q, z)); vec3 r = vec3(dot(d, x), dot(d, y), dot(d, z));
	if (max(abs(o.x), abs(o.y)) < 0.05 && o.z > -0.11 && o.z < 0.92) { return true; }               // (on the sword itself: worked out elsewhere)
	vec3 id = 1.0 / vec3(abs(r.x) < 1e-7 ? 1e-7 : r.x, abs(r.y) < 1e-7 ? 1e-7 : r.y, abs(r.z) < 1e-7 ? 1e-7 : r.z);
	const vec3 lo[3] = vec3[3](vec3(-0.0245, -0.0022, 0.054), vec3(-0.044, -0.008, 0.040), vec3(-0.0138, -0.0112, -0.054)); const vec3 hi_[3] = vec3[3](vec3(0.0245, 0.0022, 0.90), vec3(0.044, 0.008, 0.063), vec3(0.0138, 0.0112, 0.042));
	for (int i = 0; i < 3; i++) {
		vec3 a = (lo[i] - o) * id; vec3 b = (hi_[i] - o) * id; vec3 m = min(a, b); vec3 n = max(a, b); float t0 = max(m.x, max(m.y, max(m.z, 0.0))); float t1 = min(n.x, min(n.y, n.z));
		if (t0 <= t1) { if (i > 0) { return false; } vec3 h = o + r * (0.5 * (t0 + t1)); float t = (h.z - 0.058) / 0.842; float w = 0.0245 - 0.0048 * t; float e = h.z - 0.88; if (e > 0.0) { w *= sqrt(max(1.0 - e * e / 0.0004, 0.0)); } if (abs(h.x) < w) { return false; } }
	}
	vec3 c = (o - vec3(0.0, 0.0, -0.0735)) / vec3(0.0218, 0.0158, 0.019); vec3 e = r / vec3(0.0218, 0.0158, 0.019); float A = dot(e, e); float B = dot(c, e); float C = dot(c, c) - 1.0; float D = B * B - A * C; return D <= 0.0 || (-B + sqrt(D)) < 0.0;
}

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy); ivec2 n = ivec2(M[0].xy); if (any(greaterThanEqual(q, n))) { return; }
	float e = texelFetch(depth_tex, q, 0).r; if (e <= 0.0) { imageStore(mask_img, q, vec4(1.0, 1.0, 1.0, 6e4)); imageStore(glow_img, q, vec4(0.0)); return; }
	float z = M[1].z / (e + M[1].w); vec2 s = (vec2(q) + 0.5) / vec2(n) * 2.0 - 1.0; vec3 p = M[5].xyz + z * (M[2].xyz * ((s.x + M[1].x) / M[0].z) + M[3].xyz * ((s.y + M[1].y) / M[0].w) - M[4].xyz); vec3 r = vec3(1.0);
	seed = pcg(uint(q.x) + uint(q.y) * 4096u + uint(K[63].z) * 7919u); float g = fract(52.9829189 * fract(dot(vec2(q) + 5.588238 * float(uint(K[63].z) % 64u), vec2(0.06711056, 0.00583715)))); vec3 toward = normalize(M[5].xyz - p); int many = int(M[5].w); vec3 g3 = vec3(0.0);
	vec3 b = (vec3(dot(M[6].xyz, p) + M[6].w, dot(M[7].xyz, p) + M[7].w, dot(M[8].xyz, p) + M[8].w) - M[9].xyz) / M[10].xyz; bool head = all(greaterThan(b, vec3(0.0))) && all(lessThan(b, vec3(1.0)));
	for (uint j = 0u; j < 3u; j++) {
		if (K[51u + j].w <= 0.0 || K[54u + j].x + K[54u + j].z <= 1e-7) { continue; }
		vec3 l = K[51u + j].xyz; vec3 x; vec3 y; axes(l, x, y); float a = 0.0;
		for (int k = 0; k < many; k++) {
			float u = (float(k) + fract(g + float(j) * 0.38)) / float(many); float v = 6.2831853 * fract(g * 7.13 + float(k) * 0.618034 + float(j) * 0.27); float w = sin(K[54u + j].w) * sqrt(u); vec3 d = normalize(l + (x * cos(v) + y * sin(v)) * w); vec3 o = p + d * 0.004 + toward * 0.0012;
			float c = 1.0; if (!open_sharp(o, d) || !past_sword(o, d)) { c = 0.0; } else { c = past_hair(p, d); } a += c; if (head && k == 0) { g3[j] = through(p, d); }
		}
		r[j] = a / float(many);
	}
	imageStore(mask_img, q, vec4(r, z)); imageStore(glow_img, q, vec4(g3, 0.0));
}
