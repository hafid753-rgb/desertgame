#[compute]
#version 450
// Before the cut he sits still under lamps whose every move is known: the light on him was worked out beforehand, with far more looks than there is time for here
// (tools/early_light.py), and is kept as a few numbers a point. Here they are only added up: the soft light round a point, and how much of three lamps it sees.
layout(local_size_x = 64) in;
#include "boy.glslinc"
layout(set = 1, binding = 0, std430) restrict readonly buffer Lit { uint lit[]; };          // 16 bits
layout(set = 1, binding = 1, std430) restrict readonly buffer Open { uint open_[]; };       // 8 bits
layout(set = 1, binding = 2, std430) restrict readonly buffer Now { float now[]; };         // this moment: light by colour; lamps; then what each lamp gives, over PI
layout(push_constant, std430) uniform Push { int parts; int shares; int a; int b; } q;

void main() {
	uint i = gl_GlobalInvocationID.x; if (i >= N_POINT) { return; }
	vec3 e = vec3(0.0); vec3 s = vec3(0.0); int o = 3 * q.parts;
	for (int k = 0; k < q.parts; k++) { int h = int(i) * q.parts + k; uint w = lit[h >> 1]; float u = float((h & 1) != 0 ? int(w) >> 16 : int(w << 16) >> 16) / 32767.0; e += u * vec3(now[k], now[k + q.parts], now[k + 2 * q.parts]); }
	for (int k = 0; k < q.shares; k++) { int h = int(i) * q.shares + k; float v = float(int(open_[h >> 2] << (24 - 8 * (h & 3))) >> 24) / 127.0; s += v * vec3(now[o + k], now[o + k + q.shares], now[o + k + 2 * q.shares]); }
	e = max(e, vec3(0.0)); s = clamp(s, vec3(0.0), vec3(1.0)); la[i] = vec4(e, 0.0); lb[i] = vec4(s, 0.0);
	vec3 n = N[pt[i].x].xyz * (pt[i].y == 1u ? -1.0 : 1.0);
	int z = o + 3 * q.shares + (pt[i].x >= uint(K[143].y) ? 18 : 0); vec3 all = e;                       // (his skin gets another share of the lamps than his clothes)
	for (int l = 0; l < 3; l++) { int p = z + l * 6; all += vec3(now[p + 3], now[p + 4], now[p + 5]) * (s[l] * max(dot(n, vec3(now[p], now[p + 1], now[p + 2])), 0.0)); }
	uint b = i * 5u; acc[b] = vec4(all, 0.0); acc[b + 1u] = vec4(0.0, 0.0, 0.0, 1.0); acc[b + 2u] = vec4(0.0); acc[b + 3u] = vec4(0.0); acc[b + 4u] = vec4(0.0);
}
