shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/face/face.gdshaderinc"

// Lashes and brows in the close-up: round threads that turn to the lens and move with his lids.
uniform vec3 u_dark; uniform float u_f0; uniform float u_a2;
varying vec3 tan_; varying vec3 side_; varying vec3 out_; varying vec4 see0_; varying vec4 see1_; varying vec4 see2_;

void vertex() {
	bool one = now_one(MODEL_MATRIX); mat4 H = one ? u_head1 : u_head0; vec3 a = place_(spot(CUSTOM0.x), one); vec3 b = place_(spot(CUSTOM0.y), one); vec3 p = (VIEW_MATRIX * (H * vec4(place_(spot(UV2.x), one), 1.0))).xyz;
	tan_ = normalize((VIEW_MATRIX * (H * vec4(b - a, 0.0))).xyz); side_ = normalize(cross(tan_, normalize(-p))); VERTEX = p + side_ * UV.x * CUSTOM0.z * length(H[0].xyz); NORMAL = normalize(-p);
	ivec2 at = spot(UV2.y); out_ = texelFetch(u_light, at, 0).rgb; see0_ = texelFetch(u_see0, at, 0); see1_ = texelFetch(u_see1, at, 0); see2_ = texelFetch(u_see2, at, 0);
}

void fragment() {
	vec3 s = normalize(side_); vec3 t = normalize(tan_); vec3 f = normalize(cross(s, t)); if (dot(f, VIEW) < 0.0) { f = -f; } float x = clamp(UV.x, -0.98, 0.98); vec3 n = normalize(s * x + f * sqrt(1.0 - x * x)); float nv = max(dot(n, VIEW), 0.03); vec3 c = u_dark * out_ * 1.2; float dx = min(length(vec2(dFdx(UV.x), dFdy(UV.x))), 1.0); float a2 = u_a2 + 0.35 * dx * dx;
	for (int i = 0; i < u_looks; i++) {
		int who = int(u_look_c[i].w + 0.5); if (who >= 100) { continue; }
		vec3 l = u_look_d[i].xyz; float nl = dot(n, l); if (nl <= 0.0) { continue; }
		vec3 e = u_look_c[i].rgb * share_(see0_, see1_, see2_, who); vec3 h = normalize(l + VIEW); c += e * (u_dark * nl / PI + glossy(n, VIEW, l, a2 + u_look_d[i].w, nl, nv, h) * glass(max(dot(VIEW, h), 0.0), u_f0));
	}
	ALBEDO = film_dbg == 0 || film_dbg == 3 ? c : vec3(0.0);
}
