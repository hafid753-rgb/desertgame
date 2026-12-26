shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, sss_mode_skin;
// His skin: the painted map, and pores from a 25 mm tile for close range.

uniform sampler2D colour : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float pore_tiles = 10.0;
uniform float pore_depth : hint_range(0.0, 2.0) = 0.8;
uniform float scatter : hint_range(0.0, 1.0) = 0.26;

uniform float ao_least : hint_range(0.0, 1.0) = 0.32;    // the baked hollows never go to black: the picture lays its own shade (SSAO) over them

void fragment() {
	vec3 o = texture(orm, UV).rgb;
	vec3 p = texture(pores, UV * pore_tiles).rgb;
	vec2 n = texture(relief, UV).rg * 2.0 - 1.0;
	n += (p.rg * 2.0 - 1.0) * pore_depth;
	NORMAL_MAP = vec3(clamp(n, -0.98, 0.98) * 0.5 + 0.5, 1.0);
	ALBEDO = texture(colour, UV).rgb * mix(1.0, 0.72 + 0.32 * p.b, 0.55);
	AO = mix(ao_least, 1.0, o.r);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = clamp(o.g + 0.07 + (1.0 - p.b) * 0.22, 0.0, 1.0);
	SPECULAR = 0.36;
	METALLIC = 0.0;
	SSS_STRENGTH = scatter;
}
