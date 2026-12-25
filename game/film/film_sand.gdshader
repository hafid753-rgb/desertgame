shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/film_place.gdshaderinc"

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
uniform vec4 u_pond = vec4(0.0);                       // standing water: middle, how high it stands, how far from there it may reach (0: none)
uniform float u_air = 1.0;                            // 0: no haze in between (mirrors see none)
uniform bool u_close = false;                         // before the cut the sand he sits on and the dunes far behind him have lamps of their own
uniform vec3 u_far_c[3];
uniform vec3 u_far_moon = vec3(0.0, 0.0, 1.0);
varying vec3 wp; varying vec2 grid_; varying float edge_; varying float square_;      // (where in the sheet it lies, in squares; how large the squares of the ground are here)

instance uniform vec4 u_tile = vec4(0.0);              // first square across, first down, which sheet: 0, 1 fine sheets round him, 2 to 5 wide ones where he is far from the middle of the rings, 6 rings out to the horizon
uniform sampler2D u_sheet0 : filter_nearest, repeat_disable;       // height with ripples, bare
uniform sampler2D u_sheet1 : filter_nearest, repeat_disable;
uniform sampler2D u_sheet0_n : filter_linear, repeat_disable;     // facing with ripples (x, y), bare (x, y)
uniform sampler2D u_sheet1_n : filter_linear, repeat_disable;
uniform sampler2D u_rings : filter_nearest, repeat_disable;
uniform sampler2D u_rings_n : filter_linear, repeat_enable;
uniform vec4 u_win0; uniform vec4 u_win1;              // corner x, y, size of a square, squares along a side
uniform vec3 u_mid;                                    // middle of the sheets, how far they reach
uniform sampler2D u_rings_c : filter_nearest, repeat_disable;         // the rings with every second corner (height, place), with every fourth (height, place)
uniform sampler2DArray u_wide_h : filter_nearest, repeat_disable;     // the wide sheets: see make.glsl, 7
uniform sampler2DArray u_wide_n : filter_linear, repeat_disable;
uniform bool u_plain = false;                          // the game's desert: no corner has gone anywhere, the wide sheets hold one height a point, and the bare facing only (x, y)
uniform vec4 u_wide_win[4];
uniform vec4 u_wide_mid[4];                            // middle, how far it reaches (0: they are not there), where it lies in the two above
uniform float u_waves = 4.0;                           // squares of more than 2.3 cm lose the ripples: in the two fine sheets they come from so many times farther off
uniform float u_few = 120.0;                           // half the points along the picture, for every point that a double square may be large in it (film_land.gd, seen_in)

float radius(int j) { return j == 0 ? 0.0 : j < 400 ? 0.05 + 0.15 * float(j) : j < 973 ? 60.0 * pow(1.0034, float(j - 400)) : 420.0 * pow(1.0068, float(j - 973)); }
float inside(vec3 m, vec2 p) { return m.z - max(abs(p.x - m.x), abs(p.y - m.y)); }      // how far inside a sheet

// Far from the lens the ground needs fewer corners: every second, then every fourth. The engine leaves them out piece by piece (film_land.gd, _tile), by the distance of
// the piece's nearest point. Before that comes, each such corner has slid on to the triangles of the coarser net, by its own distance: so pieces of different fineness
// always meet, and nothing jumps. lens: where it stands (x, y), and from how many times its own size on a square is drawn as one with its neighbours (half that distance)
float fewer(vec2 p, float square, vec3 lens, vec2 later) { vec2 x = length(p - lens.xy) / (square * lens.z * later); return ss(1.6, 1.96, x.x) + ss(3.2, 3.92, x.y); }      // 0: every corner, 1: every second, 2: every fourth

struct Corner { vec3 p; vec2 g; };                    // where a corner stands, and where in its sheet that is (in squares; on the rings: ring, column): one beside a crest has gone to stand on it (make.glsl)
vec2 gone(int n) { return vec2(ivec2(n % 64, n / 64) - 31) / 62.0; }

