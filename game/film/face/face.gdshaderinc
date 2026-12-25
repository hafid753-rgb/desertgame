// What everything on his face goes by in the close-up. Written by film_face.gd.
uniform mat4 u_head0; uniform mat4 u_head1;                      // the head's own centimetres -> the world, now and one picture ago
uniform sampler2D u_place0 : filter_nearest, repeat_disable;
uniform sampler2D u_place1 : filter_nearest, repeat_disable;
uniform sampler2D u_facing : filter_nearest, repeat_disable;
uniform sampler2D u_light : filter_nearest, repeat_disable;      // light that comes out of his skin
uniform sampler2D u_see0 : filter_nearest, repeat_disable;       // how much of each lamp a point sees
uniform sampler2D u_see1 : filter_nearest, repeat_disable;
uniform sampler2D u_see2 : filter_nearest, repeat_disable;
uniform int u_looks;                                             // places on the lamps, the wide ones taken in several
uniform vec4 u_look_d[72];                                       // where (as the lens has it); by how much its width blurs a mirror
uniform vec4 u_look_c[72];                                       // how strong, by colour; which lamp, and + 100 if only what shines takes it

uniform float u_finer = 0.0;                                       // pictures read this much finer than one look a pixel would need: a finished picture is many looks

ivec2 spot(float id) { int i = int(id + 0.5); return ivec2(i % 2048, i / 2048); }
bool now_one(mat4 m) { return m[3].x > 0.0; }
vec3 place_(ivec2 at, bool one) { return one ? texelFetch(u_place1, at, 0).xyz : texelFetch(u_place0, at, 0).xyz; }
float share_(vec4 a, vec4 b, vec4 c, int i) { return i < 4 ? a[i] : i < 8 ? b[i - 4] : c[i - 8]; }

// a rough mirror without its colour: how much of a lamp in direction l it sends to v, for light falling straight on it
float glossy(vec3 n, vec3 v, vec3 l, float a2, float nl, float nv, vec3 h) {
	float nh = max(dot(n, h), 0.0); float d = nh * nh * (a2 - 1.0) + 1.0; float D = a2 / (PI * d * d);
	return D * nl * 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2));
}
