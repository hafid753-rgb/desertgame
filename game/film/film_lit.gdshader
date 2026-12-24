shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
// Somebody lives here: an open door or a window at night. One looks through the thickness of the wall into a small room with an oil lamp in it. There is no room:
// what the eye would meet in it is worked out from where it stands and which way it looks. And (u_flame) the lamp's own flame.
#include "res://game/film/film_common.gdshaderinc"

uniform vec3 u_haze = vec3(0.0016, 0.0027, 0.0050);
uniform float u_burn = 3.2;                 // the lamp in the room, a metre away
instance uniform vec4 u_flame = vec4(0.0);     // a flame by itself: how bright (0: this is an opening); 1: a great one, seen from near: ragged, with a tail
varying vec3 ball; varying vec3 wp; varying vec3 wn; varying vec2 at_; varying vec2 own; varying vec2 wide_;

void vertex() {
	ball = VERTEX; if (u_flame.y > 0.0 && VERTEX.z < 0.0) { VERTEX.xy *= 1.0 + 0.70 * VERTEX.z; VERTEX.z *= 1.7; }
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; at_ = UV; own = UV2; wide_ = COLOR.rg * 4.0;
}

// how far to the inside of a box, and which wall it is
float inside_of(vec3 o, vec3 r, vec3 lo, vec3 hi, out vec3 n) {
	vec3 a = (mix(lo, hi, step(vec3(0.0), r)) - o) / (abs(r) + vec3(1e-6)) * sign(r + vec3(1e-9)); float t = min(a.x, min(a.y, a.z));
	n = t == a.x ? vec3(-sign(r.x), 0.0, 0.0) : t == a.y ? vec3(0.0, -sign(r.y), 0.0) : vec3(0.0, 0.0, -sign(r.z)); return t;
}

void fragment() {
	vec3 to = normalize(wp - CAMERA_POSITION_WORLD); float d = length(VERTEX); float fr = exp(-max(d - 25.0, 0.0) / 720.0); vec3 col;
	if (u_flame.y > 0.0) {                                                      // white only in its heart; tongues of it run back and tear off
		float c = clamp(-dot(normalize(wn), to), 0.0, 1.0) * (1.0 + 0.5 * min(ball.z, 0.0)); float f = c + 1.5 * (fbm(ball * vec3(1.9, 1.9, 1.1) + vec3(0.0, 0.0, 6.0 * TIME), 3, 0.55, 0.0) - 0.5); float e = clamp(-dot(normalize(wn), to), 0.0, 1.0); f = mix(f, max(f, mix(0.24, 0.62, ss(0.05, 0.62, e))) * mix(0.55, 1.0, ss(0.0, 0.50, e)) + 0.10, ss(-0.45, -0.05, ball.z)); if (f < 0.20) { discard; }        // (its front, pressed by the air, is whole and bright to the edge)
		float h = ss(0.20, 1.05, f); col = mix(mix(vec3(1.0, 0.13, 0.015) * 0.045, FLAME * 0.22, ss(0.0, 0.5, h)), vec3(1.0, 0.74, 0.40), ss(0.60, 1.0, h)) * u_flame.x;
	} else if (u_flame.x > 0.0) { vec3 n = normalize(wn); float c = clamp(-dot(n, to), 0.0, 1.0); col = mix(FLAME * 0.8, vec3(1.0, 0.72, 0.36), c) * u_flame.x * (0.35 + 0.65 * c); }
	else {
		vec3 n = normalize(wn); vec3 up = vec3(0.0, 1.0, 0.0); vec3 right = normalize(cross(up, n)); vec3 r = vec3(dot(to, right), to.y, -dot(to, n)); r.z = max(r.z, 1e-3);
		float a = fract(own.x * 7.31); float b = fract(own.x * 13.7); float c = fract(own.x * 29.3); float breathes = 1.0 + 0.05 * sin(TIME * (5.0 + 3.0 * a) + 40.0 * a) + 0.03 * sin(TIME * 11.3 + 9.0 * b);
		vec3 lamp = vec3(mix(-0.9, 0.9, a), mix(0.75, 1.25, b), mix(1.1, 2.0, c)); vec3 lo = vec3(-1.7 + 0.4 * b, 0.0, 0.0); vec3 hi = vec3(1.7 - 0.4 * c, 2.35, 2.9); vec3 m; vec3 q;
		vec3 o = vec3(at_.x, at_.y, -0.34); float t = inside_of(o, r, vec3(-0.5 * wide_.x, 0.0, -0.4), vec3(0.5 * wide_.x, wide_.y, 9.0), m); vec3 alb = vec3(0.36, 0.235, 0.150); bool side = o.z + r.z * t < 0.0;
		if (side) { q = o + r * t; } else { o += r * (0.34 / r.z); t = inside_of(vec3(o.x, o.y + own.y, 0.0), r, lo, hi, m); q = vec3(o.x, o.y + own.y, 0.0) + r * t; }
		vec3 h = side ? vec3(q.x, q.y + own.y, q.z) : q; float px = max(length(dFdx(wp)), length(dFdy(wp))) * 1.5; float g = fbm(h * 6.0 + 31.0 * own.x, 4, 0.6, px * 6.0); alb *= mix(0.72, 1.18, g);
		if (!side && m.z < -0.5 && h.y > 0.35 && h.y < 1.75 && abs(h.x - lamp.x * 0.4) < 0.95) { float s = floor((h.y - 0.35) * 11.0); alb = mix(vec3(0.150, 0.026, 0.018), mix(vec3(0.33, 0.20, 0.09), vec3(0.035, 0.045, 0.090), step(0.5, fract(s * 0.37 + a))), step(0.62, fract(s * 0.618 + b))) * mix(0.8, 1.1, g); }      // a cloth hangs there
		if (!side && m.y > 0.5) { alb = mix(vec3(0.30, 0.185, 0.105), vec3(0.120, 0.040, 0.028), step(abs(h.x - 0.2), 0.95) * step(abs(h.z - 1.5), 0.85)); }                                       // and a mat lies there
		vec3 v = lamp - h; float e = max(dot(m, v), 0.0) / pow(dot(v, v) + 0.03, 1.5); col = alb * FLAME * (u_burn * breathes * (e / PI + 0.055)); if (side) { col += alb * sky_light(vec3(0.0, 0.0, 1.0)) * 0.25; }
		vec3 w = lamp - vec3(o.x, o.y + own.y, side ? -0.34 : 0.0); float s = dot(w, r); float near = length(w - r * s); if (!side && s < t) { col += vec3(1.0, 0.66, 0.30) * (5.0 * ss(0.035, 0.012, near)) + FLAME * (0.30 * exp(-near * near / 0.012)); }
	}
	ALBEDO = film_dbg == 0 ? col * fr + u_haze * (1.0 - fr) : vec3(0.0);
}