// k: only every so manyth corner is used
Corner corner(int which, ivec2 c, int k) {
	Corner o; o.g = vec2(c);
	if (which < 2) {
		c = min(c, ivec2(1024)); vec4 w = which == 0 ? u_win0 : u_win1; vec2 h = which == 0 ? texelFetch(u_sheet0, c, 0).xy : texelFetch(u_sheet1, c, 0).xy; o.p = vec3(w.xy + vec2(c) * w.z, h.x);
		if (which == 1) { o.p.z = mix(h.x, h.y, ss(1.0, 0.2, inside(u_mid, o.p.xy))); }                      // (towards the edge its ripples end)
	} else if (which < 6) {                                                            // the wide sheets: under the finer one inside it each goes down a little, then well out of the way
		int l = which - 2; vec4 w = u_wide_win[l]; vec4 h = texelFetch(u_wide_h, ivec3(k < 4 || u_plain ? c.x : c.x < 1024 ? c.x + 1 : 1023, c.y, int(u_wide_mid[l].w + 0.5)), 0); int n = int(h.w + 0.5);
		if (!u_plain) { o.g += gone(k == 1 ? n % 4096 : n / 4096) * float(k); } o.p = vec3(w.xy + o.g * w.z, k == 1 || u_plain ? h.x : h.z);
		if (l == 0) { float i = inside(u_mid, o.p.xy); o.p.z -= 0.02 * ss(0.0, 0.3, i) + 0.5 * ss(0.5, 1.2, i); }
		else { float i = inside(u_wide_mid[l - 1].xyz, o.p.xy) / w.z; o.p.z -= w.z * (0.16 * ss(4.0, 6.7, i) + 4.1 * ss(8.0, 15.0, i)); }
	} else {
		ivec2 at = ivec2(c.y % 3904, c.x); float h;
		if (k == 1 || u_plain) { h = texelFetch(u_rings, at, 0).x; } else { vec4 t = texelFetch(u_rings_c, at / 2, 0); h = k == 2 ? t.x : t.z; o.g += gone(int((k == 2 ? t.y : t.w) + 0.5)).yx * float(k); }
		int j = min(int(o.g.x), 1343); float r = mix(radius(j), radius(j + 1), o.g.x - float(j)); float a = 6.28318530718 * o.g.y / 3904.0; o.p = vec3(r * cos(a), r * sin(a), h);
		if (u_wide_mid[3].z > 0.0) { float i = inside(u_wide_mid[3].xyz, o.p.xy); o.p.z -= 0.3 * ss(20.0, 24.0, i) + 10.0 * ss(30.0, 40.0, i); }
		else { float i = inside(u_mid, o.p.xy); o.p.z -= 0.06 * ss(0.0, 0.5, i) + 1.5 * ss(1.2, 2.6, i); }
	}
	return o;
}

// where a corner of the full net lies on a coarser one (whose triangles share the edge from the first to the last corner of a square)
Corner on_net(int which, ivec2 c, int k) {
	ivec2 a = c - (c & ivec2(k - 1)); if (a == c) { return corner(which, c, k); }
	vec2 f = vec2(c - a) / float(k); bool x = f.x > f.y; if (!x) { f = f.yx; }
	Corner o = corner(which, a, k); Corner m = corner(which, a + (x ? ivec2(k, 0) : ivec2(0, k)), k); Corner e = corner(which, a + ivec2(k), k); o.p += f.x * (m.p - o.p) + f.y * (e.p - m.p); o.g += f.x * (m.g - o.g) + f.y * (e.g - m.g); return o;
}

void vertex() {
	ivec2 c = ivec2(u_tile.xy + 0.5) + ivec2(VERTEX.xz + 0.5); int which = int(u_tile.z + 0.5); vec3 lens = vec3(CAMERA_POSITION_WORLD.x, -CAMERA_POSITION_WORLD.z, u_few * PROJECTION_MATRIX[0][0]); vec2 p; float square;
	if (which < 6) { vec4 w = u_win0; if (which == 1) { w = u_win1; } else if (which > 1) { w = u_wide_win[which - 2]; } p = w.xy + vec2(c) * w.z; square = w.z; square_ = w.z; }
	else { float r = radius(c.x); float a = 6.28318530718 * float(c.y) / 3904.0; p = r * vec2(cos(a), sin(a)); square = max(r, 60.0) * 0.0016094; square_ = r * (r < 420.0 ? 0.0034 : 0.0057); }      // (how wide they are; further in they are as good as this, for their length)
	float few = fewer(p, square, lens, which == 0 ? vec2(1.0, u_waves) : which == 1 ? vec2(u_waves) : vec2(1.0));
	if (which == 0) { float t = ss(0.86, 0.97, 1.0 - inside(vec3(u_mid.xy, 0.5 * u_mid.z), p) / (0.5 * u_mid.z)); if (t > 0.0) { few = max(few, t * (1.0 + fewer(p, u_win1.z, lens, vec2(u_waves)))); } }      // towards its edge the fine sheet lies down on the corners of the wider one
	int i = int(few); Corner o = on_net(which, c, 1 << i); float t = few - float(i); if (t > 0.0) { Corner q = on_net(which, c, 2 << i); o.p = mix(o.p, q.p, t); o.g = mix(o.g, q.g, t); }
	edge_ = which == 0 ? 0.0 : which == 1 ? ss(1.0, 0.2, inside(u_mid, p)) : 1.0; square_ *= max(few, 1.0); grid_ = o.g; wp = from_film(o.p); VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}

