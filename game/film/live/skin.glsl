#[compute]
#version 450
// Skin, trousers and the shape his clothes lie on, hung on his bones. Film axes: x west, y south, z up; metres.
layout(local_size_x = 64) in;
struct Point { vec4 at; vec4 n; vec4 w0; vec4 w1; };          // rest place, how far it is moved along | the way it faces | three bones: shares, numbers | three more
layout(set = 0, binding = 0, std430) restrict readonly buffer Rest { Point pt[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Bones { vec4 b[]; };            // three rows a bone
layout(set = 0, binding = 2, std430) restrict buffer Shape { vec4 S[]; };                     // before | now | facing before | facing now
layout(set = 0, binding = 3, std430) restrict buffer Coarse { vec4 C[]; };                    // what is drawn
layout(push_constant, std430) uniform Push { uint body; uint trousers; uint shape; uint first; vec4 base; } pc;      // how many of each; first drawn point of the trousers; base: middle of the cloth's own world, share of this against the film's

void main() {
	uint i = gl_GlobalInvocationID.x; if (i >= pc.body + pc.trousers + pc.shape) { return; }
	Point q = pt[i]; vec4 r0 = vec4(0.0); vec4 r1 = vec4(0.0); vec4 r2 = vec4(0.0); uint a = uint(q.w0.w); uint c = uint(q.w1.w);
	for (uint k = 0u; k < 3u; k++) {
		uint j = ((a >> (7u * k)) & 127u) * 3u; float w = q.w0[k]; r0 += b[j] * w; r1 += b[j + 1u] * w; r2 += b[j + 2u] * w;
		j = ((c >> (7u * k)) & 127u) * 3u; w = q.w1[k]; r0 += b[j] * w; r1 += b[j + 1u] * w; r2 += b[j + 2u] * w;
	}
	vec4 p = vec4(q.at.xyz, 1.0); vec3 n = normalize(vec3(dot(r0.xyz, q.n.xyz), dot(r1.xyz, q.n.xyz), dot(r2.xyz, q.n.xyz))); vec3 o = vec3(dot(r0, p), dot(r1, p), dot(r2, p)) + n * q.at.w;
	if (i < pc.body + pc.trousers) { uint t = i < pc.body ? pc.first + pc.trousers + i : pc.first + i - pc.body; C[t] = vec4(mix(C[t].xyz, o, pc.base.w), i < pc.body ? 3.0 : 2.0); return; }
	i -= pc.body + pc.trousers; S[i] = S[i + pc.shape]; S[i + pc.shape] = vec4(o - pc.base.xyz, 0.0);
}
