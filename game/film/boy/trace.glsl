#[compute]
#version 450
// Light on him, worked out the way the film's renderer does it: every point looks out in a few directions each frame and remembers
// what it saw. Sky, sand (with his shadow on it) and his own clothes each send their part. What the moon and the meteors do is kept
// apart from how strong they burn, so a flash lights him in the very frame it goes off.
// Five numbers of four a point: sky, wide lamp got | moon, wide lamp whole | first meteor, looks | second meteor, looks | looks
layout(local_size_x = 64) in;
#include "boy.glslinc"
#include "walk.glslinc"
layout(set = 1, binding = 0) uniform sampler2D sky_map;
layout(set = 1, binding = 1) uniform sampler2D ground;       // height, facing x, y, known
layout(set = 1, binding = 2) uniform sampler2D sand_sky;     // light of this sky on the sand, and the moon's share thrown there by other sand
layout(set = 1, binding = 4, rgba16f) uniform restrict writeonly image2D shade_img;       // how much of the even light he leaves to the sand round his feet
layout(set = 1, binding = 5, std430) restrict buffer Shade { vec4 sg[]; };
layout(set = 1, binding = 6, rgba16f) uniform restrict writeonly image2D sees_img;        // what the sword mirrors at four places along it: steady light | first meteor | second meteor
layout(set = 1, binding = 7) uniform sampler2D round_map;     // the far desert by moon and sky, by direction; a: how much of it is desert
layout(set = 1, binding = 3) uniform sampler2D round_n;       // which way the far desert faces (x, y), and how dark it is with distance
layout(push_constant, std430) uniform Push { uint first; uint count; uint what; uint every; } pc;       // every: only one point in so many is looked at again in one picture, the others keep what they know

const vec3 SAND = vec3(0.434, 0.283, 0.177);
const vec3 SANDC = vec3(0.415, 0.2525, 0.1387);
const float COS7[7] = float[7](0.0698, 0.1392, 0.2419, 0.3746, 0.5736, 0.8192, 0.9903);

// ---------------------------------------------------------------- how the sand gives light back (same numbers as film_sand)
float on_g(float c) { if (c < 1e-6) { return (1.57079633 - 2.0 / 3.0) - c; } float s = sqrt(max(1.0 - c * c, 0.0)); return s * (acos(clamp(c, -1.0, 1.0)) - 2.0 / 3.0 - s * c) + 2.0 / 3.0 * (s / c) * (1.0 - s * s * s); }
vec3 rough(vec3 n, vec3 v, vec3 l, float sigma, vec3 alb) {
	float a = 1.0 / (PI + sigma * (1.57079633 - 2.0 / 3.0)); float b = sigma * a; float nl = max(dot(n, l), 0.0); float nv = max(dot(n, v), 1e-3);
	float t = dot(l, v) - nl * nv; if (t > 0.0) { t /= max(nl, nv) + 1e-6; }
	float ea = a * PI + ((2.0 * PI - 5.6) / 3.0) * b; vec3 ems = (alb * (ea / (1.0 - ea)) / (1.0 - alb * (1.0 - ea))) / PI; float ev = a * PI + b * on_g(nv); float el = a * PI + b * on_g(nl);
	return nl * (vec3(a + b * t) + ems * (1.0 - ev) * (1.0 - el));
}
float velvet(vec3 n, vec3 v, vec3 l, float a, float b) {
	float lz = dot(n, l); if (lz <= 0.0) { return 0.0; }
	vec3 x = v - n * dot(n, v); x = normalize(x + vec3(1e-6)); vec3 y = cross(n, x); vec3 w = vec3(a * dot(l, x) + b * lz, a * dot(l, y), lz); float q = length(w); return lz / q / PI * a * a / (q * q * q);
}
float glass(float c, float f0) { float s = sqrt(f0); float n = (1.0 + s) / (1.0 - s); float g = sqrt(max(n * n - 1.0 + c * c, 0.0)); float a = (g - c) / (g + c); float b = (c * (g + c) - 1.0) / (c * (g - c) + 1.0); return 0.5 * a * a * (1.0 + b * b); }
float ggx(vec3 n, vec3 v, vec3 l, float al, float f0) {
	float nl = dot(n, l); float nv = max(dot(n, v), 1e-3); if (nl <= 0.0) { return 0.0; }
	vec3 h = normalize(l + v); float nh = max(dot(n, h), 0.0); float vh = max(dot(v, h), 0.0); float a2 = al * al; float d = nh * nh * (a2 - 1.0) + 1.0;
	return a2 / (PI * d * d) * 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2)) * glass(vh, f0) * nl;
}
float fall(float r) {
	float x = log(r + 1.0);
	for (int i = 0; i < 10; i++) { float a = log(K[65 + i / 4][i % 4] + 1.0); int j = i + 1; float b = log(K[65 + j / 4][j % 4] + 1.0); if (x <= b) { return mix(K[68 + i / 4][i % 4], K[68 + j / 4][j % 4], clamp((x - a) / (b - a), 0.0, 1.0)); } }
	return K[70].z;
}
vec3 sand(vec3 n, vec3 v, vec3 l, float k) {                  // k: how much the sand has darkened with distance
	float nv = max(dot(n, v), 0.0); if (dot(n, l) <= 0.0) { return vec3(0.0); }
	int i = 0; for (int j = 0; j < 6; j++) { if (nv > COS7[j]) { i = j; } }
	float u = clamp((nv - COS7[i]) / (COS7[i + 1] - COS7[i]), 0.0, 1.0); vec4 T = mix(K[71 + 14 + i], K[71 + 14 + i + 1], u);
	return k * (SANDC * T.x * rough(n, v, l, 0.85, SANDC) + 0.10 * T.y * velvet(n, v, l, T.z, T.w)) + vec3(ggx(n, v, l, 0.67, 0.0176 * k));
}

