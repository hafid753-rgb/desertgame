// 'Ifrit body (docs/JINN_PLAN.md): smokeless fire, seen only as heat shimmer
// with a thin flame edge. Physics of the shimmer: air's refractivity n - 1
// is proportional to density ~ 1/T, so hot air bends light; the image
// offset follows the GRADIENT of the temperature field (not the field), and
// the field rises at a buoyant speed u ~ sqrt(g L dT / T) (Froude scaling:
// L = 1 m, dT = 300 K over T = 600 K -> ~2.2 m/s). Reads the screen behind
// it (transparent pass); flames only where the shimmer meets clear air.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float rise = 2.2;          // m/s buoyant rise (Froude estimate above)
uniform float strength = 0.02;    // UV offset per unit temperature gradient
uniform float cell = 0.45;         // turbulent eddy size (m)
uniform vec4 flame : source_color = vec4(1.0, 0.62, 0.22, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.93, 0.72, 1.0);

varying vec3 v_w;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
// temperature field: eddies advected upward at the buoyant speed
float temp(vec3 p) {
	vec3 q = p / cell - vec3(0.0, TIME * rise / cell, 0.0);
	return vnoise(q) * 0.6 + vnoise(q * 2.1 + 7.0) * 0.3 + vnoise(q * 4.3 + 3.0) * 0.1;
}

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float e = 0.06;
	float t0 = temp(v_w);
	vec2 grad = vec2(temp(v_w + vec3(e, 0, 0)) - t0, temp(v_w + vec3(0, e, 0)) - t0) / e;
	// silhouette factor: strongest through the middle of the body
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec2 off = grad * strength * facing;
	vec3 behind = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	// flame edge: where the body meets the air (grazing angles), flickering
	// with the same temperature field; no smoke anywhere
	float edge = smoothstep(0.55, 0.12, facing) * smoothstep(0.2, 0.55, t0);
	vec3 col = mix(behind * (1.0 + 0.12 * t0), mix(flame.rgb, core.rgb, t0) * 1.7, edge);
	ALBEDO = col;
	ALPHA = 1.0;
}
