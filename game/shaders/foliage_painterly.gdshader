// Painterly stylized foliage (journey): organic clumps of leaf cards, each card
// cut to a spiky tuft (shape 0) or a tapered leaflet (shape 1) procedurally (no
// textures). Colour follows a dark -> mid -> light gradient through the clump
// (COLOR.g), darkened by baked ambient occlusion (COLOR.r), with per-card hue
// noise (COLOR.b), a warm rim light and backlit translucency. Normals are
// spherified from the clump centre by the mesh builder (Flora), which gives
// the soft volumetric shading of hand-painted trees. COLOR.a = sway weight.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform float wind_gust;
global uniform float wind_gust_freq;
global uniform float wind_time;

uniform int shape = 0;
uniform vec4 col_dark : source_color = vec4(0.16, 0.24, 0.12, 1.0);
uniform vec4 col_mid : source_color = vec4(0.36, 0.48, 0.18, 1.0);
uniform vec4 col_light : source_color = vec4(0.78, 0.72, 0.3, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform float rim_strength = 0.35;
uniform float sway = 0.2;
uniform float flutter = 0.04;
uniform float ao_strength = 0.55;

varying vec4 v_col;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = COLOR.a;
	float phase = dot(wp.xz, wind_dir) * 0.12 - wind_time * 1.25;
	float gust = 0.6 + 0.4 * sin(wind_time * wind_gust_freq * 6.2831 + wp.x * 0.05) * wind_gust;
	vec2 bend = wind_dir * (sin(phase) * 0.5 + 0.7) * gust * wind_strength * sway * w * w;
	float fl = sin(wind_time * 8.0 + wp.x * 3.1 + wp.z * 2.7 + COLOR.b * 6.0) * flutter * w;
	vec3 lb = (inverse(MODEL_MATRIX) * vec4(bend.x, -0.25 * length(bend), bend.y, 0.0)).xyz;
	VERTEX += lb + NORMAL * fl;
	v_col = COLOR;
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float edge;
	if (shape == 0) {
		// a tuft of needles / small leaves: a spiky rosette, irregular per card
		float r = length(uv);
		float a = atan(uv.y, uv.x);
		float s = v_col.b * 6.2831;
		float spikes = 0.55 + 0.28 * pow(abs(sin(a * 4.5 + s)), 0.6) + 0.12 * sin(a * 9.0 + s * 1.7);
		edge = spikes - r;
	} else {
		// a tapered leaflet along uv.x (root at -1, tip at +1)
		float t = UV.x;
		float half_w = 0.9 * pow(clamp(t * 3.5, 0.0, 1.0), 0.5) * pow(1.0 - t, 0.7);
		edge = half_w - abs(uv.y);
	}
	if (edge < 0.0) discard;
	float g = clamp(v_col.g + 0.12 * edge, 0.0, 1.0);
	vec3 c = mix(col_dark.rgb, col_mid.rgb, smoothstep(0.0, 0.55, g));
	c = mix(c, col_light.rgb, smoothstep(0.5, 1.0, g));
	c *= mix(1.0 - ao_strength, 1.0, v_col.r);
	c *= 1.0 + (v_col.b - 0.5) * 0.22;
	ALBEDO = c;
	ROUGHNESS = 0.9;
	BACKLIGHT = col_light.rgb * 0.35 * g;
	// rim: the silhouette catches warm light (stronger toward the light tips)
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = rim_color.rgb * rim * rim_strength * g * 0.35;
}
