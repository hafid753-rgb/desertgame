shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"

uniform vec3 hero = vec3(0.0);                       // the light is his: the sand gives less of it back the farther it lies from him
uniform vec3 u_haze = vec3(0.0016, 0.0027, 0.0050);    // the horizon's own colour, so far dunes melt into it
uniform float u_fall_r[11];
uniform float u_fall_v[11];
uniform sampler2D u_near[4] : filter_linear, repeat_disable;      // light on the sand round him: sky (3), moon thrown back (1), any other far light thrown back (9)
uniform sampler2D u_far[4] : filter_linear, repeat_enable;        // the same out to the horizon, in rings
uniform vec3 u_moon = vec3(0.3, 0.46, 0.72);
uniform vec3 u_wide = vec3(0.015, 0.027, 0.027);      // half the width of each lamp
uniform sampler2D u_his_shade : filter_linear, repeat_enable;     // what he leaves of the sky to the sand round his feet
uniform vec3 u_patch = vec3(0.0, 0.0, 2.4);
uniform vec4 u_ink[8];                                // what the jinn take of the sky from the sand they stand on: middle, half as wide
uniform int u_inks = 0;
uniform vec3 u_fire[9];                              // the meteors, as nine numbers
uniform float u_sky = 1.0;
uniform float u_air = 1.0;                            // 0: no haze in between (mirrors see none)
uniform bool u_close = false;                         // before the cut the sand he sits on and the dunes far behind him have lamps of their own
uniform vec3 u_far_c[3];
uniform vec3 u_far_moon = vec3(0.0, 0.0, 1.0);
varying vec3 wp; varying vec2 bare; varying float edge_; varying float square_;      // (how large the squares of the ground are here)

instance uniform vec4 u_tile = vec4(0.0);              // first square across, first down, which sheet: 0, 1 fine sheets round him, 2, 3 wide ones where he is far from the middle of the rings, 4 rings out to the horizon
uniform sampler2D u_sheet0 : filter_nearest, repeat_disable;       // height with ripples, bare
uniform sampler2D u_sheet1 : filter_nearest, repeat_disable;
uniform sampler2D u_sheet0_n : filter_nearest, repeat_disable;     // facing with ripples (x, y), bare (x, y)
uniform sampler2D u_sheet1_n : filter_nearest, repeat_disable;
uniform sampler2D u_rings : filter_nearest, repeat_disable;
uniform sampler2D u_rings_n : filter_nearest, repeat_disable;
uniform vec4 u_win0; uniform vec4 u_win1;              // corner x, y, size of a square, squares along a side
uniform vec3 u_mid;                                    // middle of the sheets, how far they reach
uniform sampler2D u_sheet2 : filter_nearest, repeat_disable;       // height with the crests kept, bare
uniform sampler2D u_sheet3 : filter_nearest, repeat_disable;
uniform sampler2D u_sheet2_n : filter_nearest, repeat_disable;
uniform sampler2D u_sheet3_n : filter_nearest, repeat_disable;
uniform vec4 u_win2; uniform vec4 u_win3;
uniform bool u_plain = false;                          // (small pictures: the wide sheets and the rings are drawn with every second corner)
uniform vec3 u_mid2 = vec3(0.0); uniform vec3 u_mid3 = vec3(0.0);     // the wide sheets: middle, how far they reach; 0: they are not there

float radius(int j) { return j == 0 ? 0.0 : j < 400 ? 0.05 + 0.15 * float(j) : j < 973 ? 60.0 * pow(1.0034, float(j - 400)) : 420.0 * pow(1.0068, float(j - 973)); }

