shader_type spatial;
// Clay roof tiles (tools/town/parts.py): UV = metres along the eave and up the
// slope, COLOR the clay. Round tiles in rows, each a little different.
render_mode cull_back, diffuse_burley;
#include "lamps.gdshaderinc"
uniform vec2 size = vec2(0.24, 0.36);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = UV / size;
	float w = max(fwidth(p.x), fwidth(p.y));
	float near_ = 1.0 - smoothstep(0.25, 0.75, w);
	vec2 c = floor(p);
	vec2 f = p - c;
	float x = f.x * 2.0 - 1.0;                       // over the tile's back
	float round_ = 1.0 - x * x;
	float k = hash(c);
	float big = texture(noise, UV * 0.13).r;
	vec3 col = COLOR.rgb * mix(1.0, 0.72 + 0.50 * k, 0.55 * near_ + 0.25) * (0.88 + 0.22 * big);
	col = mix(col, vec3(0.56, 0.43, 0.29), 0.07 + 0.14 * smoothstep(0.45, 0.85, big));
	// the shade in the valleys and under each row's lip
	float shade = mix(1.0, (0.42 + 0.58 * smoothstep(0.0, 0.5, round_)) * (0.55 + 0.45 * smoothstep(0.0, 0.16, f.y)), near_);
	ALBEDO = col * mix(0.80, shade, near_);
	NORMAL_MAP = vec3(0.5 + 0.40 * x * near_, 0.5 - 0.10 * near_, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
	vec4 l = lamp_light(UV2);
	EMISSION = ALBEDO * l.rgb;
	AO = lamp_open(l.a);
}
