#[versions]

film = "";
place = "#define PLACE";
wide = "#define PLACE\n#define WIDE";

#[compute]
#version 450
#VERSION_DEFINES
// Draws the desert up on the graphics card. what 0: rings out to the horizon, bare shape | 1: how those face | 9: their corners beside crests | 2: a fine sheet round him (with ripples | bare)
// 3: how it faces (with ripples x, y | bare x, y) | 6: a wide sheet, bare | 7: its corners beside crests | 4: one footprint pressed into a sheet | 5: a trough from a.xy to a.zw, b: width, depth, how high the sand lies beside it, 1 if it goes on from the last one
// 10: what was changed apart comes back into its sheet
// 8: a piece of the trail of the sword that glides above the sand, from a.xy to a.zw (nearer to him), b: width, depth, how much lies heaped up beside it, how far behind him the piece ends; p0: how far from where the trail begins it begins (mm)
layout(local_size_x = 8, local_size_y = 8) in;
#include "land.glslinc"
layout(set = 1, binding = 0, r32f) uniform restrict image2D far_h;
layout(set = 1, binding = 1, rg16f) uniform restrict writeonly image2D far_n;
#if defined(WIDE)                                 // the game's desert has no crest a corner would have to move for: its wide sheets keep one height a point, its fine ones two
#define HEIGHTS r32f
#define FACINGS rg16f
#elif defined(PLACE)
#define HEIGHTS rg32f
#define FACINGS rgba16f
#else
#define HEIGHTS rgba32f
#define FACINGS rgba16f
#endif
layout(set = 1, binding = 2, HEIGHTS) uniform restrict writeonly image2D near_h;    // what is drawn into
layout(set = 1, binding = 3, FACINGS) uniform restrict writeonly image2D near_n;
layout(set = 1, binding = 4, rgba32f) uniform restrict writeonly image2D far_c;     // the rings with every second corner (height, place) and with every fourth (height, place)
layout(set = 1, binding = 5) uniform sampler2D near_was;                               // the sheet as it was (older Apple chips cannot read and write one picture at once)
layout(push_constant, std430) uniform Push { ivec4 at; vec4 win; vec4 a; vec4 b; int what; int size; int p0; int p1; } pc;       // at: first column, first row, columns, rows; win: corner x, y, cell

vec3 ring_point(ivec2 c) { c.x = (c.x + COLS) % COLS; float a = TAU * float(c.x) / float(COLS); float r = radius[c.y]; return vec3(r * cos(a), r * sin(a), imageLoad(far_h, c).x); }

#ifndef PLACE
float ring_base(vec2 p) {
	float z = film_base(p.x, p.y); vec2 g = vec2((p.x + 14.0) / 7.0, (p.y + 303.0) / 13.0); g *= g; float w = exp(-g.x * g.x - g.y * g.y);
	if (w > 0.01) { float m = 0.0; const float o[6] = float[6](-15.0, -12.0, -9.0, 9.0, 12.0, 15.0); for (int i = 0; i < 6; i++) { m += film_base(p.x + o[i], p.y) / 6.0; } z = mix(z, m, w); }          // one gully that caught the moon like a post
	return z;
}
#endif

// A crest that runs through a square is cut low by it, and looks as if it had teeth. So a corner beside a crest is put on it: on the nearest of it within the corner's own block (half
// way to the next corner on each side), and the crest runs from corner to corner. g: a place in the net, in squares (on the rings: column, ring)
#ifndef PLACE
vec2 place(vec2 g) {
	if (pc.what != 9) { return pc.win.xy + g * pc.win.z; }
	g.y = clamp(g.y, 0.0, float(RINGS - 1)); int j = min(int(g.y), RINGS - 2); float r = mix(radius[j], radius[j + 1], g.y - float(j)); float a = TAU * g.x / float(COLS); return r * vec2(cos(a), sin(a));
}
float high(vec2 g) { vec2 p = place(g); return pc.what == 9 ? ring_base(p) : film_base(p.x, p.y); }
#endif
float known(ivec2 c) { return pc.what == 9 ? imageLoad(far_h, ivec2((c.x + COLS) % COLS, c.y)).x : texelFetch(near_was, c, 0).y; }

