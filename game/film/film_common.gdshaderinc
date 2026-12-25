// The film's surface maths, so the game's picture comes from the same numbers.
// Film axes: x west, y south, z up. Engine: x, up, -y.
uniform int film_dbg = 0;        // (tests only) 0 picture, 1 surface colour, 2 diffuse light, 3 sheen, 4 own light, 5 normal

uniform vec3 film_sh[9];          // light of the whole sky, as irradiance coefficients / PI
uniform vec3 u_lamp_c[3];         // moon, first and second meteor: how strong, by colour
uniform vec3 u_lamp_d[3];         // where they stand (film axes)
uniform vec3 u_tail_c[2];         // the glowing train behind each meteor: it lights nothing, but whatever shines mirrors it. How strong, by colour, and where its middle is
uniform vec3 u_tail_d[2];
uniform vec3 u_train_c[6];        // the same in three parts each, for metal; w: how long the part is
uniform vec4 u_train_d[6];
uniform sampler2D u_mask : filter_nearest, repeat_disable;       // which of them reach what a pixel shows; metres from the lens
uniform vec3 film_env[9];         // sky and lit ground round the boy, as radiance coefficients (for traced transfer)

float ss(float a, float b, float x) { float t = clamp((x - a) / (b - a), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }

// lamps that stand in the land (live/film_place.gd). The nearest has the place of the second meteor, and throws shadows; what else comes out of doors and windows does not
uniform vec4 u_by = vec4(0.0);          // where it is; 1: there is one. u_lamp_c[2] is then how strong it is a metre away
uniform vec4 u_by_n = vec4(0.0);        // it burns behind an open door: which way that looks, half as wide as it is (0: a lantern, out in the open)
uniform vec4 u_by_o = vec4(0.0);        // the middle of its sill; how high it is
uniform vec4 u_fire_p[6];                 // where; how strong
uniform vec4 u_fire_n[6];                 // which way it looks (0: a lantern, every way); how large it is, squared
uniform int u_fires = 0;
const vec3 FLAME = vec3(1.0, 0.47, 0.16);

// lamp i, as a spot of the land sees it: the way there -> how strong it is here
vec3 lamp_to(int i, vec3 p, out vec3 l) {
	if (i < 2 || u_by.w <= 0.0) { l = u_lamp_d[i]; return u_lamp_c[i]; }
	vec3 v = u_by.xyz - p; float q = max(dot(v, v), 0.02); l = v * inversesqrt(q); float s = 1.0;
	if (u_by_n.w > 0.0) {                                               // only what comes through the door, its edges softer the farther out it falls
		float far = dot(p - u_by_o.xyz, u_by_n.xyz); if (far <= 0.0) { return vec3(0.0); } vec3 c = p + v * (far / max(-dot(v, u_by_n.xyz), 1e-3)) - u_by_o.xyz; float w = 0.02 + 0.045 * far; float x = abs(c.x * u_by_n.y - c.y * u_by_n.x);
		s = ss(u_by_n.w + w, u_by_n.w - w, x) * ss(u_by_o.w + w, u_by_o.w - w, c.z) * ss(-w, w, c.z);
	}
	return u_lamp_c[2] * (s / q);
}

// what the other doors and windows give to a surface, / PI
vec3 fires(vec3 p, vec3 n) {
	float s = 0.0;
	for (int i = 0; i < u_fires; i++) { vec3 v = u_fire_p[i].xyz - p; float q = dot(v, v); if (q < 260.0) { v *= inversesqrt(max(q, 1e-4)); vec3 w = u_fire_n[i].xyz; s += u_fire_p[i].w * mix(1.0, max(-dot(v, w), 0.0), dot(w, w)) * max(dot(v, n), 0.0) / (q + u_fire_n[i].w); } }
	return FLAME * (s / PI);
}

vec3 to_film(vec3 p) { return vec3(p.x, -p.z, p.y); }
vec3 from_film(vec3 p) { return vec3(p.x, p.z, -p.y); }

// at: FRAGCOORD.xy, z: metres from the lens, lean: how fast that changes from pixel to pixel; same: how far off, for each metre from the lens, still counts as the same thing
vec3 reached_(vec2 at, float z, float lean, float same) {
	ivec2 q = ivec2(at); ivec2 n = textureSize(u_mask, 0) - 1; vec4 s = vec4(0.0); float k = 1.0 / (same * z + 1.5 * lean);
	for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) { vec4 m = texelFetch(u_mask, clamp(q + ivec2(x, y), ivec2(0), n), 0); float d = abs(m.a - z) * k; float w = (exp(-d * d) + 1e-4 / (1.0 + d * d)) * (x == 0 && y == 0 ? 2.0 : x * y == 0 ? 1.0 : 0.6); s += vec4(m.rgb * w, w); } }
	return s.rgb / s.w;
}