// how high the rings lie at a place, between their corners
float ring_height(vec2 q) {
	float r = length(q); float j = clamp(r < 60.0 ? (r - 0.05) / 0.15 : r < 420.0 ? 400.0 + log(r / 60.0) / log(1.0034) : 973.0 + log(r / 420.0) / log(1.0068), 0.0, 1343.0); float i = fract(atan(q.y, q.x) / 6.28318530718) * 3904.0;
	ivec2 a = ivec2(int(i) % 3904, int(j)); ivec2 b = ivec2((a.x + 1) % 3904, a.y + 1); vec2 f = fract(vec2(i, j));
	return mix(mix(texelFetch(u_rings, a, 0).x, texelFetch(u_rings, ivec2(b.x, a.y), 0).x, f.x), mix(texelFetch(u_rings, ivec2(a.x, b.y), 0).x, texelFetch(u_rings, b, 0).x, f.x), f.y);
}

float inside(vec3 m, vec2 p) { return m.z - max(abs(p.x - m.x), abs(p.y - m.y)); }      // how far inside a sheet

// how high a wide sheet lies at a place, on the triangles it is made of
float wide_height(int l, vec2 q) {
	vec4 w = l == 2 ? u_win2 : u_win3; vec2 f = (q - w.xy) / w.z; ivec2 a = clamp(ivec2(floor(f)), ivec2(0), ivec2(1023)); f = clamp(f - vec2(a), 0.0, 1.0); ivec2 o = ivec2(0, 1); vec4 h;
	if (l == 2) { h = vec4(texelFetch(u_sheet2, a, 0).x, texelFetch(u_sheet2, a + o.yx, 0).x, texelFetch(u_sheet2, a + o.xy, 0).x, texelFetch(u_sheet2, a + o.yy, 0).x); }
	else { h = vec4(texelFetch(u_sheet3, a, 0).x, texelFetch(u_sheet3, a + o.yx, 0).x, texelFetch(u_sheet3, a + o.xy, 0).x, texelFetch(u_sheet3, a + o.yy, 0).x); }
	return f.x > f.y ? h.x + f.x * (h.y - h.x) + f.y * (h.w - h.y) : h.x + f.y * (h.z - h.x) + f.x * (h.w - h.z);
}

void vertex() {
	ivec2 c = ivec2(u_tile.xy + 0.5) + ivec2(VERTEX.xz + 0.5); int which = int(u_tile.z + 0.5); vec3 p; vec4 n;
	if (which < 2) {
		vec4 w = which == 0 ? u_win0 : u_win1; vec2 h = which == 0 ? texelFetch(u_sheet0, c, 0).xy : texelFetch(u_sheet1, c, 0).xy; n = which == 0 ? texelFetch(u_sheet0_n, c, 0) : texelFetch(u_sheet1_n, c, 0);
		p.xy = w.xy + vec2(c) * w.z; float m = max(abs(p.x - u_mid.x), abs(p.y - u_mid.y)); edge_ = 0.0; square_ = w.z;
		if (which == 0) {                                                             // towards its edge the fine sheet lies down on the corners of the wide one
			float t = ss(0.86, 0.97, m / (w.w * w.z * 0.5)); ivec2 o = c & ivec2(1);
			if (t > 0.0 && o.x + o.y > 0) { h = mix(h, 0.5 * (texelFetch(u_sheet0, c - o, 0).xy + texelFetch(u_sheet0, c + o, 0).xy), t); n = mix(n, 0.5 * (texelFetch(u_sheet0_n, c - o, 0) + texelFetch(u_sheet0_n, c + o, 0)), t); }
		} else { edge_ = ss(u_mid.z - 1.0, u_mid.z - 0.2, m); }
		p.z = mix(h.x, h.y, edge_); n.xy = mix(n.xy, n.zw, edge_);
		// (far from the middle of the rings their squares are large and lie on the highest ground of each: there the fine sheet comes up to them before it ends)
		float t = ss(u_mid.z - 5.0, u_mid.z - 1.2, m); if (t > 0.0) { p.z = mix(p.z, u_mid2.z > 0.0 ? wide_height(2, p.xy) : ring_height(p.xy), t); }
	} else if (which < 4) {                                                            // the wide sheets: each lies a little below the finer one inside it, and comes to the height of the next before it ends
		vec4 w = which == 2 ? u_win2 : u_win3; p.xy = w.xy + vec2(c) * w.z; vec3 h = which == 2 ? texelFetch(u_sheet2, c, 0).xyz : texelFetch(u_sheet3, c, 0).xyz; p.z = u_plain ? h.z : h.x; n = which == 2 ? texelFetch(u_sheet2_n, c, 0).zwzw : texelFetch(u_sheet3_n, c, 0).zwzw; edge_ = 1.0; square_ = w.z;
		if (which == 2) { float i = inside(u_mid, p.xy); float t = 1.0 - ss(1.5, 8.0, inside(u_mid2, p.xy)); if (t > 0.0) { p.z = mix(p.z, wide_height(3, p.xy), t); } p.z -= 0.02 * ss(0.0, 0.3, i) + 0.5 * ss(0.5, 1.2, i); }
		else { float i = inside(u_mid2, p.xy); float t = 1.0 - ss(6.0, 20.0, inside(u_mid3, p.xy)); if (t > 0.0) { p.z = mix(p.z, ring_height(p.xy), t); } p.z -= 0.06 * ss(0.0, 1.0, i) + 1.5 * ss(1.5, 4.0, i); }
	} else {
		float a = 6.28318530718 * float(c.y) / 3904.0; ivec2 q = ivec2(c.y % 3904, c.x); p.xy = radius(c.x) * vec2(cos(a), sin(a)); p.z = texelFetch(u_rings, q, 0).x; n = texelFetch(u_rings_n, q, 0).xyxy;
		float r = radius(c.x); square_ = r * (r < 420.0 ? 0.0034 : 0.0057); edge_ = 1.0;
		if (u_mid3.z > 0.0) { float i = inside(u_mid3, p.xy); p.z -= 0.15 * ss(0.0, 2.0, i) + 5.0 * ss(5.0, 10.0, i); }
		else { float i = inside(u_mid, p.xy); p.z -= 0.06 * ss(0.0, 0.5, i) + 1.5 * ss(1.2, 2.6, i); }      // (and under it they are well out of the way: they would come through on every slope)
	}
	bare = n.zw; wp = from_film(p); vec3 f = from_film(vec3(n.xy, sqrt(max(1.0 - dot(n.xy, n.xy), 0.0)))); VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz; NORMAL = normalize((VIEW_MATRIX * vec4(f, 0.0)).xyz);
}