// ---------------------------------------------------------------- the desert
vec2 spot(vec2 p) { return (p - GROUND.xy) / GROUND.zw; }
float height(vec2 p) { return textureLod(ground, spot(p), 0.0).x + GROUND_Z; }

bool meets(vec3 o, vec3 w, out vec3 q, out vec3 n) {
	vec2 s = vec2(w.x > 0.0 ? GROUND.x + GROUND.z - 0.02 : GROUND.x + 0.02, w.y > 0.0 ? GROUND.y + GROUND.w - 0.02 : GROUND.y + 0.02); vec2 e = (s - o.xy) / vec2(abs(w.x) < 1e-6 ? 1e-6 : w.x, abs(w.y) < 1e-6 ? 1e-6 : w.y); float far = min(min(e.x, e.y), 11.0);
	float a = 0.0; float fa = o.z - height(o.xy); if (fa < 0.0) { fa = 1e-4; }
	for (int i = 1; i <= 14; i++) {
		float b = far * float(i * i) / 196.0; vec3 p = o + w * b; float fb = p.z - height(p.xy);
		if (fb < 0.0) {
			for (int k = 0; k < 4; k++) { float m = mix(a, b, fa / (fa - fb)); vec3 r = o + w * m; float fm = r.z - height(r.xy); if (fm < 0.0) { b = m; fb = fm; } else { a = m; fa = fm; } }
			float t = mix(a, b, fa / max(fa - fb, 1e-9)); q = o + w * t; vec4 g = textureLod(ground, spot(q.xy), 0.0); n = normalize(vec3(g.y, g.z, sqrt(max(1.0 - g.y * g.y - g.z * g.z, 0.01)))); q.z = g.x + GROUND_Z; return g.w > 0.5;
		}
		a = b; fa = fb;
	}
	return false;
}

float clear_of(vec2 p, vec3 d) {                              // do the dunes let a far lamp through to this patch
	ivec2 c = clamp(ivec2(spot(p) * vec2(320.0, 240.0)), ivec2(0), ivec2(319, 239)); uint o = 720u + uint(c.y * 320 + c.x) * 4u;
	float k = mod((degrees(atan(-d.x, -d.y)) - 60.0) / 22.5 + 32.0, 16.0); uint i = uint(k); uint j = (i + 1u) % 16u; float f = k - float(i);
	float a = float((hor[o + i / 4u] >> (8u * (i % 4u))) & 255u) / 255.0; float b = float((hor[o + j / 4u] >> (8u * (j % 4u))) & 255u) / 255.0;
	float hz = radians(62.0 * pow(mix(a, b, f), 1.6) - 2.0); return smoothstep(-0.02, 0.02, asin(clamp(d.z, -1.0, 1.0)) - hz);
}