// on an outline: what reaches the lit side of it (just inside, the surface stands in its own shadow, and its lean says so already)
vec3 reached_rim(vec2 at, float z, float lean, float same) {
	ivec2 q = ivec2(at); ivec2 n = textureSize(u_mask, 0) - 1; vec3 s = vec3(0.0); float k = 1.0 / (same * z + 1.5 * lean);
	for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) { vec4 m = texelFetch(u_mask, clamp(q + ivec2(x, y), ivec2(0), n), 0); float d = abs(m.a - z) * k; s = max(s, m.rgb * exp(-d * d)); } }
	return s;
}

vec3 reached(vec2 at, float z, float lean) { return reached_(at, z, lean, 0.0012); }


// irradiance / PI for a normal in film axes
vec3 sky_light(vec3 n) {
	vec3 e = film_sh[0] + film_sh[1] * n.y + film_sh[2] * n.z + film_sh[3] * n.x
		+ film_sh[4] * (n.x * n.y) + film_sh[5] * (n.y * n.z) + film_sh[6] * (3.0 * n.z * n.z - 1.0)
		+ film_sh[7] * (n.x * n.z) + film_sh[8] * (n.x * n.x - n.y * n.y);
	return max(e, vec3(0.0));
}

// ---------------------------------------------------------------- the renderer's own noise
uint rotl(uint x, uint k) { return (x << k) | (x >> (32u - k)); }

uint hash3(uint kx, uint ky, uint kz) {
	uint a = 0xdeadbeefu + 25u; uint b = a; uint c = a;
	c += kz; b += ky; a += kx;
	c ^= b; c -= rotl(b, 14u);
	a ^= c; a -= rotl(c, 11u);
	b ^= a; b -= rotl(a, 25u);
	c ^= b; c -= rotl(b, 16u);
	a ^= c; a -= rotl(c, 4u);
	b ^= a; b -= rotl(a, 14u);
	c ^= b; c -= rotl(b, 24u);
	return c;
}

float grad3(uint h, float x, float y, float z) {
	h &= 15u;
	float u = h < 8u ? x : y;
	float vt = (h == 12u || h == 14u) ? x : z;
	float v = h < 4u ? y : vt;
	return ((h & 1u) != 0u ? -u : u) + ((h & 2u) != 0u ? -v : v);
}

float snoise(vec3 p) {
	vec3 f0 = floor(p); vec3 f = p - f0; ivec3 I = ivec3(f0);
	uint X = uint(I.x); uint Y = uint(I.y); uint Z = uint(I.z);
	vec3 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = mix(grad3(hash3(X, Y, Z), f.x, f.y, f.z), grad3(hash3(X + 1u, Y, Z), f.x - 1.0, f.y, f.z), w.x);
	float b = mix(grad3(hash3(X, Y + 1u, Z), f.x, f.y - 1.0, f.z), grad3(hash3(X + 1u, Y + 1u, Z), f.x - 1.0, f.y - 1.0, f.z), w.x);
	float c = mix(grad3(hash3(X, Y, Z + 1u), f.x, f.y, f.z - 1.0), grad3(hash3(X + 1u, Y, Z + 1u), f.x - 1.0, f.y, f.z - 1.0), w.x);
	float d = mix(grad3(hash3(X, Y + 1u, Z + 1u), f.x, f.y - 1.0, f.z - 1.0), grad3(hash3(X + 1u, Y + 1u, Z + 1u), f.x - 1.0, f.y - 1.0, f.z - 1.0), w.x);
	return 0.982 * mix(mix(a, b, w.y), mix(c, d, w.y), w.z);
}

