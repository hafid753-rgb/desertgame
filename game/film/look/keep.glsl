#[compute]
#version 450
// Every picture looks through each pixel at a slightly different spot. This keeps what the pictures before saw, carried along with whatever
// moved, so that threads, glints and far crests finer than a pixel come out as even as in the film, which looks ten times through each one.
// And since the pictures look at different spots, together they know more than one of them has room for: what is kept can have up to twice as many points each way as what
// is drawn (`big`; it is SIZE that is drawn). Then it is not the looks that are averaged but how far each was from what is remembered just there: that is laid out evenly between
// them and put right a little with every picture. (Averaging the looks themselves, by how near they came, leaves a comb of dots on all that is thin or moves.)
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D colour_tex;
layout(set = 0, binding = 2) uniform sampler2D reach_tex;            // whose movement each pixel shares, and how near that is (lens.glsl, mode 3)
layout(set = 0, binding = 4) uniform sampler2D before;               // smooth
layout(set = 0, binding = 5) uniform sampler2D count_tex;            // how many pictures it holds, and how far off the nearest thing there was
layout(rgba16f, set = 0, binding = 6) uniform restrict writeonly image2D result;
layout(rgba16f, set = 0, binding = 7) uniform restrict writeonly image2D counted;
layout(set = 0, binding = 8) uniform sampler2D top_tex;              // the brightest and the darkest seen there lately, measured by how bright it is round there, so that neither lags behind a light that grows or fades
layout(set = 0, binding = 9) uniform sampler2D low_tex;
layout(rgba16f, set = 0, binding = 10) uniform restrict writeonly image2D top_img;
layout(rgba16f, set = 0, binding = 11) uniform restrict writeonly image2D low_img;
layout(push_constant, std430) uniform P { vec2 now; vec2 was; float fresh; float most; float room; float pad; } p;   // where in the pixel it looks, now and one picture ago

const float BR = 0.8;                                                // so that one blinding thread does not outweigh its neighbours
vec4 in_(vec4 c) { c.rgb /= 1.0 + BR * max(c.r, max(c.g, c.b)); return vec4(0.25 * c.r + 0.5 * c.g + 0.25 * c.b, 0.5 * (c.r - c.b), -0.25 * c.r + 0.5 * c.g - 0.25 * c.b, c.a); }
vec4 out_(vec4 y) { vec3 c = vec3(y.x + y.y - y.z, y.x + y.z, y.x - y.y - y.z); c = max(c, vec3(0.0)); return vec4(c / max(1.0 - BR * max(c.r, max(c.g, c.b)), 1e-3), clamp(y.a, 0.0, 1.0)); }

vec4 sharp(vec2 uv, vec2 n) {                                        // the picture before, without going soft (Catmull-Rom in five looks)
	vec2 s = uv * n; vec2 c = floor(s - 0.5) + 0.5; vec2 f = s - c; vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)); vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f); vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f)); vec2 w3 = f * f * (-0.5 + 0.5 * f);
	vec2 w12 = w1 + w2; vec2 t0 = (c - 1.0) / n; vec2 t3 = (c + 2.0) / n; vec2 t12 = (c + w2 / w12) / n; vec4 r = vec4(0.0); float w = 0.0; float k;
	k = w12.x * w0.y; r += in_(textureLod(before, vec2(t12.x, t0.y), 0.0)) * k; w += k; k = w0.x * w12.y; r += in_(textureLod(before, vec2(t0.x, t12.y), 0.0)) * k; w += k;
	k = w12.x * w12.y; r += in_(textureLod(before, t12, 0.0)) * k; w += k; k = w3.x * w12.y; r += in_(textureLod(before, vec2(t3.x, t12.y), 0.0)) * k; w += k; k = w12.x * w3.y; r += in_(textureLod(before, vec2(t12.x, t3.y), 0.0)) * k; w += k;
	return r / w;
}

