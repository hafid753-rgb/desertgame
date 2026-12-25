#[compute]
#version 450
// The smoke laid over the picture as it was drawn, before the lens sees it. mode 0: the picture, how far off everything is and which way it goes, into pictures that can be written to; 1: one jinn; 2: the picture with the farther ones in it back to where the next one looks
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "../look/look.glslinc"
#define ONE_AT 1
#include "smoke.glslinc"
layout(set = 0, binding = 2) uniform sampler3D smoke;
layout(set = 0, binding = 3) uniform sampler3D lit;
layout(set = 0, binding = 4) uniform sampler3D curl;
layout(set = 0, binding = 5) uniform sampler2D depth_tex;
layout(set = 0, binding = 6) uniform sampler2D vel_tex;
layout(rgba16f, set = 0, binding = 7) uniform restrict writeonly image2D img;
layout(r32f, set = 0, binding = 8) uniform restrict writeonly image2D deep;
layout(rgba16f, set = 0, binding = 9) uniform restrict writeonly image2D way;
layout(set = 0, binding = 10) uniform sampler3D most;                     // (most.glsl)
layout(set = 0, binding = 11) uniform sampler2D was;                      // the picture without this one (older Apple chips cannot read and write one picture at once)
layout(push_constant, std430) uniform P { vec2 now; vec2 shift; vec2 at; float mode; float turn; } p;            // now: where in the pixel this picture looks; shift: how far that is from where the last one looked; at: the corner of what is to be drawn

vec3 onto_was(vec3 q) { vec3 d = q - WAS_CAM; vec3 back = cross(WAS_RIGHT, WAS_UP); float z = -dot(d, back); float k = WAS_FOC / (abs(z) < 1e-9 ? 1e-9 : z); return vec3(dot(d, WAS_RIGHT) * k + SIZE.x * 0.5, -dot(d, WAS_UP) * k + SIZE.y * 0.5, z); }

// how dense it is there: its edges torn into billows and threads, which go along with it. q: the place in its box
float torn(vec3 q, vec3 x, vec3 whole, inout vec4 m) {
	vec3 o = (x - MID) / TALL; vec3 v = m.yzw - GO; float l = length(v); v *= min(1.0, 1.1 / max(l, 1e-4)) / TALL; const float T = 0.9; float f = fract(CLOCK / T); float g = fract(CLOCK / T + 0.5); vec3 e = SEED + vec3(0.31, 0.17, 0.0); float w = 1.0 - abs(2.0 * f - 1.0);
	vec4 a = mix(textureLod(curl, (o - v * (g - 0.5) * T) * 0.80 + e, 0.0), textureLod(curl, (o - v * (f - 0.5) * T) * 0.80 + e.zxy, 0.0), w);
	m = textureLod(smoke, q + a.xyz * (0.042 * TALL) / whole, 0.0); if (m.r < 0.004) { return 0.0; }                       // (it curls also where a cell is too wide to show it)
	vec3 o2 = o + a.xyz * 0.030; vec4 b = mix(textureLod(curl, (o2 - v * (g - 0.5) * T) * 2.3 + e, 0.0), textureLod(curl, (o2 - v * (f - 0.5) * T) * 2.3 + e.yzx, 0.0), w);
	float n = 0.58 * a.a + 0.42 * b.a; float d = m.r; float core = ss(0.42, 0.80, d);
	float thin = max(DOWN, ss(0.0, 0.15, TORN)) * (1.0 - ss(0.10, 0.50, d)); return d * mix(mix(ss(0.44, 0.78, n + 0.42 * d), 0.55 * ss(0.24, 1.0, n + 0.42 * d), thin), 1.0, core);          // (what is left of one that is beaten goes softly, not in shreds with edges)
}

