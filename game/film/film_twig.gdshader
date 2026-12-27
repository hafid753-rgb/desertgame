shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
// Thorn trees and dry scrub in the film's light. The journey builds them from crossed cards; here every card is a handful of thin twigs with tiny leaves.
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/film_place.gdshaderinc"

uniform vec3 hero = vec3(0.0);
uniform vec3 u_haze = vec3(0.0016, 0.0027, 0.0050);
uniform float u_fall_r[11];
uniform float u_fall_v[11];
uniform float u_sky = 1.0;
varying vec3 wp; varying vec3 crown; varying float open_in; varying vec2 seed; varying float size_;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; vec3 c = normalize(COLOR.rgb * 2.0 - 1.0); crown = vec3(-c.x, c.y, -c.z);          // (the journey stands turned half round in the film)
	open_in = COLOR.a; seed = INSTANCE_CUSTOM.xy; size_ = length(MODEL_MATRIX[1].xyz);
}

float fall(float r) {
	float x = log(r + 1.0);
	for (int i = 0; i < 10; i++) {
		float a = log(u_fall_r[i] + 1.0); float b = log(u_fall_r[i + 1] + 1.0);
		if (x <= b) { return mix(u_fall_v[i], u_fall_v[i + 1], clamp((x - a) / (b - a), 0.0, 1.0)); }
	}
	return u_fall_v[10];
}

float h1(float a, float b) { return rnd(vec3(a + 0.5, floor(seed.x * 4096.0) + 0.5, b + 0.5)); }

void fragment() {
	vec2 q = vec2(UV.x - 0.5, 1.0 - UV.y); float px = 0.7 * length(fwidth(q)); float r = length(q); float th = atan(q.x, max(q.y, 1e-4)); float dry = seed.y; float cover = 0.0; float wood = 0.0; float tone = 0.5;
	float fine = 1.0 - ss(0.030, 0.085, px);
	for (int k = 0; k < 7; k++) {
		float fk = float(k); float a = mix(-0.78, 0.78, (fk + 0.5) / 7.0) + (h1(fk, 1.0) - 0.5) * 0.34; float len = mix(0.55, 0.98, h1(fk, 2.0)); float bend = (h1(fk, 3.0) - 0.5) * 0.9; float off = (th - a - bend * r * r) * r; float d = abs(off); if (r > len || d > 0.075) { continue; }
		float w = mix(0.0085, 0.0018, r / len); float c = clamp((w - d) / max(px, 1e-4) + 0.5, 0.0, 1.0) * min(1.0, 2.0 * w / max(px, 1e-4)); if (c > cover) { cover = c; wood = 1.0; tone = h1(fk, 4.0); }
		float s = off < 0.0 ? -1.0 : 1.0; float x = r / 0.034 + 0.25 * s + 3.0 * h1(fk, 5.0); float j = floor(x); float e1 = h1(fk + 11.0 * s, j + 7.0); float e2 = h1(fk + 23.0 * s, j + 9.0);
		vec2 o = vec2((x - j - 0.5) * 0.034 - 0.010 * (e1 - 0.5), d - 0.012 - 0.022 * e2); float ang = 0.5 + 0.9 * e1; o = vec2(o.x * cos(ang) + o.y * sin(ang), o.y * cos(ang) - o.x * sin(ang)); float leaf = length(o / vec2(0.017, 0.0085)); float has = step(0.18 + 0.62 * dry, e1) * step(0.10, r / len);
		float cl = clamp((1.0 - leaf) * 0.0085 / max(px, 1e-4) + 0.5, 0.0, 1.0) * has; if (cl > cover) { cover = cl; wood = 0.0; tone = e2; }
	}
	float mean = (1.0 - ss(0.62, 0.98, r)) * ss(0.0, 0.16, r) * (1.0 - ss(0.62, 0.95, abs(th))) * mix(0.62, 0.34, dry); mean *= mix(1.0, 0.35 + 1.1 * fbm(vec3(q * 9.0, seed.x * 91.0), 2, 0.5, px * 9.0), 1.0 - ss(0.08, 0.2, px)); cover = mix(mean, min(cover * 1.25, 1.0), fine);
	float g = fract(52.9829189 * fract(dot(FRAGCOORD.xy + 5.588238 * mod(u_turn, 64.0), vec2(0.06711056, 0.00583715)))); if (cover < max(g, 0.03)) { discard; }
	vec3 p = to_film(wp); float d = length(VERTEX); float k = fall(length(p - hero));
	vec3 leafy = mix(vec3(0.020, 0.023, 0.014), vec3(0.052, 0.054, 0.030), tone); vec3 straw = mix(vec3(0.075, 0.052, 0.032), vec3(0.150, 0.108, 0.064), tone); vec3 c = mix(mix(leafy, straw, ss(0.25, 0.75, dry)), vec3(0.062, 0.046, 0.036), wood * fine); c *= mix(0.55, 1.0, open_in) * k;
	vec3 n = normalize(to_film(normalize(crown)) + 0.35 * to_film((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0)); vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 open_ = reached(FRAGCOORD.xy, -VERTEX.z, 0.35 * size_); vec3 dif = (sky_light(n) * u_sky * 0.75 + sky_light(vec3(0.0, 0.0, 1.0)) * u_sky * 0.10) * mix(0.45, 1.0, open_in) * c;
	for (int i = 0; i < 3; i++) { if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; } vec3 l; vec3 e = lamp_to(i, p, l); float nl = dot(n, l); float lit = max(nl * 0.7 + 0.3, 0.0) + 0.45 * max(-dot(vf, l), 0.0) * max(0.4 - nl, 0.0); dif += e * open_[i] * lit * mix(0.35, 1.0, open_in) * c / PI; }
	float fr = exp(-max(d - 25.0, 0.0) / 720.0); ALBEDO = film_dbg == 0 ? dif * fr + u_haze * (1.0 - fr) : film_dbg == 1 ? c : film_dbg == 5 ? n * 0.5 + 0.5 : film_dbg == 6 ? open_ : dif;
}
