#[compute]
#version 450
// the tree of boxes round his clothes, drawn tight again: leaves first, then level by level up to the root
layout(local_size_x = 64) in;
#include "boy.glslinc"
layout(push_constant, std430) uniform Push { uint level; uint count; uint whole; uint pad; } pc;

void join(uint n) { box[n * 2u] = vec4(min(box[n * 4u].xyz, box[n * 4u + 2u].xyz), 0.0); box[n * 2u + 1u] = vec4(max(box[n * 4u + 1u].xyz, box[n * 4u + 3u].xyz), 0.0); }

void main() {
	uint i = gl_GlobalInvocationID.x;
	if (pc.whole == 1u) { if (i == 0u) { for (uint n = (1u << (pc.level + 1u)) - 1u; n >= 1u; n--) { join(n); } } return; }       // the last few levels in one go
	if (i >= pc.count) { return; }
	uint n = (1u << pc.level) + i;
	if (pc.level < DEPTH) { join(n); return; }
	vec3 lo = vec3(1e9); vec3 hi_ = vec3(-1e9); uint a = uint((i * N_TRI) >> DEPTH); uint b = uint(((i + 1u) * N_TRI) >> DEPTH);
	for (uint k = a; k < b; k++) { uvec4 t = tri[k]; vec3 p = P[t.x].xyz; vec3 q = P[t.y].xyz; vec3 r = P[t.z].xyz; lo = min(lo, min(p, min(q, r))); hi_ = max(hi_, max(p, max(q, r))); }
	box[n * 2u] = vec4(lo - 1e-5, 0.0); box[n * 2u + 1u] = vec4(hi_ + 1e-5, 0.0);
}
