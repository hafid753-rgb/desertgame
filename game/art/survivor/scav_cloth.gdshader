shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// What the scavenger wears: painted sheets, and over cloth a fine canvas weave
// for close range (its own mipmaps fade it out with distance).

uniform sampler2D colour : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D cloth : hint_default_black, repeat_disable, filter_linear_mipmap;
uniform sampler2D canvas : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float canvas_tiles = 38.0;
uniform float canvas_depth : hint_range(0.0, 2.0) = 0.55;
uniform float canvas_shade : hint_range(0.0, 1.0) = 0.42;
uniform float relief_depth : hint_range(0.0, 2.0) = 1.0;
uniform float fuzz : hint_range(0.0, 1.0) = 0.10;                 // (more, and in a room every seam had a bright edge)

uniform float ao_least : hint_range(0.0, 1.0) = 0.30;    // the baked hollows never go to black: the picture lays its own shade (SSAO) over them
uniform vec3 dye = vec3(1.0);                            // the cloth dyed over (linear), and how much of its own paint still shows
uniform float paint : hint_range(0.0, 2.0) = 1.0;
uniform float hollow : hint_range(0.0, 1.0) = 0.35;      // dirt in the folds

void fragment() {
	vec3 o = texture(orm, UV).rgb;
	float k = texture(cloth, UV).r;
	vec3 w = texture(canvas, UV * canvas_tiles).rgb;
	vec2 n = (texture(relief, UV).rg * 2.0 - 1.0) * relief_depth;
	n += (w.rg * 2.0 - 1.0) * canvas_depth * k;
	NORMAL_MAP = vec3(clamp(n, -0.98, 0.98) * 0.5 + 0.5, 1.0);
	vec3 c = texture(colour, UV).rgb;
	c = mix(vec3(dot(c, vec3(0.30, 0.55, 0.15))), c, paint) * dye;
	ALBEDO = max(c, vec3(0.0)) * mix(1.0, 1.0 + (w.b - 0.61) * 1.6, k * canvas_shade) * mix(1.0 - hollow, 1.0, smoothstep(0.15, 0.75, o.r));
	AO = mix(ao_least, 1.0, o.r);
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	SPECULAR = mix(0.45, 0.22, k);
	RIM = fuzz * k;
	RIM_TINT = 0.7;
}
