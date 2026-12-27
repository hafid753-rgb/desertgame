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
layout(push_constant, std430) uniform P { float mode; float turn; float most; float pad; } p;          // mode 0, 2: tiles; 1: the lens; 3: whose movement. turn: another set of looks in every picture, evened out by the averaging that follows; most: how many looks at the most

float disc(float z) { return z > 1e6 ? R_FAR : R_FAR * abs(z - FOCUS) / max(z, 0.05); }

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (p.mode < 0.5) {                                                    // the widest disc in each block of 8 x 8 and the blocks round it
		ivec2 n = ivec2(SIZE); float m = 0.0;
		for (int j = -4; j < 12; j += 2) { for (int i = -4; i < 12; i += 2) { ivec2 q = clamp(px * 8 + ivec2(i, j), ivec2(0), n - 1); m = max(m, disc(metres(texelFetch(depth_tex, q, 0).r))); } }
		imageStore(geo, px, vec4(min(m, WIDE))); return;
	}
	if (p.mode > 1.5 && p.mode < 2.5) {                                                    // the widest disc that reaches a block from farther away
		ivec2 n = textureSize(tile_tex, 0); if (px.x >= n.x || px.y >= n.y) { return; } int k = int(ceil(WIDE / 8.0)); float m = 0.0;
		for (int j = -k; j <= k; j++) { for (int i = -k; i <= k; i++) { ivec2 q = px + ivec2(i, j); if (q.x < 0 || q.y < 0 || q.x >= n.x || q.y >= n.y) { continue; } float r = texelFetch(tile_tex, q, 0).r; if (r + 8.0 >= 8.0 * length(vec2(i, j))) { m = max(m, r); } } }
		imageStore(geo, px, vec4(m)); return;
	}
	if (px.x >= int(SIZE.x) || px.y >= int(SIZE.y)) { return; }
	if (p.mode > 2.5) {                                                    // whose movement a pixel shares: that of the nearest thing whose disc reaches it. -> its way since the last picture, in pixels; how near it is (-40: sky)
		ivec2 at = px; float b = texelFetch(depth_tex, px, 0).r; float R = p.most > 0.0 ? texelFetch(tile_tex, px / 8, 0).r : 0.0;
		if (R > 0.4) {
			float z = metres(b) * 0.96 - 0.02; R += 1.5; float near = min(R, 5.0); int n = R > 5.0 ? 44 : 24;    // close by it looks at every other pixel, farther out here and there
			for (int i = 0; i < n; i++) {
				float a = float(i) * 2.39996323; float r = i < 24 ? near * sqrt((float(i) + 1.0) / 24.0) : mix(near, R, sqrt((float(i) - 23.0) / 20.0));
				ivec2 q = clamp(px + ivec2(round(vec2(cos(a), sin(a)) * r)), ivec2(0), ivec2(SIZE) - 1); float d = texelFetch(depth_tex, q, 0).r;
				if (d > b) { float zj = metres(d); if (zj < z && disc(zj) + 1.5 >= length(vec2(q - px))) { b = d; at = q; } }
			}
		}
		imageStore(geo, px, vec4(b > 0.0 ? texelFetch(colour_tex, at, 0).rg * SIZE : vec2(0.0), b > 0.0 ? log2(b) : -40.0, 0.0)); return;
	}
	vec4 c = texelFetch(colour_tex, px, 0); float z = metres(texelFetch(depth_tex, px, 0).r); float r = disc(z); vec2 at = vec2(px) + 0.5; float R = textureLod(tile_tex, at / SIZE, 0.0).r;
	float w = 1.0 / max(PI * r * r, 1.0); vec4 sum = c * w; float tot = w;
	if (R > 0.55) {
		int n = int(clamp(PI * (R + 0.5) * (R + 0.5) * 0.9, 6.0, p.most)); float turn = hash(uvec3(px, 7 + int(p.turn))) * 6.2831853;
		for (int i = 0; i < n; i++) {
			float d = sqrt((float(i) + 0.5) / float(n)) * (R + 0.5); float a = float(i) * 2.39996323 + turn; vec2 q = at + vec2(cos(a), sin(a)) * d; ivec2 iq = clamp(ivec2(q), ivec2(0), ivec2(SIZE) - 1);
			float zj = metres(texelFetch(depth_tex, iq, 0).r); float rj = disc(zj); if (zj > z * 1.04 + 0.02) { rj = min(rj, r); }
			float dd = length(vec2(iq) + 0.5 - at); float wj = clamp(rj + 0.5 - dd, 0.0, 1.0) / max(PI * rj * rj, 1.0); if (dd < 0.5) { wj = 0.0; }
			sum += texelFetch(colour_tex, iq, 0) * wj; tot += wj;
		}
	}
	imageStore(geo, px, max(sum / tot, vec4(0.0)));
}
