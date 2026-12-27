#[compute]
#version 450
// turns the packed numbers back into what they were (tools/pack.py wrote them)
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer In { uint a[]; };
layout(set = 0, binding = 1, std430) restrict buffer Out { uint b[]; };
layout(set = 0, binding = 2, std430) restrict readonly buffer More { uint m[]; };
layout(push_constant, std430) uniform P { uint mode, n, len, order; uint wide, from, at, ds; uint dl, kind, w, h; float lo, sc, mid, k; } p;

uint me() { return gl_GlobalInvocationID.y * gl_NumWorkGroups.x * 64u + gl_GlobalInvocationID.x; }
uint byte_(uint i) { return (a[i >> 2u] >> ((i & 3u) * 8u)) & 255u; }
void half_(uint i, uint v) { atomicOr(b[i >> 1u], (v & 0xffffu) << ((i & 1u) * 16u)); }
float base(int x, int y, int c) { uint i = uint((y * int(p.ds) + x) * 3 + c); vec2 q = unpackHalf2x16(m[i >> 1u]); return (i & 1u) == 0u ? q.x : q.y; }

// n rows of len numbers, each written as how far it is off the way the two before it went; low bytes first, then the next higher ones
void rows_() {
	uint s = me(); if (s >= p.n) { return; }
	uint v = 0u, d = 0u, all = p.n * p.len;
	for (uint l = 0u; l < p.len; l++) {
		uint i = p.from + s * p.len + l, z = 0u; for (uint q = 0u; q < p.wide; q++) { z |= byte_(i + q * all) << (q * 8u); }
		uint r = p.order == 0u ? z : (z >> 1u) ^ (0u - (z & 1u));
		if (p.order == 0u) { v = r; } else if (l == 0u || p.order == 1u) { v += r; } else { d += r; v += d; }
		uint o = p.at + s * p.ds + l * p.dl;
		if (p.kind == 0u) { b[o] = floatBitsToUint(p.lo + p.sc * float(v & 0xffffu)); } else if (p.kind == 1u) { half_(o, v); } else if (p.kind == 2u) { b[o] = v; } else { atomicOr(b[o >> 2u], (v & 255u) << ((o & 3u) * 8u)); }
	}
}

// a picture in eight bits, its colours one below the other -> half floats, colours side by side
void picture() {
	uvec2 q = uvec2(me() % p.w, me() / p.w); if (q.y >= p.h) { return; }
	for (uint c = 0u; c < p.len; c++) {
		float z = c < p.n ? float(byte_((q.y + c * p.h) * p.w + q.x)) : -1.0, v = 1.0;
		if (z >= 0.0) { v = p.kind == 0u ? sinh((z - p.mid) * p.sc) / p.k : p.lo + p.sc * pow(z / 255.0, p.k); }
		half_(p.at + (q.y * p.w + q.x) * p.len + c, packHalf2x16(vec2(v, 0.0)));
	}
}

uint nines(vec3 c) { float e = clamp(ceil(log2(max(max(c.r, c.g), max(c.b, 1e-9))) + 1e-6), -15.0, 16.0); uvec3 r = uvec3(clamp(round(c / exp2(e - 9.0)), 0.0, 511.0)); return r.x | r.y << 9u | r.z << 18u | uint(int(e) + 15) << 27u; }

// a smaller copy of a sky that is there already: every point the middle of a square of it
void smaller() {
	uvec2 q = uvec2(me() % p.w, me() / p.w); if (q.y >= p.h) { return; }
	vec3 s = vec3(0.0); for (uint i = 0u; i < p.len * p.len; i++) { uint u = a[(q.y * p.len + i / p.len) * p.ds + q.x * p.len + i % p.len]; s += vec3(u & 511u, (u >> 9u) & 511u, (u >> 18u) & 511u) * exp2(float(u >> 27u) - 24.0); }
	b[p.at + q.y * p.w + q.x] = nines(s / float(p.len * p.len));
}

// the sky: its soft part small and exact, what lies over it large and in eight bits; three nine bit numbers and their size in one word
void sky() {
	uvec2 q = uvec2(me() % p.w, me() / p.w); if (q.y >= p.h) { return; }
	uint i = (q.y * p.w + q.x) * 3u; vec3 z = vec3(byte_(i), byte_(i + 1u), byte_(i + 2u)); vec3 d = sinh((z - p.mid) * p.sc) / p.k;
	int W = int(p.ds), H = int(p.dl); vec2 u = (vec2(q) + 0.5) / vec2(p.w, p.h) * vec2(W, H) - 0.5; ivec2 g = ivec2(floor(u)); vec2 f = u - vec2(g); vec3 l = vec3(0.0);
	for (int y = 0; y < 2; y++) { for (int x = 0; x < 2; x++) { float s = (x == 0 ? 1.0 - f.x : f.x) * (y == 0 ? 1.0 - f.y : f.y); int xx = (g.x + x + W) % W, yy = clamp(g.y + y, 0, H - 1); l += s * vec3(base(xx, yy, 0), base(xx, yy, 1), base(xx, yy, 2)); } }
	b[q.y * p.w + q.x] = nines(exp2(l + d));
}

// hair: ribbons of n strands with len points; in: places (three floats a point), more: for each strand its step along the lock, how far its bends are scaled, which lock; then how thick it is at each point
void hair() {
	uint s = me(); if (s >= p.n) { return; }
	uint L = p.len, V = p.n * L * 2u, o = s * L; float du = uintBitsToFloat(m[s * 3u]), lam = uintBitsToFloat(m[s * 3u + 1u]); uint lock_ = m[s * 3u + 2u];
	for (uint j = 0u; j < L; j++) {
		vec3 q[3]; for (int c = 0; c < 3; c++) { uint jj = uint(clamp(int(j) + c - 1, 0, int(L) - 1)); for (int x = 0; x < 3; x++) { q[c][x] = uintBitsToFloat(a[(o + jj) * 3u + uint(x)]); } }
		vec3 d = (q[2] - q[0]) / (du * (j == 0u || j == L - 1u ? 1.0 : 2.0)) * lam; float r = uintBitsToFloat(m[p.n * 3u + j]);
		for (uint e = 0u; e < 2u; e++) {
			uint i = (o + j) * 2u + e; for (int x = 0; x < 3; x++) { b[i * 3u + uint(x)] = floatBitsToUint(q[1][x]); b[V * 3u + i * 4u + uint(x)] = floatBitsToUint(d[x]); }
			b[V * 3u + i * 4u + 3u] = floatBitsToUint(e == 1u ? r : -r); b[V * 7u + i * 2u] = floatBitsToUint(float(lock_)); b[V * 7u + i * 2u + 1u] = floatBitsToUint(du * float(j));
		}
		if (j < L - 1u) { uint t = V * 9u + (s * (L - 1u) + j) * 6u, i = (o + j) * 2u; b[t] = i; b[t + 1u] = i + 1u; b[t + 2u] = i + 2u; b[t + 3u] = i + 1u; b[t + 4u] = i + 3u; b[t + 5u] = i + 2u; }
	}
}

void main() { if (p.mode == 0u) { rows_(); } else if (p.mode == 1u) { picture(); } else if (p.mode == 2u) { sky(); } else if (p.mode == 3u) { hair(); } else { smaller(); } }
