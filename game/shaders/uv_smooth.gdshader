// Journey (painterly) variant of pixel_uv.gdshader: smooth filtered painted
// textures and soft wrapped light on trunks, branches and rocks.
// Optional whole-plant sway from the shared wind field.
shader_type spatial;
render_mode cull_back;
#include "res://game/shaders/pixel_common.gdshaderinc"
#include "res://game/shaders/wind.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 sway_root = vec3(0.0);
uniform float sway_height = 1.0;
uniform float sway_amount = 0.0;

void vertex() {
	if (sway_amount > 0.0) {
		vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(plant_sway(wpos, sway_root, sway_height, sway_amount), 0.0)).xyz;
	}
}

void fragment() {
	ALBEDO = texture(tex, UV).rgb * tint.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	vec3 lit = mix(vec3(0.72, 0.64, 0.68), vec3(1.05, 0.97, 0.88), smoothstep(0.25, 0.85, ndl));
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * mix(0.5, 1.0, ATTENUATION) / PI;
}
