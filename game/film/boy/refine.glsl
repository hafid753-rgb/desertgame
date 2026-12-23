#[compute]
#version 450
// drawn points: smooth cloth and skin out of the simulated points; the stiff head from the spine
layout(local_size_x = 64) in;
#include "boy.glslinc"

void main() {
	uint i = gl_GlobalInvocationID.x; if (i >= N_ALL) { return; }
	if (i < N_PLAY) {
		vec3 q = vec3(0.0);
		for (uint k = cs[i]; k < cs[i + 1u]; k++) { q += C[ci[k]].xyz * cw[k]; }
		P[i] = vec4(q, 1.0);
	} else {
		uint o = (i - N_PLAY) * 3u; vec4 a = skin[o]; vec4 b = skin[o + 1u]; vec4 c = skin[o + 2u]; float w[5] = float[5](a.w, b.w, c.x, c.y, c.z);
		vec4 r0 = vec4(0.0); vec4 r1 = vec4(0.0); vec4 r2 = vec4(0.0);
		for (int j = 0; j < 5; j++) { r0 += BONE(j * 3) * w[j]; r1 += BONE(j * 3 + 1) * w[j]; r2 += BONE(j * 3 + 2) * w[j]; }
		if (BLINK > 0.0 && i >= HEAD0 && i < LOW0) {                                     // his lids: open, half closed, closed
			uint l = (N_ALL - N_PLAY) * 3u + (i - HEAD0) * 2u; vec4 u = skin[l]; vec4 v = skin[l + 1u];
			if (dot(abs(u.xyz) + abs(v.xyz), vec3(1.0)) > 0.0) { a.xyz += BLINK * (u.xyz + BLINK * v.xyz); vec2 e = vec2(u.w, v.w); float d = 1.0 - abs(e.x) - abs(e.y); if (d < 0.0) { e = (1.0 - abs(e.yx)) * vec2(e.x >= 0.0 ? 1.0 : -1.0, e.y >= 0.0 ? 1.0 : -1.0); } b.xyz = mix(b.xyz, normalize(vec3(e.x, -d, e.y)), BLINK); }
		}
		vec4 p = vec4(a.xyz, 1.0); P[i] = vec4(dot(r0, p), dot(r1, p), dot(r2, p), 1.0);
		N[i] = vec4(normalize(vec3(dot(r0.xyz, b.xyz), dot(r1.xyz, b.xyz), dot(r2.xyz, b.xyz))), 0.0);
	}
}
