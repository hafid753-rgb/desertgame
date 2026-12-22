shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;
#include "res://game/film/film_common.gdshaderinc"

uniform vec3 hero = vec3(0.0);                       // the light is his: the sand gives less of it back the farther it lies from him
uniform vec3 u_haze = vec3(0.0016, 0.0027, 0.0050);    // the horizon's own colour, so far dunes melt into it
uniform float u_fall_r[11];
uniform float u_fall_v[11];
uniform sampler2D u_near[4] : filter_linear, repeat_disable;      // light on the sand round him: sky (3), moon thrown back (1), any other far light thrown back (9)
uniform sampler2D u_far[4] : filter_linear, repeat_enable;        // the same out to the horizon, in rings
uniform vec3 u_moon = vec3(0.3, 0.46, 0.72);
uniform vec3 u_wide = vec3(0.015, 0.027, 0.027);      // half the width of each lamp
uniform sampler2D u_his_shade : filter_linear, repeat_disable;     // what he leaves of the sky to the sand round his feet
uniform vec3 u_patch = vec3(0.0, 0.0, 2.4);
uniform vec3 u_fire[9];                              // the meteors, as nine numbers
uniform float u_sky = 1.0;
uniform float u_air = 1.0;                            // 0: no haze in between (mirrors see none)
varying vec3 wp; varying vec4 h0; varying vec4 h1; varying vec4 h2; varying vec4 h3;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; h0 = CUSTOM0; h1 = CUSTOM1; h2 = CUSTOM2; h3 = CUSTOM3; }

// how much of a far lamp stands clear of the dunes round this point
float clear_of(vec3 d, float half_angle) {
	float k = mod((degrees(atan(-d.x, -d.y)) - 60.0) / 22.5 + 32.0, 16.0); int i = int(k); float f = k - float(i); float a = 0.0; float b = 0.0; int j = (i + 1) % 16;
	a = i < 4 ? h0[i] : i < 8 ? h1[i - 4] : i < 12 ? h2[i - 8] : h3[i - 12]; b = j < 4 ? h0[j] : j < 8 ? h1[j - 4] : j < 12 ? h2[j - 8] : h3[j - 12];
	float hz = radians(62.0 * pow(clamp(mix(a, b, f), 0.0, 1.0), 1.6) - 2.0); float x = clamp((asin(clamp(d.z, -1.0, 1.0)) - hz) / half_angle, -1.0, 1.0);
	return 0.5 + (x * sqrt(1.0 - x * x) + asin(x)) / PI;
}

vec3 around(vec3 p) {
	vec2 q = vec2((p.x + 9.8) / 19.6, (p.y + 4.9) / 14.7); float r = length(p.xy); vec2 f = vec2(atan(p.y, p.x) / (2.0 * PI) + 0.5 / 640.0, clamp(log(max(r, 4.0) / 4.0) / log(1300.0), 0.5 / 288.0, 1.0 - 0.5 / 288.0));
	float e = ss(0.0, 0.06, min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y)));
	vec4 a = mix(textureLod(u_far[0], f, 0.0), textureLod(u_near[0], q, 0.0), e); vec4 b = mix(textureLod(u_far[1], f, 0.0), textureLod(u_near[1], q, 0.0), e);
	vec4 c = mix(textureLod(u_far[2], f, 0.0), textureLod(u_near[2], q, 0.0), e); vec4 d = mix(textureLod(u_far[3], f, 0.0), textureLod(u_near[3], q, 0.0), e);
	vec3 g = u_fire[0] * b.x + u_fire[1] * b.y + u_fire[2] * b.z + u_fire[3] * b.w + u_fire[4] * c.x + u_fire[5] * c.y + u_fire[6] * c.z + u_fire[7] * c.w + u_fire[8] * d.x;
	return a.rgb * u_sky + film_ground * (u_moon * a.a + max(g, vec3(0.0)));
}

float fall(float r) {
	float x = log(r + 1.0);
	for (int i = 0; i < 10; i++) {
		float a = log(u_fall_r[i] + 1.0); float b = log(u_fall_r[i + 1] + 1.0);
		if (x <= b) { return mix(u_fall_v[i], u_fall_v[i + 1], ss(0.0, 1.0, (x - a) / (b - a)) * 0.35 + 0.65 * clamp((x - a) / (b - a), 0.0, 1.0)); }
	}
	return u_fall_v[10];
}

uniform vec4 u_tab_s[28];                              // four distances (how rough the grains look), seven angles of view
uniform float u_near_s[4];
uniform vec2 u_soft_s[28];                             // what comes back of even light: plain part, velvet part