vec3 around(vec3 p, vec3 n) {
	vec2 q = vec2((p.x + 9.8) / 19.6, (p.y + 4.9) / 14.7); float r = length(p.xy); vec2 f = vec2(atan(p.y, p.x) / (2.0 * PI) + 0.5 / 640.0, clamp(log(max(r, 4.0) / 4.0) / log(1300.0), 0.5 / 288.0, 1.0 - 0.5 / 288.0));
	float e = ss(0.0, 0.06, min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y)));
	vec4 a = mix(textureLod(u_far[0], f, 0.0), textureLod(u_near[0], q, 0.0), e); vec4 b = mix(textureLod(u_far[1], f, 0.0), textureLod(u_near[1], q, 0.0), e);
	vec4 c = mix(textureLod(u_far[2], f, 0.0), textureLod(u_near[2], q, 0.0), e); vec4 d = mix(textureLod(u_far[3], f, 0.0), textureLod(u_near[3], q, 0.0), e);
	vec3 g = u_fire[0] * b.x + u_fire[1] * b.y + u_fire[2] * b.z + u_fire[3] * b.w + u_fire[4] * c.x + u_fire[5] * c.y + u_fire[6] * c.z + u_fire[7] * c.w + u_fire[8] * d.x;
	if (e < 1.0) { vec3 k = clamp(sky_light(n) / max(sky_light(vec3(bare, sqrt(max(1.0 - dot(bare, bare), 0.01)))), vec3(1e-6)), vec3(0.3), vec3(3.0)); a.rgb *= mix(k, vec3(1.0), e); }          // (out there it was worked out for the bare shape)
	return a.rgb * u_sky + film_ground * (u_moon * a.a + max(g, vec3(0.0)));
}