// k: only every so manyth corner is used. How far the corner goes (-1 to 1: half its block), how high it stands then
#ifdef PLACE                                     // (its heights are one a metre: no crest there is that sharp)
vec3 on_crest(ivec2 c, int k) { return vec3(0.0, 0.0, known(c)); }
#else
vec3 on_crest(ivec2 c, int k) {
	float z = known(c); if (map_at.w > 0.0) { return vec3(0.0, 0.0, z); } float bend = 0.0; vec2 m = place(vec2(c)); ivec2 n = pc.what == 9 ? ivec2(1 << 20, RINGS) : ivec2(pc.size); ivec2 low = pc.what == 9 ? ivec2(-1, 8) : ivec2(0);
	for (int i = 0; i < 2; i++) {
		ivec2 d = i == 0 ? ivec2(k, 0) : ivec2(0, k); if (any(lessThan(c - d, low - (pc.what == 9 && i == 0 ? ivec2(k, 0) : ivec2(0)))) || any(greaterThanEqual(c + d, n))) { continue; }
		bend = max(bend, (2.0 * z - known(c - d) - known(c + d)) * 2.0 / distance(place(vec2(c - d)), place(vec2(c + d))));
	}
	float e = ss(0.12, 0.40, bend); if (e <= 0.0) { return vec3(0.0, 0.0, z); }
	float h2 = 0.5 * float(k); vec3 best = vec3(0.0, 0.0, z); float worth = z; vec2 from = vec2(0.0); float st = 0.6;
	for (int i = 0; i < 40; i++) {                                                 // (a crest is steeper across than along: so what lies farther off counts a little lower)
		vec2 o; if (i < 24) { int j = i < 12 ? i : i + 1; o = vec2(j % 5, j / 5) * 0.5 - 1.0; } else { if ((i & 7) == 0) { from = best.xy; st *= 0.5; } float a = 0.78539816 * float(i & 7); o = clamp(from + st * vec2(cos(a), sin(a)), vec2(-1.0), vec2(1.0)); }
		vec2 g = vec2(c) + o * h2; float h = high(g); float v = h - 0.13 * distance(place(g), m); if (v > worth) { worth = v; best = vec3(o, h); }
	}
	float l = length(best.xy);
	if (l > 0.03) {                                                                // and on, the same way, to the very top
		vec2 d = best.xy / l; from = best.xy;
		for (int i = 1; i <= 8; i++) { vec2 o = from + d * 0.06 * float(i); if (any(greaterThan(abs(o), vec2(1.0)))) { break; } float h = high(vec2(c) + o * h2); if (h > best.z) { best = vec3(o, h); } }
	}
	best.xy = round(best.xy * e * 31.0) / 31.0; return vec3(best.xy, high(vec2(c) + best.xy * h2));
}
#endif
int packed(vec2 o) { ivec2 i = ivec2(round(o * 31.0)) + 31; return i.x + 64 * i.y; }

// These two say what they do to the sand: how flat its ripples get, how much is added, how much of this counts (the ground itself is worked out in one place only, main(): Apple's
// compiler writes everything out where it is used).
// nothing cuts here: the air under the blade blows the ripples flat and hollows the sand out a little. It opens behind him from nothing, its edges are ragged, what it moves lies beside it in low heaps
vec3 glided(vec2 p) {
	vec2 e = pc.a.zw - pc.a.xy; float len = max(length(e), 1e-5); e /= len; vec2 r = p - pc.a.xy; float t = dot(r, e); if (t < 0.0 || t > len + 0.012) { return vec3(0.0); }
	float y = abs(dot(r, vec2(-e.y, e.x))); float s = pc.b.w + len - t; float c = float(pc.p0) * 0.001 + t; float g = (1.0 - exp(-max(s - 0.12, 0.0) / 0.85)) * (1.0 - exp(-c / 0.7));
	float n1 = noise(p.x / 0.31, p.y / 0.31); float n2 = noise(p.x / 0.115 + 5.0, p.y / 0.115); float n3 = noise(p.x / 0.83 - 3.0, p.y / 0.83);
	float d = y / max(0.5 * pc.b.x * (0.45 + 0.55 * g) * (1.0 + 0.20 * n1 + 0.09 * n2 + 0.22 * n3), 1e-3); if (d > 2.7) { return vec3(0.0); }
	float m = 0.90 * g * (1.0 - ss(0.75, 2.1, d)); float heap = (d - 1.45) / 0.46;
	float streak = noise((s * 0.42 + y * 0.91) / 0.040, (s * 0.91 - y * 0.42) / 0.60) * exp(-(d - 0.9) * (d - 0.9) / 0.7);
	float z = -pc.b.y * g * exp(-1.7 * d * d) * (1.0 + 0.30 * n1) + pc.b.z * g * exp(-heap * heap) * clamp(0.40 + 1.0 * noise(p.x / 0.24 + 17.0, p.y / 0.24) + 0.4 * n2, 0.0, 1.5) + 0.0016 * g * streak;
	return vec3(m, z, (1.0 - ss(2.0, 2.7, d)) * min(6.0 * g, 1.0));
}

