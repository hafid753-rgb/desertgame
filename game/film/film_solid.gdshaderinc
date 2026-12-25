// Houses, towers and rocks in the film's light: hand-laid plaster, dry stone, sandstone, wood. What they are made of is worked out from where a point lies,
// so any wall can wear it. The lamps, the haze and the way the light falls off around him are the sand's.
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/film_place.gdshaderinc"

// KIND (each file says its own, so that no graphics card has to carry them all): 0 plaster, 1 dry stone, 2 sandstone, 3 its own colour, 4 bark, 5 burnt clay
uniform vec3 hero = vec3(0.0);
uniform vec3 u_haze = vec3(0.0016, 0.0027, 0.0050);
uniform float u_fall_r[11];
uniform float u_fall_v[11];
uniform float u_sky = 1.0;
instance uniform vec4 u_tint = vec4(1.0);
varying vec3 wp; varying vec3 wn; varying vec3 tint_; varying float up_;       // up_: how high over the ground it stands on

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; tint_ = COLOR.rgb * u_tint.rgb; up_ = UV2.y * u_place.w + u_tint.a - 1.0; }

float fall(float r) {
	float x = log(r + 1.0);
	for (int i = 0; i < 10; i++) {
		float a = log(u_fall_r[i] + 1.0); float b = log(u_fall_r[i + 1] + 1.0);
		if (x <= b) { return mix(u_fall_v[i], u_fall_v[i + 1], ss(0.0, 1.0, (x - a) / (b - a)) * 0.35 + 0.65 * clamp((x - a) / (b - a), 0.0, 1.0)); }
	}
	return u_fall_v[10];
}

float cell2(vec2 q) { return rnd(vec3(q, 3.0)); }

#if KIND < 2
// earth put on by hand: broad patches, streaks where rain ran down, grit and straw. h: how far it stands out (metres)
vec3 plaster(vec3 p, vec3 n, float px, out float h) {
	float a = fbm(p * vec3(0.7, 0.7, 1.0), 4, 0.55, px); float s = fbm(vec3(p.xy * 4.2, p.z * 0.42), 4, 0.6, px * 4.2); float g = fbm(p * 38.0, 4, 0.62, px * 38.0); float m = fbm(p * vec3(2.6, 2.6, 3.4), 4, 0.5, px * 3.0);
	vec3 c = mix(vec3(0.285, 0.170, 0.100), vec3(0.430, 0.285, 0.178), ss(0.25, 0.75, a)); c *= mix(0.80, 1.14, s); c *= mix(0.88, 1.12, g); c *= tint_;
	float crack = 1.0 - ss(0.0, 0.010 + 0.6 * px, abs(fbm(p * vec3(1.3, 1.3, 0.8) + 11.0, 3, 0.5, px * 1.3) - 0.5)); crack *= ss(0.52, 0.66, fbm(p * 0.45 + 5.0, 2, 0.5, px * 0.45)) * (1.0 - ss(0.01, 0.05, px)); c *= 1.0 - 0.55 * crack;
	c = mix(c, c * vec3(0.80, 0.74, 0.70), (1.0 - ss(0.15, 0.75, up_ + 0.5 * (m - 0.5))) * 0.7);                        // damp, and sand thrown up at its foot
	h = 0.030 * m + 0.0075 * fbm(p * 11.0, 3, 0.55, px * 11.0) + 0.0016 * g - 0.006 * crack; return c;
}

#endif
#if KIND == 1
instance uniform vec4 u_round = vec4(0.0);          // the wall of a well: its middle (film x, y) and how far it is from there
// flat stones laid dry: courses of uneven height, every stone a little out of line, dark between them
vec3 stones(vec3 p, vec3 n, float px, out float h) {
	float u = u_round.z > 0.0 ? atan(p.y - u_round.y, p.x - u_round.x) * u_round.z : abs(n.x) > abs(n.y) ? p.y : p.x; if (abs(n.z) > 0.8) { return plaster(p, n, px, h); }
	float v = p.z / 0.15 + 0.35 * snoise(vec3(u * 0.7, p.z * 0.4, 2.0)); float r = floor(v); float fv = v - r; float l = mix(0.24, 0.55, cell2(vec2(r, 7.0))); float many = 1e6; if (u_round.z > 0.0) { many = max(round(6.2831853 * u_round.z / l), 1.0); l = 6.2831853 * u_round.z / many; } float x = u / l + 9.0 * cell2(vec2(r, 1.0)); float k = floor(x); float fx = x - k; if (u_round.z > 0.0) { k = mod(k, many); }          // (once round and it fits)
	float id = cell2(vec2(k, r)); float id2 = cell2(vec2(k + 31.0, r)); float e = min(min(fx, 1.0 - fx) * l, min(fv, 1.0 - fv) * 0.15) + 0.007 * snoise(p * 26.0) - 0.004 * id2;
	float gap = 1.0 - ss(0.002, 0.016, e); float g = fbm(p * 21.0, 4, 0.6, px * 21.0); float near = 1.0 - ss(0.025, 0.10, px);
	vec3 c = id < 0.45 ? mix(vec3(0.300, 0.165, 0.100), vec3(0.190, 0.108, 0.070), id / 0.45) : mix(vec3(0.300, 0.165, 0.100), vec3(0.400, 0.262, 0.165), (id - 0.45) / 0.55);
	c = mix(vec3(0.270, 0.155, 0.095), c * (1.0 - 0.72 * gap), 0.25 + 0.75 * near); c *= mix(0.78, 1.18, g) * mix(0.85, 1.1, fbm(p * 0.9, 3, 0.5, px)); c *= tint_;
	h = near * (0.022 * (1.0 - gap) + 0.018 * (id2 - 0.5) + 0.007 * g); return c;
}

