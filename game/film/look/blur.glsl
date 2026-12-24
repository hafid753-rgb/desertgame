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
	// a swung blade is only a few pixels wide: where something that quick passes over (a small part of the picture) every pixel on its way is looked at once, and with it
	// those to either side, so that neither gaps nor the steps of its edge draw lines
	float lm = max(abs(vn.x), abs(vn.y)); bool quick = length(vn - v0) > 5.0; int side = 0; ivec2 beside = abs(vn.x) >= abs(vn.y) ? ivec2(0, 1) : ivec2(1, 0); bool own = false;
	if (!quick && length(v0) > 5.0) { ivec2 w = ivec2(round(v0 / length(v0) * 8.0)); own = min(length(speed(q + w, n) - v0), length(speed(q - w, n) - v0)) > 5.0; }              // (it is the blade that is seen here now)
	if (quick || own) { N = min(2 * int(ceil(lm)) + 1, 97); side = ln > 9.0 ? 2 : ln > 5.0 ? 1 : 0; }
	float j = fract(52.9829189 * fract(dot(vec2(q), vec2(0.06711056, 0.00583715)))) - 0.5;
	for (int i = 0; i < N; i++) {
		float t = quick || own ? (float(i) - 0.5 * float(N - 1)) / lm : (float(i) + 0.5 + j) / float(N) * 2.0 - 1.0; vec4 a = c;
		ivec2 o = clamp(q + ivec2(round(v0 * t)), ivec2(0), n - 1);
		if (own) {
			a = vec4(0.0); for (int k = -side; k <= side; k++) { ivec2 y = clamp(o + beside * k, ivec2(0), n - 1); a += mix(texelFetch(colour_tex, y, 0), c, clamp((z0 - far(y)) / max(0.06, 0.02 * z0), 0.0, 1.0)); }
			a /= float(2 * side + 1);
		} else if (o != q) { float zo = far(o); a = mix(texelFetch(colour_tex, o, 0), c, clamp((z0 - zo) / max(0.06, 0.02 * z0), 0.0, 1.0)); }
		ivec2 y0 = q + ivec2(round(vn * t)); float d = length(vec2(y0 - q));
		if (d >= 0.5) {
			vec4 all_ = vec4(0.0);
			for (int k = -side; k <= side; k++) {
				ivec2 y = clamp(y0 + beside * k, ivec2(0), n - 1); vec3 r = texelFetch(reach_tex, y, 0).rgb; vec2 v = r.b < -39.0 ? vec2(0.0) : (r.rg - p.shift) * p.open_ * 0.5; float l = length(v); if (l > p.most) { v *= p.most / l; l = p.most; }
				all_ += mix(a, texelFetch(colour_tex, y, 0), before(r.b < -39.0 ? 1e5 : metres(exp2(r.b)), z0) * smoothstep(0.15, 0.45, length(v - v0) / max(l, 1.0)) * clamp(l + 0.5 - d, 0.0, 1.0));
			}
			a = all_ / float(2 * side + 1);
		}
		s += a;
	}
	imageStore(result, q, s / float(N));
}
