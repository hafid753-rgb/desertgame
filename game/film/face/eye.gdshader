shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/face/face.gdshaderinc"

// One of his eyes. Its colours are the film's, light by light (tools/face_data.py reads them from tools/teaser/src/eyelook.py): the iris lies behind the clear dome, seen through the water bent and set back;
// the upper lid and its lashes shade it; the soft lamps lie mirrored in the wet, cut by the lid; small sharp points of light ride on it. Lengths in centimetres, or in radii of the iris.
const float LIMB = 0.575;
uniform vec4 u_ball;                                             // radius; how far out the iris ends; middle of the clear dome; angle at which it ends
uniform vec3 u_mid;
uniform vec2 u_turn0; uniform vec2 u_turn1;                      // to his left, up: now and one picture ago
uniform float u_pupil;
uniform vec3 u_iris[7]; uniform vec3 u_base; uniform vec3 u_limb; uniform vec3 u_white[2];
uniform vec4 u_red;                                              // the flash's red in his pupil: how strong, how far across, from which side; and the ember left in the dark
uniform vec3 u_rim; uniform vec3 u_hot; uniform vec3 u_low; uniform vec4 u_emb[7];
uniform float u_time; uniform float u_phase;
uniform vec2 u_lid_x; uniform float u_up[24]; uniform float u_lo[24];
uniform vec3 u_key;
uniform vec4 u_env_d[5]; uniform vec3 u_env_c[5];
uniform vec3 u_glint_at[8]; uniform vec3 u_glint_c[8];
uniform sampler2D u_iris_det : filter_linear_mipmap, repeat_enable; uniform sampler2D u_white_det : filter_linear_mipmap, repeat_disable;
uniform vec3 u_fall;                                             // light on whatever faces the lens
uniform vec3 u_cam;                                              // the lens, in the head's centimetres
uniform int u_many; uniform vec4 u_lamps_d[12]; uniform vec4 u_lamps_c[12];      // the lamps themselves: direction (as the lens has it), half their width; colour, kind
uniform float u_root;                                            // the skin just below the eye: what it sees of the lamps
uniform sampler2D u_fell : filter_nearest, repeat_disable;       // the light that falls on his eyes in the film's close-up, traced (tools/face_eye.py): a tile for each frame
uniform vec4 u_when;                                             // the two frames this moment lies between, how far; 1 = there is such light
uniform int u_side;                                              // 0 his left eye, 1 his right
varying vec3 loc; varying flat int one_; varying vec4 see0_; varying vec4 see1_; varying vec4 see2_;

mat3 turn(vec2 a) { float cy = cos(a.x); float sy = sin(a.x); float cp = cos(a.y); float sp = sin(a.y); return mat3(vec3(cy, 0.0, -sy), vec3(-sp * sy, cp, -sp * cy), vec3(cp * sy, sp, cp * cy)); }

void vertex() {
	bool one = now_one(MODEL_MATRIX); one_ = one ? 1 : 0; mat4 H = one ? u_head1 : u_head0; mat3 R = turn(one ? u_turn1 : u_turn0); loc = VERTEX;
	VERTEX = (VIEW_MATRIX * (H * vec4(R * loc + u_mid, 1.0))).xyz; NORMAL = normalize((VIEW_MATRIX * (H * vec4(R * NORMAL, 0.0))).xyz);
	ivec2 at = spot(u_root); see0_ = texelFetch(u_see0, at, 0); see1_ = texelFetch(u_see1, at, 0); see2_ = texelFetch(u_see2, at, 0);
}

float coat(float ph) {                          // how far out the wet surface lies, by the angle from the middle of the pupil
	float sp = u_ball.z * sin(ph); float rc = u_ball.z * cos(ph) + sqrt(max(0.64 - sp * sp, 0.0)); float x = clamp((rc - u_ball.x) / 0.0055, -40.0, 40.0); float d = (ph - u_ball.w) / 0.05;
	return u_ball.x + 0.0055 * log(1.0 + exp(x)) - 0.0015 * exp(-d * d);
}

