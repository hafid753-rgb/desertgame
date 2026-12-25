#[compute]
#version 450
// Where dunes, houses and rocks let its lamps through: at eight places along each side of its box.
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
#define ONE_AT 0
#include "smoke.glslinc"
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image3D result;
#define LAND_SET 1
#include "../land/where.glslinc"

void main() {
	ivec3 q = ivec3(gl_GlobalInvocationID); vec3 x = BOX + vec3(q) / 7.0 * vec3(CELLS) * CELL; float up = land(x.xy) + 0.05; x.z = max(x.z, up); vec3 r = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		if (LAMP(i).w <= 0.0) { continue; } vec3 l = LAMP(i).xyz; float most = 1e5; if (i == 2 && BY.w > 0.0) { l = BY.xyz - x; float d = max(length(l), 0.05); l /= d; most = max(length(BY.xy - x.xy) - 0.3, 0.02); }
		r[i] = clear_land_to(x, l, max(SHINE(i).w, 0.012), 0.05, 0.5, most);
	}
	imageStore(result, q, vec4(r, 1.0));
}