#endif
#if KIND == 2
// how far the nearest of many scattered lumps' edges is, and which lump: rubble (size 1)
vec2 lumps(vec3 q) {
	vec3 c = floor(q); float a = 9.0; float b = 9.0; float id = 0.0;
	for (int i = -1; i <= 1; i++) { for (int j = -1; j <= 1; j++) { for (int k = -1; k <= 1; k++) { vec3 e = c + vec3(float(i), float(j), float(k)); vec3 o = vec3(rnd(e), rnd(e + 17.0), rnd(e + 41.0)) * 0.8 + 0.1; float d = length(e + o - q); if (d < a) { b = a; a = d; id = rnd(e + 73.0); } else if (d < b) { b = d; } } } }
	return vec2(b - a, id);
}

// sandstone: beds that stand out or lie back, broken into blocks along upright cracks; below, on the slopes, fallen pieces of all sizes. Nearly black where the
// varnish of thousands of years has not broken off
vec3 rock(vec3 p, vec3 n, float px, out float h) {
	float w = p.z + 1.1 * (fbm(vec3(p.xy * 0.09, 1.0), 3, 0.5, px * 0.09) - 0.5) + 0.3 * (fbm(p * vec3(0.5, 0.5, 0.2), 3, 0.5, px * 0.5) - 0.5); float bed = 1.25; float ww = w / bed + 0.62 * snoise(vec3(3.7, 1.3, w * 0.55)) + 0.10 * snoise(p * vec3(0.35, 0.35, 0.8)); float k = floor(ww); float f = ww - k; float a = cell2(vec2(k, 5.0));
	float u = abs(n.x) > abs(n.y) ? p.y : p.x; float l = mix(1.4, 4.2, cell2(vec2(k, 8.0))); float x = u / l + 7.0 * cell2(vec2(k, 2.0)) + 0.12 * snoise(vec3(u * 0.8, p.z * 1.4, 4.0)); float j = floor(x); float fx = x - j; float id = cell2(vec2(j, k)); float id2 = cell2(vec2(j + 19.0, k));
	float e = min(min(fx, 1.0 - fx) * l, min(f, 1.0 - f) * bed) + 0.05 * snoise(p * 3.1); float deep = ss(0.30, 0.70, fbm(p * vec3(0.33, 0.33, 0.6) + 3.0, 3, 0.55, px * 0.4)); float up_crack = min(fx, 1.0 - fx) * l + 0.10 * snoise(p * 2.3) + 0.9 * step(id2, 0.45); e = min(e + 0.9 * step(min(fx, 1.0 - fx) * l, min(f, 1.0 - f) * bed), up_crack); float gap = (1.0 - ss(0.0, 0.09 + 0.6 * px, e)) * deep * min(1.0, 0.16 / max(px, 0.02));
	float g = fbm(p * vec3(6.0, 6.0, 11.0), 5, 0.6, px * 8.0); float m = fbm(p * vec3(0.9, 0.9, 1.6), 5, 0.55, px * 1.2); float s = fbm(vec3(p.xy * 1.6, p.z * 0.16), 4, 0.55, px * 1.6);
	vec3 c = mix(vec3(0.175, 0.088, 0.052), vec3(0.330, 0.190, 0.112), 0.55 * a + 0.45 * id); c = mix(c, vec3(0.060, 0.038, 0.031), ss(0.40, 0.70, s) * (0.45 + 0.4 * id2)); c *= 1.0 - 0.75 * gap; float hc = 0.34 * (id2 - 0.5) + 0.20 * (a - 0.5) + 0.16 * m + 0.022 * g - 0.16 * gap;
	float t = ss(0.42, 0.62, n.z); if (t > 0.0) {
		vec2 r1 = lumps(p / 1.7); vec2 r2 = lumps(p / 0.62 + 9.0); vec2 r3 = lumps(p / 0.23 + 3.0); float big = ss(0.55, 0.75, r1.y); float mid = ss(0.35, 0.6, r2.y); float q1 = 1.0 - ss(0.5, 1.2, px / 1.7); float q2 = 1.0 - ss(0.35, 0.9, px / 0.62); float q3 = 1.0 - ss(0.3, 0.8, px / 0.23);
		float er = big > 0.5 ? r1.x * 1.7 : mid > 0.5 ? r2.x * 0.62 : r3.x * 0.23; float ir = big > 0.5 ? r1.y : mid > 0.5 ? r2.y : r3.y; float qr = big > 0.5 ? q1 : mid > 0.5 ? q2 : q3; float gr = (1.0 - ss(0.0, 0.06 + 0.4 * px, er)) * qr;
		vec3 cr = mix(vec3(0.135, 0.072, 0.046), vec3(0.300, 0.172, 0.104), mix(0.5, fract(ir * 5.3), qr)); cr *= mix(0.75, 1.15, m); cr = mix(cr, vec3(0.062, 0.040, 0.032), 0.45 * step(0.5, fract(ir * 11.7)) * qr); cr *= 1.0 - 0.8 * gr;
		float hr = 0.5 * big * q1 * ss(0.0, 0.5, r1.x) + 0.2 * mid * q2 * ss(0.0, 0.45, r2.x) + 0.07 * q3 * ss(0.0, 0.4, r3.x) + 0.02 * g; c = mix(c, cr, t); hc = mix(hc, hr, t); }
	c *= mix(0.72, 1.25, m) * mix(0.80, 1.18, g) * tint_; h = hc; return c;
}

