shader_type spatial;
// The made ground of a landmark (tools/town/sheraton_grounds.py): what lies
// where is told by CUSTOM0.r in steps of 20: 0 stamped stone, 1 large slabs,
// 2 asphalt, 3 a dried lawn, 4 the earth of the beds, 5 pale stone (kerbs,
// copings, crossings), 6 blue mosaic, 7 paint on the asphalt, 8 cement,
// 9 nothing but sand, 10 the terraces' tiles.
// UV: metres in the plan (along and across a kerb). COLOR: the tint, a how
// much sand the wind has left there.
render_mode cull_back, diffuse_burley;
#include "lamps.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D flags_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flags_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slabs_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slabs_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nor : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
varying vec3 wn;
varying vec3 wt;
varying flat int kind;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
	wt = mat3(MODEL_MATRIX) * TANGENT;
	kind = int(CUSTOM0.r * 12.75 + 0.5);
}

float light_of(vec3 c) {
	return dot(c, vec3(0.30, 0.59, 0.11));
}

void fragment() {
	vec2 p = wpos.xz;
	float lo = texture(noise, p * 0.045).r;
	float mi = texture(noise, p * 0.23).r;
	float hi = texture(noise, p * 1.1).r;
	vec3 tint = COLOR.rgb;
	vec3 col = tint;
	vec2 n2 = vec2(0.0);                         // along TANGENT and across it (what lies by the world's metres: v runs the other way)
	float deep = 0.0;                            // joints: the sand stays in them
	float rough = 0.92;
	float far = length(VERTEX);
	if (kind == 0) {
		vec2 u = UV / 3.05;
		vec3 t = texture(flags_diff, u).rgb;
		vec3 n = texture(flags_nh, u).rgb;
		float l = light_of(t) / 0.27;
		float stone = texture(noise, floor(UV * vec2(1.7, 2.4)) * 0.137).r;
		col = tint * mix(1.0, l, 0.85) * (0.78 + 0.34 * mi) * mix(vec3(1.10, 0.98, 0.86), vec3(0.88, 0.97, 1.04), stone);
		n2 = (n.xy * 2.0 - 1.0) * 0.75;
		deep = 1.0 - n.z;
	} else if (kind == 1) {
		vec2 u = UV / 3.4;
		vec3 t = texture(slabs_diff, u).rgb;
		vec3 n = texture(slabs_nh, u).rgb;
		col = tint * mix(1.0, light_of(t) / 0.118, 0.70) * (0.84 + 0.30 * mi);
		n2 = (n.xy * 2.0 - 1.0) * 0.8;
		deep = 1.0 - n.z;
	} else if (kind == 2 || kind == 7) {
		vec3 t = texture(asphalt_diff, p / 3.6).rgb;
		vec3 n = texture(asphalt_nh, p / 3.6).rgb;
		col = mix(t * vec3(0.92, 0.90, 0.90), vec3(0.24, 0.20, 0.155), 0.04 + 0.12 * smoothstep(0.35, 0.7, lo)) * (0.74 + 0.3 * mi);
		n2 = (n.xy * 2.0 - 1.0) * vec2(0.8, -0.8);
		rough = 0.86;
		if (kind == 7) {
			float worn = smoothstep(0.40, 0.56, hi * 0.5 + mi * 0.35 + (1.0 - n.z) * 0.30);
			col = mix(tint, col, worn * 0.85);
		}
	} else if (kind == 3) {
		vec3 t = texture(turf_diff, p / 2.6).rgb;
		vec3 n = texture(turf_nh, p / 2.6).rgb;
		float green = smoothstep(0.34, 0.60, lo * 0.65 + mi * 0.35);
		col = mix(t * vec3(0.80, 0.70, 0.50), light_of(t) * vec3(0.36, 0.47, 0.13), 0.18 + green * 0.72) * tint * (0.72 + 0.42 * hi);
		n2 = (n.xy * 2.0 - 1.0) * vec2(1.0, -1.0);
		deep = 0.35;
	} else if (kind == 4) {
		vec3 t = texture(mud_diff, p / 2.3).rgb;
		vec3 n = texture(mud_nh, p / 2.3).rgb;
		col = mix(vec3(light_of(t)), t, 0.6) * tint * (0.75 + 0.5 * hi);
		n2 = (n.xy * 2.0 - 1.0) * vec2(0.9, -0.9);
		deep = 0.4;
	} else if (kind == 5) {
		// stones a metre long, their joints lost in the distance
		float w = fwidth(UV.x) + 0.004;
		float j = 1.0 - smoothstep(0.006, 0.006 + w, abs(fract(UV.x) - 0.5));
		col = tint * (0.80 + 0.26 * mi + 0.16 * hi) * (1.0 - 0.45 * j * clamp(1.0 - far / 45.0, 0.0, 1.0));
		n2 = vec2(hi - 0.5, mi - 0.5) * 0.25;
	} else if (kind == 6) {
		vec2 g = UV / 0.025;
		float near = clamp(1.0 - max(fwidth(g.x), fwidth(g.y)) * 1.1, 0.0, 1.0);
		vec2 c = floor(g);
		float r = fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
		vec2 f = abs(fract(g) - 0.5);
		float grout = smoothstep(0.42, 0.47, max(f.x, f.y));
		col = tint * mix(1.0, mix(0.78 + 0.46 * r, 1.35, grout), near) * (0.84 + 0.3 * mi);
		rough = mix(0.30, 0.8, grout * near);
		// what the water left: a pale line, green under it
		col = mix(col, vec3(0.20, 0.23, 0.12) * (0.7 + 0.6 * hi), 0.62 * smoothstep(0.35, 0.75, 1.0 - COLOR.a + (mi - 0.5) * 0.5) * smoothstep(0.25, 0.6, mi + 0.2));
	} else if (kind == 10) {
		vec2 g = UV / 0.60;
		vec2 f = abs(fract(g) - 0.5);
		float w = max(fwidth(g.x), fwidth(g.y));
		float j = smoothstep(0.491 - w, 0.497, max(f.x, f.y)) * clamp(1.0 - w * 5.0, 0.0, 1.0);
		float r = fract(sin(dot(floor(g), vec2(12.9898, 78.233))) * 43758.5453);
		col = tint * (0.90 + 0.15 * r) * (0.84 + 0.24 * mi) * (1.0 - 0.42 * j);
		rough = 0.55;
		deep = j * 0.7;
	} else {
		col = tint * (0.76 + 0.24 * mi + 0.22 * hi);
		n2 = vec2(hi - 0.5, mi - 0.5) * 0.2;
	}
	// the wind's sand: a veil over all of it, tongues, more in the joints
	// (the same sand as the town's, city_ground.gdshader, so that the land's edge is lost in it)
	vec3 s = texture(sand_diff, vec2(0.9394 * p.x - 0.3429 * p.y, 0.3429 * p.x + 0.9394 * p.y) / 7.5).rgb;
	s = mix(vec3(dot(s, vec3(0.333))), s, 0.45) * vec3(1.0, 0.738, 0.448) * (0.94 + 0.30 * texture(noise, p * 0.021).r) * 1.16;
	vec2 sn = (texture(sand_nor, p / 2.4).xy * 2.0 - 1.0) * 0.6;
	float up = smoothstep(0.55, 0.9, normalize(wn).y);
	float amount = COLOR.a;
	float w0 = 0.90 - amount * 0.62;
	float lie = smoothstep(w0 - 0.10, w0 + 0.12, lo * 0.48 + mi * 0.32 + hi * 0.20 + deep * 0.16) * up;
	float veil = (0.03 + 0.26 * amount) * up * (0.50 + 0.7 * mi) + deep * 0.20 * up;
	float d = kind == 6 ? lie * 0.96 : clamp(max(lie * 0.95, veil), 0.0, 0.96);
	col = mix(col, s, d);
	n2 = mix(n2, vec2(0.0), d);
	vec3 n0 = normalize(wn);
	vec3 t0 = normalize(wt - n0 * dot(wt, n0) + vec3(1e-5, 2e-5, 1e-5));
	vec3 b0 = cross(t0, n0);
	vec3 nn = normalize(n0 + t0 * n2.x + b0 * n2.y + vec3(sn.x, 0.0, -sn.y) * d);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.97, d);
	SPECULAR = mix(0.35, 0.2, d);
	vec4 l = lamp_light(UV2);
	EMISSION = col * l.rgb;
	AO = lamp_open(l.a);
}
