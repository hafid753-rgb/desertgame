#[compute]
#version 450
// His hair, alive: every lock is a chain of eleven points that springs back to where it grew (the film's curls.py), in the head's own centimetres.
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Rest { vec4 rest[]; };          // place, length of the bit
layout(set = 0, binding = 1, std430) restrict buffer Now { vec4 x[]; };                       // place | speed
layout(set = 0, binding = 2, rgba16f) uniform restrict writeonly image2D lean;
layout(set = 0, binding = 5, std430) restrict readonly buffer Leans { vec4 leans[]; };         // how the film has it (boy/guide.glsl)
layout(set = 0, binding = 3) uniform sampler3D skull;                                         // how far from the head, which way out
layout(set = 0, binding = 4, std430) restrict readonly buffer Push_ { vec4 H[]; };            // pull of the earth and of the head's own movement | wind | turning | turning faster | box of the skull | six waves
layout(push_constant, std430) uniform Push { uint locks; uint bits; uint subs; float h; float set_; float share; float a; float b; } pc;       // set_: 1 as it grew, 2 as the film has it now; share of this against the film's

vec3 blown(vec3 p) {
	vec3 w = vec3(0.0); for (int j = 0; j < 6; j++) { vec4 k = H[6 + j * 2]; w += H[7 + j * 2].xyz * sin(dot(p, k.xyz) + k.w); }
	vec3 r = p - vec3(0.0, 0.0, -2.0); return H[0].xyz + H[1].w * (H[1].xyz + 0.75 * w) - cross(H[3].xyz, r) * 0.8 - cross(H[2].xyz, cross(H[2].xyz, r)) * 0.8;
}

void main() {
	uint g = gl_GlobalInvocationID.x; if (g >= pc.locks) { return; }
	uint K = pc.bits; uint o = g * K; uint V = pc.locks * K; vec3 p[11]; vec3 v[11];
	for (uint j = 0u; j < K; j++) { p[j] = x[o + j].xyz; v[j] = x[V + o + j].xyz; if (pc.set_ > 0.0) { p[j] = rest[o + j].xyz + (pc.set_ > 1.5 ? leans[j * pc.locks + g].xyz : vec3(0.0)); v[j] = vec3(0.0); } }
	float keep = exp(-5.0 * pc.h);
	for (uint s = 0u; s < pc.subs; s++) {
		for (uint j = 2u; j < K; j++) {
			float u = float(j) / float(K - 1u); float e = clamp((u - 0.05) / 0.75, 0.0, 1.0); float k = (46.0 * pow(1.25 - u, 1.4) + 9.0) * 9.0; vec3 was = p[j];
			vec3 q = was + (v[j] + ((rest[o + j].xyz - was) * k + blown(was) * (e * e * (3.0 - 2.0 * e))) * pc.h) * keep * pc.h; vec3 d = q - p[j - 1u]; q = p[j - 1u] + d * (rest[o + j].w / max(length(d), 1e-9)); v[j] = (q - was) / pc.h; p[j] = q;
		}
		p[0] = rest[o].xyz; p[1] = rest[o + 1u].xyz; v[0] = vec3(0.0); v[1] = vec3(0.0);
	}
	for (uint j = 0u; j < K; j++) {
		if (j >= 2u) { vec4 d = textureLod(skull, (p[j] - H[4].xyz) / H[5].xyz, 0.0); if (d.x < 0.10 && d.x > -3.0) { p[j] += normalize(d.yzw + vec3(0.0, 1e-6, 0.0)) * (0.10 - d.x); } }
		x[o + j] = vec4(p[j], 0.0); x[V + o + j] = vec4(v[j], 0.0); vec3 l = p[j] - rest[o + j].xyz; if (pc.share < 1.0) { l = mix(leans[j * pc.locks + g].xyz, l, pc.share); } imageStore(lean, ivec2(int(g), int(j)), vec4(l, 0.0));
	}
}
