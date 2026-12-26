shader_type spatial;
// Heaps of what has come down, and the sand that lies in the rooms (`sand`):
// laid on from above, with the slope's own faces from the side.
render_mode cull_back, diffuse_burley;
#include "res://game/shooter/ruins/ruin_light.gdshaderinc"
uniform sampler2D rubble_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rubble_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform bool sand = false;
varying vec4 mark;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	mark = CUSTOM0;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = wpos.xz;
	float lo = texture(noise, p * 0.045).r;
	float mi = texture(noise, p * 0.23).r;
	float hi = texture(noise, p * 1.1).r;
	vec3 s = texture(sand_diff, p / 5.5).rgb;
	s = mix(vec3(dot(s, vec3(0.333))), s, 0.45) * vec3(1.0, 0.875, 0.70) * (0.94 + 0.30 * lo) * 1.16;
	vec2 sn = (texture(sand_nor, p / 2.4).xy * 2.0 - 1.0) * 0.6;
	vec3 col = s;
	vec2 nn = sn;
	float ao = 1.0;
	if (!sand) {
		vec3 k = abs(wnrm);
		k = pow(k, vec3(4.0));
		k /= k.x + k.y + k.z;
		vec3 a = texture(rubble_diff, p / 2.1).rgb * k.y + texture(rubble_diff, wpos.zy / 2.1).rgb * k.x + texture(rubble_diff, wpos.xy / 2.1).rgb * k.z;
		vec3 h = texture(rubble_nh, p / 2.1).rgb;
		// (cement blocks and plaster, no brick: its red goes)
		float g = dot(a, vec3(0.30, 0.45, 0.25));
		col = mix(vec3(g), a, 0.30) * vec3(1.32, 1.20, 1.03) * (0.75 + 0.5 * mi);
		nn = (h.xy * 2.0 - 1.0) * 1.3;
		ao = mix(0.55, 1.0, h.z);
		float c = 0.62 * smoothstep(0.50, 0.80, lo * 0.55 + mi * 0.35 + (1.0 - h.z) * 0.30 + (wnrm.y - 0.8) * 0.5);
		c = max(c, 1.0 - smoothstep(0.05, 0.75, COLOR.a + (hi - 0.5) * 0.5 + (mi - 0.5) * 0.4));
		col = mix(col * vec3(0.86, 0.84, 0.82), s * 0.92, c * 0.9);
		nn = mix(nn, sn, c);
	}
	vec4 l = room_light(UV2, mark.b);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm + vec3(nn.x, 0.0, -nn.y)), 0.0)).xyz);
	ALBEDO = col;
	EMISSION = col * l.rgb;
	AO = l.a * ao;
	AO_LIGHT_AFFECT = 0.0;
	if ((lit && UV2.x >= 0.0) || mark.b > 0.75) {
		IRRADIANCE = vec4(room_sky(), 1.0);
	}
	ROUGHNESS = 0.96;
	SPECULAR = 0.2;
}
