#[compute]
#version 450
// where the simulated points are at this moment: a smooth curve through four moments, 24 a second
layout(local_size_x = 64) in;
#include "boy.glslinc"

vec3 at(uint s, uint i, out uint part) {
	uint o = uint(K[0][s]) * N_COARSE * 2u + i * 2u; uint a = key[o]; uint b = key[o + 1u]; part = b >> 16u;
	return K[4u + s * 8u + part * 2u].xyz + vec3(a & 0xffffu, a >> 16u, b & 0xffffu) / 65535.0 * K[5u + s * 8u + part * 2u].xyz;
}

void main() {
	uint i = gl_GlobalInvocationID.x; if (i >= N_COARSE) { return; }
	uint p; vec3 q = at(1u, i, p) * K[1].y + at(2u, i, p) * K[1].z;
	if (K[1].x != 0.0 || K[1].w != 0.0) { q += at(0u, i, p) * K[1].x + at(3u, i, p) * K[1].w; }
	C[i] = vec4(q, float(p));
}
