shader_type spatial;
// Doors, gates, shutters and tiles of the town's houses, off the shared sheet
// (fronts.gdshaderinc). COLOR = the paint; CUSTOM0 = the thing's number, a
// number per house, how open to the sky it hangs (1 the street), unused.
render_mode cull_back, diffuse_burley;
#include "fronts.gdshaderinc"
#include "lamp_air.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float eye_open;
global uniform float night;
varying flat vec4 cell;
varying vec4 mark;
varying vec3 lamps_;

void vertex() {
	mark = CUSTOM0;
	cell = cell_of(CUSTOM0.r);
	lamps_ = lamp_air_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(MODEL_NORMAL_MATRIX * NORMAL));
}

void fragment() {
	vec4 c;
	vec4 n;
	look_up(cell, UV, dFdx(UV), dFdy(UV), c, n);
	vec3 col = painted(c, n, COLOR.rgb);
	// no two of them are quite alike: sun, dust
	float g = texture(noise, UV * 0.37 + mark.g * 7.0).r;
	col *= 0.90 + 0.18 * g;
	col = mix(col, vec3(0.50, 0.37, 0.24), 0.03 + 0.07 * smoothstep(0.45, 0.80, g));
	ALBEDO = col;
	ROUGHNESS = clamp(n.b + 0.12 * g, 0.12, 1.0);
	SPECULAR = 0.35;
	NORMAL_MAP = vec3(n.xy, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	AO = max(mark.b, 0.13);
	AO_LIGHT_AFFECT = 0.0;
	IRRADIANCE = vec4(mix(vec3(0.34, 0.335, 0.32), vec3(0.60, 0.595, 0.575), eye_open) * mix(vec3(1.0), vec3(0.030, 0.026, 0.022), night), 1.0 - smoothstep(0.55, 0.92, mark.b));
	EMISSION = col * lamps_;
}
