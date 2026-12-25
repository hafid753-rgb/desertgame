shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/film_boy.gdshaderinc"

uniform sampler2D u_colour_map : filter_linear_mipmap_anisotropic, repeat_disable;       // (repeated, it would be the engine's 18th way of reading a picture: older Apple chips stop at 16)
uniform vec3 u_tint = vec3(1.0);
uniform bool u_painted = false;                 // colour from the map (head) or from the noise (hands, feet)
uniform float u_rough = 0.5;
uniform float u_f0 = 0.0336;
uniform vec2 u_dry = vec2(0.30, 0.07);          // from behind and far away his skin is dry
uniform float u_face = 0.0;                      // ... but the front of his face is not
uniform vec2 u_soft[7];
uniform sampler2D u_glow : filter_nearest, repeat_disable;       // red light through his ears, by lamp
uniform sampler2D u_lut : filter_linear, repeat_disable;         // how the film's skin takes light, by how it faces the lamp and how round it is there (tools/skin_lut.py)
uniform float u_shirt = 0.0;                     // 1: he wears an undershirt (tools/shirt.py)
varying vec4 worn_;                               // place at rest, how far inside the shirt (.5: its hem)
varying vec3 amb_; varying vec3 see_; varying float lamp_; varying float open_; varying float round_; varying vec3 rest_;

float folds(vec3 q) { return snoise(q * vec3(17.0, 17.0, 6.0) + vec3(0.0, 0.0, 3.0 * q.x)) * 0.6 + snoise(q * vec3(34.0, 34.0, 15.0) + 7.0) * 0.3; }

void vertex() {
	ivec2 at = spot_of(UV2.x); vec3 p = placed(at, MODEL_MATRIX[3].x > 0.0); VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz; NORMAL = (VIEW_MATRIX * vec4(texelFetch(u_facing, at, 0).xyz, 0.0)).xyz;
	vec4 f = texelFetch(u_front, at, 0); amb_ = f.rgb; lamp_ = f.a; open_ = UV2.y; round_ = COLOR.r; rest_ = p; see_ = u_close ? texelFetch(u_see_f, at, 0).rgb : vec3(1.0);
	worn_ = vec4(0.0); if (u_shirt > 0.0) { worn_ = CUSTOM0; VERTEX += normalize(NORMAL) * (ss(0.42, 0.64, worn_.w) * (0.0065 + 0.0035 * folds(worn_.xyz))); }
	if (u_close && u_painted) { VERTEX -= normalize(NORMAL) * 0.0018; }                    // (what the finer head leaves open, under his hair, is still this one: it stays a little behind)
}

vec3 skin(float nl, int lamp) {                 // hands and feet are nearly dull; the head's deep skin takes more of what falls straight in, and small round parts gather it. lamp 0: small, 1: the wide soft one, 2: even light
	if (u_painted) { return texture(u_lut, vec2(nl * 0.5 + 0.5, (float(lamp) * 8.0 + 0.5 + round_ * 7.0) / 26.0)).rgb; }
	const vec3 w = vec3(0.012, 0.003, 0.001); return lamp == 0 ? max((vec3(nl) + w) / (1.0 + w), vec3(0.0)) : vec3(lamp == 1 ? wide(nl) : 1.0);
}

vec3 glowing(vec2 at, float z, float lean) {      // the same careful look at the neighbours as reached()
	ivec2 q = ivec2(at); ivec2 n = textureSize(u_mask, 0) - 1; vec4 s = vec4(0.0); float k = 1.0 / (0.0012 * z + 1.5 * lean);
	for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) { ivec2 i = clamp(q + ivec2(x, y), ivec2(0), n); float d = abs(texelFetch(u_mask, i, 0).a - z) * k; float w = exp(-d * d) * (x == 0 && y == 0 ? 2.0 : x * y == 0 ? 1.0 : 0.6) + 1e-6; s += vec4(texelFetch(u_glow, i, 0).rgb * w, w); } }
	return s.rgb / s.w;
}

