// Oasis water (Forward+): clear turquoise shallows fading to deep teal with depth,
// refraction of the bed, Fresnel sky reflection, slow wind ripples and a soft
// foam line where the water meets the shore. No pixel art.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform vec4 shallow : source_color = vec4(0.32, 0.9, 0.82, 1.0);
uniform vec4 deep : source_color = vec4(0.03, 0.52, 0.56, 1.0);
uniform float depth_scale = 1.4;
uniform float refraction = 0.025;
global uniform float wind_time;
global uniform vec2 wind_dir;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 drift = wind_dir * wind_time * 0.15;
	float e = 0.08;
	float h0 = noise(p * 1.7 + drift) * 0.6 + noise(p * 4.3 - drift * 1.7) * 0.4;
	float hx = noise((p + vec2(e, 0)) * 1.7 + drift) * 0.6 + noise((p + vec2(e, 0)) * 4.3 - drift * 1.7) * 0.4;
	float hz = noise((p + vec2(0, e)) * 1.7 + drift) * 0.6 + noise((p + vec2(0, e)) * 4.3 - drift * 1.7) * 0.4;
	vec3 n = normalize(vec3(-(hx - h0) / e * 0.06, 1.0, -(hz - h0) / e * 0.06));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// water depth from the depth buffer
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	float depth = clamp((VERTEX.z - v.z) / depth_scale, 0.0, 1.0);
	vec2 ruv = SCREEN_UV + n.xz * refraction * depth;
	vec3 bed = textureLod(screen_tex, ruv, 1.0).rgb;
	float k = smoothstep(0.0, 1.0, depth);
	float foam = 1.0 - smoothstep(0.0, 0.06, depth);
	foam *= 0.5 + 0.5 * noise(p * 6.0 + drift * 3.0);
	// saturated turquoise (owner reference): the bed shows only at the very
	// edge, the body of the pond is clear bright teal deepening to the centre
	float edge = 1.0 - smoothstep(0.0, 0.18, depth);
	vec3 water = mix(shallow.rgb, deep.rgb, k);
	ALBEDO = mix(water * 0.65, vec3(0.95, 0.95, 0.9), foam * 0.7);
	// stylized: the teal body leads even at grazing angles (reflections stay subtle)
	EMISSION = bed * shallow.rgb * edge * 0.6 + water * 0.38 * (1.0 - foam * 0.7);
	ROUGHNESS = 0.12;
	METALLIC = 0.0;
	SPECULAR = 0.22;
}
