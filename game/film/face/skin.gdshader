shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/face/face.gdshaderinc"

// His skin from a hand's breadth away: light that has wandered under it, pores, oil, and the film of pearl on his cheeks with its mica.
uniform sampler2D u_colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D u_gloss : filter_linear_mipmap_anisotropic, repeat_disable;       // three pictures, one below the other: how rough; how much it mirrors; how much oil
uniform sampler2D u_slope : filter_linear_mipmap_anisotropic, repeat_disable;       // two: how the pores lean, across and up
uniform sampler2D u_lut : filter_linear, repeat_disable;
uniform vec2 u_code = vec2(4.0, 1.2);
uniform float u_per = 24.7;                                      // centimetres of him to one width of the pictures
uniform vec3 u_pearl_a; uniform vec3 u_pearl_b;                  // the two colours the light makes in the film
uniform float u_sink = 0.0;                                      // (what lies under the fine skin)
uniform vec3 u_even;                                             // light from all round
varying vec3 out_; varying vec4 see0_; varying vec4 see1_; varying vec4 see2_; varying vec4 film_; varying float hue_;

void vertex() {
	ivec2 at = spot(UV2.x); bool one = now_one(MODEL_MATRIX); mat4 H = one ? u_head1 : u_head0; vec3 n = texelFetch(u_facing, at, 0).xyz; vec3 p = place_(at, one);
	VERTEX = (VIEW_MATRIX * (H * vec4(p, 1.0))).xyz; NORMAL = normalize((VIEW_MATRIX * (H * vec4(n, 0.0))).xyz);
	out_ = texelFetch(u_light, at, 0).rgb; see0_ = texelFetch(u_see0, at, 0); see1_ = texelFetch(u_see1, at, 0); see2_ = texelFetch(u_see2, at, 0);
	film_ = vec4((VIEW_MATRIX * (H * vec4(CUSTOM0.xyz, 0.0))).xyz, CUSTOM0.w); hue_ = UV2.y;
}

float unpack(float c) { float e = (c * 255.0 - 128.0) / 127.0 * asinh(u_code.y * u_code.x); return sinh(e) / u_code.x; }

// the renderer's own dice for its cells
vec2 cell(ivec2 v) { v = v * 1664525 + 1013904223; v.x += v.y * 1664525; v.y += v.x * 1664525; v = v ^ (v >> 16); v.x += v.y * 1664525; v.y += v.x * 1664525; v = v & ivec2(0x7FFFFFFF); return vec2(v) / 2147483647.0; }
vec3 flake(ivec2 k) { ivec3 v = ivec3(k, 0) * 1664525 + 1013904223; v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y; v = v ^ (v >> 16); v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y; v = v & ivec3(0x7FFFFFFF); return vec3(v) / 2147483647.0; }

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y); vec3 c = texture(u_colour, uv, u_finer).rgb; vec2 o = vec2(1.0, 1.0 / 3.0); float rough = clamp(texture(u_gloss, uv * o, u_finer).r, 0.05, 1.0); float f0 = 0.0301 * texture(u_gloss, uv * o + vec2(0.0, 1.0 / 3.0), u_finer).r; float coat = texture(u_gloss, uv * o + vec2(0.0, 2.0 / 3.0), u_finer).r; coat *= coat;
	vec2 slope = vec2(unpack(texture(u_slope, uv * vec2(1.0, 0.5), u_finer).r), unpack(texture(u_slope, uv * vec2(1.0, 0.5) + vec2(0.0, 0.5), u_finer).r)); float cm = length(u_head0[0].xyz);
	vec3 n0 = normalize(NORMAL); vec3 rel = press(n0, VERTEX, UV, slope * u_per * cm); vec3 n = normalize(mix(n0, rel, 0.95)); if (dot(n, VIEW) < 0.02) { n = normalize(n + VIEW * (0.02 - dot(n, VIEW))); } float nv = max(dot(n, VIEW), 0.02);
	vec3 dif = c * out_ * texture(u_lut, vec2(nv, 24.5 / 26.0)).rgb; vec3 glo = vec3(0.0); vec3 pearl = vec3(0.0);
	float al = rough * rough; vec3 fx = dFdx(n); vec3 fy = dFdy(n); float wide_ = min(0.25 * (dot(fx, fx) + dot(fy, fy)), 0.18); float a2 = al * al + wide_; float b2 = 0.0576 * 0.0576 + wide_;
	float hue = hue_; float k = clamp(film_.w, 0.0, 1.0); vec3 g0; vec3 gb; vec3 gf; vec3 ca; float gv = 1.0; float gw = 1.0;
	bool on = k > 0.004;
	float calm = wide_ * 0.022 + 0.00025;                    // (the pearl lies over the pores: it feels a seventh of them)
	if (on) {
		g0 = normalize(film_.xyz); gb = normalize(mix(g0, press(g0, VERTEX, UV, slope * u_per * cm), 0.14)); gv = max(dot(gb, VIEW), 0.02); ca = mix(u_pearl_a, u_pearl_b, 0.4 * hue);
		vec2 q = UV * 1500.0; ivec2 q0 = ivec2(floor(q)); vec2 f = q - vec2(q0); float best = 9.0; ivec2 who = q0;
		for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) { ivec2 d = ivec2(i, j); vec2 r = vec2(d) + cell(q0 + d) - f; float s = dot(r, r); if (s < best) { best = s; who = q0 + d; } } }
		gf = normalize(g0 + (VIEW_MATRIX * vec4(from_film((flake(who) - 0.5) * 1.05), 0.0)).xyz); gw = max(dot(gf, VIEW), 0.02);
	}
	for (int i = 0; i < u_looks; i++) {
		vec3 l = u_look_d[i].xyz; int who = int(u_look_c[i].w + 0.5); bool acc = who >= 100; if (acc) { who -= 100; } vec3 e = u_look_c[i].rgb * share_(see0_, see1_, see2_, who); vec3 h = normalize(l + VIEW); float vh = max(dot(VIEW, h), 0.0); float w2 = u_look_d[i].w; float nl = dot(n, l);
		if (nl > 0.0) { glo += e * (glossy(n, VIEW, l, a2 + w2, nl, nv, h) * glass(vh, f0) * (1.0 - coat * 0.06) + coat * glossy(n, VIEW, l, b2 + w2, nl, nv, h) * glass(vh, 0.0325)); }
		if (acc && on) {
			float bl = dot(gb, l); if (bl > 0.0) { pearl += e * k * (0.085 * ca * glossy(gb, VIEW, l, 0.01874 + w2 + calm, bl, gv, h) + 0.034 * u_pearl_b * glossy(gb, VIEW, l, 0.001303 + w2 + calm, bl, gv, h)); }
			float fl = dot(gf, l); if (fl > 0.0 && dot(gf, VIEW) > 0.0) { pearl += e * k * 0.040 * ca * glossy(gf, VIEW, l, 0.000835 + w2, fl, gw, h); }
		}
	}
	glo += u_even * mirrored(nv, al, f0);
	ALBEDO = film_dbg == 0 ? dif + glo + pearl : film_dbg == 1 ? c : film_dbg == 2 ? dif / max(c, vec3(1e-4)) : film_dbg == 3 ? glo + pearl : film_dbg == 4 ? pearl : film_dbg == 5 ? to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz) * 0.5 + 0.5 : film_dbg == 6 ? see0_.rgb : film_dbg == 7 ? vec3(k, hue, rough) : vec3(0.0);
}