vec3 heaven(vec3 d) { vec3 q = d * vec3(-1.0, -1.0, 1.0); return textureLod(sky_map, vec2(atan(q.y, -q.x) / (2.0 * PI) + 0.5, 0.5 - atan(q.z, length(q.xy)) / PI), 4.0).rgb * K[63].x; }

// all that comes from one direction: him, the sand near by with his shadow on it, the far desert, the sky. T: by lamp, for a lamp of strength one
bool look(vec3 o, vec3 w, uint skip, inout vec3 S, inout vec3 T[3]) {                        // true: nothing but sky that way
	float t = 1e9; uint h = walk(o, w, t, false, skip);
	if (h != NONE) {
		uvec4 q = tri[h]; q.w &= 255u; vec3 a = P[q.x].xyz; vec3 fn = normalize(cross(P[q.y].xyz - a, P[q.z].xyz - a)); bool behind = dot(fn, w) > 0.0; if (behind) { fn = -fn; }
		vec3 c = K[58u + q.w].rgb; uint p = pof[q.x]; if (behind && q.w < 2u) { p += uint(K[129][q.w]); }
		if (p < N_POINT) { S += c * acc[p * 5u].rgb; for (uint j = 0u; j < 3u; j++) { T[j] += c * acc[p * 5u + 1u + j].rgb; } }
		for (uint j = 0u; j < 3u && CLOSE < 0.5; j++) { float nl = dot(fn, K[51u + j].xyz); if (K[51u + j].w > 0.0 && nl > 0.0 && open_way(o + w * t + fn * 0.002, K[51u + j].xyz)) { T[j] += c * nl / PI; } }
		return false;
	}
	vec3 q; vec3 qn;
	if (w.z < 0.35 && meets(o, w, q, qn)) {
		float k = fall(length(q.xy - HERO)); vec3 p = q + qn * 0.004; vec4 e = textureLod(sand_sky, spot(q.xy), 0.0);
		if (open_way(p, lobe(qn, vec2(rnd(), rnd())))) { S += e.rgb * SAND * (k * K[64].w); T[0] += SAND * SAND * (e.a * k); }
		for (uint j = 0u; j < 3u; j++) { vec3 l = K[51u + j].xyz; if (K[51u + j].w > 0.0 && dot(qn, l) > 0.0) { float f = clear_of(q.xy, l); if (f > 0.0 && open_way(p, l)) { T[j] += sand(qn, -w, l, k) * f; } } }
		return false;
	}
	vec4 g = textureLod(round_map, vec2(atan(w.y, w.x) / (2.0 * PI), 0.5 - asin(clamp(w.z, -1.0, 1.0)) / PI), 0.0); S += heaven(w) * (1.0 - g.a) + g.rgb * K[135].w;
	if (g.a > 0.0) { vec4 m = textureLod(round_n, vec2(atan(w.y, w.x) / (2.0 * PI), 0.5 - asin(clamp(w.z, -1.0, 1.0)) / PI), 0.0); vec3 n = normalize(vec3(m.xy, sqrt(max(1.0 - dot(m.xy, m.xy), 0.01)))); n = normalize(n + w * min(-dot(n, w) - 0.03, 0.0)); for (uint j = 1u; j < 3u; j++) { if (K[51u + j].w > 0.0) { T[j] += sand(n, -w, K[51u + j].xyz, m.z) * g.a; } } }
	return g.a < 0.5;
}

