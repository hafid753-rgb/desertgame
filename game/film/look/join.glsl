#[compute]
#version 450
// The desert and him laid over the real sky, with the glow each meteor throws into the air and the sand that blows between.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#define HORIZON_AT 7
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D geo_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D air_tex;
layout(set = 0, binding = 4) uniform sampler2D sky_tex;
layout(rgba16f, set = 0, binding = 5) uniform restrict writeonly image2D img;

vec3 sky(vec3 d, float lod) { return textureLod(sky_tex, vec2((atan(d.y, d.x) - SKY_AT.x) / SKY_AT.y, (SKY_AT.z - asin(clamp(d.z, -1.0, 1.0))) / SKY_AT.w), lod).rgb; }

// no pixel stands far above all but one of those round it: the film's pictures were evened out that way too, or gold would glitter
vec3 quiet(ivec2 px, vec3 c) {
	float a = max(c.r, max(c.g, c.b)); if (a < 0.004) { return c; } vec3 t = vec3(a, 0.0, 0.0); ivec2 n = ivec2(SIZE) - 1;
	for (int i = 0; i < 9; i++) { if (i == 4) { continue; } vec3 q = texelFetch(geo_tex, clamp(px + ivec2(i % 3, i / 3) - 1, ivec2(0), n), 0).rgb; float v = max(q.r, max(q.g, q.b)); if (v > t.x) { t = vec3(v, t.x, t.y); } else if (v > t.y) { t = vec3(t.x, v, t.y); } else if (v > t.z) { t.z = v; } }
	return c * min(1.0, 1.25 * t.z / a);
}

vec3 glow_(vec3 d, float m, float far) {                                                       // the light each meteor throws into the air
	float alt = max(degrees(asin(clamp(d.z, -1.0, 1.0))), 0.0); vec3 glow = vec3(0.0);
	for (int i = 0; i < NEV; i++) {
		float q = EV(i, 5).w; if (q < 1e-3) { continue; }
		float a = degrees(acos(clamp(dot(d, EV(i, 5).xyz), -1.0, 1.0))); float w = 0.030 * exp(-a / 1.7) + 0.0105 * exp(-a / 6.0) + 0.0024 * exp(-a / 20.0) + 0.0002; glow += w * (1.0 + 1.1 * exp(-alt / 6.0)) * (EV(i, 6).rgb * 0.85 + 0.15) * q;
	}
	return glow * (m + 0.55 * far);
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); if (px.x >= int(SIZE.x) || px.y >= int(SIZE.y)) { return; }
	vec2 at = vec2(px) + 0.5; vec4 g = texelFetch(geo_tex, px, 0); if (WALL1.w < 0.5) { g.rgb = quiet(px, g.rgb); } float m = clamp(1.0 - g.a, 0.0, 1.0); vec3 c = g.rgb; vec3 r = ray(at);
	if (m > 0.002) {
		vec3 s = vec3(0.0); float R = max(R_INF, 0.35); int N = int(clamp(2.8 * (R + 0.5) * (R + 0.5), 8.0, 44.0));           // about one look for every pixel under the lens's disc, so that small stars become even discs
		bool close = WALL1.w > 0.5; if (close) { N = min(N, 40); } float lod = close ? log2(max(SKY_AT.y != 0.0 ? 1.7725 * R / sqrt(float(N)) / FOC / SKY_AT.y * float(textureSize(sky_tex, 0).x) : 1.0, 1.0)) : 0.0;
		for (int i = 0; i < N; i++) { float a = float(i) * 2.39996323; s += sky(normalize(ray(at + vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / float(N)) * R)), lod); }
		c += s / float(N) * m * U[6].w;
	}
	vec3 d = normalize(r); float z = min(metres(texelFetch(depth_tex, ivec2(at * vec2(textureSize(depth_tex, 0)) / SIZE), 0).r), 1e5); float far = (1.0 - exp(-z / 900.0)) * (1.0 - m);
	c += glow_(d, m, far);
	vec2 h = vec2(textureSize(air_tex, 0)); vec4 a = vec4(0.0); float tot = 0.0;                                     // the half-size air, softened as it is brought up
	for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) { float w = exp(-float(i * i + j * j) / 1.28); a += textureLod(air_tex, (at / SIZE * h + vec2(i, j)) / h, 0.0) * w; tot += w; } }
	a /= tot; c = max(c * a.a + a.rgb, vec3(0.0)) * FADE;
	if (WALL0.w > 0.002) {                                                                                // behind him hangs dust that takes the colour of each light
		vec2 uv = at / SIZE; vec3 wall = mix(WALL0.rgb, WALL1.rgb, ss(0.02, 0.98, uv.x + 0.10 * (uv.y - 0.5))) * (1.06 - 0.40 * (uv.y - 0.3) * (uv.y - 0.3)); float k = WALL0.w * (m + (1.0 - m) * ss(1.4, 5.0, z)); c = c * (1.0 - 0.60 * k) + wall * k * 0.10 / EXPOSURE;
	}
	imageStore(img, px, vec4(c, 1.0));
}
