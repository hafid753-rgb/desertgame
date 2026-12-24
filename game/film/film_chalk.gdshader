shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://game/film/film_common.gdshaderinc"
// What is pale on a jinn: the mask, a chalky plate with one tall hole and nothing behind it but, when it means to strike, an ember; and its long hands. The ink creeps in from the edge.

uniform int u_part = 0;                                                // 0 mask, 1 hand
uniform float u_ember = 0.0;
uniform float u_size = 1.0;
uniform float u_claw = 0.0;                                            // hand: 0 hangs, 1 spread to strike
uniform float u_seed = 0.0;
uniform float u_faint = 1.0;                                           // how much of it is there
uniform float u_turn = 0.0;
uniform float u_smoke = 0.0;                                           // 1: it is made of smoke, and melts into it where it ends
varying vec3 at_;                                                      // in its own metres
varying vec3 see_;

void vertex() {
	if (u_part == 1) { VERTEX = mix(VERTEX, CUSTOM0.xyz, u_claw); NORMAL = normalize(mix(NORMAL, CUSTOM1.xyz, u_claw)); }
	at_ = VERTEX; see_ = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX;
}

vec3 raised(vec3 n, vec3 vtx, float h, float most) {
	vec3 px = dFdx(vtx); vec3 py = dFdy(vtx); vec3 r1 = cross(py, n); vec3 r2 = cross(n, px); float det = dot(px, r1); if (abs(det) < 1e-20) { return n; }
	vec3 g = (dFdx(h) * r1 + dFdy(h) * r2) / det; return normalize(n - g * min(1.0, most / max(length(g), 1e-6)));
}

void fragment() {
	vec3 q = at_ / u_size; float pxl = max(length(dFdx(q)), length(dFdy(q))); vec3 col = vec3(0.0); float ink = 0.0; vec3 glow = vec3(0.0); vec3 n = normalize(NORMAL); if (dot(n, VIEW) < 0.0) { n = -n; }
	if (u_faint < 0.999) { float r = grain_(uvec3(uvec2(FRAGCOORD.xy), uint(u_turn + 0.5))); float w = exp2(floor(log2(max(length(vec2(dFdx(at_.x), dFdy(at_.x))), 1e-5) * 1.5))); r = r * 0.22 + 0.78 * bristle(at_.xy, vec2(w, w * 22.0), 77u + uint(u_seed * 97.0)); if (u_faint <= r * 0.98 + 0.01) { discard; } }
	float a = fbm(q * 26.0 + u_seed * 17.0, 4, 0.55, pxl * 26.0) - 0.5; float b = fbm(vec3(q.x * 90.0, q.y * 22.0, q.z * 40.0) + u_seed * 5.0, 3, 0.6, pxl * 90.0) - 0.5; float hole = 0.0;
	if (u_part == 0) {
		vec2 uv = UV; float r_ = length(uv); ink = ss(0.62, 1.02, r_ + 1.25 * a + 0.35 * b + 0.22 * max(-uv.y - 0.25, 0.0)); ink = max(ink, ss(0.18, 0.40, a * 1.6 + 0.5 * b - 0.28 + 0.30 * max(-uv.y, 0.0)));
		vec2 o = vec2(uv.x / 0.165, (uv.y - 0.17) / 0.385); o.x /= 1.0 - 0.34 * abs(o.y) - 0.10 * o.y; float e = length(vec2(o.x, o.y)) + 0.22 * a + 0.12 * b; float w = max(pxl * 9.0, 0.05); hole = 1.0 - ss(1.0 - w, 1.0 + w, e); ink = max(ink, 0.75 * (1.0 - ss(1.0, 1.22 + 0.5 * a, e)));
		// what burns lies four fingers behind the hole
		vec3 s = normalize(see_); vec2 g = q.xy - s.xy / max(-s.z, 0.15) * 0.050 - vec2(0.0, 0.028); float c = exp(-dot(g, g) / 0.00030); float c2 = exp(-dot(g, g) / 0.0016); glow = (vec3(1.0, 0.36, 0.09) * 2.6 * c + vec3(1.0, 0.16, 0.025) * 0.55 * c2) * u_ember * hole;
		glow += vec3(1.0, 0.20, 0.035) * (0.035 * u_ember * (1.0 - hole) * exp(-max(e - 1.0, 0.0) * 3.2));
	} else { ink = ss(0.35, 0.75, UV.y + 1.1 * a + 0.4 * b); ink = max(ink, ss(0.20, 0.40, a * 1.5 + 0.4 * b - 0.10)); }
	if (u_smoke > 0.5) {
		float gone = u_part == 0 ? ss(0.66, 1.04, length(UV) + 0.8 * a + 0.2 * b) : ss(0.30, 0.86, UV.y + 0.45 * a + 0.15 * b); if (gone > grain_(uvec3(uvec2(FRAGCOORD.xy), uint(u_turn + 0.5))) * 0.985 + 0.01) { discard; }
		ink *= 0.80; a *= 0.7; b *= 0.6;
	}
	ink = clamp(ink, 0.0, 1.0); n = raised(n, VERTEX, u_size * (0.0030 * a + 0.0011 * b) + 0.0012 * ink * u_size, 0.9); if (dot(n, VIEW) < 0.03) { n = normalize(n + VIEW * (0.03 - dot(n, VIEW))); }
	vec3 alb = mix(vec3(0.80, 0.785, 0.745), vec3(0.50, 0.49, 0.48), ss(-0.10, 0.28, a + 0.6 * b)); alb = mix(alb, vec3(0.012, 0.0115, 0.014), ink); alb = mix(alb, vec3(0.003), hole);
	vec3 nf = to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz); vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); float nv = max(dot(nf, vf), 0.02); vec3 open_ = reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)));
	float al = mix(mix(0.42, 0.13, ink), 0.62, u_smoke); float f0 = 0.04 * (1.0 - hole) * (1.0 - 0.6 * u_smoke * ink); col = alb * sky_light(nf) + mirrored(nv, al, f0) * sky_light(reflect(-vf, nf)) * (1.0 - hole);
	for (int i = 0; i < 3; i++) {
		if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; }
		vec3 l = u_lamp_d[i]; col += u_lamp_c[i] * open_[i] * (alb * rough_diffuse(nf, vf, l, 0.55, alb) + ggx(nf, vf, l, al, f0) * (1.0 - hole)); if (i > 0) { col += u_tail_c[i - 1] * (open_[i] * (1.0 - hole) * ggx(nf, vf, u_tail_d[i - 1], al, f0)); }
	}
	ALBEDO = film_dbg == 0 ? col + glow : film_dbg == 1 ? alb : film_dbg == 5 ? nf * 0.5 + 0.5 : film_dbg == 6 ? open_ : vec3(0.0);
}
