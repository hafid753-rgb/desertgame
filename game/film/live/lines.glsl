#[compute]
#version 450
// Robe and scarf, their threads, pulled line by line. Every thread lies on a straight line: along the cloth, across it, or on one of its two slants. One small job takes such a line (or
// several short ones, 197 points at most) into its own quick memory, pulls what shares no point at the same time, round after round, and puts it back. So the card has to be waited for four
// times in a small step, where cloth.glsl (2, 3, 4) waits for it twenty-six times: that waiting was most of what the cloth took.  (tools/lines.py lays the threads out)
// WAY: 0 along (it first does cloth.glsl's 0 and 1: the wind and a step ahead) | 1 across | 2, 3 the slants; the last notes how far every point has come in this step, for cloth.glsl's 16
layout(constant_id = 0) const int WAY = 0;
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Xb { vec4 X[]; };               // place, inverse mass
layout(set = 0, binding = 1, std430) restrict buffer Qb { vec4 Q[]; };                        // where it is going
layout(set = 0, binding = 2, std430) restrict readonly buffer Tb { vec4 T[]; };               // speed
layout(set = 0, binding = 3, std430) restrict buffer Db { vec4 D[]; };                        // how far it has come
layout(set = 0, binding = 4, std430) restrict buffer Ab { vec4 A[]; };                        // facing, wind
layout(set = 0, binding = 5, std430) restrict readonly buffer Weave { uint weave[]; };
layout(set = 0, binding = 6, std430) restrict readonly buffer Quads { uvec4 quad[]; };
layout(set = 0, binding = 7, std430) restrict readonly buffer Rest { vec4 rest[]; };
layout(set = 0, binding = 8, std430) restrict readonly buffer Now { vec4 W[]; };              // see film_live.gd
layout(set = 0, binding = 9, std430) restrict readonly buffer Lines { vec4 line[]; };         // the points of all lines, one behind the other: which, how long the thread to the next one is, how far the fifth and the fifteenth from here may get (below 0: there is none)
layout(set = 0, binding = 10, std430) restrict readonly buffer Jobs { uvec4 job[]; };         // where its points begin, how many, how soft its threads are, how softly it bends
layout(push_constant, std430) uniform Push { uint first; uint wind; float since; float dt; float soft; uint rounds; float spare0; float spare1; } pc;
#include "air.glslinc"

const uint N = gl_WorkGroupSize.x;
shared vec4 P[200];
shared vec3 L[200];

void pull(uint a, uint b, float far, float soft, bool least) {
	vec4 p = P[a]; vec4 q = P[b]; vec3 d = p.xyz - q.xyz; float l = length(d) + 1e-12; if (least && l <= far) { return; }
	d *= (l - far) / (p.w + q.w + soft) / l; P[a].xyz = p.xyz - d * p.w; P[b].xyz = q.xyz + d * q.w;
}

void main() {
	uvec4 it = job[pc.first + gl_WorkGroupID.x]; uint n = it.y; uint me = gl_LocalInvocationID.x; float soft = uintBitsToFloat(it.z) * pc.soft; float stiff = uintBitsToFloat(it.w) * pc.soft;
	for (uint k = me; k < n; k += N) {
		vec4 e = line[it.x + k]; uint i = floatBitsToUint(e.x); L[k] = e.yzw;
		if (WAY == 0) { if (pc.wind > 0u) { facing(i); } P[k] = ahead(i); } else { P[k] = Q[i]; }
	}
	barrier();
	if (WAY < 2) {
		for (uint c = 0u; c < 2u; c++) {
			for (uint j = me; ; j += N) { uint k = 10u * (j / 5u) + 5u * c + j % 5u; if (k + 5u >= n) { break; } if (L[k].y >= 0.0) { pull(k, k + 5u, L[k].y, 0.0, true); } }
			barrier();
		}
		for (uint c = 0u; c < 2u; c++) {
			for (uint j = me; ; j += N) { uint k = 30u * (j / 15u) + 15u * c + j % 15u; if (k + 15u >= n) { break; } if (L[k].z >= 0.0) { pull(k, k + 15u, L[k].z, 0.0, true); } }
			barrier();
		}
		for (uint c = 0u; c < 3u; c++) {
			for (uint k = me * 3u + c; k + 2u < n; k += N * 3u) {
				if (L[k].x < 0.0 || L[k + 1u].x < 0.0) { continue; }
				vec4 p = P[k]; vec4 o = P[k + 1u]; vec4 q = P[k + 2u]; vec3 d = (0.5 * (p.xyz + q.xyz) - o.xyz) / (0.25 * (p.w + q.w) + o.w + stiff);
				P[k].xyz = p.xyz - d * (0.5 * p.w); P[k + 2u].xyz = q.xyz - d * (0.5 * q.w); P[k + 1u].xyz = o.xyz + d * o.w;
			}
			barrier();
		}
	}
	for (uint c = 0u; c < 2u * pc.rounds; c++) {
		for (uint k = me * 2u + c % 2u; k + 1u < n; k += N * 2u) { if (L[k].x >= 0.0) { pull(k, k + 1u, L[k].x, soft, false); } }
		barrier();
	}
	for (uint k = me; k < n; k += N) { uint i = floatBitsToUint(line[it.x + k].x); Q[i] = P[k]; if (WAY == 3) { D[i] = vec4(P[k].xyz - X[i].xyz, 0.0); } }
}
