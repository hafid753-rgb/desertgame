shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
// The jinn: ink that has stood up. Nothing but strokes of a loaded brush laid round its limbs, each with the marks of the bristles in it, ragged and dry where it
// ends; a cloak of strokes that hang and blow; long ones that sweep round it. The ink is wet: it is black, but moon and meteors run along the bristle marks.

uniform highp sampler2D u_tubes : filter_nearest, repeat_disable;     // its limbs, nine rings each: middle, half width | across | front to back, half depth. Twice: this picture and the last
uniform highp sampler2D u_paths : filter_nearest, repeat_disable;     // strokes that hang, sweep or fly, twenty points each: place, half width | which way it faces, how much ink. Twice
uniform vec4 u_state0 = vec4(1.0, 0.0, 0.0, 0.0);                     // how far it has drawn itself, how hard it was struck, how far it is torn apart, seconds
uniform vec4 u_state1 = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec3 u_from = vec3(0.0);                                      // the sand it rises from (film axes, metres)
uniform vec3 u_blow = vec3(0.0);                                      // which way the blow that ended it went
uniform vec3 u_wind = vec3(1.0, 0.7, 0.1);
uniform float u_size = 1.0;
uniform float u_turn = 0.0;                                           // counts pictures
uniform float u_wet = 1.0;
uniform float u_thin = 1.0;                                           // less where it stands between the lens and him
const int ROWS = 9; const int POINTS = 20; const int HANG = 26; const int LINKS = 10;      // (as in live/film_jinn.gd)
varying vec4 ink_;                                                     // across (-1..1), metres along, share of its way, its number
varying vec4 ink2_;                                                    // half width, how high it stands off, how much ink, what it is (0 stroke, 1 what is under them, 2 free)
varying float torn_;

struct Ring { vec3 c; vec3 x; vec3 y; vec2 r; };

vec4 smooth4(float u) { return vec4(-0.5 * u + u * u - 0.5 * u * u * u, 1.0 - 2.5 * u * u + 1.5 * u * u * u, 0.5 * u + 2.0 * u * u - 1.5 * u * u * u, -0.5 * u * u + 0.5 * u * u * u); }
vec4 speed4(float u) { return vec4(-0.5 + 2.0 * u - 1.5 * u * u, -5.0 * u + 4.5 * u * u, 0.5 + 4.0 * u - 4.5 * u * u, -u + 1.5 * u * u); }

Ring ring(int tube, float t, int now) {
	float f = clamp(t, 0.0, 1.0) * float(ROWS - 1); int i = min(int(f), ROWS - 2); vec4 w = smooth4(f - float(i)); Ring g; g.c = vec3(0.0); g.x = vec3(0.0); g.y = vec3(0.0); g.r = vec2(0.0);
	for (int k = 0; k < 4; k++) { int q = tube * ROWS + clamp(i + k - 1, 0, ROWS - 1); vec4 a = texelFetch(u_tubes, ivec2(now * 3, q), 0); vec4 b = texelFetch(u_tubes, ivec2(now * 3 + 1, q), 0); vec4 c = texelFetch(u_tubes, ivec2(now * 3 + 2, q), 0); g.c += a.xyz * w[k]; g.x += b.xyz * w[k]; g.y += c.xyz * w[k]; g.r += vec2(a.w, c.w) * w[k]; }
	g.x = normalize(g.x); g.y = normalize(g.y); g.r = max(g.r, vec2(0.002)); return g;
}