// how the ground faces at a point of the picture: looked up as finely as it was drawn up, however few corners the piece has. With ripples (x, y) | bare (x, y)
vec4 facing(vec2 p) {
	int which = int(u_tile.z + 0.5); vec4 n;
	if (which == 0) {
		n = textureLod(u_sheet0_n, (grid_ + 0.5) / 1025.0, 0.0); float t = ss(0.86, 0.97, max(abs(p.x - u_mid.x), abs(p.y - u_mid.y)) / (u_win0.w * u_win0.z * 0.5));
		if (t > 0.0) { n = mix(n, textureLod(u_sheet1_n, ((p - u_win1.xy) / u_win1.z + 0.5) / 1025.0, 0.0), t); }
	} else if (which == 1) { n = textureLod(u_sheet1_n, (grid_ + 0.5) / 1025.0, 0.0); n.xy = mix(n.xy, n.zw, edge_); }
	else if (which < 6) { n = textureLod(u_wide_n, vec3((grid_ + 0.5) / 1025.0, floor(u_wide_mid[which - 2].w + 0.5)), 0.0); n = u_plain ? n.xyxy : n.zwzw; }
	else { n = textureLod(u_rings_n, vec2((grid_.y + 0.5) / 3904.0, (grid_.x + 0.5) / 1345.0), 0.0).xyxy; }
	return n;
}

