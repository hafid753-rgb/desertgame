shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/face/face.gdshaderinc"

// The little pink cushions in the inner corners of his eyes, and his teeth where the lips part. They take their light from the skin beside them.
varying vec3 own_; varying float kind_; varying vec3 out_; varying vec4 see0_; varying vec4 see1_; varying vec4 see2_;
uniform vec3 u_teeth = vec3(0.025, 0.0096, 0.0072);      // (his lips are all but closed: what light finds its way in there comes back red and very faint)

void vertex() {
	mat4 H = now_one(MODEL_MATRIX) ? u_head1 : u_head0; ivec2 at = spot(UV2.x); own_ = CUSTOM0.xyz; kind_ = CUSTOM0.w;
	VERTEX = (VIEW_MATRIX * (H * vec4(VERTEX, 1.0))).xyz; NORMAL = normalize((VIEW_MATRIX * (H * vec4(NORMAL, 0.0))).xyz);
	out_ = texelFetch(u_light, at, 0).rgb; see0_ = texelFetch(u_see0, at, 0); see1_ = texelFetch(u_see1, at, 0); see2_ = texelFetch(u_see2, at, 0);
}

void fragment() {
	vec3 c = u_teeth * out_; vec3 glo = vec3(0.0);
	if (kind_ < 0.5) {
		float px = max(length(dFdx(own_)), length(dFdy(own_))) * 3.2; float k = fbm(own_ * 3.2, 4, 0.5, px); c = mix(vec3(0.300, 0.066, 0.048), vec3(0.46, 0.150, 0.112), k) * out_;
		vec3 n = normalize(NORMAL); if (dot(n, VIEW) < 0.0) { n = -n; } float nv = max(dot(n, VIEW), 0.03); vec3 fx = dFdx(n); vec3 fy = dFdy(n); float a2 = 0.004 + min(0.25 * (dot(fx, fx) + dot(fy, fy)), 0.18);
		for (int i = 0; i < u_looks; i++) { int who = int(u_look_c[i].w + 0.5); bool acc = who >= 100; if (acc) { who -= 100; } vec3 l = u_look_d[i].xyz; float nl = dot(n, l); if (nl <= 0.0 || acc) { continue; } vec3 h = normalize(l + VIEW); glo += u_look_c[i].rgb * share_(see0_, see1_, see2_, who) * 0.22 * glossy(n, VIEW, l, a2 + u_look_d[i].w, nl, nv, h) * glass(max(dot(VIEW, h), 0.0), 0.02); }
	}
	ALBEDO = film_dbg == 0 ? c + glo : film_dbg == 3 ? glo : film_dbg == 2 ? out_ : vec3(0.0);
}