float lid(float x, bool up) { float q = clamp((x - u_lid_x.x) / (u_lid_x.y - u_lid_x.x), 0.0, 1.0) * 22.999; int i = int(q); return up ? mix(u_up[i], u_up[i + 1], q - float(i)) : mix(u_lo[i], u_lo[i + 1], q - float(i)); }
float shade(float d, float k, float w) { return 1.0 - k * exp(-pow(max(d, 0.0) / w, 1.6)); }

vec3 iris(float q) {
	const float at[7] = float[7](0.0, 0.07, 0.18, 0.42, 0.62, 0.82, 1.0);
	if (q <= 0.0) { return u_iris[0]; }
	for (int i = 0; i < 6; i++) { if (q <= at[i + 1]) { return mix(u_iris[i], u_iris[i + 1], (q - at[i]) / (at[i + 1] - at[i])); } }
	return u_iris[6];
}

vec3 pupil(vec2 p) {
	float r = length(p); float w = u_pupil; float t = u_time; float f = u_red.x * ss(-0.45, 0.45, (p.x * cos(u_red.z) + p.y * sin(u_red.z)) / w + u_red.y); vec3 hot = u_rim + max(u_hot - u_rim, vec3(0.0)) * pow(1.0 - ss(-0.12 * w, w, r), 1.25);
	float sh = 1.0 + 0.16 * sin(5.1 * p.x / w + 1.7 * t + 1.3 * sin(3.7 * p.y / w - 1.1 * t)) * sin(4.3 * p.y / w - 1.3 * t + 0.8) + 0.10 * sin(9.7 * p.x / w - 7.9 * p.y / w + 2.3 * t) + 0.07 * sin(1.9 * t + u_phase);
	vec3 e = u_emb[6].yzw; for (int i = 5; i >= 0; i--) { if (r <= u_emb[i + 1].x) { e = mix(u_emb[i].yzw, u_emb[i + 1].yzw, clamp((r - u_emb[i].x) / (u_emb[i + 1].x - u_emb[i].x), 0.0, 1.0)); } }
	e = (u_low + max(e - u_low, vec3(0.0)) * (1.0 - 0.85 * ss(0.60 * w, 1.02 * w, r))) * sh; return mix(mix(u_base, e, u_red.w), hot, f);
}

vec3 white(vec2 p) {
	float r = length(p); float u = clamp((p.x + 1.35) / 2.7, 0.0, 1.0); vec3 o = mix(u_limb, mix(u_white[0], u_white[1], u), ss(0.98, 1.26, r)); o = o * 0.72 + dot(o, vec3(1.0 / 3.0)) * vec3(1.03, 1.0, 0.97) * 0.28;
	return o * (1.0 - ss(1.30, 2.3, abs(p.x)) * vec3(0.12, 0.36, 0.42));
}

float line(float x) { float i = floor(x); float f = x - i; f = f * f * (3.0 - 2.0 * f); return mix(rnd(vec3(i, 3.0, 5.0)), rnd(vec3(i + 1.0, 3.0, 5.0)), f); }

// light that falls on a point of the eye that leans by n and lies d under the lid's edge
vec3 falls(vec3 n, vec3 nv, float d, mat3 M) {
	vec3 o = vec3(0.0);
	for (int i = 0; i < u_many; i++) {
		if (u_lamps_c[i].w > 2.5) { continue; }
		vec3 l = u_lamps_d[i].xyz; float x = dot(l, nv); float s = min(u_lamps_d[i].w, 0.75); float g = s < 0.3 ? max(x, 0.0) : max(0.25 * (1.0 + x) * (1.0 + x) * s + max(x, 0.0) * (1.0 - s), 0.0);
		vec3 lh = l * M; float over = atan(lh.y, max(dot(lh, n), 0.05)) - atan(max(d, 0.0) / 0.11); g *= 1.0 - 0.9 * ss(-s - 0.10, s + 0.10, over); o += u_lamps_c[i].rgb * g * mix(1.0, share_(see0_, see1_, see2_, i), 0.6);
	}
	return o;
}

