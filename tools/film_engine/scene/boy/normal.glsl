#[compute]
#version 450
// which way every drawn point faces; then the scarf's weave stands out along that, and faces are taken again
layout(local_size_x = 64) in;
#include "boy.glslinc"
layout(push_constant, std430) uniform Push { uint first; uint count; uint mode; uint pad; } pc;

void main() {
	uint i = gl_GlobalInvocationID.x; if (i >= pc.count) { return; }
	i += pc.first;
	if (pc.mode == 1u) { P[i].xyz += N[i].xyz * lift[i]; return; }
	vec3 o = P[i].xyz; vec3 n = vec3(0.0);
	for (uint k = rs[i]; k < rs[i + 1u]; k++) { n += cross(P[ring[k].x].xyz - o, P[ring[k].y].xyz - o); }
	N[i] = vec4(n / max(length(n), 1e-20), 0.0);
}
