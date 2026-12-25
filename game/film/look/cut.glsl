#[vertex]
#version 450
// The light a swung blade leaves behind it: on its way every spot of the steel throws moon and meteors at the lens for an instant, and the eye keeps that for a moment.
// A thin line where the tip went, and behind it a veil, streaked as the steel is by its polishing.
#include "look.glslinc"
layout(set = 0, binding = 1, std430) restrict readonly buffer Way { vec4 W[]; };       // moment by moment: where the blade leaves the hand, how long ago; its tip, how strong; the way its flat faces, how far the tip has come; which way the tip goes
layout(location = 0) out vec4 at;                                                       // along the blade; how long ago; how strong; metres along the lens's axis
layout(location = 1) out vec4 light;                                                    // what the steel sends to the lens; how far the tip has come
layout(location = 2) out vec3 line;                                                     // the tip's line: how far beside its middle, how much of it is left where it is thinner than a pixel, 1 (0: the veil)

const float KEPT = 13.0 / 60.0;                                                         // (live/film_cut.gd)

vec3 shine(vec3 X, vec3 n) {
	vec3 E = normalize(CAM - X); float h = abs(dot(n, normalize(E + U[7].xyz))); vec3 L = vec3(0.016, 0.024, 0.044) + U[8].xyz * (0.20 + 0.6 * pow(h, 5.0) + 2.4 * pow(h, 60.0));
	for (int j = 0; j < NEV; j++) { if (EV(j, 3).w > 0.0) { h = abs(dot(n, normalize(E + EV(j, 3).xyz))); L += EV(j, 4).xyz * (0.20 + 0.6 * pow(h, 5.0) + 2.4 * pow(h, 60.0)); } }
	return L;
}

void main() {
	int i = gl_InstanceIndex; gl_Position = vec4(2.0, 2.0, 0.5, 1.0); at = vec4(0.0); light = vec4(0.0); line = vec3(0.0);
	float near = min(min(-dot(W[i * 4].xyz - CAM, BACK), -dot(W[i * 4 + 1].xyz - CAM, BACK)), min(-dot(W[i * 4 + 4].xyz - CAM, BACK), -dot(W[i * 4 + 5].xyz - CAM, BACK))); if (near < 0.15) { return; }
	int v = gl_VertexIndex % 6; int k = (i + int[6](0, 1, 0, 1, 1, 0)[v]) * 4; float u = float(int[6](0, 0, 1, 0, 1, 1)[v]) * 1.03; vec4 a = W[k]; vec4 b = W[k + 1]; vec4 c = W[k + 2];
	if (gl_VertexIndex > 5) {                                                           // the line where the tip went, as wide in the picture as it has to be so that it does not break up where the blade is seen from its edge
		vec3 P = mix(a.xyz, b.xyz, 0.972); vec3 p = onto(P - CAM); vec2 d = onto(P + W[k + 3].xyz * 0.02 - CAM).xy - p.xy; d = length(d) < 1e-4 ? vec2(1.0, 0.0) : normalize(d);
		float w = mix(0.0037, 0.0103, clamp(1.0 - a.w / KEPT, 0.0, 1.0)) * FOC / p.z; float r = max(w, 0.85); float x = u > 0.5 ? 2.2 : -2.2; line = vec3(x, w / r, 1.0);
		at = vec4(0.972, a.w, b.w, p.z); light = vec4(shine(P, c.xyz), c.w); p.xy += vec2(-d.y, d.x) * x * r; gl_Position = vec4((p.xy / SIZE * 2.0 - 1.0) * p.z, 0.5 * p.z, p.z); return;
	}
	vec3 X = mix(a.xyz, b.xyz, u); vec3 s = onto(X - CAM); at = vec4(u, a.w, b.w, s.z); light = vec4(shine(X, c.xyz), c.w); gl_Position = vec4((s.xy / SIZE * 2.0 - 1.0) * s.z, 0.5 * s.z, s.z);
}

#[fragment]
#version 450
#include "look.glslinc"
layout(set = 0, binding = 4) uniform sampler2D depth_tex;
layout(set = 0, binding = 7) uniform sampler2D air_tex;
layout(location = 0) in vec4 at;
layout(location = 1) in vec4 light;
layout(location = 2) in vec3 line;
layout(location = 0) out vec4 col;

const float KEPT = 13.0 / 60.0;                                                         // (live/film_cut.gd)
float one(vec2 x) { return fract(sin(dot(x, vec2(91.3458, 47.853))) * 4745.5453); }
float streaks(vec2 x) { vec2 i = floor(x); vec2 f = x - i; f = f * f * (3.0 - 2.0 * f); return mix(mix(one(i), one(i + vec2(1.0, 0.0)), f.x), mix(one(i + vec2(0.0, 1.0)), one(i + vec2(1.0, 1.0)), f.x), f.y); }

void main() {
	float z = metres(texelFetch(depth_tex, ivec2(gl_FragCoord.xy * vec2(textureSize(depth_tex, 0)) / SIZE), 0).r); float seen = clamp((z - at.w) / 0.05 + 0.5, 0.0, 1.0); if (seen <= 0.0 || at.z <= 0.0) { discard; }
	float u = at.x; float t = at.y; float s = light.a; float left = clamp(1.0 - t / KEPT, 0.0, 1.0);
	float tip = line.z < 0.5 ? 0.0 : exp(-line.x * line.x) * line.y * exp(-t / 0.070) * (0.55 + 0.75 * streaks(vec2(3.7, s * 2.3)));
	float n = streaks(vec2(u * 34.0, s * 1.5)); float m = streaks(vec2(u * 96.0 + 9.0, s * 2.6 + 5.0));
	float veil = line.z > 0.5 ? 0.0 : u * u * u * ss(1.0, 0.94, u) * ss(3.4 * t - 0.20, 3.4 * t + 0.35, u) * exp(-t / 0.045) * (0.30 + 0.75 * n * n + 0.60 * m * m * m);
	col = vec4(light.rgb * (1.7 * tip * mix(0.45, 1.0, ss(0.0, 0.012, t)) + 0.40 * veil * ss(0.0, 0.021, t)) * at.z * left * seen * textureLod(air_tex, gl_FragCoord.xy / SIZE, 0.0).a * FADE, 0.0);
}
