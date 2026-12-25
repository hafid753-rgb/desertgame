shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, blend_add, depth_draw_never, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/face/face.gdshaderinc"

// The wet line along his lower lids.
uniform float u_root;
varying vec4 see0_; varying vec4 see1_; varying vec4 see2_;

void vertex() {
	bool one = now_one(MODEL_MATRIX); mat4 H = one ? u_head1 : u_head0; int i = int(UV2.x + 0.5); int f = int(UV2.y + 0.5); int r = i / 7; int k = i % 7; vec3 a = place_(spot(float(f + max(r - 1, 0) * 7 + k)), one); vec3 b = place_(spot(float(f + min(r + 1, 59) * 7 + k)), one); vec3 c = place_(spot(float(f + r * 7 + max(k - 1, 0))), one); vec3 d = place_(spot(float(f + r * 7 + min(k + 1, 6))), one);
	VERTEX = (VIEW_MATRIX * (H * vec4(place_(spot(float(f + i)), one), 1.0))).xyz; NORMAL = normalize((VIEW_MATRIX * (H * vec4(cross(b - a, d - c), 0.0))).xyz); if (dot(NORMAL, -VERTEX) < 0.0) { NORMAL = -NORMAL; }
	ivec2 at = spot(u_root); see0_ = texelFetch(u_see0, at, 0); see1_ = texelFetch(u_see1, at, 0); see2_ = texelFetch(u_see2, at, 0);
}

void fragment() {
	vec3 n = normalize(NORMAL); if (dot(n, VIEW) < 0.0) { n = -n; } float nv = max(dot(n, VIEW), 0.03); vec3 c = vec3(0.0); vec3 fx = dFdx(n); vec3 fy = dFdy(n); float a2 = 0.0016 + min(0.25 * (dot(fx, fx) + dot(fy, fy)), 0.18);
	for (int i = 0; i < u_looks; i++) { int who = int(u_look_c[i].w + 0.5); if (who >= 100) { who -= 100; } vec3 l = u_look_d[i].xyz; float nl = dot(n, l); if (nl <= 0.0) { continue; } vec3 h = normalize(l + VIEW); c += u_look_c[i].rgb * share_(see0_, see1_, see2_, who) * glossy(n, VIEW, l, a2 + u_look_d[i].w, nl, nv, h); }
	ALBEDO = film_dbg == 0 || film_dbg == 3 ? c * glass(nv, 0.0255) : vec3(0.0); ALPHA = 1.0;
}
