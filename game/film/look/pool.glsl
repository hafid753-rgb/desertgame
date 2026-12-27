#[compute]
#version 450
// The pool of the oasis, laid over the dry bed before the lens sees the picture: so reeds close to the lens go soft before the water too, and its ripples and all that it
// mirrors are evened out from picture to picture like everything else.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#define HORIZON_AT 7
#define WATER 6
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D geo_tex;                                       // the picture as it was drawn
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D way_tex;                                       // the way of every pixel since the last picture
layout(set = 0, binding = 4) uniform sampler2D sky_tex;
layout(rgba16f, set = 0, binding = 5) uniform restrict writeonly image2D img;
layout(rgba16f, set = 0, binding = 8) uniform restrict writeonly image2D glass_img;           // how much of the sky a pixel shows by way of the water
layout(rgba16f, set = 0, binding = 9) uniform restrict writeonly image2D way_img;
layout(push_constant, std430) uniform P { vec2 now; vec2 shift; float turn; float a; float b; float c; } p;   // where in the pixel this picture looks, and how far that is from where the last one looked

ivec2 tap(vec2 o) { return clamp(ivec2(floor(o - p.now)), ivec2(0), ivec2(SIZE) - 1); }       // the pixel that shows this spot of the picture
vec3 onto_was(vec3 q) { vec3 d = q - WAS_CAM; vec3 back = cross(WAS_RIGHT, WAS_UP); float z = -dot(d, back); float k = WAS_FOC / (abs(z) < 1e-9 ? 1e-9 : z); return vec3(dot(d, WAS_RIGHT) * k + SIZE.x * 0.5, -dot(d, WAS_UP) * k + SIZE.y * 0.5, z); }
vec3 sky(vec3 d, float lod) { return textureLod(sky_tex, vec2((atan(d.y, d.x) - SKY_AT.x) / SKY_AT.y, (SKY_AT.z - asin(clamp(d.z, -1.0, 1.0))) / SKY_AT.w), lod).rgb; }

vec3 glow_(vec3 d, float m, float far) {                                                       // the light each meteor throws into the air
	float alt = max(degrees(asin(clamp(d.z, -1.0, 1.0))), 0.0); vec3 glow = vec3(0.0);
	for (int i = 0; i < NEV; i++) {
		float q = EV(i, 5).w; if (q < 1e-3) { continue; }
		float a = degrees(acos(clamp(dot(d, EV(i, 5).xyz), -1.0, 1.0))); float w = 0.030 * exp(-a / 1.7) + 0.0105 * exp(-a / 6.0) + 0.0024 * exp(-a / 20.0) + 0.0002; glow += w * (1.0 + 1.1 * exp(-alt / 6.0)) * (EV(i, 6).rgb * 0.85 + 0.15) * q;
	}
	return glow * (m + 0.55 * far);
}

// what stands over the water, as far as the picture shows it. a: how much sky is left; -1: the picture does not show what lies that way
vec4 over(vec3 q, vec3 r, float j, out float s) {
	s = 0.03; float last = 0.0;
	for (int i = 0; i < 46; i++) {
		s *= 1.0 + 0.17 * (i == 0 ? 1.0 + j : 1.0); vec3 o = onto(q + r * s - CAM); if (o.z < 0.05 || o.x < 1.0 || o.y < 1.0 || o.x > SIZE.x - 2.0 || o.y > SIZE.y - 2.0) { return vec4(0.0, 0.0, 0.0, -1.0); }
		float z = metres(texelFetch(depth_tex, tap(o.xy), 0).r); float d = o.z - z;
		if (d > 0.0 && d < 0.20 + 0.22 * s) {
			float a = last; float b = s; for (int k = 0; k < 5; k++) { float m = 0.5 * (a + b); vec3 e = onto(q + r * m - CAM); if (e.z > metres(texelFetch(depth_tex, tap(e.xy), 0).r)) { b = m; o = e; } else { a = m; } }
			vec4 g = texelFetch(geo_tex, tap(o.xy), 0); return vec4(g.rgb, clamp(1.0 - g.a, 0.0, 1.0));
		}
		last = s;
	}
	s = 1e4; return vec4(0.0, 0.0, 0.0, 1.0);
}

