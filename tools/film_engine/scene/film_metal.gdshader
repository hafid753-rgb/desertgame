shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://game/film/film_common.gdshaderinc"

uniform int u_kind = 0;                            // 0 steel, 1 brass, 2 leather
uniform sampler2D u_marks : filter_linear_mipmap, repeat_disable;
uniform sampler2D u_blade : filter_linear_mipmap, repeat_disable;      // which way the blade faces, across and along
uniform sampler2D u_sword_sees : filter_linear, repeat_disable;       // what it mirrors at four places along it: steady light, first meteor, second meteor
uniform vec4 u_run = vec4(0.0, 0.0, 0.05, 1.0);    // a light runs down the blade: where it is, how far on, sheen left alone, share of the rest kept
varying vec3 own;

void vertex() { own = to_film(VERTEX); }

// what comes back from direction d at z along the sword, already spread the way brushed steel spreads it
vec3 mirror(vec3 d, float z) {
	d /= abs(d.x) + abs(d.y) + abs(d.z); vec2 e = d.z >= 0.0 ? d.xy : (1.0 - abs(d.yx)) * vec2(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0); e = clamp(e * 0.5 + 0.5, vec2(0.5 / 32.0), vec2(31.5 / 32.0));
	float h = z < 0.45 ? clamp((z - 0.10) / 0.35, 0.0, 1.0) : z < 0.70 ? 1.0 + (z - 0.45) / 0.25 : 2.0 + min((z - 0.70) / 0.16, 1.0); float i = min(floor(h), 2.0); vec3 s = vec3(0.0);
	for (int k = 0; k < 3; k++) { vec3 a = textureLod(u_sword_sees, vec2((e.x + i) * 0.25, (e.y + float(k)) / 3.0), 0.0).rgb; vec3 b = textureLod(u_sword_sees, vec2((e.x + i + 1.0) * 0.25, (e.y + float(k)) / 3.0), 0.0).rgb; s += mix(a, b, h - i) * (k == 0 ? vec3(1.0) : u_lamp_c[k]); }
	return s;
}

const vec2 SPOT[8] = vec2[8](vec2(0.0375, -0.1125), vec2(-0.0375, 0.1125), vec2(0.1875, 0.0375), vec2(-0.1125, -0.1875), vec2(-0.1875, 0.1875), vec2(-0.2625, -0.0375), vec2(0.1125, 0.2625), vec2(0.2625, -0.2625));

void run_light(inout vec3 e, float x) {                             // what shines stays quiet until the light has passed
	float w = x > 0.0 ? x / 0.10 : x / 0.24; float k = 1.0 - u_run.y * (1.0 - (u_run.w + (1.0 - u_run.w) * exp(-w * w))); float a = max(e.r, max(e.g, e.b)); if (a > u_run.z) { e *= (u_run.z + (a - u_run.z) * k) / a; }
}

