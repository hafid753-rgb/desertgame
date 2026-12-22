#[compute]
#version 450
// The film's shutter: open for half a frame, 24 a second. What moves is smeared along its own path; what stands behind it stays sharp.
// (McGuire and others, "A reconstruction filter for plausible motion blur", 2012.) mode 0: fastest mover in a square; 1: and in the squares round it; 2: the smear
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D colour_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D speed_tex;
layout(set = 0, binding = 4) uniform sampler2D tile_tex;
layout(rgba16f, set = 0, binding = 5) uniform restrict writeonly image2D result;
layout(push_constant, std430) uniform P { float mode; float open_; float most; float square; vec2 shift; vec2 pad; } p;       // open_: share of this picture's movement that the shutter sees, half to each side

vec2 speed(ivec2 q, ivec2 n) {                                  // half the smear, in pixels
	q = clamp(q, ivec2(0), n - 1); float d = texelFetch(depth_tex, q, 0).r; if (d <= 0.0) { return vec2(0.0); }
	vec2 v = (texelFetch(speed_tex, q, 0).rg * vec2(n) - p.shift) * p.open_ * 0.5; float l = length(v); return l > p.most ? v * p.most / l : v;
}
float cone(float d, float v) { return clamp(1.0 - d / max(v, 1e-4), 0.0, 1.0); }
float rod(float d, float v) { return 1.0 - smoothstep(0.95 * v, 1.05 * v + 1e-4, d); }
float nearer(float a, float b) { return clamp(1.0 - (a - b) / 0.06, 0.0, 1.0); }            // is a in front of b (metres)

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
	float d0 = texelFetch(depth_tex, q, 0).r; float z0 = d0 <= 0.0 ? 1e5 : metres(d0); float l0 = max(length(speed(q, n)), 0.25); const int N = 13;
	float j = fract(52.9829189 * fract(dot(vec2(q), vec2(0.06711056, 0.00583715)))) - 0.5; float w0 = 1.0 / l0 * float(N) * 0.10 + 0.5; vec4 s = c * w0; float w = w0;
	for (int i = 0; i < N; i++) {
		float t = (float(i) + 0.5 + j * 0.9) / float(N) * 2.0 - 1.0; vec2 o = vn * t; ivec2 y = clamp(q + ivec2(round(o)), ivec2(0), n - 1); float d = length(vec2(y - q)); if (d < 0.5) { continue; }
		float dy = texelFetch(depth_tex, y, 0).r; float zy = dy <= 0.0 ? 1e5 : metres(dy); float ly = max(length(speed(y, n)), 0.25);
		float a = nearer(zy, z0) * cone(d, ly) + nearer(z0, zy) * cone(d, l0) + rod(d, ly) * rod(d, l0) * 2.0;
		s += texelFetch(colour_tex, y, 0) * a; w += a;
	}
	imageStore(result, q, s / w);
}