void vertex() {
	int now = MODEL_MATRIX[3].x > 0.0 ? 0 : 1; vec4 st = now == 0 ? u_state0 : u_state1; int kind = int(CUSTOM1.w + 0.5); float u = UV.x; float id = CUSTOM0.z; float v = CUSTOM0.w; float hw = CUSTOM1.x; float late = CUSTOM1.z; float dens = 1.0; vec3 p; vec3 n; float gone = 0.0;
	if (kind < 2) {
		float a = CUSTOM0.x; float t = UV2.y; float lift = CUSTOM0.y; Ring g = ring(int(UV2.x + 0.5), t, now);
		float peel = kind == 1 ? 0.0 : ss(0.55, 1.0, v); float tr = sin(st.w * (5.0 + 3.0 * id) + id * 40.0 + v * 4.0);                          // free ends stand off and tremble
		lift += u_size * (peel * (0.014 + 0.012 * tr) + st.y * (kind == 1 ? 0.0 : 1.0) * (0.03 + 0.09 * fract(id * 7.31)) * (0.55 + 0.45 * sin(st.w * 37.0 + id * 90.0 + t * 9.0)));
		vec2 cs = vec2(cos(a), sin(a)); n = normalize(g.x * (cs.x / g.r.x) + g.y * (cs.y / g.r.y)); p = g.c + g.x * (cs.x * g.r.x) + g.y * (cs.y * g.r.y) + n * lift; p += u_wind * (peel * 0.010 * u_size * (1.0 + 0.6 * tr));
		if (st.x < 1.0) {                                                    // it draws itself: strokes sweep up off the sand and lay themselves round limbs that are not there yet
			float h = clamp((p.z - u_from.z) / (1.75 * u_size), 0.0, 1.0); float e = ss(0.0, 1.0, st.x * 2.1 - 1.1 * (0.75 * h + 0.25 * id));
			if (kind == 1) { p = mix(g.c, p, ss(0.75, 1.0, e)); } else {
				float w = id * 6.2832 + v * 2.4 - st.w * 4.6; float R = u_size * (0.16 + 0.62 * fract(id * 3.71)) * (1.0 - 0.45 * e) * (0.55 + 0.45 * ss(0.0, 0.25, st.x)); float z = u_size * (0.02 + (0.10 + 1.2 * fract(id * 5.13)) * st.x * (0.4 + 0.9 * v));
				vec3 q = u_from + vec3(cos(w) * R, sin(w) * R, z + u * hw * 0.8); vec3 m = vec3(cos(w), sin(w), 0.35); p = mix(q, p, e); n = normalize(mix(m, n, e)); hw *= mix(1.0 + 0.8 * id, 1.0, e);
			}
			dens = ss(-0.02, 0.14, st.x - 0.25 * late * v);
		}
		if (st.z > 0.0) {                                                    // torn: every stroke lets go in its own time and goes with the blow and the wind
			float e = clamp(st.z * 1.45 - 0.45 * late, 0.0, 1.0); gone = e; float q = e * e; if (kind == 1) { p = mix(p, g.c + u_blow * 0.2, ss(0.0, 0.30, st.z)); } else {
				vec3 c = vec3(sin(p.z * 5.0 + st.w * 3.0 + id * 9.0), sin(p.x * 6.0 - st.w * 2.6 + id * 17.0), cos(p.y * 5.5 + st.w * 2.2 + id * 31.0)); p += (u_blow * (0.35 + 0.9 * id) + u_wind * (0.5 + 0.5 * fract(id * 9.7)) + n * 0.45 + vec3(0.0, 0.0, 0.5 * fract(id * 5.7) - 0.05)) * (q * u_size) + c * (0.16 * q * u_size); n = normalize(n + c * e);
			}
		}
	} else {
		int pts = int(UV2.x + 0.5) < HANG ? LINKS : POINTS; float f = clamp(UV2.y, 0.0, 1.0) * float(pts - 1); int i = min(int(f), pts - 2); vec4 w = smooth4(f - float(i)); vec4 s = speed4(f - float(i)); int q = int(UV2.x + 0.5); vec3 c = vec3(0.0); vec3 tn = vec3(0.0); vec3 fc = vec3(0.0); hw = 0.0; dens = 0.0;
		for (int k = 0; k < 4; k++) { int j = clamp(i + k - 1, 0, pts - 1) * 2 + now * POINTS * 2; vec4 a = texelFetch(u_paths, ivec2(j, q), 0); vec4 b = texelFetch(u_paths, ivec2(j + 1, q), 0); c += a.xyz * w[k]; tn += a.xyz * s[k]; hw += a.w * w[k]; fc += b.xyz * w[k]; dens += b.w * w[k]; }
		hw = max(hw, 0.0); tn = normalize(tn + vec3(1e-7)); vec3 sd = cross(tn, fc); float l = length(sd); sd = l > 1e-4 ? sd / l : normalize(cross(tn, vec3(0.3, 0.9, 0.1))); n = normalize(cross(sd, tn)); p = c + sd * (u * hw) - n * (hw * 0.28 * u * u);       // (a stroke is a little hollow, like a leaf)
	}
	ink_ = vec4(u, UV.y, v, id); ink2_ = vec4(hw, CUSTOM1.y, clamp(dens, 0.0, 1.0), CUSTOM1.w); torn_ = gone; VERTEX = (VIEW_MATRIX * vec4(from_film(p), 1.0)).xyz; NORMAL = (VIEW_MATRIX * vec4(from_film(n), 0.0)).xyz;
}

