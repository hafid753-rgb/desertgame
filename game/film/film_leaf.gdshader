shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, world_vertex_coords;
// Palms, rushes, grass and thorn bushes (live/film_green.gd) in the film's light: thin leaves that take a lamp on one side and let a little of it through on the other,
// waxy enough to glint. The wind is the one that blows the sand.
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/film_place.gdshaderinc"

uniform vec3 hero = vec3(0.0);
uniform vec3 u_haze = vec3(0.0016, 0.0027, 0.0050);
uniform float u_fall_r[11];
uniform float u_fall_v[11];
uniform float u_sky = 1.0;
instance uniform vec4 u_crown = vec4(0.0);       // middle of the crown (engine axes), how wide it is: the leaves stand in each other's way. 0: grass
instance uniform vec4 u_bend = vec4(0.0, 0.0, 0.3, 0.0);      // where it stands (x, z), how far its ends give way, how high it stands there
varying vec3 wp; varying vec3 leaf; varying vec4 tone_; varying vec2 along;

void vertex() {
	float s = UV2.y; float id = UV2.x * 6.2831853; vec3 at = vec3(u_bend.x, 0.0, u_bend.y); const vec2 W = vec2(0.830455, -0.557013);
	float far = dot(at.xz, W); float gust = 0.45 + 0.35 * sin(TIME * 0.83 - far * 0.21) + 0.20 * sin(TIME * 2.1 - far * 0.5 + 1.3);
	float own = sin(TIME * (1.9 + 0.7 * sin(id * 3.0)) + id * 5.0); vec3 push = vec3(W.x, 0.0, W.y) * (gust * (0.6 + 0.3 * own)) + vec3(0.0, 0.35 * own * gust - 0.18 * gust, 0.0) + vec3(-W.y, 0.0, W.x) * (0.22 * own * gust);
	VERTEX += push * (u_bend.z * s * s); wp = VERTEX; leaf = NORMAL; tone_ = COLOR; along = UV2;
}

float fall(float r) {
	float x = log(r + 1.0);
	for (int i = 0; i < 10; i++) {
		float a = log(u_fall_r[i] + 1.0); float b = log(u_fall_r[i + 1] + 1.0);
		if (x <= b) { return mix(u_fall_v[i], u_fall_v[i + 1], clamp((x - a) / (b - a), 0.0, 1.0)); }
	}
	return u_fall_v[10];
}

// how much gets through the leaves between this one and a far lamp
float thick_(vec3 l) {
	if (u_crown.w <= 0.0) { return exp(-1.3 * (1.0 - tone_.b) * (1.4 - l.y)); }
	vec3 o = (wp - u_crown.xyz) / u_crown.w; float b = dot(o, l); float c = dot(o, o) - 1.0; float t = -b + sqrt(max(b * b - c, 0.0)); return 0.06 + 0.94 * exp(-1.25 * max(t, 0.0) * (1.3 - 0.6 * min(length(o), 1.0)));
}

void fragment() {
	vec3 p = to_film(wp); float d = length(VERTEX); float k = fall(length(p - hero)); float wood = step(0.5, tone_.a); float dry = clamp(tone_.g, 0.0, 1.0);
	vec3 green = mix(vec3(0.034, 0.046, 0.026), vec3(0.105, 0.128, 0.070), tone_.r); vec3 straw = mix(vec3(0.130, 0.088, 0.050), vec3(0.330, 0.235, 0.135), tone_.r); vec3 c = mix(mix(green, straw, ss(0.25, 0.85, dry)), mix(vec3(0.070, 0.050, 0.036), vec3(0.200, 0.150, 0.105), tone_.r), wood); c *= k;
	vec3 vw = normalize(CAMERA_POSITION_WORLD - wp); vec3 n = normalize(leaf); if (dot(n, vw) < 0.0) { n = -n; } vec3 nf = to_film(n); vec3 vf = to_film(vw);
	float open_in = u_crown.w > 0.0 ? 0.25 + 0.75 * ss(0.1, 1.0, length(wp - u_crown.xyz) / u_crown.w) : mix(0.35, 1.0, tone_.b);
	vec3 got = reached(FRAGCOORD.xy, -VERTEX.z, 0.05); vec3 dif = (sky_light(nf) + 0.30 * sky_light(-nf) * (1.0 - wood)) * u_sky * open_in * c; float f0 = 0.035 * k; vec3 glo = sky_light(reflect(-vf, nf)) * u_sky * mirrored(max(dot(nf, vf), 0.0), 0.35, f0) * open_in;
	// far off a pixel holds many leaves, each turned its own way: they gleam together, not one alone (that would be a loose dot, and it would flicker)
	float al = mix(0.75, 0.24 + 0.4 * dry, clamp((u_crown.w > 0.0 ? 0.022 : 0.006) * PROJECTION_MATRIX[0][0] * VIEWPORT_SIZE.x / (2.0 * d), 0.0, 1.0));
	for (int i = 0; i < 3; i++) {
		if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; } vec3 l; vec3 e = lamp_to(i, to_film(wp), l); float nl = dot(nf, l); e *= got[i] * thick_(from_film(l));
		dif += e * c / PI * (max(nl, 0.0) + max(-nl, 0.0) * 0.55 * (1.0 - wood) * vec3(1.05, 1.15, 0.55)); if (nl > 0.0) { glo += e * ggx(nf, vf, l, al, f0) * (1.0 - 0.8 * wood); }
	}
	float fr = exp(-max(d - 25.0, 0.0) / 720.0); ALBEDO = film_dbg == 0 ? (dif + glo) * fr + u_haze * (1.0 - fr) : film_dbg == 1 ? c : film_dbg == 5 ? nf * 0.5 + 0.5 : film_dbg == 6 ? got : dif;
}
