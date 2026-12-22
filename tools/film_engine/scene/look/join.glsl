#[compute]
#version 450
// The desert and him laid over the real sky, with the glow each meteor throws into the air and the sand that blows between.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D geo_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D air_tex;
layout(set = 0, binding = 4) uniform sampler2D sky_tex;
layout(rgba16f, set = 0, binding = 5) uniform restrict writeonly image2D img;

vec3 sky(vec3 d) { float el = degrees(asin(clamp(d.z, -1.0, 1.0))); return textureLod(sky_tex, vec2(atan(d.y, d.x) / (2.0 * PI), (90.0 - el) / 94.0), 0.0).rgb; }

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); if (px.x >= int(SIZE.x) || px.y >= int(SIZE.y)) { return; }
	vec2 at = vec2(px) + 0.5; vec4 g = texelFetch(geo_tex, px, 0); float m = clamp(1.0 - g.a, 0.0, 1.0); vec3 c = g.rgb; vec3 r = ray(at);
	if (m > 0.002) {
		vec3 s = vec3(0.0); const int N = 14; float R = max(R_INF, 0.35);
		for (int i = 0; i < N; i++) { float a = float(i) * 2.39996323; s += sky(normalize(ray(at + vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / float(N)) * R))); }
		c += s / float(N) * m * U[6].w;
	}
	vec3 d = normalize(r); float z = min(metres(texelFetch(depth_tex, px, 0).r), 1e5); float far = (1.0 - exp(-z / 900.0)) * (1.0 - m); float alt = max(degrees(asin(clamp(d.z, -1.0, 1.0))), 0.0); vec3 glow = vec3(0.0);
	for (int i = 0; i < NEV; i++) {
		float q = EV(i, 5).w; if (q < 1e-3) { continue; }
		float a = degrees(acos(clamp(dot(d, EV(i, 5).xyz), -1.0, 1.0))); float w = 0.030 * exp(-a / 1.7) + 0.0105 * exp(-a / 6.0) + 0.0024 * exp(-a / 20.0) + 0.0002; glow += w * (1.0 + 1.1 * exp(-alt / 6.0)) * (EV(i, 6).rgb * 0.85 + 0.15) * q;
	}
	c += glow * (m + 0.55 * far);
	vec2 h = floor(SIZE * 0.5); vec4 a = vec4(0.0); float tot = 0.0;                                     // the half-size air, softened as it is brought up
	for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) { float w = exp(-float(i * i + j * j) / 1.28); a += textureLod(air_tex, (at / SIZE * h + vec2(i, j)) / h, 0.0) * w; tot += w; } }
	a /= tot; imageStore(img, px, vec4(max(c * a.a + a.rgb, vec3(0.0)) * FADE, 1.0));
}
