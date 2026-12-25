#[compute]
#version 450
// Robe and scarf, alive: the film's own cloth (tz/src/xpbd.py) on the graphics card. Threads that share no point are pulled together, in small steps of
// a 720th of a second: they hardly stretch, may shear, bend a little; wind pushes on them, they lie on him, on the sand and on themselves, with friction.
// WHAT: 0 facing and wind | 1 a step ahead | 2 threads | 3 spans (only stop it from getting longer) | 4 bending | 5 empty the cells | 6 into the cells | 7 who is near whom
// 8 cloth on cloth | 9 on him, on the sand; speed | 10 nearest point of him, looked up afresh | 11 how he faces | 12 what is drawn | 13 the collar goes under the scarf
// 14 take the film's cloth as it is now | 15 the middle of its world moves
layout(constant_id = 0) const int WHAT = 0;
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict buffer Xb { vec4 X[]; };                        // place, inverse mass
layout(set = 0, binding = 1, std430) restrict buffer Qb { vec4 Q[]; };                        // where it is going
layout(set = 0, binding = 2, std430) restrict buffer Tb { vec4 T[]; };                        // speed
layout(set = 0, binding = 3, std430) restrict buffer Db { vec4 D[]; };                        // push from other cloth
layout(set = 0, binding = 4, std430) restrict buffer Ab { vec4 A[]; };                        // facing, wind
layout(set = 0, binding = 5, std430) restrict readonly buffer Links { uvec4 link[]; };        // two points, length, how soft
layout(set = 0, binding = 6, std430) restrict readonly buffer Bends { uvec4 bend[]; };        // three points, how soft
layout(set = 0, binding = 7, std430) restrict readonly buffer Weave { uint weave[]; };        // the squares round a point, the points beside it
layout(set = 0, binding = 8, std430) restrict readonly buffer Quads { uvec4 quad[]; };
layout(set = 0, binding = 9, std430) restrict readonly buffer Rest { vec4 rest[]; };          // place on the pattern, piece, inverse mass
layout(set = 0, binding = 10, std430) restrict buffer Cells { uint cell_[]; };                // 65536 first ones, then the next of each
layout(set = 0, binding = 11, std430) restrict buffer Near { uint near[]; };                  // 30 a point: nearest point of him, how many pieces of cloth, which
layout(set = 0, binding = 12, std430) restrict buffer Shape { vec4 S[]; };                    // him: before | now | facing before | facing now
layout(set = 0, binding = 13, std430) restrict readonly buffer ShapeAt { uint sa[]; };        // the triangles round a point of him, the points beside it
layout(set = 0, binding = 14, std430) restrict readonly buffer ShapeTris { uvec4 st[]; };
layout(set = 0, binding = 15, std430) restrict readonly buffer Now { vec4 W[]; };             // see film_live.gd
layout(set = 0, binding = 16, std430) restrict buffer Coarse { vec4 C[]; };                   // what is drawn
layout(set = 0, binding = 17, std430) restrict readonly buffer Drawn { uvec4 drawn[]; };      // two points that make it, is it the collar
layout(set = 0, binding = 18, std430) restrict readonly buffer Wound { uvec4 wound[]; };      // the scarf's squares that lie round the neck
layout(set = 0, binding = 19, std430) restrict readonly buffer Leash { uvec2 leash[]; };      // the place on him where a point of robe or coil belongs, and how far it may ever get from there (0: as far as it likes)
#define LAND_SET 1
#include "../land/where.glslinc"
layout(push_constant, std430) uniform Push { uint first; uint count; float before; float now; float since; float dt; float soft; uint turn; } pc;       // before, now: how far he has got between two pictures; since: seconds from the first of them

#define BASE W[0].xyz
#define SHARE W[0].w
#define WIND W[1]
#define TAIL W[2]                     // how strong, where the scarf hangs free, how long, how wide
#define DRAG W[3].x
#define FASTEST W[3].y
#define CLOCK W[3].z
#define N_SHAPE uint(W[3].w)
#define RUBS W[4]                     // friction: robe, scarf, robe on sand, scarf on sand
#define NECK W[5].xyz
#define LEASHED W[5].w
#define SHIFT W[6].xyz
#define PACE W[6].w                   // how much faster its ripples run when he moves through the air
#define GO vec3(W[12].w, W[14].w, W[16].w)     // his own speed
#define PAST W[10].w                  // how fast the air goes past him
#define AT(i) uint(W[7][i])           // where in weave: squares, beside - and in sa
#define BSIDE(i) uint(W[8][i])
#define WAVE(i) W[9 + (i)]
const float WAKE = 0.76; const float TIGHT = 0.5;
const uint NONE = 0xffffffffu; const float THICK = 0.0045; const float APART = 0.0088; const float CELL = 0.0148; const uint MOST = 28u;

