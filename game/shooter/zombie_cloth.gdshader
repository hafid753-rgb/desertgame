shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Their clothes: the painted sheet with the tears in its alpha (never fully
// smooth: threads end in steps), and a fine weave for close range. The inside
// shows through the holes, darker.

uniform sampler2D colour : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D canvas : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float canvas_tiles = 46.0;

#include "res://game/shooter/zombie_cut.gdshaderinc"

void vertex() {
	limb = UV2;
}

uniform float ao_least : hint_range(0.0, 1.0) = 0.42;    // the baked hollows never go to black: the picture lays its own shade (SSAO) over them

void fragment() {
	float left = cut_left(UV, 0.030);
	if (left < 0.0) {
		discard;
	}
	vec4 c = texture(colour, UV);
	vec3 o = texture(orm, UV).rgb;
	vec3 w = texture(canvas, UV * canvas_tiles).rgb;
	float dry = smoothstep(0.62, 0.80, o.g);
	vec2 n = texture(relief, UV).rg * 2.0 - 1.0;
	n += (w.rg * 2.0 - 1.0) * 0.5 * dry;
	NORMAL_MAP = vec3(clamp(n, -0.98, 0.98) * 0.5 + 0.5, 1.0);
	ALBEDO = c.rgb * mix(1.0, 1.0 + (w.b - 0.61) * 1.5, 0.45 * dry) * (FRONT_FACING ? 1.0 : 0.45);
	float soaked = smoothstep(0.085, 0.0, left + 0.03 * cut_noise(UV * 70.0));            // round a cut
	ALBEDO = mix(ALBEDO, vec3(0.035, 0.006, 0.005), soaked * 0.92);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	AO = mix(ao_least, 1.0, o.r);
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = o.g;
	SPECULAR = mix(0.20, 0.10, dry);              // dried blood is as dull as the cloth
}