// px: size of a pixel in the noise's own units; octaves finer than that average out
float fbm(vec3 p, int detail, float rough, float px) {
	float s = 0.0; float amp = 1.0; float m = 0.0; float f = 1.0;
	for (int i = 0; i <= detail; i++) {
		float k = 1.0 - ss(0.35, 1.1, px * f);
		if (k > 0.0) { s += snoise(p * f) * amp * k; }
		m += amp; amp *= rough; f *= 2.0;
	}
	return 0.5 * s / m + 0.5;
}

float rnd(vec3 p) { uvec3 q = uvec3(ivec3(floor(p))); return float(hash3(q.x, q.y, q.z)) / 4294967295.0; }

// ---------------------------------------------------------------- rough diffuse, as the renderer has it
float on_g(float c) {
	if (c < 1e-6) { return (1.57079633 - 2.0 / 3.0) - c; }
	float s = sqrt(max(1.0 - c * c, 0.0));
	return s * (acos(clamp(c, -1.0, 1.0)) - 2.0 / 3.0 - s * c) + 2.0 / 3.0 * (s / c) * (1.0 - s * s * s);
}

// value to be multiplied with the surface colour and the light's irradiance; nl already inside
vec3 rough_diffuse(vec3 n, vec3 v, vec3 l, float sigma, vec3 alb) {
	float a = 1.0 / (PI + sigma * (1.57079633 - 2.0 / 3.0)); float b = sigma * a;
	float nl = max(dot(n, l), 0.0); float nv = max(dot(n, v), 1e-3);
	float t = dot(l, v) - nl * nv; if (t > 0.0) { t /= max(nl, nv) + 1e-6; }
	float ea = a * PI + ((2.0 * PI - 5.6) / 3.0) * b;
	vec3 ems = (alb * (ea / (1.0 - ea)) / (1.0 - alb * (1.0 - ea))) / PI;
	float ev = a * PI + b * on_g(nv); float el = a * PI + b * on_g(nl);
	return nl * (vec3(a + b * t) + ems * (1.0 - ev) * (1.0 - el));
}

// mirror share of a clear surface as weak as f0, by the true law, not the usual shortcut (which is far too strong at a glancing angle when f0 is small)
float glass(float c, float f0) {
	float s = sqrt(f0); float n = (1.0 + s) / (1.0 - s); float g = sqrt(max(n * n - 1.0 + c * c, 0.0)); float a = (g - c) / (g + c); float b = (c * (g + c) - 1.0) / (c * (g - c) + 1.0);
	return 0.5 * a * a * (1.0 + b * b);
}

// how much even light a rough clear surface mirrors
float mirrored(float nv, float al, float f0) {
	return (0.8054 + 0.4437 * al - 0.9721 * al * al) * f0 + (2.2036 - 4.9349 * al - 6.1362 * f0 + 3.3958 * al * al) * sqrt(f0) * pow(1.0 - clamp(nv, 0.0, 1.0), 2.0899 + 1.3332 * al + 0.6629 * sqrt(f0));
}

