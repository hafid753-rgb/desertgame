shader_type spatial;
// What is left of a pool's water: still, green and brown, dust on it. COLOR.a:
// how deep it is there (1 = one cannot see the floor).
render_mode blend_mix, cull_back, depth_draw_opaque;
#include "lamps.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float a = texture(noise, p * 0.11 + vec2(TIME * 0.0012, 0.0)).r;
	float b = texture(noise, p * 0.71 - vec2(0.0, TIME * 0.002)).r;
	float scum = smoothstep(0.56, 0.72, a * 0.7 + b * 0.3);
	vec2 w = vec2(texture(noise, p * 0.9 + TIME * vec2(0.010, 0.006)).r, texture(noise, p.yx * 0.9 - TIME * vec2(0.008, 0.011)).r) - 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(w.x * 0.05, 1.0, w.y * 0.05)), 0.0)).xyz);
	vec3 water = mix(vec3(0.045, 0.062, 0.030), vec3(0.028, 0.052, 0.040), a);
	ALBEDO = mix(water, vec3(0.23, 0.21, 0.10) * (0.6 + 0.8 * b), scum * 0.75);
	ROUGHNESS = mix(0.045, 0.75, scum);
	SPECULAR = 0.55;
	EMISSION = ALBEDO * lamp_light(UV2).rgb;
	ALPHA = clamp(mix(0.55, 0.97, COLOR.a) + scum * 0.3, 0.0, 1.0) * smoothstep(0.0, 0.08, COLOR.a);
}