// the same, read from the film's own moments: how far along the slit, how far down from the upper lid; layer 0 the white, 1 the iris
vec3 fell(vec2 at, int layer) {
	vec2 g = clamp(vec2(at.x * 16.0, sqrt(clamp(at.y, 0.0, 1.0)) * 8.0) - 0.5, vec2(0.0), vec2(14.999, 6.999)); ivec2 i = ivec2(g); vec2 f = g - vec2(i); vec3 o = vec3(0.0);
	for (int k = 0; k < 2; k++) {
		ivec2 b = ivec2(int(k == 0 ? u_when.x : u_when.y) * 16, (u_side * 2 + layer) * 8) + i; float w = k == 0 ? 1.0 - u_when.z : u_when.z;
		o += w * mix(mix(texelFetch(u_fell, b, 0).rgb, texelFetch(u_fell, b + ivec2(1, 0), 0).rgb, f.x), mix(texelFetch(u_fell, b + ivec2(0, 1), 0).rgb, texelFetch(u_fell, b + ivec2(1, 1), 0).rgb, f.x), f.y);
	}
	return o;
}

vec3 lit(vec3 T, vec3 got) { const float AMB = 0.22; vec3 all = max(u_fall, vec3(1e-3)); vec3 al = min(PI * (1.0 - AMB) * T / all, vec3(0.88)); return al * got / PI + max(T - al * all / PI, vec3(0.0)); }