// grooves, ground lines and hammer marks are finer than a pixel: look eight times inside each
void fragment() {
	vec3 o = own; vec3 n = normalize(NORMAL); vec3 ox = dFdx(o); vec3 oy = dFdy(o); float px = max(length(ox), length(oy)); vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); mat3 R = mat3(MODEL_MATRIX); vec3 no = from_film(to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz)); no = to_film(transpose(R) * no);
	vec3 lit = reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z))); vec3 sum = vec3(0.0); vec3 d = vec3(0.0); vec3 c; float r; vec3 e = vec3(0.0); vec3 g = vec3(0.0);
	if (u_kind == 0) {
		float n1 = fbm(o * vec3(900.0, 900.0, 16.0), 3, 0.5, px * 900.0); float n2 = fbm(o * 38.0, 6, 0.62, px * 38.0); vec4 m = texture(u_marks, vec2(UV.x, 1.0 - UV.y));
		c = mix(vec3(0.56, 0.57, 0.58), vec3(0.45, 0.445, 0.44), clamp((n2 - 0.40) / 0.32, 0.0, 1.0)); c = mix(c, vec3(0.16, 0.15, 0.14), m.r); c = mix(c, vec3(0.80, 0.55, 0.22), m.g); r = 0.10 + 0.16 * n1 + 0.16 * n2;
	} else if (u_kind == 1) { float n1 = fbm(o * 160.0, 5, 0.5, px * 160.0); c = mix(vec3(0.62, 0.40, 0.15), vec3(0.36, 0.21, 0.075), n1); r = 0.13 + 0.3 * n1; }
	else { float n1 = fbm(o * 420.0, 4, 0.5, px * 420.0); c = mix(vec3(0.050, 0.020, 0.012), vec3(0.020, 0.009, 0.007), n1); r = 0.52; }
	// what turns inside the pixel is looked at eight times below; only the rest widens the shine
	vec3 dx = dFdx(no); vec3 dy = dFdy(no); float turn = u_kind == 0 ? 0.0 : min(0.04 * (dot(dx, dx) + dot(dy, dy)), 0.02); float al = sqrt(min(r * r * r * r + turn, 1.0)); vec3 F = u_kind == 2 ? vec3(0.032) : c; vec2 ux = dFdx(UV); vec2 uy = dFdy(UV); int k = u_kind == 2 ? 1 : 8;
	for (int j = 0; j < k; j++) {
		vec3 q = no; vec2 s = SPOT[j];
		if (u_kind == 0) { vec2 b = textureLod(u_blade, UV + ux * s.x + uy * s.y, clamp(log2(max(length(ux), length(uy)) * 256.0) - 1.5, 0.0, 5.0)).rg; q = vec3(b.x, (o.y >= 0.0 ? 1.0 : -1.0) * sqrt(max(1.0 - dot(b, b), 0.0)), b.y); }
		else if (u_kind == 1) { float a = mix(3400.0 * (o.x + ox.x * s.x + oy.x * s.y), float(j) * 0.785398 + o.z * 900.0, smoothstep(0.0003, 0.0009, px)); q = normalize(no + clamp(dx * s.x + dy * s.y, vec3(-0.5), vec3(0.5)) + vec3(0.163 * cos(a), 0.0, 0.0)); }
		vec3 nf = to_film(R * from_film(normalize(q))); float nv = max(dot(nf, vf), 0.02);
		e += mirror(reflect(-vf, nf), o.z) * (u_kind == 2 ? vec3(0.032) : c + (1.0 - c) * pow(1.0 - nv, 5.0) * 0.6);
		for (int i = 0; i < 3; i++) { g += u_lamp_c[i] * lit[i] * F * ggx(nf, vf, u_lamp_d[i], al, 1.0); if (u_kind == 2) { d += u_lamp_c[i] * lit[i] * c * max(dot(nf, u_lamp_d[i]), 0.0) / PI; } }
		for (int i = 0; i < 6; i++) { if (u_train_c[i].x > 1e-6) { g += u_train_c[i] * lit[1 + i / 3] * F * ggx(nf, vf, u_train_d[i].xyz, sqrt(al * al + 0.11 * u_train_d[i].w * u_train_d[i].w), 1.0); } }
		if (u_kind == 2) { d += sky_light(nf) * c * 0.7; }
	}
	e /= float(k); g /= float(k); if (u_run.y > 0.0) { run_light(e, o.z / 0.90 - u_run.x); run_light(g, o.z / 0.90 - u_run.x); }
	ALBEDO = film_dbg == 0 ? d + e + g : film_dbg == 3 ? e + g : film_dbg == 2 ? d : film_dbg == 5 ? to_film(R * from_film(no)) * 0.5 + 0.5 : film_dbg == 1 ? c : film_dbg == 7 ? g : film_dbg == 8 ? e : film_dbg == 9 ? lit : vec3(0.0);
}