float ggx(vec3 n, vec3 v, vec3 l, float alpha, float f0) {
	float nl = dot(n, l); float nv = max(dot(n, v), 1e-3);
	if (nl <= 0.0) { return 0.0; }
	vec3 h = normalize(l + v); float nh = max(dot(n, h), 0.0); float vh = max(dot(v, h), 0.0); float a2 = alpha * alpha;
	float d = nh * nh * (a2 - 1.0) + 1.0; float D = a2 / (PI * d * d);
	float g = 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2));
	float F = f0 > 0.2 ? f0 + (1.0 - f0) * pow(1.0 - vh, 5.0) : glass(vh, f0);
	return D * g * F * nl;
}

// towards an outline the shine changes many times over inside one pixel: the mean of what lies there. around: from nv squared at the pixel's near side to its far side (nv squared runs evenly across a round edge)
// (nv as it is, also below zero, where the smoothed normal already looks away at the rim of a triangle)
vec2 across(float nv) { float s = nv * abs(nv); float d = min(0.5 * length(vec2(dFdx(s), dFdy(s))), 0.25); return vec2(max(s - d, 0.0), clamp(max(s + d, 0.5 * d), 4e-4, 1.0)); }

// how the surface leans at one of five places from the near to the far side of the pixel
vec3 lean_(vec3 n, vec3 v, vec2 around, int i) { float q = mix(around.x, around.y, (float(i) + 0.5) * 0.2); return normalize(n - v * dot(n, v) + vec3(1e-6)) * sqrt(1.0 - q) + v * sqrt(q); }
bool thin(vec2 around) { return around.y - around.x > 0.3 * around.y; }

float mirrored_rim(float nv, float al, float f0, vec2 around) {
	if (!thin(around)) { return mirrored(nv, al, f0); }
	return (mirrored(sqrt(mix(around.x, around.y, 0.1667)), al, f0) + mirrored(sqrt(mix(around.x, around.y, 0.5)), al, f0) + mirrored(sqrt(mix(around.x, around.y, 0.8333)), al, f0)) / 3.0;
}

const float COS7[7] = float[7](0.0698, 0.1392, 0.2419, 0.3746, 0.5736, 0.8192, 0.9903);

vec4 tab7(vec4 t[7], float c) {
	if (c <= COS7[0]) { return t[0]; }
	for (int i = 0; i < 6; i++) { if (c <= COS7[i + 1]) { return mix(t[i], t[i + 1], (c - COS7[i]) / (COS7[i + 1] - COS7[i])); } }
	return t[6];
}

// velvet: a cosine lobe leaned over by (a, b), as measured from the film's cloth and sand
float velvet(vec3 n, vec3 v, vec3 l, float a, float b) {
	float lz = dot(n, l); if (lz <= 0.0) { return 0.0; }
	vec3 x = v - n * dot(n, v); x = normalize(x + vec3(1e-6)); vec3 y = cross(n, x);
	vec3 w = vec3(a * dot(l, x) + b * lz, a * dot(l, y), lz); float q = length(w);
	return lz / q / PI * a * a / (q * q * q);
}

// what reaches a point of him, traced once and true for any light: straight from the sky, off the
// sand round him (with his shadow on it), and off his own clothes. Six texels a vertex.
uniform sampler2D u_carried : filter_nearest, repeat_disable;
uniform sampler2D u_carried_b : filter_nearest, repeat_disable;   // the same for the other face of a cloth
uniform vec3 film_far[9];         // everything far away that shines on the sand: sky, moon, meteors
uniform vec3 film_ground = vec3(0.434, 0.283, 0.177);
uniform vec3 film_lamp = vec3(0.0);    // one wide soft lamp on him alone: a breath of sky on his back
uniform vec3 film_lamp_dir = vec3(0.0, 0.0, 1.0);

void y9(vec3 d, out float y[9]) {
	y[0] = 0.282095; y[1] = 0.488603 * d.y; y[2] = 0.488603 * d.z; y[3] = 0.488603 * d.x; y[4] = 1.092548 * d.x * d.y; y[5] = 1.092548 * d.y * d.z;
	y[6] = 0.315392 * (3.0 * d.z * d.z - 1.0); y[7] = 1.092548 * d.x * d.z; y[8] = 0.546274 * (d.x * d.x - d.y * d.y);
}