// (the weight 2.83 is Blender's own pixel filter, measured on a clean edge of its picture)
void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy); ivec2 n = ivec2(SIZE); ivec2 full = imageSize(result); if (any(greaterThanEqual(q, full))) { return; }
	bool same = full == n; vec2 P = same ? vec2(q) + 0.5 : (vec2(q) + 0.5) * vec2(n) / vec2(full); ivec2 o_ = same ? q : ivec2(P); vec2 off = vec2(o_) + 0.5 - P;
	vec4 m1 = vec4(0.0); vec4 m2 = vec4(0.0); vec4 c = vec4(0.0); vec4 lo = vec4(1e9); vec4 hi_ = vec4(-1e9); float wc = 0.0; float best = -99.0; ivec2 at = o_;
	for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) {
		ivec2 i = clamp(o_ + ivec2(x, y), ivec2(0), n - 1); vec4 v = in_(max(texelFetch(colour_tex, i, 0), vec4(0.0))); m1 += v; m2 += v * v; lo = min(lo, v); hi_ = max(hi_, v);
		vec2 d = vec2(x, y) + p.now + off; float w = exp(-2.83 * dot(d, d)); c += v * w; wc += w; float z = texelFetch(reach_tex, i, 0).b; if (z > best) { best = z; at = i; }
	} }
	c /= max(wc, 1e-12); m1 /= 9.0; vec4 sg = sqrt(max(m2 / 9.0 - m1 * m1, vec4(0.0)));
	float far_ = best; best = best > -39.0 ? exp2(best) : 0.0; vec2 mv = best > 0.0 ? texelFetch(reach_tex, at, 0).rg - (p.now - p.was) : vec2(0.0); vec2 uv = same ? (vec2(q) + 0.5 + mv) / vec2(n) : (vec2(q) + 0.5) / vec2(full) + mv / vec2(n);
	float mid_ = max(m1.x, 1e-6); vec4 up1 = vec4(hi_.xyz / mid_, hi_.a); vec4 dn1 = vec4(lo.xyz / mid_, lo.a); imageStore(top_img, q, up1); imageStore(low_img, q, dn1);
	if (p.fresh > 0.5 || any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) { imageStore(result, q, out_(c)); imageStore(counted, q, vec4(1.0, far_, 0.0, 0.0)); return; }
	float stir = length(mv); for (int i = 0; i < 8; i++) { float w = float(i) * 0.7853982; vec3 r = texelFetch(reach_tex, clamp(o_ + ivec2(round(vec2(cos(w), sin(w)) * 3.0)), ivec2(0), n - 1), 0).rgb; if (r.b > -39.0) { stir = max(stir, length(r.rg - (p.now - p.was))); } }
	float calm = 1.0 - clamp(stir * 2.0, 0.0, 1.0); vec4 wide = sg * (p.room + 2.0 * calm);                   // where nothing moves, nor close by, small glints may stay
	vec4 h = sharp(uv, vec2(textureSize(before, 0)));                    // (the picture before may have been a finer or a coarser one)
	 vec4 a = mix(max(m1 - wide, lo), m1 - wide, calm); vec4 b = mix(min(m1 + wide, hi_), m1 + wide, calm);
	vec2 had = textureLod(count_tex, uv, 0.0).rg;
	if (metres(best) > 8.0 && best > 0.0 && abs(had.y - far_) < 0.07) {  // a crest of a far dune finer than a pixel is not in every picture: what was seen there lately still counts
		float r = mix(0.25, 0.60, clamp(length(mv) / 12.0, 0.0, 1.0)); vec4 up = max(up1, mix(textureLod(top_tex, uv, 0.0), up1, r)); vec4 dn = min(dn1, mix(textureLod(low_tex, uv, 0.0), dn1, r));
		imageStore(top_img, q, up); imageStore(low_img, q, dn); a = min(a, vec4(dn.xyz * mid_, dn.a)); b = max(b, vec4(up.xyz * mid_, up.a));
	}
	vec4 mid = 0.5 * (a + b); vec4 e = 0.5 * (b - a) + 1e-6; vec4 o = h - mid; vec4 s = abs(o / e); float k = max(max(s.x, s.y), max(s.z, s.w));
	if (k > 1.0) { h = mid + o / k; }                                  // what it remembers has to be something that could be here now
	float cnt = min(had.x + 1.0, p.most); if (k > 3.0) { cnt = min(cnt, 4.0); } cnt = min(cnt, mix(p.most, 6.0, clamp(length(mv) / 24.0, 0.0, 1.0)));
	if (length(mv) > 20.0) { cnt = min(cnt, mix(6.0, 1.0, smoothstep(20.0, 44.0, length(mv)))); }          // a swung blade turns and flashes from one picture to the next: what it was before no longer counts
	if (!same) {
		vec4 was_ = vec4(0.0);
		for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) {
			vec2 d = vec2(x, y) + p.now + off; float w = exp(-2.83 * dot(d, d)); vec4 r = in_(textureLod(before, (P + d + mv) / vec2(n), 0.0)); o = r - mid; s = abs(o / e); k = max(max(s.x, s.y), max(s.z, s.w)); if (k > 1.0) { r = mid + o / k; }
			was_ += r * w;
		} }
		c += h - was_ / max(wc, 1e-12); lo = min(lo, h); hi_ = max(hi_, h);
	}
	c = mix(h, c, 1.0 / cnt); if (!same) { c = clamp(c, lo, hi_); }        // (put right, not more than that)
	imageStore(result, q, out_(c)); imageStore(counted, q, vec4(cnt, far_, 0.0, 0.0));
}