vec3 sky_(vec3 n) {
	vec3 e = SKY(0).rgb + SKY(1).rgb * n.y + SKY(2).rgb * n.z + SKY(3).rgb * n.x + SKY(4).rgb * (n.x * n.y) + SKY(5).rgb * (n.y * n.z) + SKY(6).rgb * (3.0 * n.z * n.z - 1.0) + SKY(7).rgb * (n.x * n.z) + SKY(8).rgb * (n.x * n.x - n.y * n.y); return max(e, vec3(0.0));
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); 
	if (p.mode < 0.5) { if (px.x < int(SIZE.x) && px.y < int(SIZE.y)) { imageStore(img, px, texelFetch(was, px, 0)); imageStore(deep, px, vec4(texelFetch(depth_tex, px, 0).r)); imageStore(way, px, vec4(texelFetch(vel_tex, px, 0).rg, 0.0, 0.0)); } return; }
	px += ivec2(p.at); if (px.x >= int(SIZE.x) || px.y >= int(SIZE.y)) { return; }
	if (p.mode > 1.5) { imageStore(img, px, texelFetch(was, px, 0)); return; }
	vec2 at = vec2(px) + 0.5 + p.now; vec3 r = ray(at); vec3 whole = vec3(CELLS) * CELL; vec3 id = 1.0 / vec3(abs(r.x) < 1e-6 ? 1e-6 : r.x, abs(r.y) < 1e-6 ? 1e-6 : r.y, abs(r.z) < 1e-6 ? 1e-6 : r.z);
	vec3 u = (BOX - CAM) * id; vec3 v = u + whole * id; vec3 lo = min(u, v); vec3 hi = max(u, v); float t = max(max(lo.x, lo.y), max(lo.z, 0.06)); float end = min(min(hi.x, min(hi.y, hi.z)), metres(texelFetch(depth_tex, px, 0).r)); if (end <= t) { return; }
	float l = length(r); vec3 d = r / l; float st = CELL * 1.05 / l; float j = fract(52.9829189 * fract(dot(vec2(px), vec2(0.06711056, 0.00583715))) + 0.618034 * p.turn); t += st * j;
	vec3 ph; for (int i = 0; i < 3; i++) { float mu = dot(LAMP(i).xyz, d); ph[i] = mix(hg(mu, 0.55), hg(mu, -0.20), 0.45); }
	vec3 up = sky_(vec3(0.0, 0.0, 1.0)); vec3 side = sky_(vec3(0.0, -1.0, 0.0)); vec3 amb = 0.5 * up + 0.5 * side;
	float T = 1.0; vec3 C = vec3(0.0); float zs = 0.0; vec3 vs = vec3(0.0); float ws = 0.0; float much = THICK * THIN * st * l;
	for (int i = 0; i < 220; i++) {
		if (t >= end || T < 0.008) { break; } vec3 x = CAM + r * t; vec3 q = (x - BOX) / whole; ivec3 b = clamp(ivec3(q * vec3(CELLS) * 0.125), ivec3(0), textureSize(most, 0) - 1);
		if (texelFetch(most, b, 0).r < 0.0015) { vec3 e = (BOX + (vec3(b) + step(vec3(0.0), r)) * (8.0 * CELL) - CAM) * id; t += st * max(ceil((min(e.x, min(e.y, e.z)) - t) / st), 1.0); continue; }                      // nothing here: on to the next
		vec4 m = textureLod(smoke, q, 0.0); if (m.r < 0.003) { t += st * 1.7; continue; }
		float a = torn(q, x, whole, m);
		if (a > 0.002) {
			float k = 1.0 - exp(-a * much); vec4 L = textureLod(lit, q, 0.0); vec3 alb = mix(vec3(0.20, 0.194, 0.21), vec3(0.030, 0.028, 0.034), ss(0.03, 0.50, a)); vec3 s = amb * (L.a * 0.55);
			for (int n = 0; n < 3; n++) { if (LAMP(n).w <= 0.0) { continue; } float g = ph[n]; float f = 1.0; if (n == 2 && BY.w > 0.0) { vec3 w = BY.xyz - x; float e = max(dot(w, w), 0.09); f = BY.w / e; float mu = dot(w, d) * inversesqrt(e); g = mix(hg(mu, 0.55), hg(mu, -0.20), 0.45); } s += SHINE(n).rgb * (g * f * L[n]); }
			s *= alb; if (EMBER > 0.01) { vec3 w = x - MASK; float e = dot(w, w) / (TALL * TALL); s += vec3(1.0, 0.27, 0.05) * (EMBER * 0.020 * exp(-e / 0.010) + EMBER * 0.0035 * exp(-e / 0.05)); }
			if (WOUND.w > 0.01) { vec3 w = x - WOUND.xyz; float h = clamp(dot(w, GASH.xyz) / max(dot(GASH.xyz, GASH.xyz), 1e-6), -1.0, 1.0); w -= GASH.xyz * h + INTO * (h * h); float e = dot(w, w) / (GASH.w * GASH.w); s += (vec3(1.0, 0.42, 0.11) * exp(-e) + vec3(1.0, 0.24, 0.04) * 0.030 * exp(-e * 0.10)) * (WOUND.w * 0.55); }      // (a line that goes round its front, so that it is one from every side)
			C += T * k * s; zs += T * k * t; vs += T * k * m.yzw; ws += T * k; T *= 1.0 - k;
		}
		t += st;
	}
	if (ws < 0.002) { return; }
	vec4 g = texelFetch(was, px, 0); imageStore(img, px, vec4(C + T * g.rgb, (1.0 - T) + T * g.a));
	if (ws > 0.45) {                                                     // what is thick has its own place and its own way through the picture
		float z = zs / ws; vec3 e = vs / ws; imageStore(deep, px, vec4(Z_B / z - Z_A)); vec3 x = r * z; vec3 k0 = onto(x); vec3 k1 = onto_was(CAM + x - e * DT); if (PER_STEP > 0.0) { imageStore(way, px, vec4((k1.xy - k0.xy + p.shift) / SIZE, 0.0, 0.0)); }
	}
}
