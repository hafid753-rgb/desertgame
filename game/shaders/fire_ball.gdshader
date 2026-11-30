// 'Ifrit fireball: smokeless fire (marij min nar). Physics, not colours by eye:
//  * COLOUR is a temperature: a blackbody ramp (Blackbody.ramp_texture:
//    Planck x CIE 1931, brightness from luminance). Core ~2200 K (yellow-
//    white), the flame cools outward and along the tail.
//  * NO SMOKE: below the Draper point (~798 K) a hot gas gives no visible
//    light, so the flame's edge simply ends (ramp alpha) instead of turning
//    to soot. Emission only, additive: nothing absorbs.
//  * SHAPE: a sphere stretched into a tail that streams along the relative
//    wind (-velocity) bent upward by buoyancy (fireball.gd computes the
//    direction: Froude rise speed u = sqrt(g L dT / T_air)). The mesh's +Z is
//    the tail.
//  * TURBULENCE: eddies advected down the tail at the relative air speed.
//  * THICKNESS: emission ~ path length through the ball, ~ N.V for a sphere.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D ramp : filter_linear, repeat_disable;  // over [T0, T1]
uniform float t0 = 700.0;
uniform float t1 = 2400.0;
uniform float t_core = 2250.0;
uniform float t_tail = 900.0;
uniform float tail = 2.6;          // tail length in radii
uniform float flow = 10.0;         // relative air speed (m/s) / radius scale
uniform float heat = 1.0;          // fades the whole ball when it dies
uniform float seed = 0.0;

varying vec3 v_l;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.03 + 5.1) * 0.28 + vnoise(p * 4.1 + 2.7) * 0.17;
}

void vertex() {
	vec3 v = VERTEX;   // unit sphere
	float z = max(v.z, 0.0);
	// tongue: the back half stretches down the tail and thins (a plume
	// spreads only slowly; it narrows as it cools and fades)
	float s = z * tail;
	v.z = v.z < 0.0 ? v.z : s;
	v.xy *= mix(1.0, 0.25, smoothstep(0.0, 1.0, z));
	// eddies push the surface out so tongues lick off the tail
	vec3 q = vec3(v.xy * 2.2, v.z * 1.4 - TIME * flow * 0.35) + seed;
	v += NORMAL * (fbm(q) - 0.45) * (0.18 + 0.35 * z);
	VERTEX = v;
	v_l = v;
}

void fragment() {
	float along = clamp(v_l.z / tail, 0.0, 1.0);
	vec3 q = vec3(v_l.xy * 3.0, v_l.z * 1.6 - TIME * flow * 0.35) + seed;
	float turb = fbm(q);
	float thick = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	// temperature: hottest at the front centre, cooling down the tail and
	// at the rim; turbulence mixes hot and cool gas
	float t = mix(t_core, t_tail, along);
	t = mix(t * 0.62, t, pow(thick, 0.6));
	t += (turb - 0.5) * 520.0 * (0.4 + along);
	t = mix(t0, t, heat);
	vec4 c = texture(ramp, vec2(clamp((t - t0) / (t1 - t0), 0.0, 1.0), 0.5));
	ALBEDO = c.rgb * (0.6 + 0.8 * thick);
	ALPHA = c.a * clamp(heat * 1.5, 0.0, 1.0);
}
