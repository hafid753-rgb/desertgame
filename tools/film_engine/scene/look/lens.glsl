#[compute]
#version 450
// The lens: everything out of the plane of focus is spread over its disc, weighted so that what is sharp keeps its edge.
// Works on light already multiplied by coverage; 1 - alpha is how much open sky a pixel sees.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D colour_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D tile_tex;
layout(rgba16f, set = 0, binding = 4) uniform restrict writeonly image2D geo;
layout(push_constant, std430) uniform P { float mode; float a; float b; float c; } p;

float disc(float z) { return z > 1e6 ? R_INF : R_INF * abs(z - FOCUS) / max(z, 0.05); }

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (p.mode < 0.5) {                                                    // the widest disc in each block of 8 x 8 and the blocks round it
		ivec2 n = ivec2(SIZE); float m = 0.0;
		for (int j = -4; j < 12; j += 2) { for (int i = -4; i < 12; i += 2) { ivec2 q = clamp(px * 8 + ivec2(i, j), ivec2(0), n - 1); m = max(m, disc(metres(texelFetch(depth_tex, q, 0).r))); } }
		imageStore(geo, px, vec4(min(m, 16.0))); return;
	}
	if (px.x >= int(SIZE.x) || px.y >= int(SIZE.y)) { return; }
	vec4 c = texelFetch(colour_tex, px, 0); float z = metres(texelFetch(depth_tex, px, 0).r); float r = disc(z); vec2 at = vec2(px) + 0.5; float R = textureLod(tile_tex, at / SIZE, 0.0).r;
	float w = 1.0 / max(PI * r * r, 1.0); vec4 sum = c * w; float tot = w;
	if (R > 0.55) {
		int n = int(clamp(PI * (R + 0.5) * (R + 0.5) * 0.9, 6.0, 72.0)); float turn = hash(uvec3(px, 7)) * 6.2831853;
		for (int i = 0; i < n; i++) {
			float d = sqrt((float(i) + 0.5) / float(n)) * (R + 0.5); float a = float(i) * 2.39996323 + turn; vec2 q = at + vec2(cos(a), sin(a)) * d; ivec2 iq = clamp(ivec2(q), ivec2(0), ivec2(SIZE) - 1);
			float zj = metres(texelFetch(depth_tex, iq, 0).r); float rj = disc(zj); if (zj > z * 1.04 + 0.02) { rj = min(rj, r); }
			float dd = length(vec2(iq) + 0.5 - at); float wj = clamp(rj + 0.5 - dd, 0.0, 1.0) / max(PI * rj * rj, 1.0); if (dd < 0.5) { wj = 0.0; }
			sum += texelFetch(colour_tex, iq, 0) * wj; tot += wj;
		}
	}
	imageStore(geo, px, max(sum / tot, vec4(0.0)));
}