vec3 around(vec3 p, vec3 n, vec2 bare) {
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

// how the ground faces at a place beyond the fine sheets (on the rings: at the corner nearest to it)
vec3 far_facing(vec2 q) {
	for (int l = 0; l < 4; l++) {
		if (inside(u_wide_mid[l].xyz, q) > 5.0 * u_wide_win[l].z) {
			vec2 g = (q - u_wide_win[l].xy) / u_wide_win[l].z; ivec3 i = ivec3(ivec2(floor(g)), int(u_wide_mid[l].w + 0.5)); g -= vec2(i.xy); ivec2 o = ivec2(0, 1);
			vec4 e = mix(mix(texelFetch(u_wide_n, i, 0), texelFetch(u_wide_n, i + o.yxx, 0), g.x), mix(texelFetch(u_wide_n, i + o.xyx, 0), texelFetch(u_wide_n, i + o.yyx, 0), g.x), g.y); vec2 m = u_plain ? e.xy : e.zw; return vec3(m, sqrt(max(1.0 - dot(m, m), 0.0)));
		}
	}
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
	float wet = 0.0; if (u_pond.w > 0.0 && length(p.xy - u_pond.xy) < u_pond.w + 3.0) { wet = 1.0 - ss(0.012, 0.115, p.z - u_pond.z + 0.05 * (fbm(p * 1.1, 4, 0.55, px * 1.1) - 0.5)); c = mix(c, c * vec3(0.40, 0.37, 0.37) * mix(0.85, 1.12, n2), wet); }           // the bank drinks: dark, and a little shiny
	float k = fall(length(p - hero)); c *= k;
	vec4 fc = facing(p.xy); vec3 nf = normalize(vec3(fc.xy, sqrt(max(1.0 - dot(fc.xy, fc.xy), 0.0)))); vec3 n = (VIEW_MATRIX * vec4(from_film(nf), 0.0)).xyz;
	vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	if (edge_ >= 1.0 && d > 30.0) {                                                // the squares round a far crest off and cut it a little low here and there, and a sliver of what lies behind shows: it takes the light of the near face, as the sharp crest itself would
		vec2 to = normalize(vf.xy + vec2(1e-6)) * max(square_ * 1.32, px); float own = max(0.02, 2.5 * dot(nf, vf)); vec3 best = nf; float more = 0.0;
		for (int i = 1; i < 4; i++) { vec3 m = far_facing(p.xy + to * float(i)); float q = dot(m, vf) - own; if (q > more) { more = q; best = m; } }
		if (more > 0.0) { nf = normalize(mix(nf, best, ss(0.0, 0.08, more))); n = (VIEW_MATRIX * vec4(from_film(nf), 0.0)).xyz; }
	}
	float nv = max(dot(n, VIEW), 0.0); vec3 amb = u_place_as.z > 0.0 ? place_light(p, nf, FRAGCOORD.xy) * u_sky : around(p, nf, fc.zw); vec2 hq = (p.xy - u_patch.xy) / u_patch.z; float he = max(abs(hq.x), abs(hq.y));
	if (he < 1.0) { amb *= mix(clamp(textureLod(u_his_shade, p.xy / (2.0 * u_patch.z), 0.0).rgb, vec3(0.0), vec3(1.2)), vec3(1.0), ss(0.75, 1.0, he)); }
	for (int i = 0; i < u_inks; i++) { vec3 m = u_ink[i].xyz - p; float q = max(dot(m, m), u_ink[i].w * u_ink[i].w); amb *= 1.0 - 0.85 * clamp((dot(m, nf) + 0.3 * u_ink[i].w) / sqrt(q), 0.0, 1.0) * u_ink[i].w * u_ink[i].w / q; }
	float far_ = (1.0 - exp(-max(-VERTEX.z * length(VIEW / VIEW.z) - 25.0, 0.0) / 720.0)) * u_air;
	// close by, as the film's own sand measures lamp by lamp: a little more of its colour, less velvet
	float near = 1.0 / (1.0 + (d / 2.4) * (d / 2.4)); vec2 so_; vec4 T = table(nv, near, so_); T.xy *= mix(vec2(1.0), vec2(1.06, 0.77), ss(0.03, 0.30, near)); float fr = 1.0 - far_; float fk = k * fr; float f0 = 0.0176 * k;
	vec3 glo = amb * vec3(0.96, 0.88, 0.81) * mirrored(nv, 0.67, f0) * 1.4 * fr; vec3 dif = amb * (so_.x + 0.10 * so_.y / max(c / k, vec3(0.05))) * c * fr; vec3 open_ = reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)));
	T.y *= 1.0 - 0.8 * wet; if (wet > 0.0) { vec3 rf = reflect(-vf, nf); glo += wet * sky_light(normalize(rf + 0.35 * nf)) * u_sky * mirrored(nv, 0.30, 0.022) * fr; for (int i = 0; i < 3; i++) { if (u_lamp_c[i].x + u_lamp_c[i].z > 1e-6) { vec3 l; vec3 e = lamp_to(i, p, l); glo += wet * e * open_[i] * fr * ggx(nf, vf, l, 0.22, 0.022); } } }
	bool out_ = u_close && (abs(p.x) > 13.0 || p.y < -13.2 || p.y > 6.0);
	for (int i = 0; i < 3; i++) {
		if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; }
		vec3 l; vec3 irr = lamp_to(i, p, l) * open_[i]; if (out_) { irr = u_far_c[i] * (i == 0 ? 1.0 : open_[i]); if (i == 0) { l = u_far_moon; } }
		dif += irr * (T.x * rough_diffuse(nf, vf, l, 0.85, c) * c * fr + fk * 0.10 * T.y * velvet(nf, vf, l, T.z, T.w)); glo += irr * fr * ggx(nf, vf, l, 0.67, f0);
		if (i > 0 && !u_close) {                                                           // the train hangs 420 m away, as in the film, and its film kept a fifth of such rare glints in the sand
			l = to_film(CAMERA_POSITION_WORLD) + 420.0 * u_tail_d[i - 1] - p; float q = dot(l, l); l /= sqrt(q); glo += u_tail_c[i - 1] * (0.2 * 176400.0 / q * abs(dot(l, u_tail_d[i - 1]))) * open_[i] * fr * ggx(nf, vf, l, 0.67, f0);
		}
	}
	if (u_fires > 0) { dif += fires(p, nf) * c * fr; }
	ALBEDO = film_dbg == 0 ? dif + glo + u_haze * far_ : film_dbg == 1 ? c * fr : film_dbg == 2 ? dif : film_dbg == 3 ? glo : film_dbg == 5 ? nf * 0.5 + 0.5 : film_dbg == 6 ? open_ : film_dbg == 4 ? vec3(k) : vec3(0.0);
}
