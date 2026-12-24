#[compute]
#version 450
// The desert and him laid over the real sky, with the glow each meteor throws into the air and the sand that blows between.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#define HORIZON_AT 7
#define WATER 6
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D geo_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D air_tex;
layout(set = 0, binding = 4) uniform sampler2D sky_tex;
layout(rgba16f, set = 0, binding = 5) uniform restrict writeonly image2D img;
layout(rgba16f, set = 0, binding = 8) uniform restrict writeonly image2D glass_img;           // how much of the sky a pixel shows by way of the water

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

// what stands over the water, as far as the picture shows it. a: how much sky is left; -1: the picture does not show what lies that way
vec4 over(vec3 q, vec3 r, float j) {
	float s = 0.03; float last = 0.0;
	for (int i = 0; i < 46; i++) {
		s *= 1.0 + 0.17 * (i == 0 ? 1.0 + j : 1.0); vec3 o = onto(q + r * s - CAM); if (o.z < 0.05 || o.x < 1.0 || o.y < 1.0 || o.x > SIZE.x - 2.0 || o.y > SIZE.y - 2.0) { return vec4(0.0, 0.0, 0.0, -1.0); }
		float z = metres(texelFetch(depth_tex, ivec2(o.xy), 0).r); float d = o.z - z;
		if (d > 0.0 && d < 0.20 + 0.22 * s) {
			float a = last; float b = s; for (int k = 0; k < 5; k++) { float m = 0.5 * (a + b); vec3 e = onto(q + r * m - CAM); if (e.z > metres(texelFetch(depth_tex, ivec2(e.xy), 0).r)) { b = m; o = e; } else { a = m; } }
			vec4 g = texelFetch(geo_tex, ivec2(o.xy), 0); return vec4(g.rgb, clamp(1.0 - g.a, 0.0, 1.0));
		}
		last = s;
	}
	return vec4(0.0, 0.0, 0.0, 1.0);
}

// The pool of the oasis. The desert is drawn as if it were dry; where one looks through its surface, the bed grows dim and green with every hand of water, and the
// surface mirrors the night: more of it the flatter one looks. seen: how much of the real sky is in that
vec3 pool(vec3 c, vec3 r, float z, vec2 at, out float seen) {
	seen = 0.0; if (POND.w <= 0.0 || CAM.z <= POND.z) { return c; } vec3 P = CAM + r * z; float h = POND.z - P.z; if (h <= 0.0) { return c; }
	vec3 q = CAM + r * (z * (CAM.z - POND.z) / (CAM.z - P.z)); if (length(q.xy - POND.xy) > POND.w) { return c; }
	vec3 v = normalize(r); float t = length(q - CAM); float px = t / FOC; vec3 w = waves(q.xy, px / max(-v.z, 0.15)); vec3 n = normalize(vec3(-w.xy, 1.0)); float in_ = length(P - q);
	vec3 o = onto(vec3(P.xy + w.xy * h * 1.4, P.z) - CAM); if (o.x > 1.0 && o.y > 1.0 && o.x < SIZE.x - 2.0 && o.y < SIZE.y - 2.0) { vec3 b = CAM + ray(o.xy) * min(metres(texelFetch(depth_tex, ivec2(o.xy), 0).r), 1e4); if (b.z < POND.z) { c = textureLod(geo_tex, o.xy / SIZE, 0.0).rgb; } }
	c *= exp(-in_ * vec3(2.6, 1.15, 1.05)); c += vec3(0.00035, 0.00075, 0.00085) * (1.0 - exp(-in_ * 2.0));
	float nv = max(-dot(v, n), 0.03); float F = glass(nv, 0.0204); F *= ss(0.0, 0.006, h); vec3 d = v - 2.0 * dot(v, n) * n; d.z = max(d.z, 0.002); d = normalize(d);
	float j = fract(52.9829189 * fract(dot(at, vec2(0.06711056, 0.00583715)))); vec4 e = over(q + vec3(0.0, 0.0, 0.004), d, j); float left = e.a; vec3 back = e.rgb;
	if (left < 0.0) { left = clear_of(q.xy, d); back = (1.0 - left) * (vec3(0.0020, 0.0024, 0.0040) + U[8].xyz * 0.018 * vec3(0.434, 0.283, 0.177)); }
	if (left > 0.0) { back += left * U[6].w * sky(d, 0.0) + glow_(d, left, 0.0); }
	c = c * (1.0 - F) + back * F; seen = F * left;
	for (int i = -1; i < NEV; i++) {                                                               // lamps, in every little wave that leans the right way (Cox and Munk)
		vec3 l; vec3 I; float wide; if (i < 0) { l = U[7].xyz; I = U[8].xyz; wide = 0.0002; } else { if (EV(i, 3).w <= 0.0) { continue; } l = EV(i, 3).xyz; I = EV(i, 4).xyz; wide = 0.00016; }
		vec3 m = l - v; if (m.z <= 0.05) { continue; } vec2 s = -m.xy / m.z - w.xy; float s2 = 2.0 * w.z + 0.00006 + wide; float k = exp(-dot(s, s) / s2) / (3.14159265 * s2); if (k < 1e-3) { continue; }
		m = normalize(m); c += I * (glass(max(dot(m, l), 0.0), 0.0204) * k / (4.0 * nv * pow(m.z, 4.0)) * clear_of(q.xy, l) * ss(0.0, 0.006, h));
	}
	return c;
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
	vec3 d = normalize(r); float z = min(metres(texelFetch(depth_tex, px, 0).r), 1e5); float far = (1.0 - exp(-z / 900.0)) * (1.0 - m); float seen = 0.0;
	if (POND.w > 0.0) { c = pool(c, r, z, at, seen); imageStore(glass_img, px, vec4(seen)); }
	c += glow_(d, m, far);
	vec2 h = floor(SIZE * 0.5); vec4 a = vec4(0.0); float tot = 0.0;                                     // the half-size air, softened as it is brought up
	for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) { float w = exp(-float(i * i + j * j) / 1.28); a += textureLod(air_tex, (at / SIZE * h + vec2(i, j)) / h, 0.0) * w; tot += w; } }
	a /= tot; c = max(c * a.a + a.rgb, vec3(0.0)) * FADE;
	if (WALL0.w > 0.002) {                                                                                // behind him hangs dust that takes the colour of each light
		vec2 uv = at / SIZE; vec3 wall = mix(WALL0.rgb, WALL1.rgb, ss(0.02, 0.98, uv.x + 0.10 * (uv.y - 0.5))) * (1.06 - 0.40 * (uv.y - 0.3) * (uv.y - 0.3)); float k = WALL0.w * (m + (1.0 - m) * ss(1.4, 5.0, z)); c = c * (1.0 - 0.60 * k) + wall * k * 0.10 / EXPOSURE;
	}
	imageStore(img, px, vec4(c, 1.0));
}
