#[compute]
#version 450
// What the light-tracing round the boy knows of the ground near him: how high it stands and faces, this sky's light on it, how high the
// dunes rise round every square of it in sixteen directions, and how high they stand round him.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict writeonly image2D ground_img;       // height above the middle, facing x, y, 1
layout(set = 0, binding = 1, rgba16f) uniform restrict writeonly image2D sky_img;          // light of this sky on the sand, and the moon's share thrown there by other sand
layout(set = 0, binding = 2, std430) restrict writeonly buffer Horizon { uint hor[]; };
layout(set = 0, binding = 3) uniform sampler2D near_map;                                   // the same light, worked out before: round the crest | in rings
layout(set = 0, binding = 4) uniform sampler2D far_map;
layout(set = 0, binding = 5, std430) restrict readonly buffer Sky { vec4 sh[9]; };
layout(set = 0, binding = 6, r32f) uniform restrict writeonly image2D high_img;            // the bare shape, every 8 cm
#define LAND_SET 1
#include "where.glslinc"
layout(push_constant, std430) uniform Push { vec4 win; vec4 him; int what; int row; int p1; int p2; } pc;       // win: corner x, y, size; him: place, height of the middle; row: the first of this piece

vec3 light(vec3 n) { return max(sh[0].rgb + sh[1].rgb * n.y + sh[2].rgb * n.z + sh[3].rgb * n.x + sh[4].rgb * (n.x * n.y) + sh[5].rgb * (n.y * n.z) + sh[6].rgb * (3.0 * n.z * n.z - 1.0) + sh[7].rgb * (n.x * n.z) + sh[8].rgb * (n.x * n.x - n.y * n.y), vec3(1e-6)); }
vec3 facing(vec2 p, float h) { return normalize(vec3(land(p - vec2(h, 0.0)) - land(p + vec2(h, 0.0)), land(p - vec2(0.0, h)) - land(p + vec2(0.0, h)), 2.0 * h)); }

float rises(vec3 o, vec2 d, float first, float last, int steps) {
	float k = pow(last / first, 1.0 / float(steps - 1)); float s = first; float m = -0.035;
	float near = is_close(o.xy) ? 2.0 / (POINTS_ * close_win.z) : 2.0 * solid_as.y;
	for (int i = 0; i < steps; i++) { vec2 q = o.xy + d * s; float h = land(q); if (s > near) { h = max(h, solid(q)); } m = max(m, (h - o.z) / s); s *= k; }
	return atan(m);
}

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy) + ivec2(0, pc.row);
	if (pc.what == 0) {
		if (q.x >= 640 || q.y >= 480) { return; }
		vec2 p = pc.win.xy + (vec2(q) + 0.5) / vec2(640.0, 480.0) * pc.win.zw; float w = pc.win.z / 640.0; vec3 n = facing(p, w); imageStore(ground_img, q, vec4(land(p) - pc.him.w, n.xy, 1.0));
		vec2 u = vec2((p.x + 9.8) / 19.6, (p.y + 4.9) / 14.7); float e = land_ss(0.0, 0.06, min(min(u.x, 1.0 - u.x), min(u.y, 1.0 - u.y))); vec4 c = vec4(0.0);
		if (e < 1.0) { float r = length(p); c = textureLod(far_map, vec2(atan(p.y, p.x) / 6.28318530718 + 0.5 / 640.0, clamp(log(max(r, 4.0) / 4.0) / log(1300.0), 0.5 / 288.0, 1.0 - 0.5 / 288.0)), 0.0); c.rgb *= clamp(light(n) / light(facing(p, 0.3)), vec3(0.3), vec3(3.0)); }
		if (solid_win.w > 0.0) { c = vec4(light(n) * 0.92, 0.012); e = 0.0; }          // (elsewhere than in the film)
		imageStore(sky_img, q, mix(c, textureLod(near_map, u, 0.0), e)); return;
	}
	if (pc.what == 1) {                                                                       // sixteen bytes a square: elevation = 62 (b / 255)^1.6 - 2 degrees; direction k: film azimuth 60 + 22.5 k
		if (q.x >= 320 || q.y >= 240) { return; }
		vec2 p = pc.win.xy + (vec2(q) + 0.5) / vec2(320.0, 240.0) * pc.win.zw; vec3 n = facing(p, 0.03); vec3 o = vec3(p, land(p)) + n * 0.003; uint w[4] = uint[4](0u, 0u, 0u, 0u);
		for (int k = 0; k < 16; k++) { float a = radians(60.0 + 22.5 * float(k)); float el = degrees(rises(o, vec2(-sin(a), -cos(a)), 0.02, 700.0, 36)); uint b = uint(clamp(pow(clamp((el + 2.0) / 62.0, 0.0, 1.0), 0.625) * 255.0 + 0.5, 0.0, 255.0)); w[k >> 2] |= b << uint(8 * (k & 3)); }
		uint i = 720u + uint(q.y * 320 + q.x) * 4u; for (int k = 0; k < 4; k++) { hor[i + uint(k)] = w[k]; } return;
	}
	if (pc.what == 3) { if (q.x < 512 && q.y < 512) { imageStore(high_img, q, vec4(land_bare(pc.win.xy + vec2(q) * pc.win.z))); } return; }
	int i = q.y * 8 + q.x; if (q.x >= 8 || i >= 720) { return; }                                 // round him, every half degree
	float a = radians(0.5 * float(i)); hor[i] = floatBitsToUint(degrees(rises(vec3(pc.him.xy, pc.him.z), vec2(cos(a), sin(a)), 8.0, 5000.0, 72)));
}