void fragment() {
	bool one = one_ == 1; mat3 R = turn(one ? u_turn1 : u_turn0); mat3 H = mat3(one ? u_head1 : u_head0); mat3 M = mat3(VIEW_MATRIX) * H; M = M * (1.0 / length(M[0])); mat3 A = M * R;                       // eye -> lens
	float ph = acos(clamp(loc.z / length(loc), -1.0, 1.0)); float th = atan(loc.y, loc.x); float r1 = coat(ph + 0.004); float r0 = coat(max(ph - 0.004, 0.0)); float lean = (r1 - r0) / (ph + 0.004 - max(ph - 0.004, 0.0)) / coat(ph);
	vec3 out_ = normalize(loc); vec3 along = vec3(cos(ph) * cos(th), cos(ph) * sin(th), -sin(ph)); vec3 n = normalize(out_ - along * lean); vec3 nv = A * n; vec3 v = VIEW * A; float x = ph / u_ball.w; vec3 ph_ = R * loc + u_mid;
	float d1 = lid(ph_.x, true) - ph_.y; float d2 = ph_.y - lid(ph_.x, false); float u = (ph_.x - u_lid_x.x) / (u_lid_x.y - u_lid_x.x); vec2 pw = loc.xy / LIMB; vec3 c = vec3(0.0); float f = ss(0.86, 1.10, x);
	if (f < 1.0) {
		vec3 d = normalize(mix(refract(-v, n, 1.0 / 1.376), -v, ss(0.74, 0.93, x))); d.z = min(d.z, -0.05); float rp = u_pupil * LIMB; const float R0 = 0.552; vec3 q = loc; float r = length(loc.xy);
		for (int i = 0; i < 4; i++) { float e = (r - rp) / 0.02; float z = u_ball.y - 0.070 - 0.050 * (1.0 - r * r / (R0 * R0)) + 0.012 * exp(-e * e); q = loc + d * max((z - loc.z) / d.z, 0.0); r = length(q.xy); }
		vec3 in_;
		if (r > rp) {
			vec3 qh = R * q + u_mid; float dl = lid(qh.x, true) - qh.y; float rr = r / LIMB; vec3 k = u_key * R; vec2 uv = vec2(atan(q.y, q.x) / 6.2831853, 1.0 - clamp((r - rp) / (R0 - rp), 0.002, 0.998)); vec2 gx = dFdx(q.xy); vec2 gy = dFdy(q.xy); float px = max(length(gx), length(gy)); float lod = log2(max(px / (6.2831853 * max(r, 0.05)) * 3072.0, 1.0));
			vec3 det = textureLod(u_iris_det, uv, max(lod + u_finer, 0.0)).rgb * 2.0; vec3 T = iris((rr - u_pupil) / (1.0 - u_pupil)) * shade(dl, 0.74, 0.165) * (1.0 - 0.42 * ss(0.25, 0.95, rr) * dot(q.xy, k.xy) / LIMB) * det; vec3 ax = vec3(0.0, 0.0, 1.0); float dw = qh.y - lid(qh.x, false);
			in_ = lit(T, u_when.w > 0.5 ? fell(vec2((qh.x - u_lid_x.x) / (u_lid_x.y - u_lid_x.x), dl / max(dl + dw, 1e-3)), 1) : falls(R * ax, A * ax, dl, M));
		} else { vec3 q2 = loc + d * ((u_ball.y - 0.22 - loc.z) / d.z); vec3 qh = R * q2 + u_mid; in_ = pupil(q2.xy / LIMB) * shade(lid(qh.x, true) - qh.y, 0.40, 0.165); }
		c = in_;
	}
	if (f > 0.0) {
		vec2 uv = vec2(cos(th), sin(th)) * ph / radians(115.0) * 0.5 + 0.5; vec3 det = texture(u_white_det, vec2(uv.x, 1.0 - uv.y), u_finer).rgb * 2.0; float e = abs(2.0 * u - 1.0);
		vec3 T = white(pw) * shade(d1, 0.70, 0.15) * (1.0 - 0.42 * exp(-max(d2, 0.0) / 0.045)) * (1.0 - 0.34 * ss(0.55, 1.0, e)) * det; c = mix(c, lit(T, u_when.w > 0.5 ? fell(vec2(u, d1 / max(d1 + d2, 1e-3)), 0) : falls(R * n, nv, d1, M)), f);
	}
	vec3 back = reflect(-VIEW, nv); vec3 wet = vec3(0.0); float lx = u * 3.0; float reach = 0.07 + 0.17 * ss(0.30, 0.70, line(lx * 9.0 + 3.0)); float lash = ss(0.44, 0.60, line(lx * 24.0 + 11.0)) * (1.0 - ss(0.55, 1.15, d1 / reach));
	for (int i = 0; i < 5; i++) { wet += u_env_c[i] * (1.0 - ss(0.45, 1.30, acos(min(dot(back, u_env_d[i].xyz), 0.99999)) / u_env_d[i].w)); }
	c += wet * ss(0.025, 0.105, d1) * (1.0 - 0.82 * lash);
	vec3 c0 = u_mid + R * vec3(0.0, 0.0, u_ball.y - 0.05); vec3 w = normalize(u_cam - c0); vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), w)); vec3 up = cross(w, rt); vec2 at = vec2(dot(ph_ - c0, rt), dot(ph_ - c0, up)) / LIMB;
	for (int i = 0; i < 8; i++) { float k = length(at - u_glint_at[i].xy) / max(u_glint_at[i].z, 1e-4); if (k < 1.45) { c += u_glint_c[i] * (k < 0.5 ? mix(1.0, 0.90, k * 2.0) : k < 0.92 ? mix(0.90, 0.34, (k - 0.5) / 0.42) : mix(0.34, 0.0, (k - 0.92) / 0.53)); } }
	ALBEDO = film_dbg == 0 || film_dbg == 2 ? c : film_dbg == 3 ? wet : film_dbg == 5 ? to_film((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz) * 0.5 + 0.5 : vec3(0.0);
}
