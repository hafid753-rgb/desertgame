shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform, blend_add, depth_draw_never;
#include "res://game/film/film_common.gdshaderinc"

// The stars he carries just under his skin (the Big Dipper on his right cheek, Cassiopeia on his left, the Little Dipper on his brow): hard small points of light. A light that
// passes over wakes them; then they sink back to an ember. They stay points at any distance: what does not fit in a pixel only makes them fainter.
uniform float u_time = 0.0;
uniform float u_ember = 0.12;                      // what they keep in the dark
uniform float u_wake = 3.6;                        // how strongly a light wakes them
uniform float u_moon_ = 0.10;                      // the moon hardly does
varying vec2 at_; varying vec3 tint_; varying flat vec4 star_; varying vec3 n_; varying flat float big_;

void vertex() {
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; n_ = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz); float s = length(MODEL_MATRIX[0].xyz);
	float a = CUSTOM0.x * s * 1.2; float px = -p.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); float w = sqrt(0.36 * a * a + 0.30 * px * px);       // its own width, and at least the pixel's
	star_ = vec4(a, w, fract(CUSTOM0.y / 6.2832) * 6.2832, floor(CUSTOM0.y / 6.2832) / 64.0); tint_ = CUSTOM1.xyz; big_ = CUSTOM1.w; at_ = UV * max(3.2 * w, 5.0 * a);
	vec3 v = normalize(-p); vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), v)); VERTEX = p + v * (0.10 * s + 0.6 * px) + x * at_.x + cross(v, x) * at_.y; NORMAL = v;
}

void fragment() {
	vec3 got = reached_(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)), 0.004); vec3 n = normalize(n_); vec3 L = vec3(0.0); float dark = 0.0;
	for (int j = 0; j < 3; j++) {
		vec3 e = u_lamp_c[j] * got[j] * (j == 0 ? 0.45 * u_moon_ : 0.45); dark += dot(e, vec3(1.0)); if (e.x + e.z < 1e-7) { continue; }
		vec3 l = (VIEW_MATRIX * vec4(from_film(u_lamp_d[j]), 0.0)).xyz; float a = acos(clamp(dot(normalize(l + VIEW), n), -1.0, 1.0)) / 0.62; L += (0.35 * e + 0.65 * max(e.r, max(e.g, e.b))) * ((0.35 + 0.65 * exp(-0.5 * a * a)) * ss(-0.05, 0.35, dot(n, l)));
	}
	float lum = max(L.r, max(L.g, L.b)); L /= 1.0 + 0.28 * lum; L *= (big_ > 0.5 ? 1.25 : 1.05) * (1.0 + (big_ > 0.5 ? 0.13 : 0.30) * sin(star_.z + u_time * (5.0 + 6.0 * star_.w)));
	float g = (big_ > 0.5 ? 1.0 : 0.45) * (0.76 + 0.42 * star_.w) * (1.0 + 0.14 * sin(star_.z + u_time * 1.7)); vec3 c = (L * vec3(0.94, 1.0, 1.16) * u_wake + g * vec3(0.86, 1.0, 1.24) * u_ember * exp(-3.0 * dark)) * tint_;
	float r2 = dot(at_, at_); float a2 = star_.x * star_.x; float w2 = star_.y * star_.y; float core = 0.5 * a2 / w2 * exp(-0.5 * r2 / w2); float q = 0.9 / sqrt((r2 + w2 - 0.36 * a2) / a2 + 0.81);                       // the point itself, and the little that the skin over it spreads, red widest
	vec3 halo = vec3(0.200, 0.092, 0.046) * vec3(pow(q, 2.6), pow(q, 3.3), pow(q, 3.9)) * ss(1.0, 0.45, sqrt(r2) / max(3.2 * star_.y, 5.0 * star_.x));
	float facing = ss(0.02, 0.30, dot(n, VIEW)); ALPHA = 0.001; ALBEDO = film_dbg == 0 ? c * (core + halo) * facing * 1000.0 : vec3(0.0);
}
