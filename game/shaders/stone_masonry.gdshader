// Mauritanian dry-stone masonry (Chinguetti / Ouadane ksour) and Adrar rock.
// Procedural and world-space, so modular boxes of any size share one
// material and never stretch: irregular courses of flat stones with dark
// joints, per-stone colour variation, sand banked against the foot of walls
// and a dusty, sun-bleached top. mode 1 = natural rock (sandstone strata,
// cracks) for cliffs and boulders. Vertex colour tints each piece.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform int mode = 0;
uniform vec4 stone_a : source_color = vec4(0.62, 0.40, 0.29, 1.0);
uniform vec4 stone_b : source_color = vec4(0.47, 0.30, 0.22, 1.0);
uniform vec4 stone_c : source_color = vec4(0.71, 0.55, 0.42, 1.0);
uniform vec4 joint_color : source_color = vec4(0.22, 0.14, 0.11, 1.0);
uniform vec4 sand_color : source_color = vec4(0.86, 0.6, 0.47, 1.0);
uniform float course = 0.2;
uniform float stone_len = 0.38;
uniform float joint = 0.07;
uniform float sand_height = 0.35;   // metres above the local ground (UV2.y)
uniform float strata = 1.1;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// returns (stone colour mix id, joint mask)
vec2 masonry(vec2 uv) {
	float row = floor(uv.y / course);
	float rh = hash(vec2(row, 3.1));
	float u = uv.x / stone_len + rh * 7.0;
	// irregular stone lengths: warp the column index per row
	float col = floor(u + 0.35 * sin(row * 1.7 + floor(u) * 2.3));
	float fu = fract(u + 0.35 * sin(row * 1.7 + floor(u) * 2.3));
	float fv = fract(uv.y / course);
	// thin flat stones are wedged into some joints
	float jv = joint * (0.8 + 0.6 * hash(vec2(col, row)));
	float m = max(smoothstep(jv, 0.0, fu) + smoothstep(1.0 - jv, 1.0, fu) * 0.9,
		smoothstep(jv * 1.4, 0.0, fv) + smoothstep(1.0 - jv * 0.9, 1.0, fv));
	return vec2(hash(vec2(col, row) * 1.37), clamp(m, 0.0, 1.0));
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 an = abs(n);
	vec2 uv = an.x > an.z ? vec2(wpos.z, wpos.y) : vec2(wpos.x, wpos.y);
	if (an.y > 0.75) uv = wpos.xz;
	vec3 base;
	float joints = 0.0;
	if (mode == 0) {
		vec2 ms = masonry(uv);
		float id = ms.x;
		base = id < 0.45 ? mix(stone_a.rgb, stone_b.rgb, id / 0.45) : mix(stone_a.rgb, stone_c.rgb, (id - 0.45) / 0.55);
		base *= 0.88 + 0.24 * vnoise(uv * 9.0);
		joints = ms.y;
		base = mix(base, joint_color.rgb, joints * 0.85);
	} else {
		// sandstone strata with soft wavy bedding and vertical cracks
		float h = wpos.y + 0.6 * vnoise(wpos.xz * 0.08) + 0.15 * vnoise(uv * 0.7);
		float band = fract(h / strata);
		float bid = hash(vec2(floor(h / strata), 1.0));
		base = mix(stone_b.rgb, stone_c.rgb, bid);
		base = mix(base, stone_a.rgb, smoothstep(0.75, 1.0, band) * 0.6);
		base *= 0.82 + 0.3 * vnoise(uv * 3.0) * vnoise(uv * 0.6 + 4.0);
		float crack = smoothstep(0.035, 0.0, abs(fract(uv.x * 0.37 + vnoise(uv * vec2(0.4, 0.15)) * 0.8) - 0.5));
		base = mix(base, joint_color.rgb, crack * 0.5 * step(an.y, 0.75));
		joints = crack;
	}
	// sun-bleached, dusty tops; sand banked at the foot (UV2.y = height above ground)
	base = mix(base, sand_color.rgb, smoothstep(0.55, 1.0, n.y) * 0.45);
	float foot = 1.0 - smoothstep(0.0, sand_height, UV2.y + vnoise(uv * 1.5) * 0.15);
	base = mix(base, sand_color.rgb, foot * 0.8);
	ALBEDO = base * COLOR.rgb;
	ROUGHNESS = 1.0;
	// cheap cavity darkening in the joints
	AO = 1.0 - joints * 0.5;
	AO_LIGHT_AFFECT = 0.4;
}
