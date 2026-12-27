shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"

// His eyes: a wet white ball, and behind the clear dome in front of it the iris, seen through the water as it really is, bent and set back.
// All in the head's own centimetres: x to his left, y up, z the way he faces.
uniform sampler2D u_eyes : filter_linear, repeat_disable;             // seen straight on, his left eye left: white above, iris and pupil below (tools/face_parts.py)
uniform sampler2D u_front : filter_nearest, repeat_disable;
uniform vec2 u_under;                             // the skin under each eye, whose light they borrow
uniform vec3 u_mid[2];                            // the middle of each eye
uniform vec2 u_plane;                             // how far in front of it the iris lies
uniform vec2 u_lim;                               // where the dome ends, as an angle
uniform vec3 u_white = vec3(0.70, 0.70, 0.74);          // the white goes dark in the dark
uniform vec3 u_ember = vec3(0.0262, 0.0034, 0.0044);     // in the dark his eyes throw back a little red, as a cat's do, to whoever looks straight into them
uniform float u_ember_k = 0.75;
varying vec3 loc; varying vec3 amb_; varying flat int which_;

void vertex() {
	which_ = int(UV2.x + 0.5); int id = int(u_under[which_] + 0.5); loc = VERTEX - u_mid[which_]; amb_ = texelFetch(u_front, ivec2(id % 2048, id / 2048), 0).rgb;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int i = which_; mat3 M = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX); float k = 1.0 / length(M[0]); vec3 n = normalize(NORMAL); vec3 v = transpose(M) * VIEW * k; vec3 nh = normalize(transpose(M) * n * k);
	float x = acos(clamp(loc.z / length(loc), -1.0, 1.0)) / u_lim[i]; vec2 q = loc.xy / 0.575; float rim = ss(0.86, 1.10, x);
	vec4 white = texture(u_eyes, vec2(clamp(q.x / 4.6 + 0.5, 0.01, 0.99) + float(i), clamp(0.5 - q.y / 4.6, 0.01, 0.99)) * 0.5); vec4 in_ = vec4(0.0); vec2 p = q;
	if (rim < 1.0) { vec3 d = refract(-v, nh, 1.0 / 1.376); p = (loc.xy + d.xy * ((u_plane[i] - loc.z) / min(d.z, -0.15))) / 0.575; float r = length(p); p *= min(1.0, 1.1 / max(r, 1e-4)); in_ = textureLod(u_eyes, vec2(p.x / 2.24 + 0.5 + float(i), 1.5 - p.y / 2.24) * 0.5, 0.0); }
	vec3 c = mix(in_.rgb, white.rgb * u_white, rim); vec3 open_ = reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)));
	vec3 fx = dFdx(n); vec3 fy = dFdy(n); float al = sqrt(min(0.0036 + min(0.5 * (dot(fx, fx) + dot(fy, fy)), 0.25), 1.0)); float nv = max(dot(n, VIEW), 0.05); vec3 back = to_film((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
	vec3 dif = c * amb_ * 0.85; vec3 glo = sky_light(back) * mirrored(nv, 0.06, 0.025) * 0.7 * white.a; float lit = dot(amb_, vec3(0.6));
	for (int j = 0; j < 3; j++) {
		vec3 e = u_lamp_c[j] * open_[j]; if (e.x + e.z < 1e-7) { continue; }
		vec3 l = (VIEW_MATRIX * vec4(from_film(u_lamp_d[j]), 0.0)).xyz; vec3 lh = transpose(M) * l * k;
		float nl = max((dot(n, l) + 0.22) / 1.22, 0.0); float il = max(lh.z, 0.0) * (1.0 - 0.42 * ss(0.25, 0.95, length(p)) * dot(p, lh.xy)); dif += e * c * mix(il, nl, rim) / PI; lit += dot(e, vec3(0.3333)) * nl / PI;
		glo += e * ggx(n, VIEW, l, al, 0.025) * white.a; if (j > 0) { glo += u_tail_c[j - 1] * open_[j] * ggx(n, VIEW, (VIEW_MATRIX * vec4(from_film(u_tail_d[j - 1]), 0.0)).xyz, sqrt(al * al + 0.004), 0.025) * 0.4 * white.a; }
	}
	vec3 red = u_ember * (u_ember_k * in_.a * (1.0 - rim) * pow(clamp(v.z, 0.0, 1.0), 5.0) * exp(-lit / 0.05));
	ALBEDO = film_dbg == 0 ? dif + glo + red : film_dbg == 1 ? c : film_dbg == 2 ? dif : film_dbg == 3 ? glo : film_dbg == 5 ? to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz) * 0.5 + 0.5 : film_dbg == 6 ? open_ : vec3(0.0);
}
