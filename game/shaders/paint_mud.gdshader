// Mud-brick walls (owner's village drawings): hand-plastered earth in the
// flat cel style of the references: a warm ochre lit side, a darker
// orange-brown shadow (not grey: the shadow keeps the earth's hue), the top
// rims bleached lighter by the sun, a darker splash band at the foot (rain
// and sand thrown up), soft horizontal trowel strokes, a few cracks, sand
// banked against the base (UV2.y = height above the ground).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 lit_col : source_color = vec4(0.88, 0.62, 0.42, 1.0);
uniform vec4 shade_col : source_color = vec4(0.5, 0.27, 0.18, 1.0);
uniform vec4 rim_col : source_color = vec4(0.96, 0.8, 0.6, 1.0);
uniform vec4 foot_col : source_color = vec4(0.62, 0.4, 0.28, 1.0);
uniform vec4 sand_color : source_color = vec4(0.86, 0.6, 0.47, 1.0);
uniform float sand_height = 0.5;

varying vec3 wpos;
varying vec3 wnrm;
varying float v_h;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_h = UV2.y;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec2 wall = vec2(wpos.x + wpos.z, wpos.y);
	// trowel strokes: long, soft, mostly horizontal
	float stroke = vnoise(vec2(wall.x * 1.3, wall.y * 6.0)) * 0.6 + vnoise(wall * vec2(3.0, 11.0)) * 0.4;
	vec3 col = COLOR.rgb * lit_col.rgb * (0.94 + 0.12 * stroke);
	// sun-bleached tops and roof rims
	col = mix(col, rim_col.rgb * COLOR.rgb, smoothstep(0.6, 0.95, n.y) * 0.6);
	// the splash band at the foot
	float foot = 1.0 - smoothstep(0.15, 0.7, v_h + (vnoise(wall * 4.0) - 0.5) * 0.25);
	col = mix(col, foot_col.rgb, foot * 0.5);
	// a few thin cracks
	float ck = smoothstep(0.012, 0.0, abs(vnoise(wall * vec2(2.0, 0.7)) - 0.5)) * step(0.7, vnoise(wall * 0.4 + 7.0));
	col = mix(col, shade_col.rgb * 0.6, ck * 0.5 * (1.0 - n.y));
	// sand banked at the base
	float bank = 1.0 - smoothstep(0.0, sand_height, v_h + vnoise(wpos.xz * 1.6) * 0.18);
	col = mix(col, sand_color.rgb, bank);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	// shadows keep the earth's hue: a warm brown fill instead of grey ambient
	EMISSION = col * shade_col.rgb * 0.55;
	AO = 0.4;
	AO_LIGHT_AFFECT = 0.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	// flat painted bands: lit / half / shadow
	float lit = smoothstep(0.28, 0.34, nl) * 0.6 + smoothstep(0.0, 0.06, nl) * 0.4;
	lit *= mix(0.3, 1.0, step(0.5, ATTENUATION));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit / PI * 1.1;
}