void fragment() {
	vec3 c;
	vec2 dry = mix(u_dry, vec2(0.55, 0.13), u_face * ss(0.36, 0.27, abs(UV.x - 0.5)));
	if (u_shirt > 0.0) { dry = mix(vec2(1.0, 0.08), vec2(0.45, 0.06), ss(0.30, 0.10, worn_.z)); }      // (as he plays: sand sticks to his bare feet and takes their shine; with the moon behind him his instep was white as a slipper)
	if (u_painted) { c = texture(u_colour_map, vec2(UV.x, 1.0 - UV.y)).rgb * u_tint; }
	else { float n = fbm(rest_ * 26.0, 5, 0.5, 0.05); c = mix(vec3(0.225, 0.100, 0.054), vec3(0.310, 0.150, 0.084), n); c = mix(c, vec3(0.20, 0.078, 0.046), UV.x * 0.35) * u_tint; }
	if (u_painted) { c *= mix(0.62, 1.0, ss(0.30, 0.80, open_)); }                         // (the game has fewer hairs than the film, each thicker: more of the scalp peeps through)
	float under = u_painted ? open_ : 1.0;                                                // hair over it keeps light away
	float cloth = 0.0; vec3 n = normalize(NORMAL); vec3 amb = amb_;
	if (u_shirt > 0.0) {
		float fw = max(fwidth(worn_.w), 0.01); cloth = smoothstep(0.5 - fw, 0.5 + fw, worn_.w); c *= mix(0.55, 1.0, ss(0.5, 0.40, worn_.w));
		if (cloth > 0.0) {                                                   // blue cotton, near the robe's own colour, with a few creases; its hem throws a thin shadow
			c = mix(c, vec3(0.022, 0.048, 0.150) * mix(0.6, 1.0, ss(0.5, 0.60, worn_.w)), cloth); float h = 0.0045 * folds(worn_.xyz); vec3 px = dFdx(VERTEX); vec3 py = dFdy(VERTEX); vec3 r1 = cross(py, n); vec3 r2 = cross(n, px); float det = dot(px, r1);
			if (abs(det) > 1e-20) { vec3 g = (dFdx(h) * r1 + dFdy(h) * r2) / det; n = normalize(n - g * min(cloth, 0.9 / max(length(g), 1e-6))); }
			amb = mix(amb, max(amb, 0.55 * sky_light(to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz))), cloth);      // (where the robe opens and one sees it, the sky sees it too)
		}
	}
	vec2 rim = across(dot(n, VIEW)); if (dot(n, VIEW) < 0.02) { n = normalize(n + VIEW * (0.02 - dot(n, VIEW))); } float nv = max(dot(n, VIEW), 0.0); float kb = soft7(u_soft, nv).x; vec3 ld = (VIEW_MATRIX * vec4(from_film(film_lamp_dir), 0.0)).xyz;
	vec3 dif = c * kb * under * (amb * skin(0.0, 2) + film_lamp * lamp_ * skin(dot(n, ld), 1) / PI);
	vec3 glo = under * (amb * mirrored_rim(nv, u_rough * u_rough, u_f0, rim) * 1.15 + film_lamp * lamp_ * ggx(n, VIEW, ld, 0.4, u_f0)) * (film_dbg == 0 ? dry.x : 1.0) * (1.0 - 0.7 * cloth);
	float slant = abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)); vec3 got = u_close ? see_ : thin(rim) ? reached_rim(FRAGCOORD.xy, -VERTEX.z, slant, u_painted ? 0.0002 : 0.0012) : reached_(FRAGCOORD.xy, -VERTEX.z, slant, u_painted ? 0.0002 : 0.0012);        // (the hair just over his scalp is something else)
	if (u_painted) { dif *= texture(u_lut, vec2(nv, 25.0 / 26.0)).rgb; }                       // (deep skin looks brighter the more edge-on one sees it)
	vec3 red = u_painted ? glowing(FRAGCOORD.xy, -VERTEX.z, abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z))) : vec3(0.0);
	int many = thin(rim) ? 5 : 1;                                                         // (see film_cloth)
	for (int i = 0; i < 3; i++) {
		float e = red[i]; if (e > 1e-4) { dif += u_lamp_c[i] * c * vec3(e, 0.75 * pow(e / 0.75, 2.78), 0.75 * pow(e / 0.75, 5.0)) / PI; }
		vec3 irr = u_lamp_c[i] * got[i]; if (irr.x + irr.z < 1e-7) { continue; }
		vec3 l = (VIEW_MATRIX * vec4(from_film(u_lamp_d[i]), 0.0)).xyz; dif += irr * kb * c * skin(dot(n, l), 0) * (u_painted ? texture(u_lut, vec2(nv, 25.0 / 26.0)).rgb : vec3(1.0)) / PI;
		vec3 g = vec3(0.0); vec3 lt = i > 0 ? (VIEW_MATRIX * vec4(from_film(u_tail_d[i - 1]), 0.0)).xyz : l;
		for (int k = 0; k < many; k++) { vec3 m = many > 1 ? lean_(n, VIEW, rim, k) : n; g += irr * ggx(m, VIEW, l, u_rough * u_rough, u_f0); if (i > 0) { g += u_tail_c[i - 1] * got[i] * ggx(m, VIEW, lt, u_rough * u_rough, u_f0); } } g /= float(many);
		 float m = max(g.r, max(g.g, g.b)); if (film_dbg == 0) { g *= dry.x / (1.0 + m / dry.y); } glo += g * (1.0 - 0.8 * cloth);
	}
	ALBEDO = film_dbg == 0 ? dif + glo : film_dbg == 1 ? c * kb : film_dbg == 2 ? dif : film_dbg == 3 ? glo : film_dbg == 5 ? to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz) * 0.5 + 0.5 : film_dbg == 6 ? got : film_dbg == 7 ? red : film_dbg == 10 ? vec3(0.0, 0.001, 0.0) : film_dbg == 11 ? vec3(dif.r, dif.b, 0.0) : vec3(0.0);
}