vec3 raised(vec3 n, vec3 vtx, float h, float most) {                   // a relief, pressed into the surface by how it changes from pixel to pixel
	vec3 px = dFdx(vtx); vec3 py = dFdy(vtx); vec3 r1 = cross(py, n); vec3 r2 = cross(n, px); float det = dot(px, r1); if (abs(det) < 1e-20) { return n; }
	vec3 g = (dFdx(h) * r1 + dFdy(h) * r2) / det; return normalize(n - g * min(1.0, most / max(length(g), 1e-6)));
}

void fragment() {
	int kind = int(ink2_.w + 0.5); float u = ink_.x; float m = ink_.y; float v = ink_.z; float id = ink_.w; float hw = max(ink2_.x, 1e-4); float px = max(length(vec2(dFdx(u), dFdy(u))), 1e-4); float cover = 1.0; float wash = 0.0; float h;
	float w = kind == 1 ? 6.0 : clamp(hw / (0.0075 * u_size), 1.8, 11.0); float m1 = m / u_size;                             // how many bristles lie side by side; no two as thick or as wet as each other
	float uw = u + 0.16 * sin(u * 5.3 + id * 71.0) + 0.05 * sin(m1 * 7.0 + id * 33.0); float b1 = snoise(vec3(uw * w * 0.45 + id * 57.0, m1 * 1.7, id * 31.7)); float k2 = 1.0 - ss(0.22, 0.75, px * w * 1.7); float b2 = k2 > 0.0 ? snoise(vec3(uw * w * 1.7 + id * 91.0, m1 * 2.6, id * 13.3 + 7.0)) * k2 : 0.0;
	float br = snoise(vec3(u * 2.0 + id * 19.0, m1 * 9.0, id * 47.0)); float streak = ss(0.05, 0.75, 0.75 * b2 + 0.55 * b1 + 0.20 * br); h = ink2_.y * (1.0 - u * u) + u_size * (0.0030 * b1 + 0.0024 * b2);
	if (kind != 1) {
		float e = 1.0 - abs(u) + 0.20 * b1 + 0.16 * b2 + 0.07 * br - 0.05; cover = ss(0.0, max(0.09, px * 1.6), e);          // its edge, frayed by the bristles
		float dry = ss(0.18, 1.0, v); cover *= ss(-0.10, 0.14, 0.95 * b2 + 0.60 * b1 + 0.30 * br + 1.20 - 1.85 * dry * (0.70 + 0.5 * id)); if (v < 0.06) { cover *= ss(0.0, 0.06, v + 0.05 * b1); }       // and the brush runs dry
		wash = kind == 2 ? ss(0.25, 1.0, v) * 0.55 + 0.45 * (1.0 - ink2_.z) : 0.25 * dry; cover *= mix(1.0, 0.62, wash) * (kind == 2 ? ink2_.z : 1.0);
		if (torn_ > 0.0) { cover *= ss(-0.12, 0.12, v * 0.55 + 0.30 * b1 + 0.55 - 1.5 * torn_) ; wash = max(wash, torn_ * 0.7); }
	}
	cover *= ink2_.z * u_thin * ss(1.0, 2.9, -VERTEX.z); float r = grain_(uvec3(uvec2(FRAGCOORD.xy), uint(u_turn + 0.5)));
	{ float a = exp2(floor(log2(max(length(vec2(dFdx(u * hw), dFdy(u * hw))), 1e-5) * 1.5))); r = r * 0.22 + 0.78 * bristle(vec2(u * hw, m), vec2(a, a * 22.0), uint(id * 9973.0) + 31u); } if (cover <= r * 0.98 + 0.01) { discard; }                       // (and a little of it changes from picture to picture, so that a few of them together are soft)
	vec3 n = normalize(NORMAL); if (dot(n, VIEW) < 0.0) { n = -n; h = -h; } n = raised(n, VERTEX, h, 1.1); if (dot(n, VIEW) < 0.03) { n = normalize(n + VIEW * (0.03 - dot(n, VIEW))); }
	vec3 nf = to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz); vec3 vf = to_film((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); float nv = max(dot(nf, vf), 0.02); vec3 open_ = reached(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)));
	vec3 alb = mix(vec3(0.0075, 0.0072, 0.0095), vec3(0.062, 0.060, 0.070), wash); alb = mix(alb, vec3(0.088, 0.086, 0.096), streak * (0.20 + 0.75 * fract(id * 6.7)));       // where the brush was dry the ink is grey
	float ro = clamp(0.44 - 0.16 * b1 + 0.10 * br, 0.26, 0.66) + 0.14 * wash + 0.12 * streak; float al = ro * ro; { vec3 a = dFdx(n); vec3 b = dFdy(n); al = sqrt(clamp(al * al + min(0.5 * (dot(a, a) + dot(b, b)), 0.20), 0.0, 1.0)); }           // (what turns within a pixel shines as wide as it turns, not as a hard square)
	const float F0 = 0.042; float wet = u_wet * (1.0 - 0.6 * wash) * mix(0.16, 1.0, ss(-0.25, 0.45, b1 + 0.5 * br)) * (1.0 - 0.65 * streak); if (kind == 2) { wet *= mix(0.25, 1.0, ink2_.z * (1.0 - torn_)); }
	vec3 col = alb * sky_light(nf) + wet * mirrored(nv, al, F0) * sky_light(reflect(-vf, nf));
	for (int i = 0; i < 3; i++) {
		if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; }
		vec3 l = u_lamp_d[i]; col += u_lamp_c[i] * open_[i] * (alb * rough_diffuse(nf, vf, l, 0.5, alb) + wet * ggx(nf, vf, l, al, F0) + alb * (wash * 0.9 * max(-dot(nf, l), 0.0) / PI));
		if (i > 0) { col += u_tail_c[i - 1] * (open_[i] * wet * ggx(nf, vf, u_tail_d[i - 1], al, F0)); }
	}
	{ float y = max(col.r, max(col.g, col.b)); float top = kind == 2 ? 0.07 : 0.15; float k = kind == 2 ? 9.0 : 4.0; if (y > top) { col *= (top + (y - top) / (1.0 + (y - top) * k)) / y; } }              // (white is white: were it any brighter, a quick movement would draw it out into dots)
	ALBEDO = film_dbg == 0 ? col : film_dbg == 1 ? alb : film_dbg == 5 ? nf * 0.5 + 0.5 : film_dbg == 6 ? open_ : film_dbg == 3 ? col : vec3(0.0);
}