void hold(uint b, vec3 S, vec3 T[3], float sum, float sky) {              // steady light | first meteor | second meteor, each remembered over a few pictures
	bool fresh = K[64].x > 0.0; float most = K[63].w; float old = sg[b + 2u].w; float c0 = fresh ? 1.0 : min(sg[b].w + 1.0, most); float cA = fresh || K[64].y > 0.0 ? 1.0 : min(sg[b + 1u].w + 1.0, most); float cB = fresh || K[64].z > 0.0 ? 1.0 : min(sg[b + 2u].w + 1.0, most);
	vec3 s0 = (S + T[0] * K[54].rgb) / sum; sg[b] = vec4(c0 <= 1.0 ? s0 : mix(sg[b].rgb, s0, 1.0 / c0), c0); sg[b + 1u] = vec4(cA <= 1.0 ? T[1] / sum : mix(sg[b + 1u].rgb, T[1] / sum, 1.0 / cA), cA); sg[b + 2u] = vec4(cB <= 1.0 ? T[2] / sum : mix(sg[b + 2u].rgb, T[2] / sum, 1.0 / cB), cB);
	if (CLOSE > 0.5) { sg[b + 2u].w = c0 <= 1.0 ? sky / sum : mix(old, sky / sum, 1.0 / c0); }                  // (before the cut that place says how much of it is bare sky: the wide lamps stand there)
}

