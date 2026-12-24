shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The scavenger's cloth and gear (scav_cloth.gdshader) on a zombie: a boot goes
// where its foot goes.

uniform sampler2D colour : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D cloth : hint_default_black, repeat_disable, filter_linear_mipmap;
uniform sampler2D canvas : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float canvas_tiles = 38.0;
uniform float canvas_depth : hint_range(0.0, 2.0) = 0.55;
uniform float canvas_shade : hint_range(0.0, 1.0) = 0.42;
uniform float relief_depth : hint_range(0.0, 2.0) = 1.0;
uniform float fuzz : hint_range(0.0, 1.0) = 0.22;

#include "res://game/shooter/zombie_cut.gdshaderinc"

void vertex() {
	limb = UV2;
}

uniform float ao_least : hint_range(0.0, 1.0) = 0.42;    // the baked hollows never go to black: the picture lays its own shade (SSAO) over them

void fragment() {
	if (cut_left(UV, 0.004) < 0.0) {
		discard;
	}
	vec3 o = texture(orm, UV).rgb;
	float k = texture(cloth, UV).r;
	vec3 w = texture(canvas, UV * canvas_tiles).rgb;
	vec2 n = (texture(relief, UV).rg * 2.0 - 1.0) * relief_depth;
	n += (w.rg * 2.0 - 1.0) * canvas_depth * k;
	NORMAL_MAP = vec3(clamp(n, -0.98, 0.98) * 0.5 + 0.5, 1.0);
	ALBEDO = texture(colour, UV).rgb * mix(1.0, 1.0 + (w.b - 0.61) * 1.6, k * canvas_shade);
	AO = mix(ao_least, 1.0, o.r);
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	SPECULAR = mix(0.45, 0.22, k);
	RIM = fuzz * k;
	RIM_TINT = 0.7;
}
