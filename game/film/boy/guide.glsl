#[compute]
#version 450
// how far each lock of hair leans from where it rests (centimetres in the head's own axes)
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Guides { ivec2 g[]; };
layout(set = 0, binding = 1, rgba16f) uniform restrict writeonly image2D lean;
layout(set = 0, binding = 2, std430) restrict writeonly buffer Leans { vec4 leans[]; };     // the same once more, for live/curls.glsl
layout(push_constant, std430) uniform Push { vec4 s; vec4 w; vec4 n; } pc;

vec3 at(int slot, ivec2 p) { ivec2 q = g[(slot * int(pc.n.x) + p.x) * int(pc.n.y) + p.y]; return vec3(bitfieldExtract(q.x, 0, 16), q.x >> 16, bitfieldExtract(q.y, 0, 16)) / 32767.0; }

void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy); if (p.x >= int(pc.n.x) || p.y >= int(pc.n.y)) { return; }
	vec4 l = vec4(at(int(pc.s.x), p) * pc.w.x + at(int(pc.s.y), p) * pc.w.y + at(int(pc.s.z), p) * pc.w.z + at(int(pc.s.w), p) * pc.w.w, 0.0); imageStore(lean, p, l); leans[p.y * int(pc.n.x) + p.x] = l;
}
