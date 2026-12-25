#[compute]
#version 450
// The film's shutter: open for half a frame, 24 a second. What moves is smeared along its own path; what stands behind it stays sharp.
// (Squares of fastest movers as in McGuire and others, "A reconstruction filter for plausible motion blur", 2012.) mode 0: fastest mover in a square; 1: and in the squares round it; 2: the smear
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D colour_tex;
layout(set = 0, binding = 2) uniform sampler2D reach_tex;       // whose movement each pixel shares, and how near that is (lens.glsl, mode 3)
layout(set = 0, binding = 4) uniform sampler2D tile_tex;
layout(rgba16f, set = 0, binding = 5) uniform restrict writeonly image2D result;
layout(push_constant, std430) uniform P { float mode; float open_; float most; float square; vec2 shift; float looks; float pad; } p;       // looks: at how many moments; open_: share of this picture's movement that the shutter sees, half to each side

vec2 speed(ivec2 q, ivec2 n) {                                  // half the smear, in pixels
	vec3 r = texelFetch(reach_tex, clamp(q, ivec2(0), n - 1), 0).rgb; if (r.b < -39.0) { return vec2(0.0); }
	vec2 v = (r.rg - p.shift) * p.open_ * 0.5; float l = length(v); return l > p.most ? v * p.most / l : v;
}
float far(ivec2 q) { float d = texelFetch(reach_tex, q, 0).b; return d < -39.0 ? 1e5 : metres(exp2(d)); }
// how much of what lies at depth a counts as standing before, or beside, what lies at b
float before(float a, float b) { return clamp(1.0 - (a - b) / max(0.06, 0.02 * b), 0.0, 1.0); }

