#[compute]
#version 450
// Draws the desert up on the graphics card. what 0: rings out to the horizon, bare shape | 1: how those face | 2: a fine sheet round him (with ripples | bare)
// 3: how it faces (with ripples x, y | bare x, y) | 6, 7: a wide sheet, bare | 4: one footprint pressed into a sheet | 5: a trough from a.xy to a.zw, b: width, depth, how high the sand lies beside it, 1 if it goes on from the last one
layout(local_size_x = 8, local_size_y = 8) in;
#include "land.glslinc"
layout(set = 1, binding = 0, r32f) uniform restrict image2D far_h;
layout(set = 1, binding = 1, rg16f) uniform restrict writeonly image2D far_n;
layout(set = 1, binding = 2, rgba32f) uniform restrict image2D near_h;              // (two numbers would do, but Apple's Metal reads and writes one picture only with one or four)
layout(set = 1, binding = 3, rgba16f) uniform restrict writeonly image2D near_n;
layout(push_constant, std430) uniform Push { ivec4 at; vec4 win; vec4 a; vec4 b; int what; int size; int p0; int p1; } pc;       // at: first column, first row, columns, rows; win: corner x, y, cell

vec3 ring_point(ivec2 c) { c.x = (c.x + COLS) % COLS; float a = TAU * float(c.x) / float(COLS); float r = radius[c.y]; return vec3(r * cos(a), r * sin(a), imageLoad(far_h, c).x); }

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy); if (any(greaterThanEqual(q, pc.at.zw))) { return; }
	q += pc.at.xy;
	if (pc.what == 0) {
		if (q.x >= COLS || q.y >= RINGS) { return; }
		float a = TAU * float(q.x) / float(COLS); float r = radius[q.y]; vec2 d = vec2(cos(a), sin(a)); float z = base(r * d.x, r * d.y);
		if (r > 38.0) {                                                              // a crest between two rings would break into teeth: every ring takes the highest ground of its own strip
			float w = 0.5 * (radius[min(q.y + 1, RINGS - 1)] - radius[q.y - 1]);
			for (int i = 0; i < 9; i++) { if (i == 4) { continue; } float s = r + w * (float(i) / 8.0 - 0.5); z = max(z, base(s * d.x, s * d.y)); }
		}
		vec2 p = r * d; vec2 g = vec2((p.x + 14.0) / 7.0, (p.y + 303.0) / 13.0); g *= g; float w = exp(-g.x * g.x - g.y * g.y);
		if (w > 0.01) { float m = 0.0; const float o[6] = float[6](-15.0, -12.0, -9.0, 9.0, 12.0, 15.0); for (int i = 0; i < 6; i++) { m += base(p.x + o[i], p.y) / 6.0; } z = mix(z, m, w); }          // one gully that caught the moon like a post
		imageStore(far_h, q, vec4(z));
	} else if (pc.what == 1) {
		if (q.x >= COLS || q.y >= RINGS) { return; }
		vec3 u = ring_point(q + ivec2(1, 0)) - ring_point(q - ivec2(1, 0)); vec3 v = ring_point(ivec2(q.x, min(q.y + 1, RINGS - 1))) - ring_point(ivec2(q.x, max(q.y - 1, 0))); vec3 n = cross(v, u); if (q.y < 2) { n = vec3(0.0, 0.0, 1.0); }
		n = normalize(n * (n.z < 0.0 ? -1.0 : 1.0)); imageStore(far_n, q, vec4(n.xy, 0.0, 0.0));
	} else if (pc.what == 2) {
		if (any(greaterThanEqual(q, ivec2(pc.size)))) { return; }
		vec2 p = pc.win.xy + vec2(q) * pc.win.z; float z = base(p.x, p.y); imageStore(near_h, q, vec4(fine(p.x, p.y, z), z, 0.0, 0.0));
	} else if (pc.what == 6) {
		if (any(greaterThanEqual(q, ivec2(pc.size)))) { return; }
		vec2 p = pc.win.xy + vec2(q) * pc.win.z; float z = base(p.x, p.y); imageStore(near_h, q, vec4(z, z, z, 0.0));
	} else if (pc.what == 7) {                                                       // a crest that runs through a square would be cut low, and show teeth: a corner beside it takes the highest ground close by (x: every corner is used; z: every second one)
		if (any(greaterThanEqual(q, ivec2(pc.size)))) { return; }
		float w = pc.win.z; float z = imageLoad(near_h, q).y; vec2 p = pc.win.xy + vec2(q) * w; vec2 h = vec2(z);
		for (int s = 0; s < 2; s++) {
			ivec2 a = max(q - 1 - s, ivec2(0)); ivec2 b = min(q + 1 + s, ivec2(pc.size - 1)); float r = w * float(1 + s);
			vec2 bend = (2.0 * z - vec2(imageLoad(near_h, ivec2(a.x, q.y)).y, imageLoad(near_h, ivec2(q.x, a.y)).y) - vec2(imageLoad(near_h, ivec2(b.x, q.y)).y, imageLoad(near_h, ivec2(q.x, b.y)).y)) / r; float e = ss(0.12, 0.40, max(bend.x, bend.y));
			if (e > 0.0) { float top = z; for (int i = 0; i < 8; i++) { float k = 0.78539816 * float(i); top = max(top, base(p.x + 0.5 * r * cos(k), p.y + 0.5 * r * sin(k))); } h[s] = mix(z, top, e); }
		}
		imageStore(near_h, q, vec4(h.x, z, h.y, 0.0));
	} else if (pc.what == 3) {
		if (any(greaterThanEqual(q, ivec2(pc.size))) || any(lessThan(q, ivec2(0)))) { return; }
		ivec2 a = max(q - 1, ivec2(0)); ivec2 b = min(q + 1, ivec2(pc.size - 1)); vec2 w = vec2(b - a) * pc.win.z;
		vec2 x = (imageLoad(near_h, ivec2(b.x, q.y)).xy - imageLoad(near_h, ivec2(a.x, q.y)).xy) / w.x; vec2 y = (imageLoad(near_h, ivec2(q.x, b.y)).xy - imageLoad(near_h, ivec2(q.x, a.y)).xy) / w.y;
		vec3 f = normalize(vec3(-x.x, -y.x, 1.0)); vec3 g = normalize(vec3(-x.y, -y.y, 1.0)); imageStore(near_n, q, vec4(f.xy, g.xy));
	} else {
		if (any(greaterThanEqual(q, ivec2(pc.size))) || any(lessThan(q, ivec2(0)))) { return; }
		vec2 p = pc.win.xy + vec2(q) * pc.win.z; vec4 h = imageLoad(near_h, q);
		if (pc.what == 4) { h.x += print_(p, pc.a, pc.b); }
		else {                                                                         // (where he rolled, slid or landed: the ripples are gone in it, and going over it twice does not make it deeper)
			vec2 e = pc.a.zw - pc.a.xy; float t = dot(p - pc.a.xy, e) / max(dot(e, e), 1e-9); if (pc.b.w > 0.5 && t < 0.0) { return; }          // (a piece that goes on from the last one leaves what lies behind it alone: its own round end would heap up sand across the track, piece after piece, like a rope)
			t = clamp(t, 0.0, 1.0); float d = length(p - pc.a.xy - e * t) / (0.5 * pc.b.x);
			// (its sides rise gently out over the ripples: cut off straight, every crest and every valley of them would end in a dark step, like the rungs of a ladder)
			if (d < 1.8) { float i = max(1.0 - d * d, 0.0); float o = max(d - 0.55, 0.0); h.x = min(h.x, h.y - pc.b.y * i * i + 0.020 * o * o); }
			float r = (d - 1.14) / 0.17; if (pc.b.z > 0.0 && d > 0.8 && d < 1.8) { h.x = max(h.x, h.y + pc.b.z * exp(-r * r) - 0.006 * r * r); }
		}
		imageStore(near_h, q, h);
	}
}
