// Painterly rock (owner's environment paintings): the surface reads as flat
// palette-knife strokes, not texture. World-space, so any mesh (boxes,
// imported boulders, cliffs) shares it without UVs.
//
//   * STROKES: the surface is cut into rectangular dabs aligned to the slope
//     (long axis down the face on cliffs, round the form on boulders), rows
//     offset like brickwork, each dab slightly rotated, with ragged ends.
//     Every dab picks one colour from a small palette (cream, ochre, red,
//     brown) and a value jitter.
//   * PLANES: the lighting normal is pulled toward a faceted normal so big
//     forms break into a few flat planes.
//   * LIGHT: N.L is banded into lit / half / shadow with the band threshold
//     jittered PER DAB, so light/shadow edges break along stroke edges.
//     Shadows keep the albedo and take the sky's purple-blue ambient.
//   * a few pale flecks (lichen / sparkle strokes) and dark slit cracks.
//   * sand banked at the foot (UV2.y = height above ground, as the masonry).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 lit_a : source_color = vec4(0.95, 0.84, 0.70, 1.0);   // cream
uniform vec4 lit_b : source_color = vec4(0.88, 0.66, 0.50, 1.0);   // peach-ochre
uniform vec4 mid_a : source_color = vec4(0.74, 0.36, 0.24, 1.0);   // red
uniform vec4 mid_b : source_color = vec4(0.58, 0.40, 0.32, 1.0);   // brown
uniform vec4 crack : source_color = vec4(0.17, 0.12, 0.14, 1.0);
uniform vec4 fleck : source_color = vec4(0.95, 0.90, 0.80, 1.0);
uniform vec4 sand_color : source_color = vec4(0.86, 0.6, 0.47, 1.0);
uniform float stroke_len = 2.2;       // metres
uniform float stroke_w = 0.75;
uniform float red_amount = 0.35;      // share of red / brown dabs
uniform float facet = 0.55;           // how much the faceted normal wins
uniform float band_jitter = 0.45;
uniform float sand_height = 0.0;
uniform float paint_height = 0.35;    // stroke-edge bump strength
uniform float shade_floor = 0.03;     // keeps a hint of light in the shadow band
// painted shadow: the sky's ambient is damped and replaced by a deep navy /
// purple that does not take the rock's orange (the paintings' shadows)
uniform vec4 shadow_col : source_color = vec4(0.16, 0.14, 0.26, 1.0);
uniform float shadow_strength = 0.75;
uniform float ambient_keep = 0.3;

varying vec3 wpos;
varying vec3 wnrm;
varying float v_jit;     // per-dab threshold jitter (fragment -> light)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// dab field in a 2D frame: returns (cell id hash, along-stroke t, edge mask)
vec3 dabs(vec2 p, float len, float w) {
	float row = floor(p.y / w);
	float off = hash(vec2(row, 7.3)) * len;
	float u = (p.x + off) / len;
	float col = floor(u);
	vec2 id = vec2(col, row);
	float h = hash(id);
	// ragged dab ends: the cut between dabs wanders along the row
	float fu = fract(u + 0.18 * (vnoise(vec2(p.y * 6.0, col * 3.1)) - 0.5));
	float fv = fract(p.y / w);
	float edge = smoothstep(0.0, 0.05, fu) * smoothstep(1.0, 0.95, fu) * smoothstep(0.0, 0.08, fv) * smoothstep(1.0, 0.92, fv);
	return vec3(h, fu, edge);
}

// one stroke layer: cells on a rotated grid, each holding one dab that covers
// a random part of it. Returns (hash, inside).
vec2 stroke_layer(vec2 p, float len, float w, float rot, float seed) {
	p = mat2(vec2(cos(rot), sin(rot)), vec2(-sin(rot), cos(rot))) * p;
	float row = floor(p.y / w);
	float off = hash(vec2(row, seed)) * len;
	float u = (p.x + off) / len;
	vec2 id = vec2(floor(u), row);
	float h = hash(id + seed * 3.1);
	vec2 f = vec2(fract(u), fract(p.y / w));
	// the dab: a random sub-rectangle with ragged ends
	float l0 = hash(id + 1.7 + seed) * 0.35;
	float l1 = 1.0 - hash(id + 2.9 + seed) * 0.35;
	float w0 = hash(id + 4.3 + seed) * 0.3;
	float rag = 0.12 * (vnoise(vec2(p.y * 5.0, id.x * 2.7)) - 0.5);
	float inside = step(l0 + rag, f.x) * step(f.x, l1 + rag) * step(w0, f.y) * step(f.y, 1.0 - w0 * 0.5);
	return vec2(h, inside * step(0.25, hash(id + 6.1 + seed)));
}

// chisel planes: voronoi cells on the face, each tilting the light a little
vec3 plane_tilt(vec2 p, float size) {
	vec2 g = floor(p / size);
	float best = 1e9;
	vec2 bid = g;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 c = g + vec2(float(i), float(j));
		vec2 o = c + vec2(hash(c), hash(c + 9.7));
		float dd = length(p / size - o);
		if (dd < best) { best = dd; bid = c; }
	}
	return vec3(hash(bid + 1.3) - 0.5, hash(bid + 2.6) - 0.5, hash(bid + 3.9) - 0.5);
}