#define BESIDE 0.015                                            // so far off (share of the picture's width) along its way a blade is over; and no farther than it goes itself: a scarf or a sleeve
                                                                // that moves a little is wider than that and hides what is behind it (the sand showed through both, with hard edges)

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy); ivec2 n = textureSize(colour_tex, 0); int sq = int(p.square);
	if (p.mode < 0.5) {
		vec2 m = vec2(0.0); float b = 0.0;
		for (int y = 0; y < sq; y += 2) { for (int x = 0; x < sq; x += 2) { vec2 v = speed(q * sq + ivec2(x, y), n); float l = dot(v, v); if (l > b) { b = l; m = v; } } }
		imageStore(result, q, vec4(m, 0.0, 0.0)); return;
	}
	if (p.mode < 1.5) {
		vec2 m = vec2(0.0); float b = 0.0; ivec2 t = textureSize(tile_tex, 0);
		for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) { vec2 v = texelFetch(tile_tex, clamp(q + ivec2(x, y), ivec2(0), t - 1), 0).rg; float l = dot(v, v); if (l > b) { b = l; m = v; } } }
		imageStore(result, q, vec4(m, 0.0, 0.0)); return;
	}
	if (any(greaterThanEqual(q, n))) { return; }
	vec4 c = texelFetch(colour_tex, q, 0); vec2 vn = texelFetch(tile_tex, q / sq, 0).rg; float ln = length(vn);
	if (ln < 0.4) { imageStore(result, q, c); return; }
	// every look is a moment of the open shutter. This spot's own thing was elsewhere on its own path then: one sees another spot of it, or what lies behind it. And did something else that stands
	// before it pass over it then, one sees that. (Its own path, not the fastest mover's: else the sand would be smeared one way in one square and another way in the next, and the squares would show.)
	float z0 = far(q); vec2 v0 = speed(q, n); int N = clamp(int(ceil(ln * 2.0)) + 1, 9, int(p.looks)); vec4 s = vec4(0.0);
	// A swung blade is only a few pixels wide: where something that quick passes over (a small part of the picture) every pixel on its way is looked at once, and with it those to either side,
	// so that neither gaps nor the steps of its edge draw lines.
	float lm = max(abs(vn.x), abs(vn.y)); bool quick = length(vn - v0) > 5.0, own = false; ivec2 q0 = q, q1 = q; vec2 v1 = v0; vec4 c1 = c; float z1 = z0;
	if (length(v0) > max(5.0, 0.5 * ln)) {
		// where the blade itself is seen now it is reckoned as on either side of it, with what lies on both sides for what lies behind it (worked out from its own path it came out brighter or darker:
		// a hard line along the middle of the smear)
		ivec2 w = ivec2(round(v0 / length(v0) * min(BESIDE * float(n.x), 1.2 * length(v0) + 2.0))); ivec2 a_ = clamp(q + w, ivec2(0), n - 1), b_ = clamp(q - w, ivec2(0), n - 1); vec2 va = speed(a_, n), vb = speed(b_, n);
		own = min(length(va - v0), length(vb - v0)) > 5.0;
		if (own) {
			float za = far(a_), zb = far(b_); bool na = za < z0 - 0.3, nb = zb < z0 - 0.3;           // (what stands before the blade does not lie behind it)
			if (na && !nb) { a_ = b_; za = zb; va = vb; } else if (nb && !na) { b_ = a_; zb = za; vb = va; }
			q0 = a_; v0 = va; c = texelFetch(colour_tex, a_, 0); q1 = b_; v1 = vb; c1 = texelFetch(colour_tex, b_, 0); z0 = za; z1 = zb;
		}
	}
	if (quick || own) {
		N = min(2 * int(ceil(lm)) + 1, 97); int side = ln > 9.0 ? 2 : ln > 5.0 ? 1 : 0; ivec2 beside = abs(vn.x) >= abs(vn.y) ? ivec2(0, 1) : ivec2(1, 0); vec4 over = vec4(0.0); float share = 0.0;
		for (int i = 0; i < N; i++) {
			float t = (float(i) - 0.5 * float(N - 1)) / lm; ivec2 o = clamp(q0 + ivec2(round(v0 * t)), ivec2(0), n - 1);
			vec4 e = o == q0 ? c : mix(texelFetch(colour_tex, o, 0), c, clamp((z0 - far(o)) / max(0.06, 0.02 * z0), 0.0, 1.0));      // what is seen there while nothing quick is before it
			if (own) { o = clamp(q1 + ivec2(round(v1 * t)), ivec2(0), n - 1); e = 0.5 * (e + (o == q1 ? c1 : mix(texelFetch(colour_tex, o, 0), c1, clamp((z1 - far(o)) / max(0.06, 0.02 * z1), 0.0, 1.0)))); }
			s += e;
			ivec2 y0 = q + ivec2(round(vn * t)); float d = length(vec2(y0 - q));
			for (int k = -side; k <= side; k++) {
				ivec2 y = clamp(y0 + beside * k, ivec2(0), n - 1); vec3 r = texelFetch(reach_tex, y, 0).rgb; if (r.b < -39.0) { continue; }
				vec2 v = (r.rg - p.shift) * p.open_ * 0.5; float l = length(v); if (l > p.most) { v *= p.most / l; l = p.most; }
				float w = before(metres(exp2(r.b)), max(z0, z1)) * smoothstep(0.15, 0.45, length(v - v0) / max(l, 1.0)) * smoothstep(1.0, 3.0, l) * clamp(l + 0.5 - d, 0.0, 1.0); if (w <= 0.0) { continue; }
				// for how long it is there: the slower it goes the longer (only what is about as quick as the blade is reckoned so exactly). A shutter does not open and close all at once: brightest in the middle of its way it fades towards both ends (else it is a slab
				// with hard edges; .586: the mean). And the two outermost to its sides count half: on a slanting way a thin blade is then met equally often from every pixel, else a chessboard shows
				w *= mix(min(ln / max(l, 0.5), 3.0), ln / l * (1.0 - 0.92 * smoothstep(0.1, 1.0, d / l)) / 0.586, smoothstep(0.3, 0.5, l / ln)) * (side == 0 ? 1.0 : abs(k) == side ? 0.25 / float(side) : 0.5 / float(side));
				over += texelFetch(colour_tex, y, 0) * w; share += w;
			}
		}
		s /= float(N); over /= float(N); share /= float(N);
		imageStore(result, q, share > 1.0 ? over / share : s * (1.0 - share) + over); return;
	}
	// (what passes over this spot slower than the fastest near by is over it for longer: reckoned as if it went as fast, the smear of his robe broke off in a line two pixels beside it)
	float j = fract(52.9829189 * fract(dot(vec2(q), vec2(0.06711056, 0.00583715)))) - 0.5; vec4 over = vec4(0.0); float share = 0.0;
	for (int i = 0; i < N; i++) {
		float t = (float(i) + 0.5 + j) / float(N) * 2.0 - 1.0; vec4 a = c;
		ivec2 o = clamp(q + ivec2(round(v0 * t)), ivec2(0), n - 1); if (o != q) { float zo = far(o); a = mix(texelFetch(colour_tex, o, 0), c, clamp((z0 - zo) / max(0.06, 0.02 * z0), 0.0, 1.0)); }
		ivec2 y = clamp(q + ivec2(round(vn * t)), ivec2(0), n - 1); float d = length(vec2(y - q));
		if (d >= 0.5) {
			vec3 r = texelFetch(reach_tex, y, 0).rgb; vec2 v = r.b < -39.0 ? vec2(0.0) : (r.rg - p.shift) * p.open_ * 0.5; float l = length(v); if (l > p.most) { v *= p.most / l; l = p.most; }
			float w = before(r.b < -39.0 ? 1e5 : metres(exp2(r.b)), z0) * smoothstep(0.15, 0.45, length(v - v0) / max(l, 1.0)) * clamp(l + 0.5 - d, 0.0, 1.0) * min(ln / max(l, 0.5), 3.0);
			over += texelFetch(colour_tex, y, 0) * w; share += w;
		}
		s += a;
	}
	s /= float(N); over /= float(N); share /= float(N);
	imageStore(result, q, share > 1.0 ? over / share : s * (1.0 - share) + over);
}
