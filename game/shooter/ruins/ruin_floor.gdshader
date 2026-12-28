shader_type spatial;
// Floors and roofs of the ruins. UV = metres, CUSTOM0.r says what lies there
// (steps of 40/255: beige tiles, cream and ochre squares, black and white,
// white bath tiles, cement, the roof), g a number per house, b 1 indoors;
// COLOR.a how sandy the house is. Tiles are missing in patches, sand lies in
// the joints and gathers where the noise is low.
render_mode cull_back, diffuse_burley;
#include "ruin_light.gdshaderinc"
#include "../town/lamps.gdshaderinc"
uniform sampler2D tile_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_a_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_b_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_c_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cast_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cast_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float tile_size = 2.4;                // metres one picture of tiles covers
varying vec4 mark;
varying float sandy;

void vertex() {
	mark = CUSTOM0;
	sandy = COLOR.a;
}

void fragment() {
	int kind = int(round(mark.r * 255.0 / 40.0));
	float id = mark.g;
	vec2 p = UV + vec2(id * 31.0, id * 13.0);
	float lo = texture(noise, p * 0.045).r;
	float mi = texture(noise, p * 0.21 + 0.4).r;
	float hi = texture(noise, p * 1.1).r;
	vec3 cem = texture(cast_diff, p / 2.7).rgb;
	vec3 cn = texture(cast_nh, p / 2.7).rgb;
	vec3 col = mix(vec3(dot(cem, vec3(0.333))), cem, 0.45) * 1.75 * (0.8 + 0.4 * mi);
	vec3 n3 = vec3(cn.xy, 1.0);
	float rgh = 0.9;
	float low = 0.4;                             // joints and hollows fill first
	if (kind < 4) {
		vec2 t = UV / tile_size;
		vec3 c;
		vec3 n;
		if (kind == 0) { c = texture(tile_a, t).rgb; n = texture(tile_a_nh, t).rgb; }
		else if (kind == 1) { c = texture(tile_b, t).rgb; n = texture(tile_b_nh, t).rgb; }
		else if (kind == 2) { c = texture(tile_c, t).rgb; n = texture(tile_c_nh, t).rgb; }
		else { c = texture(tile_a, t * 1.6).rgb; c = vec3(dot(c, vec3(0.333))) * vec3(1.45, 1.5, 1.5); n = texture(tile_a_nh, t * 1.6).rgb; }
		// where they have come off
		vec2 cell = floor(UV / (tile_size / 6.0));
		float gone = step(0.70, texture(noise, cell * 0.093 + id).r * 0.75 + lo * 0.35);
		c *= 0.70 + 0.35 * mi;
		col = mix(c, col * 0.85, gone);
		n3 = mix(vec3(n.xy, 1.0), n3, gone);
		rgh = mix(0.42 + 0.35 * mi, 0.93, gone);
		low = mix(n.z, 0.15, gone);
	} else if (kind == 5) {
		col *= vec3(1.0, 0.92, 0.80) * 0.95;
	}
	// dust, then sand
	float deep = sandy * 0.95 + (lo - 0.5) * 0.9 + (mi - 0.5) * 0.45 + (hi - 0.5) * 0.12 - 0.10;
	float cover = smoothstep(low * 0.55, low * 0.55 + 0.22, deep);
	vec3 s = texture(sand_diff, p / 5.5).rgb;
	s = mix(vec3(dot(s, vec3(0.333))), s, 0.45) * vec3(1.0, 0.738, 0.448) * (0.94 + 0.30 * lo) * 1.16;
	float film = clamp(0.20 + 0.5 * smoothstep(-0.2, 0.4, deep), 0.0, 0.7);
	col = mix(col, s * 0.85, film * 0.6);
	col = mix(col, s, cover);
	n3 = mix(n3, vec3(texture(sand_nor, p / 2.4).xy * 0.6 + 0.2, 1.0), cover);
	rgh = mix(mix(rgh, 0.95, film), 0.96, cover);
	vec4 l = room_light(UV2, mark.b);
	ALBEDO = col;
	vec4 lamp = lamp_light(UV2);
	EMISSION = col * (l.rgb + lamp.rgb);
	AO = l.a * lamp_open(lamp.a);
	AO_LIGHT_AFFECT = 0.0;
	if ((lit && UV2.x >= 0.0) || mark.b > 0.75) {
		IRRADIANCE = vec4(room_sky(), 1.0);
	}
	ROUGHNESS = rgh;
	SPECULAR = 0.35;
	NORMAL_MAP = n3;
	NORMAL_MAP_DEPTH = 0.8;
}