uint hash(ivec3 c) { return (uint(c.x) * 73856093u ^ uint(c.y) * 19349663u ^ uint(c.z) * 83492791u) & 65535u; }
vec3 him(uint i) { return mix(S[i].xyz, S[i + N_SHAPE].xyz, pc.now); }

vec3 closest(vec3 p, vec3 a, vec3 b, vec3 c) {                 // the point of a triangle nearest to p, as shares of its corners
	vec3 ab = b - a; vec3 ac = c - a; vec3 ap = p - a; float d1 = dot(ab, ap); float d2 = dot(ac, ap); if (d1 <= 0.0 && d2 <= 0.0) { return vec3(1.0, 0.0, 0.0); }
	vec3 bp = p - b; float d3 = dot(ab, bp); float d4 = dot(ac, bp); if (d3 >= 0.0 && d4 <= d3) { return vec3(0.0, 1.0, 0.0); }
	float vc = d1 * d4 - d3 * d2; if (vc <= 0.0 && d1 >= 0.0 && d3 <= 0.0) { float v = d1 / (d1 - d3 + 1e-20); return vec3(1.0 - v, v, 0.0); }
	vec3 cp = p - c; float d5 = dot(ab, cp); float d6 = dot(ac, cp); if (d6 >= 0.0 && d5 <= d6) { return vec3(0.0, 0.0, 1.0); }
	float vb = d5 * d2 - d1 * d6; if (vb <= 0.0 && d2 >= 0.0 && d6 <= 0.0) { float v = d2 / (d2 - d6 + 1e-20); return vec3(1.0 - v, 0.0, v); }
	float va = d3 * d6 - d5 * d4; if (va <= 0.0 && d4 - d3 >= 0.0 && d5 - d6 >= 0.0) { float v = (d4 - d3) / ((d4 - d3) + (d5 - d6) + 1e-20); return vec3(0.0, 1.0 - v, v); }
	float q = 1.0 / (va + vb + vc + 1e-30); return vec3(1.0 - (vb + vc) * q, vb * q, vc * q);
}

