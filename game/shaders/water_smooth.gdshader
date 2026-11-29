// Oasis water (Forward+): clear shallows fading to deep green-blue with depth,
// refraction of the bed, Fresnel sky reflection, slow wind ripples and a soft
// foam line where the water meets the shore. No pixel art.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform vec4 shallow : source_color = vec4(0.42, 0.66, 0.6, 1.0);
uniform vec4 deep : source_color = vec4(0.07, 0.24, 0.27, 1.0);
uniform float depth_scale = 1.2;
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
	float foam = 1.0 - smoothstep(0.0, 0.08, depth);
	foam *= 0.5 + 0.5 * noise(p * 6.0 + drift * 3.0);
	// the refracted bed is already lit: show it as emission in the shallows;
	// the deep colour and the foam take the scene light normally
	ALBEDO = mix(deep.rgb * k, vec3(0.95, 0.92, 0.85), foam * 0.6);
	EMISSION = bed * shallow.rgb * 1.25 * (1.0 - k) * (1.0 - foam * 0.6);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
