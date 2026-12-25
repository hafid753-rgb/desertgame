shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"

uniform mat4 u_head0; uniform mat4 u_head1;       // the head's own centimetres -> the world, now and one picture ago
uniform sampler2D u_lean0 : filter_nearest, repeat_disable;
uniform sampler2D u_lean1 : filter_nearest, repeat_disable;
uniform sampler2D u_hair_soft : filter_nearest, repeat_disable;       // even light that gets to ten places along a strand; what the finish keeps
uniform sampler2D u_hair_lamp : filter_nearest, repeat_disable;       // share of moon, first and second meteor and the soft lamp that gets there
uniform float u_widen = 1.0;                      // fewer strands, each this much thicker: the same dark mass
uniform int u_points = 40;                        // so many points along each
uniform float u_lift = 1.0;                       // broad strands hide the lit ones beside them: what that takes from the bright rim
uniform vec2 u_going = vec2(1e6, 1.0);            // from this strand on they are about to be left out: how much of their width there still is
uniform sampler2D u_lobes : filter_linear, repeat_disable;            // what one hair sends on: by angle round it, by how far it leans towards the eye (0 to 88 degrees)
uniform float u_v = 0.04407;                      // how wide along it
uniform float u_many = 0.005;                     // a little wider still, and wider the more hairs one pixel holds: they all lean differently
uniform float u_gain = 1.12;                      // what hairs throw on one another
uniform bool u_close = false;                     // before the cut: his four lamps are wide ones
uniform vec4 u_wide_l = vec4(0.0);                // half of how wide each is
uniform float u_fire = 0.72;                      // the film's finish took the sharpest glints of the meteors out of his hair
varying vec3 tan_; varying vec4 soft_; varying vec4 lamp_; varying float fine_;

void vertex() {
	bool one = MODEL_MATRIX[3].x > 0.0; mat4 H = one ? u_head1 : u_head0; int k = int(min(UV.y, 9.999)); float f = UV.y - float(k); ivec2 at = ivec2(int(UV.x + 0.5), k);
	vec3 a = one ? texelFetch(u_lean1, at, 0).xyz : texelFetch(u_lean0, at, 0).xyz; vec3 b = one ? texelFetch(u_lean1, at + ivec2(0, 1), 0).xyz : texelFetch(u_lean0, at + ivec2(0, 1), 0).xyz;
	vec3 p = (VIEW_MATRIX * (H * vec4(VERTEX + mix(a, b, f), 1.0))).xyz; vec3 t = normalize((VIEW_MATRIX * (H * vec4(CUSTOM0.xyz + b - a, 0.0))).xyz); vec3 s = normalize(cross(t, normalize(-p)));
	int v = VERTEX_ID / 2;
	VERTEX = p + s * CUSTOM0.w * length(H[0].xyz) * u_widen * (float(v / u_points) >= u_going.x ? u_going.y : 1.0); NORMAL = normalize(-p); tan_ = t; fine_ = min(-p.z / length(H[0].xyz) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y), 0.5);      // a pixel there, in his centimetres
	float g = float(v % u_points) * 9.0 / float(u_points - 1); int q = (v / u_points) * 10 + int(min(g, 8.999)); float h = g - floor(min(g, 8.999)); ivec2 i0 = ivec2(q % 2048, q / 2048); ivec2 i1 = ivec2((q + 1) % 2048, (q + 1) / 2048);
	soft_ = mix(texelFetch(u_hair_soft, i0, 0), texelFetch(u_hair_soft, i1, 0), h); lamp_ = mix(texelFetch(u_hair_lamp, i0, 0), texelFetch(u_hair_lamp, i1, 0), h);
}

float along(float ti, float to, float v) { return exp(-(1.0 - cos(ti + to)) / v) / sqrt(6.2831853 * v * max(cos(ti) * cos(to), 0.02)); }

void fragment() {
	vec3 t = normalize(tan_); float so = dot(t, VIEW); float to = asin(clamp(so, -1.0, 1.0)); vec3 vp = normalize(VIEW - t * so + vec3(1e-5)); float lean = min(abs(to) / 0.13962634, 11.0);
	vec3 c = soft_.rgb * textureLod(u_lobes, vec2(25.5 / 26.0, (lean + 12.5) / 24.0), 0.0).rgb;
	vec3 part = vec3(dot(c, vec3(0.3333)), 0.0, 0.0);
	for (int i = 0; i < 4; i++) {
		if (lamp_[i] < 1e-4) { continue; }
		vec3 l = (VIEW_MATRIX * vec4(from_film(i < 3 ? u_lamp_d[i] : film_lamp_dir), 0.0)).xyz; float si = dot(t, l); float ti = asin(clamp(si, -1.0, 1.0)); float ph = acos(clamp(dot(normalize(l - t * si + vec3(1e-5)), vp), -1.0, 1.0)) / PI * 24.0;
		vec4 a = textureLod(u_lobes, vec2((ph + 0.5) / 26.0, (lean + 0.5) / 24.0), 0.0); vec3 b = textureLod(u_lobes, vec2((ph + 0.5) / 26.0, (lean + 12.5) / 24.0), 0.0).rgb; float w = u_many + 0.11 * fine_ + (u_close ? 0.25 * u_wide_l[i] * u_wide_l[i] : i < 3 ? 0.0 : 0.04);
		vec3 e = (i == 0 ? u_lamp_c[0] : i < 3 ? u_lamp_c[i] + (u_close ? vec3(0.0) : u_tail_c[i - 1]) : film_lamp) * (lamp_[i] * (u_close ? 1.0 : i == 1 || i == 2 ? u_fire : u_gain)); vec3 g = e * a.x * along(ti, to - 0.07, u_v + w); vec3 r = e * a.yzw * along(ti, to + 0.035, u_v * 0.25 + w); c += g + r + e * b * along(ti, to + 0.07, u_v * 4.0 + w); part.y += dot(g, vec3(0.3333)); part.z += dot(r, vec3(0.3333));
	}
	c *= u_lift; vec3 n = to_film((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = film_dbg == 0 || film_dbg == 3 ? c * soft_.a : film_dbg == 5 ? n * 0.5 + 0.5 : film_dbg == 1 ? vec3(0.1) : film_dbg == 11 ? vec3(0.0, 0.0, dot(c, vec3(0.3333))) : film_dbg == 12 ? part : film_dbg == 13 ? 0.001 * lamp_.xyz : vec3(0.0);
}
