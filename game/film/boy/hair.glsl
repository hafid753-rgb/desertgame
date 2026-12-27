#[compute]
#version 450
// Light that finds its way into the hair. Which directions every bit of a strand can see past all the others was counted once, with rays,
// as 16 x 16 directions over an octahedron in the head's own axes, two bits each. Here they only have to be looked up for each lamp and added up
// for what is round him.
layout(local_size_x = 64) in;
struct Bit { vec4 at; uvec4 a; uvec4 b; uvec4 c; uvec4 d; };                                   // place, what the finish keeps | how many of three rays got out, by direction
layout(set = 0, binding = 0, std430) restrict readonly buffer See { Bit h[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Now { vec4 L[]; };              // four lamps (direction, on) | strength of the two meteors | how much of the whole round each of 64 directions stands for | 1 before the cut, where a lamp's last number says how wide it is, plus one
layout(set = 0, binding = 2, std430) restrict readonly buffer Shade { vec4 sg[]; };          // from 20480: what his head has round it, steady | first meteor | second meteor
layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image2D soft_img;
layout(set = 0, binding = 4, rgba16f) uniform restrict writeonly image2D lamp_img;
layout(push_constant, std430) uniform Push { uint count; uint a; uint b; uint c; } pc;
uint bits[16];

float at_(ivec2 p) {                                             // over an edge of the square one comes back in on the same edge, mirrored
	if (p.x < 0) { p = ivec2(0, 15 - p.y); } else if (p.x > 15) { p = ivec2(15, 15 - p.y); }
	if (p.y < 0) { p = ivec2(15 - p.x, 0); } else if (p.y > 15) { p = ivec2(15 - p.x, 15); }
	return float((bits[p.y] >> uint(p.x * 2)) & 3u) / 3.0;
}

float open_to(vec3 d) {
	d /= abs(d.x) + abs(d.y) + abs(d.z); vec2 u = d.z >= 0.0 ? d.xy : (1.0 - abs(d.yx)) * vec2(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0);
	vec2 q = (u * 0.5 + 0.5) * 16.0 - 0.5; ivec2 i = ivec2(floor(q)); vec2 f = q - vec2(i);
	return mix(mix(at_(i), at_(i + ivec2(1, 0)), f.x), mix(at_(i + ivec2(0, 1)), at_(i + ivec2(1, 1)), f.x), f.y);
}

void main() {
	uint i = gl_GlobalInvocationID.x; if (i >= pc.count) { return; }
	uvec4 w[4] = uvec4[4](h[i].a, h[i].b, h[i].c, h[i].d); vec3 a = vec3(0.0); for (int k = 0; k < 16; k++) { bits[k] = w[k >> 2][k & 3]; }
	for (int y = 0; y < 8; y++) {                            // four directions at a time (each pair of rows, added up in fours of bits)
		uint u = bits[2 * y]; uint v = bits[2 * y + 1]; u = (u & 0x33333333u) + ((u >> 2) & 0x33333333u); v = (v & 0x33333333u) + ((v >> 2) & 0x33333333u); u += v; if (u == 0u) { continue; }
		for (int x = 0; x < 8; x++) { int k = y * 8 + x; int o = 20480 + k * 3; a += (sg[o].rgb + sg[o + 1].rgb * L[4].rgb + sg[o + 2].rgb * L[5].rgb) * (float((u >> uint(x * 4)) & 15u) / 12.0 * L[6 + (k >> 2)][k & 3]); }
	}
	vec4 t = vec4(0.0);
	if (L[22].x > 0.5) {                                      // wide lamps: five looks at each
		for (int k = 0; k < 4; k++) {
			if (L[k].w <= 0.0) { continue; }
			vec3 d = L[k].xyz; vec3 x = normalize(abs(d.z) < 0.9 ? cross(d, vec3(0.0, 0.0, 1.0)) : cross(d, vec3(1.0, 0.0, 0.0))); vec3 y = cross(d, x); float s = tan(min((L[k].w - 1.0) * 0.72, 1.0));
			t[k] = s < 0.06 ? open_to(d) : 0.2 * (open_to(d) + open_to(normalize(d + x * s)) + open_to(normalize(d - x * s)) + open_to(normalize(d + y * s)) + open_to(normalize(d - y * s)));
		}
	} else { for (int k = 0; k < 4; k++) { if (L[k].w > 0.0) { t[k] = open_to(L[k].xyz); } } }
	if (L[22].x < 0.5) { t.yz *= sqrt(t.yz); }                                      // (between two directions a half stands for 'one of them shut': against a bright lamp behind him that let too much through)
	ivec2 at = ivec2(i % 2048u, i / 2048u); imageStore(soft_img, at, vec4(max(a, vec3(0.0)), h[i].at.w)); imageStore(lamp_img, at, t);
}
