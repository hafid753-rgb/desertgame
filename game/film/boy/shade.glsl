#[compute]
#version 450
// what each point has gathered, times how the lamps burn right now; smoothed over its neighbours; handed on to every drawn point as pictures
layout(local_size_x = 64) in;
#include "boy.glslinc"
layout(set = 1, binding = 0, rgba32f) uniform restrict writeonly image2D place_img;
layout(set = 1, binding = 1, rgba16f) uniform restrict writeonly image2D facing_img;
layout(set = 1, binding = 2, rgba16f) uniform restrict writeonly image2D front_img;
layout(set = 1, binding = 3, rgba16f) uniform restrict writeonly image2D back_img;
layout(push_constant, std430) uniform Push { uint mode; uint pad0; uint pad1; uint pad2; } pc;

vec3 facing(uint i) { return N[pt[i].x].xyz * (pt[i].y == 1u ? -1.0 : 1.0); }
vec4 get(uint i) { return pc.mode == 1u ? la[i] : lb[i]; }
vec4 all_(uint i) { return pc.mode == 4u ? lb[i] : la[i]; }      // (4: how much of its lamps every point sees, before the cut)

void main() {
	uint i = gl_GlobalInvocationID.x;
	if (pc.mode == 0u) {
		if (i >= N_POINT) { return; }
		uint b = i * 5u; la[i] = vec4(acc[b].rgb + acc[b + 1u].rgb * K[54].rgb + acc[b + 2u].rgb * K[55].rgb + acc[b + 3u].rgb * K[56].rgb, acc[b].w / max(acc[b + 1u].w, 1e-5));
	} else if (pc.mode < 3u) {
		if (i >= N_POINT) { return; }
		vec3 n = facing(i); vec4 s = get(i); float w = 1.0;
		for (uint k = 0u; k < 8u; k++) { uint j = nbr[i * 8u + k]; if (j == 0xffffffffu) { break; } float c = max(dot(n, facing(j)), 0.0); c *= c; c *= c; s += get(j) * c; w += c; }
		if (pc.mode == 1u) { lb[i] = s / w; } else { la[i] = s / w; }
	} else {
		if (i >= N_ALL) { return; }
		ivec2 at = ivec2(i % 2048u, i / 2048u); vec4 f = vec4(0.0); vec4 r = vec4(0.0);
		if (i < N_PLAY) {
			uint part = uint(C[ci[cs[i]]].w); uint o = uint(K[128][part]); uint bk = uint(K[129][part]);
			for (uint k = cs[i]; k < cs[i + 1u]; k++) { uint p = ci[k] + o; f += all_(p) * cw[k]; if (bk > 0u) { r += all_(p + bk) * cw[k]; } }
		} else if (i < LOW0) { uint o = (i - HEAD0) * 3u; for (uint k = 0u; k < 3u; k++) { f += all_(hi[o + k]) * hw[o + k]; } }
		else { f = all_(pof[i]); }
		vec3 p = P[i].xyz; vec3 n = N[i].xyz;
		if (pc.mode == 3u) { imageStore(place_img, at, vec4(p.x, p.z, -p.y, 1.0)); imageStore(facing_img, at, vec4(n.x, n.z, -n.y, 0.0)); }
		imageStore(front_img, at, max(f, vec4(0.0))); imageStore(back_img, at, max(r, vec4(0.0)));
	}
}