// The pool of the oasis. The desert is drawn as if it were dry; where one looks through its surface, the bed grows dim and green with every hand of water, and the
// surface mirrors the night: more of it the flatter one looks. seen: how much of the real sky is in that
vec3 pool(vec3 c, vec3 r, float z, vec2 at, out float seen, inout vec2 way) {
	seen = 0.0; if (POND.w <= 0.0 || CAM.z <= POND.z) { return c; } vec3 P = CAM + r * z; float h = POND.z - P.z; if (h <= 0.0) { return c; }
	vec3 q = CAM + r * (z * (CAM.z - POND.z) / (CAM.z - P.z)); if (length(q.xy - POND.xy) > POND.w) { return c; }
	vec3 v = normalize(r); float t = length(q - CAM); float px = t / FOC; vec3 w = waves(q.xy, px / max(-v.z, 0.15)); vec3 n = normalize(vec3(-w.xy, 1.0)); float in_ = length(P - q);
	vec3 o = onto(vec3(P.xy + w.xy * h * 1.4, P.z) - CAM); if (o.x > 1.0 && o.y > 1.0 && o.x < SIZE.x - 2.0 && o.y < SIZE.y - 2.0) { vec3 b = CAM + ray(o.xy) * min(metres(texelFetch(depth_tex, tap(o.xy), 0).r), 1e4); if (b.z < POND.z) { c = texelFetch(geo_tex, tap(o.xy), 0).rgb; } }
	c *= exp(-in_ * vec3(2.6, 1.15, 1.05)); c += vec3(0.00035, 0.00075, 0.00085) * (1.0 - exp(-in_ * 2.0));
	float nv = max(-dot(v, n), 0.03); float F = glass(nv, 0.0204); F *= ss(0.0, 0.006, h); vec3 d = v - 2.0 * dot(v, n) * n; d.z = max(d.z, 0.002); d = normalize(d);
	float j = fract(52.9829189 * fract(dot(at, vec2(0.06711056, 0.00583715))) + 0.618034 * p.turn); float away; vec4 e = over(q + vec3(0.0, 0.0, 0.004), d, j, away); float left = e.a; vec3 back = e.rgb;
	if (left < 0.0) { left = clear_of(q.xy, d); back = (1.0 - left) * (vec3(0.0020, 0.0024, 0.0040) + U[8].xyz * 0.018 * vec3(0.434, 0.283, 0.177)); }
	if (left > 0.0) { back += left * U[6].w * sky(d, 0.0) + glow_(d, left, 0.0); }
	c = c * (1.0 - F) + back * F; seen = F * left;
	vec3 i_ = v * (t + away); vec3 k0 = onto(i_); vec3 k1 = onto_was(CAM + i_); float F0 = glass(max(-v.z, 0.03), 0.0204);                    // what is mirrored goes its own way through the picture, not that of the bed under it
	way = mix(way, (k1.xy - k0.xy + p.shift) / SIZE, F0 / (F0 + 0.25 * exp(-1.5 * in_)));
	for (int i = -1; i < NEV; i++) {                                                               // lamps, in every little wave that leans the right way (Cox and Munk)
		vec3 l; vec3 I; float wide; if (i < 0) { l = U[7].xyz; I = U[8].xyz; wide = 0.0002; } else { if (EV(i, 3).w <= 0.0) { continue; } l = EV(i, 3).xyz; I = EV(i, 4).xyz; wide = 0.00016; }
		vec3 m = l - v; if (m.z <= 0.05) { continue; } vec2 s = -m.xy / m.z - w.xy; float s2 = 2.0 * w.z + 0.00006 + wide; float k = exp(-dot(s, s) / s2) / (3.14159265 * s2); if (k < 1e-3) { continue; }
		m = normalize(m); c += I * (glass(max(dot(m, l), 0.0), 0.0204) * k / (4.0 * nv * pow(m.z, 4.0)) * clear_of(q.xy, l) * ss(0.0, 0.006, h));
	}
	return c;
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); if (px.x >= int(SIZE.x) || px.y >= int(SIZE.y)) { return; }
	vec4 g = texelFetch(geo_tex, px, 0); vec2 way = texelFetch(way_tex, px, 0).rg; float seen = 0.0; vec2 at = vec2(px) + 0.5;
	if (g.a > 0.5) { g.rgb = pool(g.rgb, ray(at + p.now), min(metres(texelFetch(depth_tex, px, 0).r), 1e5), at, seen, way); }
	imageStore(img, px, g); imageStore(glass_img, px, vec4(seen)); imageStore(way_img, px, vec4(way, 0.0, 0.0));
}