void main() {
	uint every = max(pc.every, 1u); uint i = gl_GlobalInvocationID.x * every + pc.first; if (i >= pc.count) { return; }
	if (pc.what == 2u) {                                                        // squares of sand, 64 x 64 round him; each keeps its place in the picture while he walks on, new ones come in where old ones drop out
		vec2 at = K[142].xy + mod(vec2(float(i % 64u), float(i / 64u)) - K[142].xy, 64.0); bool unseen = any(lessThan(at, K[142].zw)) || any(greaterThanEqual(at, K[142].zw + 64.0)); vec2 q = (at + 0.5) * (K[134].z / 32.0); vec4 e = textureLod(ground, spot(q), 0.0); vec3 n = normalize(vec3(e.y, e.z, sqrt(max(1.0 - e.y * e.y - e.z * e.z, 0.01)))); vec3 o = vec3(q, e.x + GROUND_Z) + n * 0.004;
		uint rays = max(uint(K[63].y), 4u); uint frame = uint(K[63].z); vec3 a = vec3(0.0); vec3 b = vec3(0.0); uint h0 = pcg(i * 2u + 911u); uint h1 = pcg(i * 2u + 912u); vec2 shift = vec2(float(h0 >> 8u), float(h1 >> 8u)) / 16777216.0;
		for (uint r = 0u; r < rays; r++) {
			uint ix = frame * rays + r; vec3 w = lobe(n, fract(shift + vec2(float(ix % 65521u)) * vec2(0.7548776662, 0.5698402910))); vec3 c = w.z > 0.0 ? heaven(w) : K[130].rgb * SAND; b += c; float t = 1e9; uint h = walk(o, w, t, false, 2u);
			if (h == NONE) { a += c; continue; }
			uvec4 u = tri[h]; u.w &= 255u; vec3 p = P[u.x].xyz; vec3 fn = cross(P[u.y].xyz - p, P[u.z].xyz - p); uint g = pof[u.x]; if (dot(fn, w) > 0.0 && u.w < 2u) { g += uint(K[129][u.w]); }
			if (g < N_POINT) { a += K[58u + u.w].rgb * (acc[g * 5u].rgb + acc[g * 5u + 1u].rgb * K[54].rgb); }
		}
		float c0 = K[64].x > 0.0 || unseen ? 1.0 : min(sg[i * 2u].w + 1.0, K[63].w * 2.0); sg[i * 2u] = vec4(c0 <= 1.0 ? a : mix(sg[i * 2u].rgb, a, 1.0 / c0), c0); sg[i * 2u + 1u] = vec4(c0 <= 1.0 ? b : mix(sg[i * 2u + 1u].rgb, b, 1.0 / c0), 0.0);
		imageStore(shade_img, ivec2(int(i % 64u), int(i / 64u)), vec4(sg[i * 2u].rgb / max(sg[i * 2u + 1u].rgb, vec3(1e-7)), 1.0)); return;
	}
	if (pc.what == 4u) {                                                        // what his hair has round it, from 64 directions of the head
		seed = pcg(i * 31u + uint(K[63].z) * 1723u + 5u); vec3 S = vec3(0.0); vec3 T[3] = vec3[3](vec3(0.0), vec3(0.0), vec3(0.0));
		int many = CLOSE > 0.5 ? 12 : 4; float sky = 0.0;
		for (int m = 0; m < many; m++) {
			vec2 e = (vec2(float(i % 8u), float(i / 8u)) + vec2(rnd(), rnd())) / 4.0 - 1.0; vec3 r = vec3(e, 1.0 - abs(e.x) - abs(e.y)); if (r.z < 0.0) { r.xy = (1.0 - abs(r.yx)) * vec2(r.x >= 0.0 ? 1.0 : -1.0, r.y >= 0.0 ? 1.0 : -1.0); } r = normalize(r);
			sky += float(look(K[136].xyz, K[137].xyz * r.x + K[138].xyz * r.y + K[139].xyz * r.z, 3u, S, T));
		}
		hold(20480u + i * 3u, S, T, float(many), sky); return;
	}
	if (pc.what == 3u) {                                                        // what brushed steel mirrors, by the way it throws the look back
		uint c = i % 1024u; const float at[4] = float[4](0.10, 0.45, 0.70, 0.86); uint frame = uint(K[63].z); seed = pcg(i * 13u + frame * 977u); vec2 e = (vec2(float(c % 32u), float(c / 32u)) + 0.5) / 16.0 - 1.0;
		vec3 r = vec3(e, 1.0 - abs(e.x) - abs(e.y)); if (r.z < 0.0) { r.xy = (1.0 - abs(r.yx)) * vec2(r.x >= 0.0 ? 1.0 : -1.0, r.y >= 0.0 ? 1.0 : -1.0); } r = normalize(r);
		vec3 o = K[131].xyz + K[132].xyz * at[i / 1024u]; vec3 v = normalize(K[135].xyz - o); vec3 n = v + r; n = dot(n, n) < 1e-3 ? normalize(cross(v, vec3(0.3, 0.5, 0.8))) : normalize(n); vec3 x; vec3 y; axes(n, x, y);
		vec3 S = vec3(0.0); vec3 T[3] = vec3[3](vec3(0.0), vec3(0.0), vec3(0.0)); float sum = 1e-6; float sky = 0.0; const float A2 = 0.00457; int many = CLOSE > 0.5 ? 16 : 4;
		for (int m = 0; m < many; m++) {
			float u = rnd(); float a = 6.2831853 * rnd(); float ct = sqrt((1.0 - u) / (1.0 + (A2 - 1.0) * u)); float st = sqrt(max(1.0 - ct * ct, 0.0)); vec3 h = x * (st * cos(a)) + y * (st * sin(a)) + n * ct; vec3 w = 2.0 * dot(v, h) * h - v;
			if (dot(w, n) <= 0.0) { continue; } sum += 1.0; sky += float(look(o + w * 0.006, w, 2u, S, T));
		}
		uint b = 8192u + i * 3u; hold(b, S, T, sum, sky);
		ivec2 q = ivec2(int(c % 32u) + 32 * int(i / 1024u), int(c / 32u)); for (int k = 0; k < 3; k++) { imageStore(sees_img, q + ivec2(0, 32 * k), vec4(sg[b + uint(k)].rgb, k == 0 && CLOSE > 0.5 ? sg[b + 2u].w : 1.0)); } return;
	}
	uvec2 g = pt[i]; vec3 n = N[g.x].xyz * (g.y == 1u ? -1.0 : 1.0); vec3 o = P[g.x].xyz + n * 0.0012;
	uint rays = uint(K[63].y); uint frame = uint(K[63].z) / every; seed = pcg(i * 9781u + frame * 6271u + 77u); uint h0 = pcg(i * 2u + 11u); uint h1 = pcg(i * 2u + 12u); vec2 shift = vec2(float(h0 >> 8u), float(h1 >> 8u)) / 16777216.0;
	uint on[3]; uint m = 0u; for (uint j = 0u; j < 3u; j++) { if (K[51u + j].w > 0.0) { on[m++] = j; } }
	vec3 S = vec3(0.0); vec3 T[3] = vec3[3](vec3(0.0), vec3(0.0), vec3(0.0)); float got = 0.0; float tot = 0.0;
	for (uint r = 0u; r < rays; r++) {
		uint ix = frame * rays + r; vec2 u = fract(shift + vec2(float(ix % 65521u)) * vec2(0.7548776662, 0.5698402910)); vec3 w = lobe(n, u);
		float t = 1e9; uint h = walk(o, w, t, false, 2u); uint j = m > 0u ? on[min(uint(rnd() * float(m)), m - 1u)] : 0u; vec3 l = K[51u + j].xyz; float each = float(m);
		if (h != NONE) {
			uvec4 q = tri[h]; q.w &= 255u; vec3 a = P[q.x].xyz; vec3 fn = normalize(cross(P[q.y].xyz - a, P[q.z].xyz - a)); bool behind = dot(fn, w) > 0.0; if (behind) { fn = -fn; }
			vec3 c = K[58u + q.w].rgb; uint p = pof[q.x]; if (behind && q.w < 2u) { p += uint(K[129][q.w]); }
			if (p < N_POINT) { S += c * acc[p * 5u].rgb; T[0] += c * acc[p * 5u + 1u].rgb; T[1] += c * acc[p * 5u + 2u].rgb; T[2] += c * acc[p * 5u + 3u].rgb; }
			float nl = dot(fn, l); if (m > 0u && nl > 0.0) { if (open_way(o + w * t + fn * 0.002, l)) { T[j] += c * nl / PI * each; } }
			continue;
		}
		vec3 q; vec3 qn;
		if (w.z < 0.35 && meets(o, w, q, qn)) {
			float k = fall(length(q.xy - HERO)); vec3 p = q + qn * 0.004; vec4 e = textureLod(sand_sky, spot(q.xy), 0.0);
			if (open_way(p, lobe(qn, vec2(rnd(), rnd())))) { S += e.rgb * SAND * (k * K[64].w); T[0] += SAND * SAND * (e.a * k); }
			if (m > 0u && dot(qn, l) > 0.0) { float f = clear_of(q.xy, l); if (f > 0.0) { if (open_way(p, l)) { T[j] += sand(qn, -w, l, k) * (f * each); } } }
			continue;
		}
		float el = degrees(asin(clamp(w.z, -1.0, 1.0))); uint az = uint(mod(degrees(atan(w.y, w.x)), 360.0) * 2.0) % 720u;
		if (el < uintBitsToFloat(hor[az])) {
			float k = fall(max((o.z + 0.5) / max(-w.z, 0.004), 11.0)); S += K[130].rgb * SAND * (k * K[64].w); if (m > 0u) { T[j] += sand(vec3(0.0, 0.0, 1.0), normalize(vec3(-w.xy, max(-w.z, 0.02))), l, k) * each; }
		} else { S += heaven(w); }
	}
	vec3 x; vec3 y; axes(K[57].xyz, x, y); float sh = sin(K[57].w);
	for (int k = 0; k < 2; k++) { float r = sqrt(rnd()) * sh; float a = rnd() * 2.0 * PI; vec3 v = x * (r * cos(a)) + y * (r * sin(a)) + K[57].xyz * sqrt(1.0 - r * r); float c = dot(n, v); if (c > 0.0) { tot += c; if (open_way(o, v)) { got += c; } } }
	float f = 1.0 / float(rays); float most = max(K[63].w / float(every), 1.0); uint b = i * 5u; bool fresh = K[64].x > 0.0;
	float c0 = fresh ? 1.0 : min(acc[b + 4u].x + 1.0, most); float cA = fresh || K[64].y > 0.0 ? 1.0 : min(acc[b + 2u].w + 1.0, most); float cB = fresh || K[64].z > 0.0 ? 1.0 : min(acc[b + 3u].w + 1.0, most);
	acc[b] = c0 <= 1.0 ? vec4(S * f, got) : mix(acc[b], vec4(S * f, got), 1.0 / c0); acc[b + 1u] = c0 <= 1.0 ? vec4(T[0] * f, tot) : mix(acc[b + 1u], vec4(T[0] * f, tot), 1.0 / c0);
	acc[b + 2u] = vec4(cA <= 1.0 ? T[1] * f : mix(acc[b + 2u].rgb, T[1] * f, 1.0 / cA), cA); acc[b + 3u] = vec4(cB <= 1.0 ? T[2] * f : mix(acc[b + 3u].rgb, T[2] * f, 1.0 / cB), cB); acc[b + 4u] = vec4(c0, 0.0, 0.0, 0.0);
}
