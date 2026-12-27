shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://game/film/film_common.gdshaderinc"

uniform int u_kind = 0;                            // 0 steel, 1 brass, 2 leather
uniform sampler2D u_marks : filter_linear_mipmap, repeat_disable;
uniform sampler2D u_blade : filter_linear_mipmap, repeat_disable;      // which way the blade faces, across and along
uniform sampler2D u_sword_sees : filter_linear, repeat_disable;       // what it mirrors at four places along it: steady light, first meteor, second meteor
uniform bool u_close = false;                      // before the cut: nothing stands between it and its lamps, and it mirrors the wide ones (boy/trace.glsl)
uniform vec3 u_seen_c[3];                          // the lamps on the sand it mirrors
uniform vec3 u_wide_c[3];                          // what the leather gets of them
uniform vec3 u_wide_d[3];
uniform vec4 u_caps_d[6];                          // the wide lamps it mirrors: where, and half of how wide
uniform vec3 u_caps_c[6];                          // how bright each is
uniform vec4 u_run = vec4(0.0, 0.0, 0.05, 1.0);    // a light runs down the blade: where it is, how far on, sheen left alone, share of the rest kept
varying vec3 own;
varying vec2 thin_;                                // how many times wider than it is the blade is drawn; how many pixels wide it is

void vertex() {
	own = to_film(VERTEX); thin_ = vec2(1.0, 99.0);
	if (u_kind == 0) {                             // seen from its edge the blade is thinner than a pixel: it is kept nearly one wide, or it would break into dots
		vec3 v = to_film(transpose(mat3(MODEL_MATRIX)) * ((INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz)); vec2 s = normalize(vec2(-v.y, v.x) + vec2(1e-6, 0.0));
		float one = length(v) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); float half_ = max(0.022 * abs(s.x), 0.0022 * abs(s.y)); float k = max(0.45 * one / half_, 1.0); thin_ = vec2(k, 2.0 * half_ / one);
		if (k > 1.0) { VERTEX = from_film(own + vec3(s * (dot(own.xy, s) * (k - 1.0)), 0.0)); }
	}
}

// what comes back from direction d at z along the sword, already spread the way brushed steel spreads it
vec3 mirror(vec3 d, float z) {
	vec3 w = d; d /= abs(d.x) + abs(d.y) + abs(d.z); vec2 e = d.z >= 0.0 ? d.xy : (1.0 - abs(d.yx)) * vec2(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0); e = clamp(e * 0.5 + 0.5, vec2(0.5 / 32.0), vec2(31.5 / 32.0));
	float h = z < 0.45 ? clamp((z - 0.10) / 0.35, 0.0, 1.0) : z < 0.70 ? 1.0 + (z - 0.45) / 0.25 : 2.0 + min((z - 0.70) / 0.16, 1.0); float i = min(floor(h), 2.0); vec3 s = vec3(0.0);
	if (u_close) {
		vec3 c = vec3(0.0); for (int k = 0; k < 6; k++) { if (u_caps_d[k].w > 0.0) { float a = acos(clamp(dot(w, u_caps_d[k].xyz), -1.0, 1.0)); c += u_caps_c[k] * smoothstep(u_caps_d[k].w + 0.13, u_caps_d[k].w - 0.13, a); } }
		s += c * mix(textureLod(u_sword_sees, vec2((e.x + i) * 0.25, e.y / 3.0), 0.0).a, textureLod(u_sword_sees, vec2((e.x + i + 1.0) * 0.25, e.y / 3.0), 0.0).a, h - i);
	}
	for (int k = 0; k < 3; k++) { vec3 a = textureLod(u_sword_sees, vec2((e.x + i) * 0.25, (e.y + float(k)) / 3.0), 0.0).rgb; vec3 b = textureLod(u_sword_sees, vec2((e.x + i + 1.0) * 0.25, (e.y + float(k)) / 3.0), 0.0).rgb; s += mix(a, b, h - i) * (k == 0 ? vec3(1.0) : u_close ? u_seen_c[k] : u_lamp_c[k]); }
	return s;
}

const vec2 SPOT[8] = vec2[8](vec2(0.0375, -0.1125), vec2(-0.0375, 0.1125), vec2(0.1875, 0.0375), vec2(-0.1125, -0.1875), vec2(-0.1875, 0.1875), vec2(-0.2625, -0.0375), vec2(0.1125, 0.2625), vec2(0.2625, -0.2625));

void run_light(inout vec3 e, float x) {                             // what shines stays quiet until the light has passed
	float w = x > 0.0 ? x / 0.10 : x / 0.24; float k = 1.0 - u_run.y * (1.0 - (u_run.w + (1.0 - u_run.w) * exp(-w * w))); float a = max(e.r, max(e.g, e.b)); if (a > u_run.z) { e *= (u_run.z + (a - u_run.z) * k) / a; }
}

