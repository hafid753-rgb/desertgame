#[compute]
#version 450
// His face in the close-up, worked out for every moment: where each point of it is, how it leans, how much light comes out of his skin there (it wanders under it first), how much of each lamp it sees.
// All in the head's own centimetres. The numbers come from tools/face_data.py.
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Mean { float mean[]; };        // 3 a point: skin first, then lashes, brows, wet lines
layout(set = 0, binding = 1, std430) restrict readonly buffer Shape { uint shape[]; };       // 16 bits a number: shape by shape, point by point, x y z
layout(set = 0, binding = 2, std430) restrict readonly buffer Near { uvec4 near[]; };        // four neighbours, across from one another two and two
layout(set = 0, binding = 3, std430) restrict readonly buffer Ref { uvec4 ref_[]; };         // the points of light a point goes by
layout(set = 0, binding = 4, std430) restrict readonly buffer Lit { uint lit_[]; };          // 16 bits: what light does to a point, in a few numbers
layout(set = 0, binding = 5, std430) restrict readonly buffer Open { uint open_[]; };        // 8 bits: what it sees
layout(set = 0, binding = 6, std430) restrict readonly buffer Now { float now[]; };          // this moment: how far each shape is on; the light's numbers, by colour; the numbers of twelve lamps
layout(set = 0, binding = 7, std430) restrict buffer Place { vec4 P[]; };
layout(set = 0, binding = 8, std430) restrict buffer Light { vec4 E[]; };                    // four a point of light: light; lamps 0-3, 4-7, 8-11
layout(rgba32f, set = 0, binding = 9) uniform restrict writeonly image2D place;
layout(rgba16f, set = 0, binding = 10) uniform restrict writeonly image2D facing;
layout(rgba16f, set = 0, binding = 11) uniform restrict writeonly image2D light;
layout(rgba16f, set = 0, binding = 12) uniform restrict writeonly image2D see0;
layout(rgba16f, set = 0, binding = 13) uniform restrict writeonly image2D see1;
layout(rgba16f, set = 0, binding = 14) uniform restrict writeonly image2D see2;
layout(push_constant, std430) uniform Push { int mode; int count; int all; int shapes; int parts; int shares; int many; float step; } q;

float half_(uint h) { uint w = shape[h >> 1u]; return float((h & 1u) != 0u ? int(w) >> 16 : int(w << 16) >> 16); }

void main() {
	int i = int(gl_GlobalInvocationID.x); if (i >= q.count) { return; }
	ivec2 at = ivec2(i % 2048, i / 2048);
	if (q.mode == 0) {                                                                       // where it is
		vec3 p = vec3(0.0);
		for (int k = 0; k < q.shapes; k++) { uint h = uint((k * q.all + i) * 3); p += now[k] * vec3(half_(h), half_(h + 1u), half_(h + 2u)); }
		p = p * q.step + vec3(mean[i * 3], mean[i * 3 + 1], mean[i * 3 + 2]); P[i] = vec4(p, 1.0); imageStore(place, at, vec4(p, 1.0));
	} else if (q.mode == 1) {                                                                // light, and lamps
		vec3 e = vec3(0.0); float s[12];
		for (int k = 0; k < q.parts; k++) { int h = i * q.parts + k; uint w = lit_[h >> 1]; float u = float((h & 1) != 0 ? int(w) >> 16 : int(w << 16) >> 16) / 32767.0; int o = 32 + k; e += u * vec3(now[o], now[o + q.parts], now[o + 2 * q.parts]); }
		for (int l = 0; l < 12; l++) { s[l] = 0.0; }
		for (int k = 0; k < q.shares; k++) { int h = i * q.shares + k; float v = float(int(open_[h >> 2] << (24 - 8 * (h & 3))) >> 24) / 127.0; for (int l = 0; l < q.many; l++) { s[l] += v * now[32 + q.parts * 3 + l * q.shares + k]; } }
		E[i * 4] = vec4(max(e, vec3(0.0)), 1.0); E[i * 4 + 1] = clamp(vec4(s[0], s[1], s[2], s[3]), 0.0, 1.0); E[i * 4 + 2] = clamp(vec4(s[4], s[5], s[6], s[7]), 0.0, 1.0); E[i * 4 + 3] = clamp(vec4(s[8], s[9], s[10], s[11]), 0.0, 1.0);
	} else {                                                                                 // how it leans; and all of it as pictures, for what is drawn
		uvec4 a = near[i]; vec3 n = cross(P[a.x].xyz - P[a.y].xyz, P[a.z].xyz - P[a.w].xyz); imageStore(facing, at, vec4(n / max(length(n), 1e-20), 0.0));
		uvec4 r = ref_[i] * 4u;
		imageStore(light, at, (E[r.x] + E[r.y] + E[r.z] + E[r.w]) * 0.25); r += 1u;
		imageStore(see0, at, (E[r.x] + E[r.y] + E[r.z] + E[r.w]) * 0.25); r += 1u;
		imageStore(see1, at, (E[r.x] + E[r.y] + E[r.z] + E[r.w]) * 0.25); r += 1u;
		imageStore(see2, at, (E[r.x] + E[r.y] + E[r.z] + E[r.w]) * 0.25);
	}
}
