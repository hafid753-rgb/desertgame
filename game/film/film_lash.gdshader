shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"

// Lashes and brows: threads that turn to the lens. All in the head's own centimetres.
uniform vec3 u_base = vec3(0.011, 0.0085, 0.007);
uniform float u_shine = 0.020;
uniform sampler2D u_front : filter_nearest, repeat_disable;
uniform vec2 u_brow;                              // the skin whose light they borrow, his left first
uniform sampler2D u_lids : filter_nearest, repeat_disable;       // the lashes: one column each; where it runs with the lids open, and what closing does to it (tools/lids.py)
uniform int u_along = 0;                          // points along each; 0: a brow, which stays where it is
uniform float u_blink = 0.0;                      // how far the lids are closed
varying vec3 tan_; varying vec3 amb_;

vec3 lash(int i, int j, float b) { j = clamp(j, 0, u_along - 1); return texelFetch(u_lids, ivec2(i, j), 0).xyz + b * (texelFetch(u_lids, ivec2(i, j + u_along), 0).xyz + b * texelFetch(u_lids, ivec2(i, j + 2 * u_along), 0).xyz); }

void vertex() {
	int id = int((VERTEX.x > 0.0 ? u_brow.x : u_brow.y) + 0.5); amb_ = texelFetch(u_front, ivec2(id % 2048, id / 2048), 0).rgb;
	vec3 at = VERTEX; vec3 on = NORMAL;
	if (u_along > 0) { int v = VERTEX_ID / 2; int i = v / u_along; int j = v % u_along; at = lash(i, j, u_blink); on = normalize(lash(i, j + 1, u_blink) - lash(i, j - 1, u_blink)); }
	vec3 p = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz; tan_ = normalize((MODELVIEW_MATRIX * vec4(on, 0.0)).xyz); vec3 s = normalize(cross(tan_, normalize(-p))); VERTEX = p + s * UV.x * UV.y * length(MODEL_MATRIX[0].xyz); NORMAL = normalize(-p);
}

void fragment() {
	vec3 t = normalize(tan_); vec3 c = u_base * amb_ + vec3(u_shine) * amb_ * 0.35; vec3 open_ = reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z))); float so = clamp(dot(t, VIEW), -1.0, 1.0); float co = sqrt(1.0 - so * so);
	for (int j = 0; j < 3; j++) { vec3 e = u_lamp_c[j] * open_[j]; if (e.x + e.z < 1e-7) { continue; } vec3 l = (VIEW_MATRIX * vec4(from_film(u_lamp_d[j]), 0.0)).xyz; float si = clamp(dot(t, l), -1.0, 1.0); float ci = sqrt(1.0 - si * si); float h = max(ci * co - si * so, 0.0); c += e * (u_base * ci / PI + vec3(u_shine) * pow(h, 24.0)); }
	ALBEDO = film_dbg == 0 ? c : film_dbg == 1 ? u_base : vec3(0.0);
}
