// Painterly foliage tuft (owner's tree references: brush-stroke needle tufts,
// dark interior, bright sunlit tips, blue-teal shade). One card = a fan of
// tapered brush strokes radiating from the base (UV (0.5, 1)) toward the tip.
// Opaque with alpha scissor (sorts and casts shadows like geometry).
// Per instance: COLOR.rgb = crown normal * 0.5 + 0.5 (smooth crown lighting,
// not the card's flat normal), COLOR.a = baked AO (inner tufts darker);
// INSTANCE_CUSTOM.x = seed, .y = dryness (0 green .. 1 orange dead needles),
// .z = height up its tree / the tree's sway height, .w = the tree's wind
// phase: the tuft rides the same whole-tree bend as the bark (they move as
// one plant), plus its own flutter.
shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
#include "res://game/shaders/wind.gdshaderinc"

uniform vec4 base_col : source_color = vec4(0.16, 0.22, 0.13, 1.0);   // deep interior
uniform vec4 mid_col : source_color = vec4(0.36, 0.45, 0.20, 1.0);
uniform vec4 tip_col : source_color = vec4(0.80, 0.80, 0.32, 1.0);    // sunlit yellow-green
uniform vec4 dry_col : source_color = vec4(0.88, 0.52, 0.20, 1.0);    // orange dead needles
uniform vec4 shade_col : source_color = vec4(0.12, 0.17, 0.26, 1.0);  // blue-teal shadow
uniform float strokes = 9.0;
uniform float spread = 0.85;          // half fan angle (rad)
uniform float sway = 0.3;            // whole-tree bend, metres per unit wind at rel 1
uniform float flutter = 0.035;
instance uniform float crown_r = 2.0;       // the tree's limb reach (m)
instance uniform float branch_amount = 1.0; // 0 for ground scrub
uniform float ambient_keep = 0.35;
uniform float shadow_strength = 0.8;

varying vec3 v_crown;
varying float v_ao;
varying vec2 v_seed;
varying float v_jit;
varying float v_face;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float rel = clamp(1.0 - UV.y, 0.0, 1.0);
	float rt = clamp(INSTANCE_CUSTOM.z, 0.0, 1.5);
	// the tree's bend at this height (same field, phase and response as the
	// bark), then the tuft's own flutter growing toward its tip
	vec3 w = wind_at(root, INSTANCE_CUSTOM.w, 0.4) * sway * rt * rt;
	float gust = 0.5 + wind_strength + wind_gust * wind_gust_at(root);
	// the tuft rides its limb rigidly (same branch function as the bark, at
	// the tuft's attachment point), then a calm leaf flutter toward its tip
	w += branch_sway(root, NODE_POSITION_WORLD, crown_r, branch_amount);
	float ph = wind_time * 1.7 + root.x * 0.6 + root.z * 0.45;
	w += vec3(sin(ph), 0.25 * sin(ph * 1.3), cos(ph * 0.8)) * flutter * rel * gust;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(w, 0.0)).xyz;
	// card facing (for the edge-on fade)
	v_face = abs(dot(normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), normalize(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)));
	v_crown = normalize(COLOR.rgb * 2.0 - 1.0);
	v_ao = COLOR.a;
	v_seed = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 b = vec2(0.5, 1.0);
	vec2 d = UV - b;
	float r = length(d);
	float th = atan(d.x, -d.y);
	float seed = v_seed.x;
	float best = 0.0;
	float tone = 0.0;
	float rr = 0.0;
	float cover = 0.0;
	float px = length(fwidth(UV)) * 0.7;     // one pixel in UV units
	for (int k = 0; k < 14; k++) {
		if (float(k) >= strokes) break;
		float fk = float(k);
		float h1 = hash(vec2(fk, seed * 13.7));
		float h2 = hash(vec2(fk + 3.1, seed * 7.3));
		float h3 = hash(vec2(fk + 7.7, seed * 3.9));
		float a = mix(-spread, spread, (fk + 0.5) / strokes) + (h1 - 0.5) * 0.25;
		float len = mix(0.55, 1.0, h2);
		float curve = (h3 - 0.5) * 0.6;
		float ak = a + curve * r * r;
		float t = r / len;
		// tapered stroke: wide near the base third, needle-thin at the tip
		float wdt = 0.075 * pow(max(0.0, 1.0 - t), 0.55) * smoothstep(0.0, 0.12, t) + 0.004;
		float dist = abs(th - ak) * r;
		float w_eff = max(wdt, px);             // no sub-pixel needles (shimmer)
		float inside = smoothstep(w_eff + px, w_eff - px * 0.5, dist) * step(t, 1.0);
		if (inside > 0.02 && h2 >= best) {
			best = h2 + 0.001;
			tone = h1;
			rr = t;
		}
		cover = max(cover, inside);
	}
	if (best <= 0.0) discard;
	// edge-on cards read as lines: fade them (the crossed card takes over)
	cover *= smoothstep(0.08, 0.3, v_face);
	float dry = v_seed.y;
	vec3 col = mix(base_col.rgb, mid_col.rgb, smoothstep(0.0, 0.55, rr));
	col = mix(col, tip_col.rgb, smoothstep(0.45, 1.0, rr) * (0.55 + 0.45 * tone));
	col = mix(col, mix(dry_col.rgb * 0.6, dry_col.rgb, rr), dry);
	col *= 0.88 + 0.24 * tone;
	col *= mix(0.55, 1.0, v_ao);
	ALBEDO = col;
	AO = ambient_keep;
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = shade_col.rgb * shadow_strength * mix(0.6, 1.0, v_ao) * (1.0 - dry * 0.5);
	NORMAL = normalize((VIEW_MATRIX * vec4(v_crown, 0.0)).xyz);
	v_jit = (tone - 0.5) * 0.35;
	ALPHA = cover;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ROUGHNESS = 1.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT) + v_jit;
	float lit = smoothstep(-0.05, 0.12, nl) * 0.7 + smoothstep(0.35, 0.5, nl) * 0.3;
	lit *= mix(0.25, 1.0, ATTENUATION);
	// a little light through the needles from behind (translucency)
	float back = max(0.0, -nl) * 0.18;
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * (lit + back) / PI * 1.2;
}
