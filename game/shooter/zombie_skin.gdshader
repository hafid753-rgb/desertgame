shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, sss_mode_skin;
// Dead skin: the painted map (tools/zombie/colour.py), pores up close, wet where
// the map is smooth (blood, open flesh).

uniform sampler2D colour : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float pore_tiles = 10.0;
uniform float pore_depth : hint_range(0.0, 2.0) = 0.7;
uniform vec3 tone : source_color = vec3(1.0);

void fragment() {
	vec3 o = texture(orm, UV).rgb;
	vec3 p = texture(pores, UV * pore_tiles).rgb;
	float wet = smoothstep(0.50, 0.34, o.g);
	vec2 n = texture(relief, UV).rg * 2.0 - 1.0;
	n += (p.rg * 2.0 - 1.0) * pore_depth * (1.0 - wet);
	NORMAL_MAP = vec3(clamp(n, -0.98, 0.98) * 0.5 + 0.5, 1.0);
	ALBEDO = texture(colour, UV).rgb * tone * mix(1.0, 0.74 + 0.30 * p.b, 0.5 * (1.0 - wet));
	AO = o.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = clamp(o.g + (1.0 - p.b) * 0.16 * (1.0 - wet), 0.0, 1.0);
	SPECULAR = mix(0.32, 0.5, wet);
	SSS_STRENGTH = 0.10;
}
