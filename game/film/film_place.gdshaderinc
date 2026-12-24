// Another land than the film's (live/film_place.gd): what the sky gives a spot there, and what the ground and the walls round it throw back. Looked up for every
// point of the picture in a few directions, turned a little from picture to picture. (film_common.gdshaderinc comes first.)
uniform sampler2D u_place_h : filter_linear, repeat_disable;       // its bare heights, one a metre, in its own metres
uniform sampler2D u_solids : filter_linear, repeat_disable;        // how high houses and rocks stand (film metres; far below the ground: nothing) | the higher of that and the ground
uniform vec4 u_place = vec4(0.0, 0.0, 0.0, 1.0);                     // which point of it lies where the film has its crest: x, z, how high; film metres in one of its own
uniform vec3 u_place_as = vec3(1.0, 1.0, 0.0);                       // heights along a side, half its size, 1: there is such a land
uniform vec4 u_solid_win = vec4(0.0);                                // corner x, y, 1 / size, 1: there are some
uniform sampler2D u_fine : filter_linear, repeat_disable;          // the same round him, finer, counted from ...
uniform vec4 u_fine_win = vec4(0.0);                                 // corner x, y, 1 / size (0: there is none), ... this height
uniform vec3 u_sky_L[9];                                             // how bright the sky is, by direction
uniform float u_turn = 0.0;
uniform int u_steps = 12;                                              // so many looks in every direction

float ground_at(vec2 p) { return (textureLod(u_place_h, (vec2(u_place.x - p.x / u_place.w, u_place.y + p.y / u_place.w) + u_place_as.y + 0.5) / u_place_as.x, 0.0).x - u_place.z) * u_place.w; }

float solid_at(vec2 p) {
	vec2 q = (p - u_solid_win.xy) * u_solid_win.z; if (u_solid_win.w <= 0.0 || any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0)))) { return -1e4; }
	return textureLod(u_solids, vec2(q.x, 1.0 - q.y), 0.0).x;
}

float high_at(vec2 p, float s) {                                       // s: how far off that is
	vec2 f = (p - u_fine_win.xy) * u_fine_win.z; if (s < 5.0 && u_fine_win.z > 0.0 && all(greaterThan(f, vec2(0.002))) && all(lessThan(f, vec2(0.998)))) { return textureLod(u_fine, vec2(f.x, 1.0 - f.y), 0.0).y + u_fine_win.w; }
	vec2 q = (p - u_solid_win.xy) * u_solid_win.z; if (u_solid_win.w <= 0.0 || any(lessThan(q, vec2(0.001))) || any(greaterThan(q, vec2(0.999)))) { return ground_at(p); }
	return textureLod(u_solids, vec2(q.x, 1.0 - q.y), 0.0).y;
}

vec3 sky_from(vec3 d) { float y[9]; y9(d, y); vec3 s = vec3(0.0); for (int i = 0; i < 9; i++) { s += u_sky_L[i] * y[i]; } return max(s, vec3(0.0)); }

// even light on a surface / PI. at: the point of the picture
vec3 place_light(vec3 p, vec3 n, vec2 at) {
	const int D = 8; int N = u_steps; const float FIRST = 0.30; const float LAST = 140.0; vec3 sky = vec3(0.0); vec3 back = vec3(0.0);
	float g = fract(52.9829189 * fract(dot(at + 5.588238 * mod(u_turn, 64.0), vec2(0.06711056, 0.00583715)))); float g2 = fract(g * 7.13 + 0.618034 * u_turn);
	for (int a = 0; a < D; a++) {
		float w = 2.0 * PI * (float(a) + g) / float(D); vec2 d = vec2(cos(w), sin(w)); float low = atan(-dot(n.xy, d), max(n.z, 1e-3)); float m = tan(clamp(low, -1.52, 1.52)); float far = -1.0; float s = FIRST; float k = pow(LAST / FIRST, 1.0 / float(N - 1)); s *= pow(k, g2 - 0.5);
		for (int i = 0; i < N; i++) { vec2 q = p.xy + d * s; float t = (high_at(q, s) - p.z) / s; if (t > m) { m = t; far = s; } s *= k; }
		float el = atan(m); float da = (0.5 * PI - el) / 3.0;
		for (int i = 0; i < 3; i++) { float e = el + (float(i) + 0.5) * da; vec3 o = vec3(d * cos(e), sin(e)); sky += sky_from(o) * (max(dot(n, o), 0.0) * cos(e) * da); }
		if (far > 0.0 && el > low) {
			vec2 q = p.xy + d * far; float h = ground_at(q); vec3 b = solid_at(q) > h + 0.25 ? vec3(-d, 0.0) : normalize(vec3(ground_at(q - vec2(1.0, 0.0)) - ground_at(q + vec2(1.0, 0.0)), ground_at(q - vec2(0.0, 1.0)) - ground_at(q + vec2(0.0, 1.0)), 2.0));
			float f = 0.0; for (int i = 0; i < 2; i++) { float e = mix(low, el, 0.25 + 0.5 * float(i)); f += max(dot(n, vec3(d * cos(e), sin(e))), 0.0) * cos(e) * 0.5 * (el - low); }
			vec3 got = sky_light(b) * 0.6; for (int i = 0; i < 3; i++) { vec3 l; vec3 e = lamp_to(i, vec3(q, h), l); got += e * max(dot(b, l), 0.0) * (0.75 / PI); } if (u_fires > 0) { got += fires(vec3(q, h), b); } back += got * f;
		}
	}
	return (sky + back * film_ground) * (2.0 / float(D));          // (2 PI / D wide each, and all of it by PI)
}
