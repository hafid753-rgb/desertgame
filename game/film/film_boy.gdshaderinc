// where the points of him are now, and one picture ago (for how fast they move); what light has got to them. Written by film_boy.gd
uniform sampler2D u_place0 : filter_nearest, repeat_disable;
uniform sampler2D u_place1 : filter_nearest, repeat_disable;
uniform sampler2D u_facing : filter_nearest, repeat_disable;
uniform sampler2D u_front : filter_nearest, repeat_disable;       // light on the face the point looks out of, and how much of the wide lamp
uniform sampler2D u_back : filter_nearest, repeat_disable;        // on the other face of a cloth

uniform bool u_close = false;                                     // before the cut: how much of its three lamps a point sees was worked out beforehand
uniform sampler2D u_see_f : filter_nearest, repeat_disable;       // ... on the face it looks out of
uniform sampler2D u_see_b : filter_nearest, repeat_disable;       // ... on the other face of a cloth

ivec2 spot_of(float id) { int i = int(id + 0.5); return ivec2(i % 2048, i / 2048); }
vec3 placed(ivec2 at, bool one) { return one ? texelFetch(u_place1, at, 0).xyz : texelFetch(u_place0, at, 0).xyz; }

// a relief may face a lamp that its cloth does not: fade it out the way the film's renderer does
float gate(vec3 smooth_n, vec3 n, vec3 l) {
	float g = dot(smooth_n, l) / max(dot(n, l) * dot(smooth_n, n), 1e-5); if (g >= 1.0) { return 1.0; } if (g <= 0.0) { return 0.0; } float g2 = g * g; return -g2 * g + g2 + g;
}
// what turns fast within a pixel shines as if it were rougher
float broad(float al, vec3 n) { vec3 x = dFdx(n); vec3 y = dFdy(n); return sqrt(min(al * al + min(0.5 * (dot(x, x) + dot(y, y)), 0.18), 1.0)); }
