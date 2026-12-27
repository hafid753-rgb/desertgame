#[compute]
#version 450
// The print: warm breath of the film base round what burns, darker corners, a small clean halo, wide soft bloom, the film's tone curve, silver grain.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D a_tex;      // the picture
layout(set = 0, binding = 2) uniform sampler2D b_tex;      // halation
layout(set = 0, binding = 3) uniform sampler2D c_tex;
layout(set = 0, binding = 4) uniform sampler2D d_tex;
layout(set = 0, binding = 5) uniform sampler2D e_tex;
layout(set = 0, binding = 6) uniform sampler2D f_tex;
layout(set = 0, binding = 7) uniform sampler2D g_tex;
layout(set = 0, binding = 8) uniform sampler2D h_tex;
layout(set = 0, binding = 9) uniform sampler2D i_tex;
layout(set = 0, binding = 10) uniform sampler2D j_tex;
layout(rgba16f, set = 0, binding = 11) uniform restrict writeonly image2D dst;
layout(set = 0, binding = 12) uniform sampler2D k_tex;     // the lights under his skin; and the same, soft, twice
layout(set = 0, binding = 13) uniform sampler2D l_tex;
layout(set = 0, binding = 14) uniform sampler2D m_tex;
layout(push_constant, std430) uniform P { float mode; float sigma; float dx; float dy; vec2 size; float amt; float pad; } p;

vec3 lit(ivec2 q) {                                        // the exposed picture with halation and dark corners
	ivec2 hi = ivec2(SIZE) - 1; q = clamp(q, ivec2(0), hi); vec3 c = texelFetch(a_tex, q, 0).rgb * EXPOSURE + textureLod(b_tex, (vec2(q) + 0.5) / SIZE, 0.0).rgb * vec3(1.0, 0.56, 0.30) * PRINT0.x;
	vec2 d = (vec2(q) - SIZE * 0.5) / (SIZE * 0.5); return c * (1.0 - PRINT0.y * ss(0.18, 1.22, d.x * d.x * 0.80 + d.y * d.y * 0.34));
}

vec3 halo(vec2 uv) { return (textureLod(c_tex, uv, 0.0).rgb * 0.46 + textureLod(d_tex, uv, 0.0).rgb * 0.34 + textureLod(e_tex, uv, 0.0).rgb * 0.20) * PRINT0.z; }

const mat3 A1 = mat3(0.842479, 0.0423282, 0.0423757, 0.0784336, 0.878469, 0.0784336, 0.0792237, 0.0791661, 0.879143);
vec3 agx(vec3 x, float pw, float sat) {
	vec3 v = max(A1 * x, vec3(1e-10)); v = clamp((log2(v) + 12.47393) / 16.5, vec3(0.0), vec3(1.0)); vec3 v2 = v * v; vec3 v4 = v2 * v2; vec3 y = 15.5 * v4 * v2 - 40.14 * v4 * v + 31.96 * v4 - 6.868 * v2 * v + 0.4298 * v2 + 0.1191 * v - 0.00232;
	y = pow(clamp(y, vec3(0.0), vec3(1.0)), vec3(pw)); float l = dot(y, vec3(0.2126, 0.7152, 0.0722)); y = l + (y - l) * sat; return clamp(inverse(A1) * pow(max(y, vec3(0.0)), vec3(2.2)), vec3(0.0), vec3(1.0));
}
vec3 srgb(vec3 x) { return mix(1.055 * pow(max(x, vec3(1e-9)), vec3(1.0 / 2.4)) - 0.055, 12.92 * x, lessThanEqual(x, vec3(0.0031308))); }
vec3 linear(vec3 d) { return mix(pow((d + 0.055) / 1.055, vec3(2.4)), d / 12.92, lessThanEqual(d, vec3(0.04045))); }

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); if (px.x >= int(p.size.x) || px.y >= int(p.size.y)) { return; }
	int mode = int(p.mode + 0.5); vec2 uv = (vec2(px) + 0.5) / p.size; vec3 o = vec3(0.0);
	if (mode == 0) {                                       // quarter size: what is bright enough to scatter back off the film base
		for (int i = 0; i < 16; i++) { vec3 c = texelFetch(a_tex, min(px * 4 + ivec2(i & 3, i >> 2), ivec2(SIZE) - 1), 0).rgb * EXPOSURE; float l = max(c.r, max(c.g, c.b)); o += min(c * clamp((l - 1.6) / max(l, 1e-6), 0.0, 1.0), vec3(4.0)) / 16.0; }
	} else if (mode == 1) {                                // one direction of a soft blur
		vec2 st = vec2(p.dx, p.dy) / p.size; int n = int(ceil(p.sigma * 3.0)); float tot = 1.0; o = textureLod(c_tex, uv, 0.0).rgb;
		for (int i = 1; i <= n; i += 2) { float a = exp(-float(i * i) / (2.0 * p.sigma * p.sigma)); float b = exp(-float((i + 1) * (i + 1)) / (2.0 * p.sigma * p.sigma)); float w = a + b; float x = float(i) + b / w; o += (textureLod(c_tex, uv + st * x, 0.0).rgb + textureLod(c_tex, uv - st * x, 0.0).rgb) * w; tot += 2.0 * w; }
		o /= tot;
	} else if (mode == 2) {                                // half size: points of light, for the halo
		for (int i = 0; i < 4; i++) { vec3 c = lit(px * 2 + ivec2(i & 1, i >> 1)); float l = max(c.r, max(c.g, c.b)); c *= clamp((l - 0.85) / max(l, 1e-6), 0.0, 1.0); o += c * min(1.0, 9.0 / max(max(c.r, max(c.g, c.b)), 1e-6)) * 0.25; }
	} else if (mode == 3) {                                // half size: the whole picture with its halo, for the bloom
		for (int i = 0; i < 4; i++) { ivec2 q = px * 2 + ivec2(i & 1, i >> 1); o += (lit(q) + halo((vec2(q) + 0.5) / SIZE)) * 0.25; }
	} else if (mode == 4) {                                // half of a half; nothing brighter than amt
		for (int i = 0; i < 4; i++) { o += min(texelFetch(c_tex, min(px * 2 + ivec2(i & 1, i >> 1), textureSize(c_tex, 0) - 1), 0).rgb, vec3(p.amt)) * 0.25; }
	} else if (mode == 9) { o = texelFetch(a_tex, px, 0).rgb;
	} else {
		vec3 c = lit(px) + halo(uv);
		c = c * (1.0 - PRINT0.w) + PRINT0.w * (textureLod(f_tex, uv, 0.0).rgb * 0.34 + textureLod(g_tex, uv, 0.0).rgb * 0.26 + textureLod(h_tex, uv, 0.0).rgb * 0.19 + textureLod(i_tex, uv, 0.0).rgb * 0.13 + textureLod(j_tex, uv, 0.0).rgb * 0.08);
		if (WALL1.w > 0.5) { c += texelFetch(k_tex, px, 0).rgb + 0.045 * (textureLod(l_tex, uv, 0.0).rgb * 0.62 + textureLod(m_tex, uv, 0.0).rgb * 0.38); }      // his stars go on after the lens's glow, so that nothing softens their edge
		c = agx(c, PRINT1.x, PRINT1.y); c = LIFT.rgb + c * LIFT.a; c = srgb(c); o = clamp(c * PRINT1.w, vec3(0.0), vec3(1.0));
	}
	imageStore(dst, px, vec4(o, 1.0));
}