vec4 table(float nv, float near, out vec2 so) {
	int k = near > u_near_s[1] ? 0 : near > u_near_s[2] ? 1 : 2; float f = clamp((near - u_near_s[k + 1]) / (u_near_s[k] - u_near_s[k + 1]), 0.0, 1.0);
	int i = 0; for (int j = 0; j < 6; j++) { if (nv > COS7[j]) { i = j; } }
	float u = clamp((nv - COS7[i]) / (COS7[i + 1] - COS7[i]), 0.0, 1.0);
	so = mix(mix(u_soft_s[(k + 1) * 7 + i], u_soft_s[(k + 1) * 7 + i + 1], u), mix(u_soft_s[k * 7 + i], u_soft_s[k * 7 + i + 1], u), f);
	return mix(mix(u_tab_s[(k + 1) * 7 + i], u_tab_s[(k + 1) * 7 + i + 1], u), mix(u_tab_s[k * 7 + i], u_tab_s[k * 7 + i + 1], u), f);
}

void fragment() {
	vec3 p = to_film(wp); float d = length(VERTEX); float px = max(length(dFdx(wp)), length(dFdy(wp)));
	float n1 = fbm(p * 0.9, 6, 0.55, px * 0.9); float n2 = fbm(p * 17.0, 5, 0.62, px * 17.0); float fa = fbm(p * 0.011, 5, 0.5, px * 0.011);
	vec3 c = mix(vec3(0.36, 0.200, 0.096), vec3(0.48, 0.300, 0.165), n1);
	c = mix(c, vec3(0.42, 0.245, 0.130), n2 * 0.5); c = mix(c, vec3(0.40, 0.21, 0.10), fa * 0.5);
	float g = px * 1150.0; float gr = mix(rnd(p * 1150.0), 0.5, clamp(1.0 - 1.0 / max(g, 1.0), 0.0, 1.0));
	c = mix(c, mix(vec3(0.17, 0.088, 0.042), vec3(0.66, 0.48, 0.31), gr), 0.30);
	float k = fall(length(p - hero)); c *= k;
	vec3 n = normalize(NORMAL); vec3 nf = to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); float nv = max(dot(n, VIEW), 0.0); vec3 amb = around(p); vec2 hq = (p.xy - u_patch.xy) / u_patch.z; float he = max(abs(hq.x), abs(hq.y));
	if (he < 1.0) { amb *= mix(clamp(textureLod(u_his_shade, hq * 0.5 + 0.5, 0.0).rgb, vec3(0.0), vec3(1.2)), vec3(1.0), ss(0.75, 1.0, he)); }
	float far_ = (1.0 - exp(-max(-VERTEX.z * length(VIEW / VIEW.z) - 25.0, 0.0) / 720.0)) * u_air;
	float near = 1.0 / (1.0 + (d / 2.4) * (d / 2.4)); vec2 so_; vec4 T = table(nv, near, so_); float fr = 1.0 - far_; float fk = k * fr; float f0 = 0.0176 * k;
	vec3 glo = amb * mirrored(nv, 0.67, f0) * 1.4 * fr; vec3 dif = amb * (so_.x + 0.10 * so_.y / max(c / k, vec3(0.05))) * c * fr; vec3 open_ = d < 60.0 ? reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z))) : vec3(1.0);
	for (int i = 0; i < 3; i++) {
		if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; }
		vec3 l = u_lamp_d[i]; vec3 irr = u_lamp_c[i] * open_[i] * clear_of(l, u_wide[i]);
		dif += irr * (T.x * rough_diffuse(nf, vf, l, 0.85, c) * c * fr + fk * 0.10 * T.y * velvet(nf, vf, l, T.z, T.w)); glo += irr * fr * ggx(nf, vf, l, 0.67, f0);
		if (i > 0) {                                                                       // the train hangs 420 m away, as in the film, and its film kept a fifth of such rare glints in the sand
			l = to_film(CAMERA_POSITION_WORLD) + 420.0 * u_tail_d[i - 1] - p; float q = dot(l, l); l /= sqrt(q); glo += u_tail_c[i - 1] * (0.2 * 176400.0 / q * abs(dot(l, u_tail_d[i - 1]))) * open_[i] * clear_of(l, 0.10) * fr * ggx(nf, vf, l, 0.67, f0);
		}
	}
	ALBEDO = film_dbg == 0 ? dif + glo + u_haze * far_ : film_dbg == 1 ? c * fr : film_dbg == 2 ? dif : film_dbg == 3 ? glo : film_dbg == 5 ? nf * 0.5 + 0.5 : film_dbg == 6 ? open_ : film_dbg == 4 ? vec3(k) : vec3(0.0);
}