float fall(float r) {
	float x = log(r + 1.0);
	for (int i = 0; i < 10; i++) {
		float a = log(u_fall_r[i] + 1.0); float b = log(u_fall_r[i + 1] + 1.0);
		if (x <= b) { return mix(u_fall_v[i], u_fall_v[i + 1], ss(0.0, 1.0, (x - a) / (b - a)) * 0.35 + 0.65 * clamp((x - a) / (b - a), 0.0, 1.0)); }
	}
	return u_fall_v[10];
}

uniform vec4 u_tab_s[28];                              // four distances (how rough the grains look), seven angles of view
uniform float u_near_s[4];
uniform vec2 u_soft_s[28];                             // what comes back of even light: plain part, velvet part

vec4 table(float nv, float near, out vec2 so) {
	int k = near > u_near_s[1] ? 0 : near > u_near_s[2] ? 1 : 2; float f = clamp((near - u_near_s[k + 1]) / (u_near_s[k] - u_near_s[k + 1]), 0.0, 1.0);
	int i = 0; for (int j = 0; j < 6; j++) { if (nv > COS7[j]) { i = j; } }
	float u = clamp((nv - COS7[i]) / (COS7[i + 1] - COS7[i]), 0.0, 1.0);
	so = mix(mix(u_soft_s[(k + 1) * 7 + i], u_soft_s[(k + 1) * 7 + i + 1], u), mix(u_soft_s[k * 7 + i], u_soft_s[k * 7 + i + 1], u), f);
	return mix(mix(u_tab_s[(k + 1) * 7 + i], u_tab_s[(k + 1) * 7 + i + 1], u), mix(u_tab_s[k * 7 + i], u_tab_s[k * 7 + i + 1], u), f);
}

// how the ground faces at the corner nearest to a place, beyond the fine sheets
vec3 far_facing(vec2 q) {
	if (inside(u_mid3, q) > 1.0) { vec2 m = inside(u_mid2, q) > 1.0 ? texelFetch(u_sheet2_n, ivec2((q - u_win2.xy) / u_win2.z + 0.5), 0).zw : texelFetch(u_sheet3_n, ivec2((q - u_win3.xy) / u_win3.z + 0.5), 0).zw; return vec3(m, sqrt(max(1.0 - dot(m, m), 0.0))); }
	float r = length(q); int j = int((r < 60.0 ? (r - 0.05) / 0.15 : r < 420.0 ? 400.0 + log(r / 60.0) / log(1.0034) : 973.0 + log(r / 420.0) / log(1.0068)) + 0.5); int i = int(fract(atan(q.y, q.x) / 6.28318530718) * 3904.0 + 0.5) % 3904;
	vec2 m = texelFetch(u_rings_n, ivec2(i, clamp(j, 0, 1344)), 0).xy; return vec3(m, sqrt(max(1.0 - dot(m, m), 0.0)));
}

