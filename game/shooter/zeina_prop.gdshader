shader_type spatial;
// Poly Haven's props in the district: their own colour, roughness and relief,
// under the dust of the street. Sand lies on what faces up and creeps up from
// the foot of things. COLOR (the instance's) tints them; its alpha is how much
// of the sky's light reaches them (tools/ruins/light.py; 1 out of doors).
render_mode depth_prepass_alpha;
uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 base : source_color = vec4(1.0);
uniform float metal = 1.0;
uniform float rough = 1.0;
uniform float cutoff = 0.0;
uniform float relief = 1.0;
uniform float dust = 0.55;
uniform float foot = 0.22;                      // how high the sand creeps, metres
uniform vec3 dust_color : source_color = vec3(0.70, 0.55, 0.39);
uniform float glow = 0.0;                       // a lamp's glass or shade
uniform float paint = 0.0;                      // 1: COLOR is paint worn off the texture
global uniform float eye_open;
global uniform float night;
#include "town/lamp_air.gdshaderinc"
instance uniform vec4 own : instance_index(0) = vec4(1.0);          // a piece that stands by itself has its tint and light here (ZeinaProps.one)
varying vec3 wpos;
varying float tall;
varying vec3 lamps_;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tall = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	lamps_ = lamp_air_light(wpos, normalize(MODEL_NORMAL_MATRIX * NORMAL));
}

void fragment() {
	vec4 c = texture(diff, UV) * base;
	vec4 made = COLOR * own;
	vec3 tint = pow(max(made.rgb, vec3(0.0)), vec3(2.2));
	if (cutoff > 0.0 && c.a < cutoff) {
		discard;
	}
	vec3 m = texture(arm, UV).rgb;
	vec3 n3 = texture(nor, UV).rgb;
	vec3 tn = vec3(n3.xy * 2.0 - 1.0, 1.0);
	tn.xy *= relief;
	tn.z = sqrt(max(1.0 - dot(tn.xy, tn.xy), 0.02));
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(normalize(TANGENT * tn.x + BINORMAL * tn.y + NORMAL * tn.z), 0.0)).xyz);
	float g = texture(noise, wpos.xz * 0.31 + wpos.y * 0.17).r * 0.6 + texture(noise, wpos.xz * 1.9 + wpos.yy * 1.3).r * 0.4;
	float lie = smoothstep(0.35, 0.95, wn.y) * smoothstep(0.75 - dust * 0.8, 1.15 - dust * 0.6, g + 0.35 * (1.0 - m.r));
	float creep = (1.0 - smoothstep(foot * 0.25, foot, tall + (g - 0.5) * foot)) * 0.75;
	float veil = 0.22 * dust;
	float d = clamp(max(lie, max(creep * step(0.001, foot), veil * (0.5 + g))) , 0.0, 0.92);
	vec3 col = c.rgb * tint;
	if (paint > 0.0) {
		float w = texture(noise, wpos.xz * 0.77 + wpos.y * 2.1).r * 0.55 + texture(noise, wpos.zx * 3.7 + wpos.y).r * 0.45;
		col = mix(c.rgb, tint * (0.75 + 0.5 * dot(c.rgb, vec3(0.3333))), paint * smoothstep(0.40, 0.47, w + 0.10 * (m.r - 0.5)));
	}
	ALBEDO = mix(col, dust_color * (0.82 + 0.3 * g), d);
	AO = mix(m.r, 1.0, d * 0.5) * max(made.a, 0.13);
	AO_LIGHT_AFFECT = 0.25;
	// in a room: what comes in at its windows (ruins/ruin_light.gdshaderinc)
	IRRADIANCE = vec4(mix(vec3(0.34, 0.335, 0.32), vec3(0.60, 0.595, 0.575), eye_open) * mix(vec3(1.0), vec3(0.030, 0.026, 0.022), night), 1.0 - smoothstep(0.55, 0.92, made.a));
	ROUGHNESS = mix(clamp(m.g * rough, 0.12, 1.0), 0.97, d);
	METALLIC = m.b * metal * (1.0 - d);
	SPECULAR = mix(0.5, 0.25, d);
	EMISSION = col * glow + ALBEDO * lamps_;
	NORMAL_MAP = vec3(tn.xy * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = mix(1.0, 0.45, d);
}
