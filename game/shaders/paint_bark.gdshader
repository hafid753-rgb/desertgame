// Painterly bark (owner's trunk reference): big vertical bark plates painted
// in purple-brown, red and orange, separated by dark crack lines, lit in
// flat warm bands with purple shadow. UV is in metres (u round the trunk,
// v along it), as written by PaintTree.
shader_type spatial;
render_mode specular_disabled, diffuse_lambert;
#include "res://game/shaders/wind.gdshaderinc"

// owner: desaturated wood - grey-browns with only a hint of warmth
uniform vec4 plate_a : source_color = vec4(0.36, 0.31, 0.31, 1.0);   // grey-brown
uniform vec4 plate_b : source_color = vec4(0.50, 0.41, 0.36, 1.0);   // weathered brown
uniform vec4 plate_c : source_color = vec4(0.66, 0.57, 0.49, 1.0);   // sun-bleached
uniform vec4 crack_col : source_color = vec4(0.15, 0.13, 0.13, 1.0);
uniform vec4 shadow_col : source_color = vec4(0.15, 0.14, 0.16, 1.0);   // desaturated (owner)
uniform vec2 plate_size = vec2(0.13, 0.38);
uniform float sway = 0.3;
instance uniform float sway_height = 4.0;   // set per tree
uniform float ambient_keep = 0.35;
instance uniform float crown_r = 2.0;       // limb reach (m), set per tree
instance uniform float branch_amount = 1.0;

varying float v_jit;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float rel = clamp(VERTEX.y / max(sway_height, 0.01), 0.0, 1.5);
	vec3 w = wind_at(root, root.x * 0.37, 0.4) * sway * rel * rel;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w += branch_sway(wp, NODE_POSITION_WORLD, crown_r, branch_amount);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(w, 0.0)).xyz;
}

void fragment() {
	vec2 p = UV / plate_size;
	p.x += sin(p.y * 0.9) * 0.3;
	vec2 g = floor(p);
	float f1 = 9.0, f2 = 9.0;
	vec2 id = g;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 c = g + vec2(float(i), float(j));
		vec2 o = c + vec2(hash(c), hash(c + 5.3)) * 0.85;
		float dd = length((p - o) * vec2(1.0, 0.8));
		if (dd < f1) { f2 = f1; f1 = dd; id = c; } else if (dd < f2) { f2 = dd; }
	}
	float h = hash(id + 2.2);
	vec3 col = h < 0.3 ? plate_a.rgb : (h < 0.66 ? plate_b.rgb : plate_c.rgb);
	col *= 0.88 + 0.24 * hash(id + 9.1);
	// strokes inside each plate (dry-brush streaks along the trunk)
	col *= 0.93 + 0.1 * hash(vec2(floor(p.x * 6.0), id.y));
	float edge = f2 - f1;
	col = mix(crack_col.rgb, col, smoothstep(0.025, 0.07, edge));
	ALBEDO = col;
	AO = ambient_keep;
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = shadow_col.rgb * 0.75;
	v_jit = (h - 0.5) * 0.3;
	ROUGHNESS = 1.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT) + v_jit;
	float lit = smoothstep(0.0, 0.08, nl) * 0.6 + smoothstep(0.35, 0.45, nl) * 0.4;
	lit *= mix(0.3, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit / PI * 1.2;
}