void fragment() {
	vec3 p = to_film(wp); float d = length(VERTEX); float px = max(length(dFdx(wp)), length(dFdy(wp)));
	float n1 = fbm(p * 0.9, 6, 0.55, px * 0.9); float n2 = fbm(p * 17.0, 5, 0.62, px * 17.0); float fa = fbm(p * 0.011, 5, 0.5, px * 0.011);
	vec3 c = mix(vec3(0.36, 0.200, 0.096), vec3(0.48, 0.300, 0.165), n1);
	c = mix(c, vec3(0.42, 0.245, 0.130), n2 * 0.5); c = mix(c, vec3(0.40, 0.21, 0.10), fa * 0.5);
	float g = px * 1150.0; float gr = mix(rnd(p * 1150.0), 0.5, clamp(1.0 - 1.0 / max(g, 1.0), 0.0, 1.0));
	c = mix(c, mix(vec3(0.17, 0.088, 0.042), vec3(0.66, 0.48, 0.31), gr), 0.30);
	float k = fall(length(p - hero)); c *= k;
	vec3 n = normalize(NORMAL); vec3 nf = to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	if (edge_ >= 1.0 && d > 30.0) {                                                // the squares round a far crest off and cut it a little low here and there, and a sliver of what lies behind shows: it takes the light of the near face, as the sharp crest itself would
		vec2 to = normalize(vf.xy + vec2(1e-6)) * max(square_ * 1.32, px); float own = max(0.02, 2.5 * dot(nf, vf)); vec3 best = nf; float more = 0.0;
		for (int i = 1; i < 4; i++) { vec3 m = far_facing(p.xy + to * float(i)); float q = dot(m, vf) - own; if (q > more) { more = q; best = m; } }
		if (more > 0.0) { nf = normalize(mix(nf, best, ss(0.0, 0.08, more))); n = (VIEW_MATRIX * vec4(from_film(nf), 0.0)).xyz; }
	}
	float nv = max(dot(n, VIEW), 0.0); vec3 amb = around(p, nf); vec2 hq = (p.xy - u_patch.xy) / u_patch.z; float he = max(abs(hq.x), abs(hq.y));
	if (he < 1.0) { amb *= mix(clamp(textureLod(u_his_shade, p.xy / (2.0 * u_patch.z), 0.0).rgb, vec3(0.0), vec3(1.2)), vec3(1.0), ss(0.75, 1.0, he)); }
	for (int i = 0; i < u_inks; i++) { vec3 m = u_ink[i].xyz - p; float q = max(dot(m, m), u_ink[i].w * u_ink[i].w); amb *= 1.0 - 0.85 * clamp((dot(m, nf) + 0.3 * u_ink[i].w) / sqrt(q), 0.0, 1.0) * u_ink[i].w * u_ink[i].w / q; }
	float far_ = (1.0 - exp(-max(-VERTEX.z * length(VIEW / VIEW.z) - 25.0, 0.0) / 720.0)) * u_air;
	// close by, as the film's own sand measures lamp by lamp: a little more of its colour, less velvet
	float near = 1.0 / (1.0 + (d / 2.4) * (d / 2.4)); vec2 so_; vec4 T = table(nv, near, so_); T.xy *= mix(vec2(1.0), vec2(1.06, 0.77), ss(0.03, 0.30, near)); float fr = 1.0 - far_; float fk = k * fr; float f0 = 0.0176 * k;
	vec3 glo = amb * vec3(0.96, 0.88, 0.81) * mirrored(nv, 0.67, f0) * 1.4 * fr; vec3 dif = amb * (so_.x + 0.10 * so_.y / max(c / k, vec3(0.05))) * c * fr; vec3 open_ = reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)));
	bool out_ = u_close && (abs(p.x) > 13.0 || p.y < -13.2 || p.y > 6.0);
	for (int i = 0; i < 3; i++) {
		if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; }
		vec3 l = u_lamp_d[i]; vec3 irr = u_lamp_c[i] * open_[i]; if (out_) { irr = u_far_c[i] * (i == 0 ? 1.0 : open_[i]); if (i == 0) { l = u_far_moon; } }
		dif += irr * (T.x * rough_diffuse(nf, vf, l, 0.85, c) * c * fr + fk * 0.10 * T.y * velvet(nf, vf, l, T.z, T.w)); glo += irr * fr * ggx(nf, vf, l, 0.67, f0);
		if (i > 0 && !u_close) {                                                           // the train hangs 420 m away, as in the film, and its film kept a fifth of such rare glints in the sand
			l = to_film(CAMERA_POSITION_WORLD) + 420.0 * u_tail_d[i - 1] - p; float q = dot(l, l); l /= sqrt(q); glo += u_tail_c[i - 1] * (0.2 * 176400.0 / q * abs(dot(l, u_tail_d[i - 1]))) * open_[i] * fr * ggx(nf, vf, l, 0.67, f0);
		}
	}
	ALBEDO = film_dbg == 0 ? dif + glo + u_haze * far_ : film_dbg == 1 ? c * fr : film_dbg == 2 ? dif : film_dbg == 3 ? glo : film_dbg == 5 ? nf * 0.5 + 0.5 : film_dbg == 6 ? open_ : film_dbg == 4 ? vec3(k) : vec3(0.0);
}