#endif
void fragment() {
	// (some of the game's rocks carry their directions inside out: turned)
	vec3 p = to_film(wp); float d = length(VERTEX); float px = max(length(dFdx(wp)), length(dFdy(wp))); vec3 flat_ = normalize(cross(dFdx(VERTEX), dFdy(VERTEX))); flat_ *= sign(dot(flat_, VIEW)); float turned = dot(NORMAL, flat_) < 0.0 ? -1.0 : 1.0; vec3 nw = to_film(normalize(wn)) * turned; float h = 0.0; vec3 c = tint_;
#if KIND == 0
	c = plaster(p, nw, px, h);
#elif KIND == 1
	c = stones(p, nw, px, h);
#elif KIND == 2
	c = rock(p, nw, px, h);
#elif KIND == 4
	{ float f = fbm(vec3(p.xy * 17.0, p.z * 2.6), 4, 0.6, px * 17.0); float g = fbm(p * 60.0, 3, 0.6, px * 60.0); c = mix(vec3(0.052, 0.040, 0.033), vec3(0.200, 0.150, 0.115), ss(0.30, 0.70, f)) * mix(0.8, 1.2, g); h = 0.016 * f + 0.002 * g; }
#elif KIND == 5
	{ float f = fbm(p * 9.0, 4, 0.6, px * 9.0); float g = fbm(p * 70.0, 3, 0.6, px * 70.0); float turned = sin(p.z * 210.0 + 3.0 * f); c = mix(vec3(0.215, 0.098, 0.055), vec3(0.360, 0.185, 0.108), ss(0.25, 0.75, f)) * mix(0.82, 1.12, g); c = mix(c, vec3(0.060, 0.042, 0.036), ss(0.56, 0.78, fbm(p * 4.0 + 7.0, 3, 0.5, px * 4.0)) * 0.7); h = 0.0012 * turned * (1.0 - ss(0.004, 0.012, px)) + 0.0010 * g; }
#else
	c *= mix(0.75, 1.15, fbm(p * 24.0, 4, 0.6, px * 24.0));
#endif
	float lies = 0.0;          // sand lies on what is flat, and against its foot
#if KIND == 2
	lies = max(ss(0.86, 0.985, nw.z + 0.10 * snoise(p * 0.8)) * 0.8, 1.0 - ss(0.02, 0.9, up_ + 0.55 * snoise(p * 0.7)));
#elif KIND < 2
	lies = max(ss(0.55, 0.95, nw.z) * 0.75, 1.0 - ss(0.02, 0.22, up_ + 0.12 * snoise(p * 3.0)));
#endif
	c = mix(c, vec3(0.425, 0.262, 0.145), lies); h *= 1.0 - 0.8 * lies; float k = fall(length(p - hero)); c *= k;
	vec3 n = normalize(NORMAL) * turned; vec3 a = dFdx(VERTEX); vec3 b = dFdy(VERTEX); vec3 r1 = cross(b, n); vec3 r2 = cross(n, a); float det = dot(a, r1);
	if (abs(det) > 1e-14) { vec3 g = (dFdx(h) * r1 + dFdy(h) * r2) / det; g *= min(1.0, 1.4 / max(length(g), 1e-6)); n = normalize(n - g); }
	vec3 nf = to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz); vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float fr = exp(-max(d - 25.0, 0.0) / 720.0); vec3 open_ = reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)));
	vec3 dif = place_light(p + nw * 0.02, nf, FRAGCOORD.xy) * u_sky * c; float f0 = 0.02 * k;
	for (int i = 0; i < 3; i++) { if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; } vec3 l; vec3 e = lamp_to(i, p, l) * open_[i]; if (dot(nw, l) < -0.05) { continue; } dif += e * (rough_diffuse(nf, vf, l, 0.7, c) * c + vec3(ggx(nf, vf, l, 0.62, f0))); }
	if (u_fires > 0) { dif += fires(p, nf) * c; }
	ALBEDO = film_dbg == 0 ? dif * fr + u_haze * (1.0 - fr) : film_dbg == 1 ? c : film_dbg == 5 ? nf * 0.5 + 0.5 : film_dbg == 6 ? open_ : dif;
}
