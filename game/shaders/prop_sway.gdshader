// Wind for imported plant meshes (CC0 palms, shrubs, grass): the same shared
// wind field as the hand-built vegetation (wind.gdshaderinc). The whole plant
// bends from its root (quadratic in height, like plant_sway), and the upper
// part flutters (fronds, leaves) with gusts. Works per MeshInstance3D and per
// MultiMesh instance: the root is the instance origin.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "res://game/shaders/wind.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool use_vertex_color = false;
uniform float local_height = 5.0;     // mesh height in its own units
uniform float sway = 0.3;             // metres of bend at the top per unit wind
uniform float flutter = 0.05;         // frond / leaf flutter amplitude
uniform float roughness_v = 0.85;

varying float v_rel;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float rel = clamp(VERTEX.y / max(local_height, 0.01), 0.0, 1.5);
	vec3 w = wind_at(root, root.x * 0.37, 0.4) * sway * rel * rel;
	float gust = 0.5 + wind_strength + wind_gust * wind_gust_at(root);
	float ph = wind_time * 3.1 + dot(VERTEX, vec3(2.3, 1.7, 3.1)) + root.z * 0.7;
	vec3 fl = vec3(sin(ph), 0.45 * sin(ph * 1.3 + 1.0), cos(ph * 0.9)) * flutter * rel * rel * rel * gust;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(w + fl, 0.0)).xyz;
	v_rel = rel;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (t.a < 0.4) {
		discard;
	}
	vec3 c = albedo.rgb * t.rgb;
	if (use_vertex_color) {
		c *= COLOR.rgb;
	}
	// painterly: a touch darker at the root, sunlit tips
	c *= mix(0.82, 1.08, clamp(v_rel, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = roughness_v;
	BACKLIGHT = c * 0.35;
}
