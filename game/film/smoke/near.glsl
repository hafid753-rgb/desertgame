#[compute]
#version 450
// Which limbs, strands and blades pass near every square of eight cells, so that no cell has to ask all of them.
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
#define ONE_AT 0
#include "smoke.glslinc"
layout(set = 0, binding = 1, std430) restrict writeonly buffer Near { uint L[]; };

void main() {
	ivec3 b = ivec3(gl_GlobalInvocationID); ivec3 n = bricks(); if (any(greaterThanEqual(b, n))) { return; }
	vec3 c = BOX + (vec3(b) * float(BRICK) + 0.5 * float(BRICK)) * CELL; float reach = float(BRICK) * CELL * 0.8661; uint o = uint((b.z * n.y + b.y) * n.x + b.x) * LIST; uint k = 0u;
	for (int i = 0; i < PUFFS; i++) {
		Puff p = puff(uint(i)); if (p.va.w <= 0.0) { continue; } vec3 e = p.b.xyz - p.a.xyz; float t = clamp(dot(c - p.a.xyz, e) / max(dot(e, e), 1e-9), 0.0, 1.0);
		float d = length(c - p.a.xyz - e * t); float r = max(p.a.w, p.b.w) * 2.0 + CELL + reach + max(length(p.va.xyz), length(p.vb.xyz)) * DT;
		if (d < r && k < LIST - 1u) { k++; L[o + k] = uint(i); }
	}
	L[o] = k;
}