// (where he rolled, slid or landed: the ripples are gone in it, and going over it twice does not make it deeper)
vec3 trough(vec2 p) {
	vec2 e = pc.a.zw - pc.a.xy; float t = dot(p - pc.a.xy, e) / max(dot(e, e), 1e-9); if (pc.b.w > 0.5 && t < 0.0) { return vec3(0.0); }          // (a piece that goes on from the last one leaves what lies behind it alone: its own round end would heap up sand across the track, piece after piece, like a rope)
	float behind = max(-t, 0.0) * length(e); t = clamp(t, 0.0, 1.0); float n1 = noise(p.x / 0.150 + 3.0, p.y / 0.150); float n2 = noise(p.x / 0.052, p.y / 0.052 - 7.0);
	float d = length(p - pc.a.xy - e * t) / (0.5 * pc.b.x * (1.0 + 0.13 * n1 + 0.05 * n2)); if (d > 2.2) { return vec3(0.0); }
	// (the ripples die away towards it: cut off where its side meets them, every crest and every valley of them would end in a dark step, like the rungs of a ladder)
	float i = max(1.0 - d * d, 0.0); float r = (d - 1.22) / 0.30; float z = -pc.b.y * i * i;
	z += pc.b.z * exp(-r * r) * clamp(0.80 + 0.75 * n1 + 0.45 * n2, 0.10, 1.6) * exp(-behind / (0.4 * pc.b.x)); return vec3(1.0 - ss(0.90, 2.2, d), z, 1.0 - ss(1.5, 2.2, d));
}

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy); if (any(greaterThanEqual(q, pc.at.zw))) { return; }
	q += pc.at.xy;
	if (pc.what == 0) {
		if (q.x >= COLS || q.y >= RINGS) { return; }
		float a = TAU * float(q.x) / float(COLS); vec2 p = radius[q.y] * vec2(cos(a), sin(a));
#ifdef PLACE
		imageStore(far_h, q, vec4(place_land(p.x, p.y)));
#else
		imageStore(far_h, q, vec4(map_at.w > 0.0 ? place_land(p.x, p.y) : ring_base(p)));
#endif
	} else if (pc.what == 9) {
		if (2 * q.x >= COLS || 2 * q.y >= RINGS) { return; }
		vec3 two = on_crest(2 * q, 2); vec3 four = (q.x & 1) + (q.y & 1) == 0 ? on_crest(2 * q, 4) : vec3(0.0); imageStore(far_c, q, vec4(two.z, float(packed(two.xy)), four.z, float(packed(four.xy))));
	} else if (pc.what == 1) {
		if (q.x >= COLS || q.y >= RINGS) { return; }
		vec3 u = ring_point(q + ivec2(1, 0)) - ring_point(q - ivec2(1, 0)); vec3 v = ring_point(ivec2(q.x, min(q.y + 1, RINGS - 1))) - ring_point(ivec2(q.x, max(q.y - 1, 0))); vec3 n = cross(v, u); if (q.y < 2) { n = vec3(0.0, 0.0, 1.0); }
		n = normalize(n * (n.z < 0.0 ? -1.0 : 1.0)); imageStore(far_n, q, vec4(n.xy, 0.0, 0.0));
	} else if (pc.what == 7) {                                                       // x: height with every corner | y: bare height, right here | z: height with every second corner (beside a corner of every fourth: height with those) | w: the places that go with x and z
		if (any(greaterThanEqual(q, ivec2(pc.size)))) { return; }
		vec3 one = on_crest(q, 1); vec3 more = vec3(0.0, 0.0, one.z); int end = pc.size - 1;
		if (((q.x | q.y) & 1) == 0) { more = on_crest(q, 2); } else if ((q.y & 3) == 0 && ((q.x & 3) == 1 || q.x == end - 1)) { more = on_crest(ivec2(q.x == end - 1 ? end : q.x - 1, q.y), 4); }
		imageStore(near_h, q, vec4(one.z, known(q), more.z, float(packed(one.xy) + 4096 * packed(more.xy))));
	} else if (pc.what == 3) {
		if (any(greaterThanEqual(q, ivec2(pc.size))) || any(lessThan(q, ivec2(0)))) { return; }
		ivec2 a = max(q - 1, ivec2(0)); ivec2 b = min(q + 1, ivec2(pc.size - 1)); vec2 w = vec2(b - a) * pc.win.z;
		vec2 x = (texelFetch(near_was, ivec2(b.x, q.y), 0).xy - texelFetch(near_was, ivec2(a.x, q.y), 0).xy) / w.x; vec2 y = (texelFetch(near_was, ivec2(q.x, b.y), 0).xy - texelFetch(near_was, ivec2(q.x, a.y), 0).xy) / w.y;
		vec3 f = normalize(vec3(-x.x, -y.x, 1.0)); vec3 g = normalize(vec3(-x.y, -y.y, 1.0)); imageStore(near_n, q, vec4(f.xy, g.xy));
	} else if (pc.what == 10) {
		if (all(lessThan(q, ivec2(pc.size))) && all(greaterThanEqual(q, ivec2(0)))) { imageStore(near_h, q, texelFetch(near_was, q, 0)); }
	} else {
		if (any(greaterThanEqual(q, ivec2(pc.size))) || any(lessThan(q, ivec2(0)))) { return; }
		vec2 p = pc.win.xy + vec2(q) * pc.win.z; bool anew = pc.what == 2 || pc.what == 6; vec4 h = vec4(0.0); if (anew) { h.xyz = vec3(base(p.x, p.y)); } else { h = texelFetch(near_was, q, 0); }
		if (pc.what == 4) { h.x += print_(p, pc.a, pc.b); } else if (pc.what != 6) {
			vec3 g = pc.what == 8 ? glided(p) : pc.what == 5 ? trough(p) : vec3(0.0, 0.0, 1.0);
			if (g.z > 0.0) { h.x = mix(h.x, mix(fine(p.x, p.y, h.y), h.y, g.x) + g.y, g.z); }
			if (anew) { h.z = 0.0; }
		}
		imageStore(near_h, q, h);
	}
}