// grooves, ground lines and hammer marks are finer than a pixel: look eight times inside each
void fragment() {
	vec3 o = own; vec3 n = normalize(NORMAL); vec3 ox = dFdx(o); vec3 oy = dFdy(o); float px = max(length(ox), length(oy)); vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); mat3 R = mat3(MODEL_MATRIX); vec3 no = from_film(to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz)); no = to_film(transpose(R) * no);
	vec3 lit = u_close ? vec3(1.0) : reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z))); vec3 sum = vec3(0.0); vec3 d = vec3(0.0); vec3 c; float r; vec3 e = vec3(0.0); vec3 g = vec3(0.0);
	if (u_kind == 0) {
		float n1 = fbm(o * vec3(900.0, 900.0, 16.0), 3, 0.5, px * 900.0); float n2 = fbm(o * 38.0, 6, 0.62, px * 38.0); vec4 m = texture(u_marks, vec2(UV.x, 1.0 - UV.y));
		c = mix(vec3(0.56, 0.57, 0.58), vec3(0.45, 0.445, 0.44), clamp((n2 - 0.40) / 0.32, 0.0, 1.0)); c = mix(c, vec3(0.16, 0.15, 0.14), m.r); c = mix(c, vec3(0.80, 0.55, 0.22), m.g); r = 0.10 + 0.16 * n1 + 0.16 * n2;
	} else if (u_kind == 1) { float n1 = fbm(o * 160.0, 5, 0.5, px * 160.0); c = mix(vec3(0.62, 0.40, 0.15), vec3(0.36, 0.21, 0.075), n1); r = 0.13 + 0.3 * n1; }
	else { float n1 = fbm(o * 420.0, 4, 0.5, px * 420.0); c = mix(vec3(0.050, 0.020, 0.012), vec3(0.020, 0.009, 0.007), n1); r = 0.52; }
	// what turns inside the pixel is looked at eight times below; only the rest widens the shine
	vec3 dx = dFdx(no); vec3 dy = dFdy(no); float turn = u_kind == 0 ? 0.0 : min(0.30 * (dot(dx, dx) + dot(dy, dy)), 0.10); float al = sqrt(min(r * r * r * r + turn, 1.0)); vec3 F = u_kind == 2 ? vec3(0.032) : c; vec2 ux = dFdx(UV); vec2 uy = dFdy(UV); bool edge = u_kind == 0 && thin_.y < 1.6; int k = u_kind == 2 ? 1 : edge ? 20 : 8; float all_ = 0.0;      // (edge: a pixel sees all of its width, both sides)
	for (int j = 0; j < k; j++) {
		vec3 q = no; vec2 s = SPOT[j & 7];
		if (edge) { vec2 b = textureLod(u_blade, vec2((float(j >> 1) + 0.5) * 0.1, UV.y), 4.0).rg; q = vec3(b.x, ((j & 1) == 0 ? 1.0 : -1.0) * sqrt(max(1.0 - dot(b, b), 0.0)), b.y); }
		else if (u_kind == 0) { vec2 b = textureLod(u_blade, UV + ux * s.x + uy * s.y, clamp(log2(max(length(ux), length(uy)) * 256.0) - 1.5, 0.0, 5.0)).rg; q = vec3(b.x, (o.y >= 0.0 ? 1.0 : -1.0) * sqrt(max(1.0 - dot(b, b), 0.0)), b.y); }
		else if (u_kind == 1) { float a = mix(3400.0 * (o.x + ox.x * s.x + oy.x * s.y), float(j) * 0.785398 + o.z * 900.0, smoothstep(0.0003, 0.0009, px)); q = normalize(no + clamp(dx * s.x + dy * s.y, vec3(-0.5), vec3(0.5)) + vec3(0.163 * cos(a), 0.0, 0.0)); }
		vec3 nf = to_film(R * from_film(normalize(q))); float nv = max(dot(nf, vf), 0.02); float w = u_kind == 0 ? max(dot(nf, vf), edge ? 0.0 : 0.002) / max(abs(normalize(q).y), 0.15) : 1.0; all_ += w; if (w <= 0.0) { continue; }      // (a slope of the blade that turns away shows less of itself)
		vec3 ej = mirror(reflect(-vf, nf), o.z) * (u_kind == 2 ? vec3(0.032) : c + (1.0 - c) * pow(1.0 - nv, 5.0) * 0.6); vec3 gj = vec3(0.0);
		for (int i = 0; i < 3; i++) { gj += u_lamp_c[i] * lit[i] * F * ggx(nf, vf, u_lamp_d[i], al, 1.0); if (u_kind == 2) { d += u_lamp_c[i] * lit[i] * c * max(dot(nf, u_lamp_d[i]), 0.0) / PI; } }
		for (int i = 0; i < 6; i++) { if (u_train_c[i].x > 1e-6) { gj += u_train_c[i] * lit[1 + i / 3] * F * ggx(nf, vf, u_train_d[i].xyz, sqrt(al * al + 0.11 * u_train_d[i].w * u_train_d[i].w), 1.0); } }
		if (edge && u_run.y > 0.0) { run_light(ej, o.z / 0.90 - u_run.x); run_light(gj, o.z / 0.90 - u_run.x); }              // (on so thin a line every glint is held back by itself, or a few of them would colour all of it)
		e += ej * w; g += gj * w;
		if (u_kind == 2) { d += sky_light(nf) * c * 0.7; if (u_close) { for (int i = 0; i < 3; i++) { d += u_wide_c[i] * c * max(dot(nf, u_wide_d[i]), 0.0) / PI; } } }
	}
	all_ = max(all_, 1e-4); e /= all_; g /= all_; if (u_run.y > 0.0 && !edge) { run_light(e, o.z / 0.90 - u_run.x); run_light(g, o.z / 0.90 - u_run.x); }
	if (thin_.x > 1.001) { e = e / thin_.x + (1.0 - 1.0 / thin_.x) * vec3(0.0030, 0.0040, 0.0058); g /= thin_.x; }              // no brighter for being drawn wider; for what it hides, a dune by night
	ALBEDO = film_dbg == 0 ? d + e + g : film_dbg == 3 ? e + g : film_dbg == 2 ? d : film_dbg == 5 ? to_film(R * from_film(no)) * 0.5 + 0.5 : film_dbg == 1 ? c : film_dbg == 7 ? g : film_dbg == 8 ? e : film_dbg == 9 ? lit : vec3(0.0);
}