void main() {
	uint g = gl_GlobalInvocationID.x; if (g >= pc.count) { return; }
	uint i = pc.first + g;
	if (WHAT == 0) {
		vec3 n = vec3(0.0); uint o = AT(1); for (uint k = weave[i]; k < weave[i + 1u]; k++) { uvec4 f = quad[weave[o + k]]; n += cross(X[f.z].xyz - X[f.x].xyz, X[f.w].xyz - X[f.y].xyz); }
		n /= length(n) + 1e-15; float s = length(WIND.xyz); vec3 a = vec3(0.0); vec3 p = X[i].xyz - WIND.xyz * (0.62 * pc.since);
		for (int m = 0; m < 8; m++) { a += WAVE(m * 2 + 1).xyz * sin(dot(WAVE(m * 2).xyz, p) + WAVE(m * 2).w); }
		vec3 w = WIND.xyz + a * (s * WIND.w); float h = rest[i].x - TAIL.y;
		if (rest[i].z > 0.5) { w.z += WAKE * GO.z; }                                              // (his body takes the air at his neck along with it as he jumps and falls: the scarf slid up over his head and stood a metre above him)
		if (rest[i].z > 0.5 && h > -0.02 && TAIL.x > 0.0) {                                       // the gauze is a feather: its loose end rides the same breeze higher than the robe does, and ripples run down it
			float t = CLOCK + pc.since * PACE; float v = rest[i].y / TAIL.w; w += TAIL.x * pow(clamp(h / TAIL.z, 0.15, 1.0), 0.6) * vec3(0.62 + 0.10 * sin(t * 1.7), 0.60 + 0.14 * sin(t * 1.1 + 2.0), 0.20 + 0.13 * sin(t * 2.3 + 1.0));
			float fl = 0.9 * sin(6.2832 * (h / 0.80 - 1.1 * t) + 0.5 * v + 2.6) + 1.0 * sin(6.2832 * (h / 0.46 - 1.9 * t) + 1.6 * v) + 0.75 * sin(6.2832 * (h / 0.27 - 3.1 * t) - 2.3 * v + 1.7) + 0.40 * sin(6.2832 * (h / 0.17 - 4.6 * t) + 3.1 * v + 4.0);
			w += n * (0.50 * (TAIL.x + 0.75 * max(s, PAST)) * h / TAIL.z * fl);
		}
		A[i * 2u] = vec4(n, 0.0); A[i * 2u + 1u] = vec4(w, 0.0);
	} else if (WHAT == 1) {
		vec3 v = T[i].xyz; vec3 m = vec3(0.0); uint a = weave[AT(2) + i]; uint b = weave[AT(2) + i + 1u]; for (uint k = a; k < b; k++) { m += T[weave[AT(3) + k]].xyz; }
		v += 0.012 * (m / float(max(b - a, 1u)) - v); vec3 n = A[i * 2u].xyz; vec3 r = A[i * 2u + 1u].xyz - v; float s = length(r); if (s > 5.0) { r *= (5.0 + 0.25 * (s - 5.0)) / s; s = 5.0 + 0.25 * (s - 5.0); } v += pc.dt * (n * (5.0 * s * dot(r, n)) + r * (0.14 * s + DRAG) + vec3(0.0, 0.0, -9.81));
		s = length(v - GO); if (s > FASTEST) { v = GO + (v - GO) * (FASTEST / s); }                  // (as fast as that beside him, not over the ground: he rides faster)
		Q[i] = vec4(X[i].xyz + pc.dt * v, X[i].w);
	} else if (WHAT == 2 || WHAT == 3) {
		uint a = link[i].x; uint b = link[i].y; vec2 c = uintBitsToFloat(link[i].zw); vec4 p = Q[a]; vec4 q = Q[b]; vec3 d = p.xyz - q.xyz; float l = length(d) + 1e-12; float w = p.w + q.w; if (w <= 0.0) { return; }
		if (WHAT == 3 && l <= c.x) { return; }
		d *= (l - c.x) / (w + (WHAT == 2 ? c.y * pc.soft : 0.0)) / l; Q[a].xyz = p.xyz - d * p.w; Q[b].xyz = q.xyz + d * q.w;
	} else if (WHAT == 4) {
		uint a = bend[i].x; uint m = bend[i].y; uint b = bend[i].z; float soft = uintBitsToFloat(bend[i].w); vec4 p = Q[a]; vec4 o = Q[m]; vec4 q = Q[b];
		vec3 d = (0.5 * (p.xyz + q.xyz) - o.xyz) / (0.25 * (p.w + q.w) + o.w + soft * pc.soft); Q[a].xyz = p.xyz - d * (0.5 * p.w); Q[b].xyz = q.xyz - d * (0.5 * q.w); Q[m].xyz = o.xyz + d * o.w;
	} else if (WHAT == 5) {
		cell_[i] = NONE;
	} else if (WHAT == 6) {
		cell_[65536u + i] = atomicExchange(cell_[hash(ivec3(floor(Q[i].xyz / CELL)))], i);
	} else if (WHAT == 7) {
		vec3 p = Q[i].xyz; ivec3 c = ivec3(floor(p / CELL)); uint n = 0u; vec4 r = rest[i]; uint o = i * 30u;
		for (int x = -1; x <= 1; x++) { for (int y = -1; y <= 1; y++) { for (int z = -1; z <= 1; z++) {
			ivec3 e = c + ivec3(x, y, z); uint j = cell_[hash(e)];
			for (int guard = 0; guard < 200 && j != NONE; guard++) {
				vec3 q = Q[j].xyz; vec3 d = p - q;
				if (j != i && n < MOST && dot(d, d) <= CELL * CELL && all(equal(ivec3(floor(q / CELL)), e))) { vec4 s = rest[j]; vec2 u = r.xy - s.xy; if (r.z != s.z || dot(u, u) >= 0.0001860496) { near[o + 2u + n] = j; n++; } }          // (not the neighbours it is woven with: 1.55 x APART)
				j = cell_[65536u + j];
			}
		} } }
		near[o + 1u] = n;
	} else if (WHAT == 8) {
		vec4 p = Q[i]; vec3 a = vec3(0.0); vec3 x = p.xyz - X[i].xyz; uint n = near[i * 30u + 1u]; float m = 0.0;
		for (uint k = 0u; k < n; k++) {
			uint j = near[i * 30u + 2u + k]; vec4 q = Q[j]; vec3 d = p.xyz - q.xyz; float l = dot(d, d); if (l >= APART * APART) { continue; }
			l = sqrt(l) + 1e-9; float push = (APART - l) * p.w / (p.w + q.w); d /= l; a += d * push; m += 1.0;
			vec3 r = x - (q.xyz - X[j].xyz); r -= d * dot(r, d); float t = length(r); if (t > 1e-12) { a -= r * min(0.5, 0.5 * push / t); }
		}
		D[i] = vec4(a / max(1.0, m * 0.5), 0.0);
	} else if (WHAT == 9) {
		vec3 p = Q[i].xyz + D[i].xyz; vec3 x = X[i].xyz; bool gauze = rest[i].z > 0.5; uint N = N_SHAPE; uint n = near[i * 30u]; vec3 d = p - him(n); float best = dot(d, d);
		if (best <= 0.0036) {
			uint k = sa[BSIDE(2) + n]; uint b = sa[BSIDE(2) + n + 1u]; uint m = n;                   // on to a nearer neighbour as long as there is one (one plain loop: two in one another crash Mesa's software driver)
			for (uint s = 0u; s < 64u && k < b; s++) {
				uint q = sa[BSIDE(3) + k]; d = p - him(q); float e = dot(d, d); if (e < best) { best = e; m = q; }
				k++; if (k == b && m != n && s < 40u) { n = m; k = sa[BSIDE(2) + n]; b = sa[BSIDE(2) + n + 1u]; }
			}
			n = m;
			near[i * 30u] = n; float bd = 1e9; uvec3 bt = uvec3(0u); vec3 bc = vec3(0.0); vec3 c = vec3(0.0);
			for (uint k = sa[BSIDE(0) + n]; k < sa[BSIDE(0) + n + 1u]; k++) {
				uvec3 t = st[sa[BSIDE(1) + k]].xyz; vec3 A_ = him(t.x); vec3 B_ = him(t.y); vec3 C_ = him(t.z); vec3 w = closest(p, A_, B_, C_); vec3 o = A_ * w.x + B_ * w.y + C_ * w.z; d = p - o; float e = dot(d, d); if (e < bd) { bd = e; bt = t; bc = w; c = o; }
			}
			if (bd < 1e8) {
				vec3 now_ = S[bt.x + N].xyz * bc.x + S[bt.y + N].xyz * bc.y + S[bt.z + N].xyz * bc.z; vec3 was = S[bt.x].xyz * bc.x + S[bt.y].xyz * bc.y + S[bt.z].xyz * bc.z; vec3 skin = (now_ - was) * (pc.now - pc.before);       // how far his skin went in this step
				vec3 f0 = S[bt.x + 2u * N].xyz * bc.x + S[bt.y + 2u * N].xyz * bc.y + S[bt.z + 2u * N].xyz * bc.z; vec3 f1 = S[bt.x + 3u * N].xyz * bc.x + S[bt.y + 3u * N].xyz * bc.y + S[bt.z + 3u * N].xyz * bc.z; vec3 f = normalize(mix(f0, f1, pc.now) + vec3(0.0, 0.0, 1e-9));
				float far = sqrt(bd); float push = 0.0; if (dot(p - c, f) >= 0.0) { if (far < THICK) { push = THICK - far; if (far > 1e-5) { f = (p - c) / far; } } } else if (far <= 0.03) { push = min(THICK + far, 0.003); if (far > 1e-5) { f = (c - p) / far; } }
				if (push > 0.0) { p += f * push; vec3 r = p - x - skin; r -= f * dot(r, f); float t = length(r); if (t > 1e-12) { p -= r * min(1.0, (gauze ? RUBS.y : RUBS.x) * push / t); } }
			}
		}
		float L = uintBitsToFloat(leash[i].y); if (gauze) { L *= 1.0 - TIGHT * smoothstep(1.0, 3.5, abs(GO.z)); }      // (wound round his neck it stays there in a leap)
		if (LEASHED > 0.5 && L > 0.0) { vec3 a = him(leash[i].x); vec3 e = p - a; float l = length(e); if (l > L) { p = a + e * (L / l); } }          // (never reached in the film: it only keeps his clothes on and about him when he runs, tumbles and strikes)
		vec2 o = p.xy + BASE.xy; float h = p.z + BASE.z - land(o) - 0.003;
		if (h < 0.0) {
			const float e = 0.0115; vec3 f = normalize(vec3(land(o - vec2(e, 0.0)) - land(o + vec2(e, 0.0)), land(o - vec2(0.0, e)) - land(o + vec2(0.0, e)), 2.0 * e)); float push = -h * f.z;
			p += f * push; vec3 r = p - x; r -= f * dot(r, f); float t = length(r); if (t > 1e-12) { p -= r * min(1.0, (gauze ? RUBS.w : RUBS.z) * push / t); }
		}
		T[i] = vec4((p - x) / pc.dt, 0.0); X[i].xyz = p;
	} else if (WHAT == 10) {                                                                       // an eighth of the cloth a picture looks through all of him, coarsely; from there it finds its own way
		i = g * 8u + pc.turn % 8u; if (i >= pc.first) { return; }
		// (him as he was when this picture begins, for so is the cloth: beside him as he will be, five centimetres on, a collar at his throat would be nearest to the back of his neck and slip through it)
		vec3 p = X[i].xyz; uint n = min(near[i * 30u], N_SHAPE - 1u); vec3 d = p - S[n].xyz; float best = dot(d, d) * 0.98; for (uint k = pc.turn % 3u; k < N_SHAPE; k += 3u) { d = p - S[k].xyz; float e = dot(d, d); if (e < best) { best = e; n = k; } }
		near[i * 30u] = n;
	} else if (WHAT == 11) {
		uint N = N_SHAPE; vec3 n = vec3(0.0); for (uint k = sa[i]; k < sa[i + 1u]; k++) { uvec4 t = st[sa[BSIDE(1) + k]]; vec3 a = S[t.x + N].xyz; n += cross(S[t.y + N].xyz - a, S[t.z + N].xyz - a); }
		S[i + 2u * N] = S[i + 3u * N]; S[i + 3u * N] = vec4(n / max(length(n), 1e-15), 0.0);
	} else if (WHAT == 12) {
		uvec4 a = drawn[i]; vec3 p = 0.5 * (X[a.x].xyz + X[a.y].xyz) + BASE; C[i] = vec4(mix(C[i].xyz, p, SHARE), rest[a.x].z);
	} else if (WHAT == 13) {                                                                       // where the robe's collar would show through the scarf wound over it, it is laid back beneath
		uvec4 a = drawn[i]; if (a.z == 0u) { return; }
		vec3 p = 0.5 * (X[a.x].xyz + X[a.y].xyz); float most = 0.0; vec3 go = vec3(0.0);
		for (uint k = 0u; k < pc.turn; k++) {
			uvec4 q = wound[k]; vec3 x0 = X[q.x].xyz; vec3 x1 = X[q.y].xyz; vec3 x2 = X[q.z].xyz; vec3 x3 = X[q.w].xyz; vec3 c = 0.25 * (x0 + x1 + x2 + x3); vec3 r = p - c; if (dot(r, r) > 0.00057) { continue; }
			vec3 n = normalize(cross(x2 - x0, x3 - x1) + vec3(0.0, 0.0, 1e-12)); if (dot(n, c - NECK) < 0.0) { n = -n; }
			float h = dot(r, n); if (h > -0.0035 && h < 0.022 && length(r - h * n) < 0.009 && h + 0.0045 > most) { most = h + 0.0045; go = n; }
		}
		C[i].xyz -= go * (most * SHARE);
	} else if (WHAT == 14) {
		uvec4 a = drawn[i]; vec3 p = C[i].xyz - BASE; vec4 v = vec4((p - X[a.x].xyz) / max(pc.dt, 1e-4), 0.0); if (pc.turn == 0u) { v = vec4(0.0); }
		X[a.x].xyz = p; X[a.y].xyz = p; T[a.x] = v; T[a.y] = v;
	} else if (WHAT == 15) {
		if (g < pc.turn) { X[g].xyz -= SHIFT; }
		if (g < N_SHAPE) { S[g].xyz -= SHIFT; }
	}
}
