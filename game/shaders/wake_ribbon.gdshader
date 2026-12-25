// Surf wake ribbon: the sheet of sand thrown off the blade, left behind as a
// crisp bright streak with a softer band around it (owner reference: the white
// wake behind a board). UV.x across the ribbon (0..1), UV.y metres along it,
// COLOR.a = age fade. No round smoke puffs.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_lambert, specular_disabled;

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.86, 1.0);
uniform vec4 sheet : source_color = vec4(0.97, 0.82, 0.66, 1.0);
uniform float core_width = 0.18;

#include "res://game/shaders/path_sheet.gdshaderinc"

// It lies on the sand and spreads as it settles.
void vertex() {
	int i = point(VERTEX.x);
	float age = age_of(i);
	float u = VERTEX.y;
	VERTEX = u_where[i].xyz + u_side[i].xyz * u_more[i].y * (1.0 + age * 0.6) * (u - 0.5);
	NORMAL = vec3(0.0, 1.0, 0.0);
	UV = vec2(u, u_more[i].z);
	COLOR = vec4(1.0, 1.0, 1.0, (1.0 - age) * (1.0 - age) * begun(i));
}

float hash(float x) { return fract(sin(x * 91.7) * 43758.5453); }

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	// streaks of grains running along the wake
	float lane = floor(UV.x * 14.0);
	float streak = 0.55 + 0.45 * sin(UV.y * (6.0 + hash(lane) * 9.0) + hash(lane + 3.0) * 6.28);
	float band = (1.0 - smoothstep(0.35, 1.0, x)) * streak;
	float c = 1.0 - smoothstep(core_width * 0.5, core_width, x);
	vec3 col = mix(sheet.rgb, core.rgb, c);
	ALBEDO = col;
	EMISSION = col * 0.25 * c;
	// the wake runs back up the slip face past the chase camera: fade it near
	// the lens, or that stretch becomes a screen-wide beam in perspective
	float near = smoothstep(2.5, 8.0, -VERTEX.z);
	EMISSION *= near;
	ALPHA = clamp((band * 0.55 + c * 0.9) * COLOR.a * near, 0.0, 1.0);
	ROUGHNESS = 1.0;
}
