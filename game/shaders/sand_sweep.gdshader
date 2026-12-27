// Swept sand plume sheet (SandSpray): a curved ribbon swept along the
// board's path (PathSheet). UV.x runs across the profile (0 at the blade, 1 at
// the plume's crest), UV.y is distance along the path; COLOR.a is the age fade.
// Grainy fbm noise scrolls out along the profile so the sheet reads as
// streaming sand rather than a solid card; soft edges + depth fade.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, diffuse_lambert_wrap, specular_disabled;

uniform vec4 sand : source_color = vec4(0.93, 0.76, 0.58, 1.0);
uniform vec4 sand_lit : source_color = vec4(1.0, 0.9, 0.74, 1.0);
uniform float opacity = 0.75;
uniform float grain_scale = 7.0;
uniform float flow = 2.4;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

#include "res://game/shaders/path_sheet.gdshaderinc"

// The plume out of the blade, up and over to the outside of the turn; it
// rises, spreads and falls back with age. Lower on the inside.
void vertex() {
	int i = point(VERTEX.x);
	float u = VERTEX.y;
	float side = VERTEX.z;
	float scale = side > 0.0 ? 1.0 : 0.45;
	float age = age_of(i);
	float much = u_side[i].w;
	float carve = u_way[i].w;
	// capped at sizes the cushion can actually throw sand to: unbounded, at
	// boost speed the sheet ballooned to ~10 m and its edges swept past the
	// chase camera as bright beams
	float reach = min((0.25 + 1.5 * carve + 0.6 * much) * scale * (1.0 + age * 1.3), 2.2 * scale);
	float lift = min((0.2 + 0.9 * carve + 0.55 * much) * scale * (1.0 + age * 0.9), 1.4 * scale);
	VERTEX = u_where[i].xyz + u_side[i].xyz * side * (0.08 + u * reach) - u_way[i].xyz * min(age * u_more[i].x * 0.12, 1.5) * u;
	VERTEX.y += lift * sin(u * PI * 0.62) - 4.9 * age * age * u * 0.6;
	NORMAL = vec3(0.0, 1.0, 0.0);
	UV = vec2(u, u_more[i].z);
	COLOR = vec4(1.0 - age, 1.0, 1.0, (1.0 - age) * begun(i) * (much > 0.0 ? clamp(0.45 + much * 1.6, 0.0, 1.0) : 0.0));
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float a = 0.5, s = 0.0;
	for (int k = 0; k < 4; k++) { s += a * vnoise(p); p = p * 2.07 + 13.1; a *= 0.5; }
	return s;
}

void fragment() {
	vec2 q = vec2(UV.x * 2.2 - TIME * flow * 0.35, UV.y * 1.1);
	float n = fbm(q * grain_scale * 0.25);
	float streak = fbm(vec2(UV.x * 1.5 - TIME * flow * 0.5, UV.y * 9.0));
	float body = smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.55, 1.0, UV.x));
	float a = COLOR.a * body * (0.35 + 0.9 * n * streak) * opacity;
	// dissolve: older sheets break up into clumps first
	a *= smoothstep(0.75 - COLOR.r * 0.8, 1.05 - COLOR.r * 0.8, n);
	// soft intersection with the dune
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 wp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene_z = -wp.z / wp.w;
	a *= clamp((scene_z - (-VERTEX.z)) / 0.25, 0.0, 1.0);
	ALBEDO = mix(sand.rgb, sand_lit.rgb, n);
	// plumes that fly past the chase camera fade out near the lens
	a *= smoothstep(2.5, 6.0, -VERTEX.z);
	ALPHA = clamp(a, 0.0, 1.0);
	BACKLIGHT = vec3(0.55, 0.42, 0.3);     // sun through the sand
}