// light for a point, all but the lamps the engine draws. cloth: mean light on the clothes round it; w: share of the wide lamp that gets to it; fing: spare number
vec3 carried(sampler2D tex, float id, vec3 cloth, out float w, out float fing) {
	int i = int(id + 0.5) * 6; ivec2 p = ivec2(i % 2046, i / 2046); vec4 a = texelFetch(tex, p, 0); vec4 b = texelFetch(tex, p + ivec2(1, 0), 0);
	vec4 c = texelFetch(tex, p + ivec2(2, 0), 0); vec4 d = texelFetch(tex, p + ivec2(3, 0), 0); vec4 e = texelFetch(tex, p + ivec2(4, 0), 0); vec4 f = texelFetch(tex, p + ivec2(5, 0), 0);
	vec3 sky = film_env[0] * a.x + film_env[1] * a.y + film_env[2] * a.z + film_env[3] * a.w + film_env[4] * b.x + film_env[5] * b.y + film_env[6] * b.z + film_env[7] * b.w + film_env[8] * c.x;
	vec3 gnd = film_far[0] * c.y + film_far[1] * c.z + film_far[2] * c.w + film_far[3] * d.x + film_far[4] * d.y + film_far[5] * d.z + film_far[6] * d.w + film_far[7] * e.x + film_far[8] * e.y;
	w = f.w;
	fing = f.z; return max(sky, vec3(0.0)) + max(gnd, vec3(0.0)) * film_ground + cloth * vec3(e.z, e.w, f.x);
}

// a lamp as wide as that one still reaches what faces a little away from it
float wide(float c) { const float s = 0.389; return c >= s ? c : c > -s ? (c + s) * (c + s) / (4.0 * s) : 0.0; }

vec2 soft7(vec2 t[7], float c) {
	if (c <= COS7[0]) { return t[0]; }
	for (int i = 0; i < 6; i++) { if (c <= COS7[i + 1]) { return mix(t[i], t[i + 1], (c - COS7[i]) / (COS7[i + 1] - COS7[i])); } }
	return t[6];
}

// a relief h (metres), given by its slopes along uv (metres), pressed into the surface
vec3 press(vec3 n, vec3 vtx, vec2 uv, vec2 slope) {
	vec3 px = dFdx(vtx); vec3 py = dFdy(vtx); vec2 ux = dFdx(uv); vec2 uy = dFdy(uv);
	vec3 r1 = cross(py, n); vec3 r2 = cross(n, px); float det = dot(px, r1);
	if (abs(det) < 1e-20) { return n; }
	vec3 g = (dot(slope, ux) * r1 + dot(slope, uy) * r2) / det; float m = length(g);
	return normalize(n - g * min(1.0, 2.5 / max(m, 1e-6)));
}

// ---------------------------------------------------------------- the jinn: ink and chalk
// (like the grain of a dry brush: a tidier pattern shows as a net where a stroke is thin)
float grain_(uvec3 v) { v = v * 1664525u + 1013904223u; v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y; v ^= v >> 16u; v.x += v.y * v.z; return float(v.x >> 8u) / 16777216.0; }

// thin ink is lines, not dots: each bristle as wide as a pixel, and for some way it leaves ink and for some way it does not. 0..1, as often one as the other
float bristle(vec2 at, vec2 fine, uint seed) {                         // at: across and along (metres); fine: how wide and how long one is
	float x = at.x / fine.x + 4096.0; float i = floor(x); uint q = uint(i); float y = at.y / fine.y + 9.0 * grain_(uvec3(q, seed, 7u)) + 4096.0; float j = floor(y); float f = y - j; f = f * f * (3.0 - 2.0 * f);
	return clamp((mix(grain_(uvec3(q, uint(j), seed)), grain_(uvec3(q, uint(j) + 1u, seed)), f) - 0.5) * 1.16 + 0.5, 0.0, 1.0);
}