void fragment() {
	vec3 n = normalize(wnrm);
	// faceted normal: big forms break into a few flat planes; the strokes are
	// laid out per facet so they stay straight on round boulders
	vec3 fn_ = normalize(round(n * 1.6) + n * 0.4);
	vec3 sn = normalize(mix(n, fn_, 0.85));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 t = normalize(cross(up, sn) + vec3(1e-4, 0.0, 0.0));
	vec3 b = normalize(cross(sn, t));
	float steep = 1.0 - abs(n.y);
	vec2 p = vec2(dot(wpos, b), dot(wpos, t));
	if (steep < 0.35) p = vec2(wpos.x * 0.8 + wpos.z * 0.6, wpos.z * 0.8 - wpos.x * 0.6);
	float rg = (vnoise(wpos.xz * 0.05 + wpos.y * 0.03) - 0.5) * 0.7;
	p = mat2(vec2(cos(rg), sin(rg)), vec2(-sin(rg), cos(rg))) * p;
	vec3 d = dabs(p, stroke_len, stroke_w);
	vec3 d2 = dabs(p * 2.6 + 13.0, stroke_len, stroke_w);
	// overlapping stroke layers, coarse to fine: the top-most dab wins
	float h = d.x;
	vec2 L1 = stroke_layer(p, stroke_len * 1.3, stroke_w * 1.4, 0.35, 11.0);
	vec2 L2 = stroke_layer(p, stroke_len * 0.75, stroke_w * 0.8, -0.25, 23.0);
	vec2 L3 = stroke_layer(p, stroke_len * 0.4, stroke_w * 0.45, 0.6, 37.0);
	h = mix(h, L1.x, L1.y);
	h = mix(h, L2.x, L2.y);
	h = mix(h, L3.x, L3.y * 0.3);
	// colour comes in REGIONS (low-frequency), cream on the tops; each dab
	// only nudges value / hue a little
	float region = vnoise(wpos.xz * 0.09 + vec2(wpos.y * 0.07, 0.0));
	float region2 = vnoise(wpos.xz * 0.21 + 5.0 + wpos.y * 0.15);
	vec3 col = mix(lit_b.rgb, mid_a.rgb, smoothstep(0.42, 0.72, region) * red_amount * 2.0);
	col = mix(col, mid_b.rgb, smoothstep(0.62, 0.88, region2) * 0.45);
	col = mix(col, lit_a.rgb, smoothstep(0.45, 0.85, n.y) * 0.8);
	col *= 0.94 + 0.12 * h;
	col = mix(col, col * vec3(1.06, 0.96, 0.92), step(0.7, fract(h * 5.3)) * 0.6);
	// a sparse layer of smaller dabs: lighter / redder accents
	float acc = step(0.86, d2.x) * d2.z;
	col = mix(col, mix(lit_a.rgb, mid_a.rgb, fract(d2.x * 11.0)), acc * 0.35);
	// rare thin cracks down steep faces
	float ck = smoothstep(0.02, 0.0, abs(fract(p.y / (stroke_w * 4.0) + 0.4 * vnoise(p * 0.5)) - 0.5) - 0.485);
	ck *= step(0.88, hash(vec2(floor(p.y / (stroke_w * 4.0)), floor(p.x / (stroke_len * 2.0)))));
	col = mix(col, crack.rgb, ck * steep * 0.6);
	float fl = step(0.995, hash(floor(p * vec2(6.0, 15.0))));
	col = mix(col, fleck.rgb, fl * 0.4);
	float foot = 1.0 - smoothstep(0.0, max(sand_height, 1e-3), UV2.y + vnoise(wpos.xz * 1.5) * 0.15);
	col = mix(col, sand_color.rgb, foot * step(0.001, sand_height));
	ALBEDO = col;
	AO = ambient_keep;
	AO_LIGHT_AFFECT = 0.0;
	// navy shadow, warmed a touch by the rock's own colour (bounce)
	EMISSION = mix(shadow_col.rgb, shadow_col.rgb * 1.4 + col * 0.12, 0.35) * shadow_strength;
	vec3 ln = normalize(mix(n, fn_, facet));
	vec3 tilt = plane_tilt(p, 3.5);
	ln = normalize(ln + (t * tilt.x + b * tilt.y) * 0.9 * steep);
	// paint thickness: each coarse knife stroke is a slightly raised slab of
	// paint; its edges catch / lose the light (stroke-height bump)
	float e = 0.06;
	float h0 = L1.y * (0.6 + 0.4 * L1.x);
	vec2 Lx = stroke_layer(p + vec2(e, 0.0), stroke_len * 1.3, stroke_w * 1.4, 0.35, 11.0);
	vec2 Ly = stroke_layer(p + vec2(0.0, e), stroke_len * 1.3, stroke_w * 1.4, 0.35, 11.0);
	float hx = Lx.y * (0.6 + 0.4 * Lx.x) - h0;
	float hy = Ly.y * (0.6 + 0.4 * Ly.x) - h0;
	ln = normalize(ln - (b * hx + t * hy) * paint_height);
	NORMAL = normalize((VIEW_MATRIX * vec4(ln, 0.0)).xyz);
	// the band jitter is per dab (small dabs win where they sit on top)
	v_jit = (h - 0.5) * band_jitter;
	ROUGHNESS = 1.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT) + v_jit;
	float a = ATTENUATION;
	// three flat bands with crisp, painted edges
	float lit = smoothstep(0.30, 0.36, nl) * 0.55 + smoothstep(0.02, 0.08, nl) * 0.45;
	lit = max(lit * mix(0.35, 1.0, step(0.5, a)) * a, shade_floor);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit / PI * 1.15;
}
