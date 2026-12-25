#[vertex]
#version 450
// The lights under his skin, each drawn as a hard point with a clean edge: true place, slant, focus and movement; hidden where nose, lid or hand stands before it;
// round it the hairline of warm glow that skin lets through.
#include "look.glslinc"
layout(set = 0, binding = 1, std430) restrict readonly buffer Dots { vec4 D[]; };          // four each: place, radius; the way it faces, 1 if it is one of the great ones; light; how far it moves while the shutter is open (pixels)
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(location = 0) out vec2 at;
layout(location = 1) flat out vec4 shape;      // radius, slant, the way it slants
layout(location = 2) flat out vec3 light;
layout(location = 3) flat out vec3 blur;       // out of focus by; movement

void main() {
	int i = gl_InstanceIndex * 4; vec2 corner = vec2(float(int[6](0, 1, 0, 1, 1, 0)[gl_VertexIndex]), float(int[6](0, 0, 1, 0, 1, 1)[gl_VertexIndex])) * 2.0 - 1.0; gl_Position = vec4(2.0, 2.0, 0.5, 1.0); at = vec2(0.0); shape = vec4(0.0); light = vec3(0.0); blur = vec3(0.0);
	vec3 P = D[i].xyz - CAM; vec3 q = onto(P); vec3 n = D[i + 1].xyz; if (q.z < 0.02 || D[i].w <= 0.0) { return; }
	float c = dot(n, -normalize(P)); float seen = ss(0.03, 0.20, c); if (seen <= 0.0) { return; }
	float a = D[i].w * FOC / q.z; float r = 0.38 * R_INF * abs(q.z - FOCUS) / q.z; float near = FOC / q.z / 100.0 * 1440.0 / SIZE.x; vec2 mv = D[i + 3].xy; float b = max(r, 0.5 * length(mv));
	int k = clamp(int(round(0.8 * a)), 1, 6); int st = max(k / 2, 1); float s = 0.0; float t = 0.0;
	for (int y = -k; y <= k; y += st) { for (int x = -k; x <= k; x += st) { float z = metres(texelFetch(depth_tex, ivec2(vec2(clamp(ivec2(q.xy) + ivec2(x, y), ivec2(0), ivec2(SIZE) - 1)) * vec2(textureSize(depth_tex, 0)) / SIZE), 0).r); s += ss(-0.011, -0.004, z - q.z); t += 1.0; } }
	seen *= s / t; if (seen < 0.01) { return; }
	light = D[i + 2].rgb * (D[i + 1].w > 0.5 ? 0.42 + 0.58 * ss(9.0, 34.0, near) : 0.05 + 0.95 * ss(14.0, 44.0, near)) * seen; vec2 m = vec2(dot(n, RIGHT), -dot(n, UP)); shape = vec4(a, c, m / max(length(m), 1e-6)); blur = vec3(r, mv);
	at = corner * (6.5 * max(a, 0.4) + b + 1.5); gl_Position = vec4((q.xy + at) / SIZE * 2.0 - 1.0, 0.5, 1.0);
}

#[fragment]
#version 450
#include "look.glslinc"
layout(set = 0, binding = 3) uniform sampler2D air_tex;
layout(location = 0) in vec2 at;
layout(location = 1) flat in vec4 shape;
layout(location = 2) flat in vec3 light;
layout(location = 3) flat in vec3 blur;
layout(location = 0) out vec4 col;

void main() {
	float a = shape.x; float b = max(blur.x, 0.5 * length(blur.yz)); int N = b < 0.3 ? 16 : int(clamp(36.0 * (b / max(a, 0.4)) * (b / max(a, 0.4)), 32.0, 96.0)); vec3 s = vec3(0.0);
	for (int j = 0; j < N; j++) {
		float g = float(j) * 2.39996323; vec2 o = vec2(cos(g), sin(g)) * sqrt((float(j) + 0.5) / float(N)) * blur.x + blur.yz * (fract((float(j) + 0.5) * 0.618034) - 0.5);
		vec2 d = at - o + vec2(fract(float(j) * 0.7548777 + 0.5), fract(float(j) * 0.5698403 + 0.5)) - 0.5; float x = length(vec2(dot(d, shape.zw) / max(shape.y, 0.22), dot(d, vec2(-shape.w, shape.z)))) / a;
		s += (1.0 - ss(0.84, 1.10, x)) + vec3(0.078, 0.033, 0.015) * pow(vec3(0.9 / sqrt(x * x + 0.81)), vec3(3.4, 4.2, 4.8)) * (1.0 - ss(3.6, 6.5, x));
	}
	col = vec4(s / float(N) * light * EXPOSURE * textureLod(air_tex, gl_FragCoord.xy / SIZE, 0.0).a, 0.0);
}
