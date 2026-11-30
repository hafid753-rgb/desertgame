// Shadow figure body (owner reference: an ink-brush shadow with a pale mask).
// Flat black ink laid in long brush strokes that run down the body (the way
// cloth hangs: gravity), with a lighter wash where the brush ran dry; at
// grazing angles the ink breaks into strands (dry-brush edge), so the
// silhouette reads as painted, not modelled. No lighting: a shadow.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.045, 0.043, 0.05, 1.0);
uniform vec4 wash : source_color = vec4(0.2, 0.2, 0.22, 1.0);
uniform float stroke_scale = 7.0;
uniform float crawl = 0.12;        // ink creeps downward (m/s)
uniform float form = 1.0;          // 0 = not yet formed / dissolved, 1 = whole

varying vec3 v_w;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm(vec3 p) { return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.3 + vnoise(p * 4.3 + 1.3) * 0.15; }

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// strokes: noise stretched 8x along the vertical
	vec3 sp = (v_w + vec3(0.0, TIME * crawl, 0.0)) * vec3(stroke_scale, stroke_scale * 0.12, stroke_scale);
	float n = fbm(sp);
	vec3 col = mix(ink.rgb, wash.rgb, smoothstep(0.58, 0.9, n) * 0.55);
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float strand = fbm(v_w * vec3(26.0, 2.5, 26.0) + vec3(0.0, TIME * crawl * 3.0, 0.0));
	ALPHA = 1.0 - smoothstep(0.62, 0.92, (1.0 - facing) + (strand - 0.5) * 0.55);
	// forming / dissolving: ink gathers from the top-down noise field
	float gather = fbm(v_w * 2.3 + vec3(0.0, -TIME * 0.6, 0.0));
	ALPHA *= step(gather, form * 1.25 - 0.1);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = col;
}
