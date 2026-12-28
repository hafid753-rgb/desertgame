shader_type spatial;
// Mouldings, wood and metal of the large buildings (tools/town/parts.py):
// COLOR the paint (a how rough, 1: cloth, no dust stays on it). Dust lies on what looks up, the rain's
// streaks run down what stands, the paint is a little uneven.
render_mode cull_back, diffuse_burley;
#include "lamps.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 up;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float along = at.x * 0.83 + at.z * 0.71;
	float big = texture(noise, vec2(along, at.y + at.z * 0.3) * 0.11).r;
	float run = texture(noise, vec2(along * 0.61, at.y * 0.045)).r * 0.62 + texture(noise, vec2(along * 2.9, at.y * 0.10)).r * 0.38;
	float fine = texture(noise, vec2(along, at.y) * 1.7).r;
	float lies = smoothstep(0.35, 0.95, up.y);
	lies *= COLOR.a > 0.985 ? 0.18 : 1.0;
	vec3 col = COLOR.rgb * (0.86 + 0.20 * big + 0.10 * (fine - 0.5));
	float pale = dot(COLOR.rgb, vec3(0.333));
	// streaks show on white, hardly on wood
	col *= 1.0 - smoothstep(0.50, 0.82, run) * (1.0 - lies) * vec3(0.22, 0.27, 0.34) * smoothstep(0.10, 0.45, pale);
	vec3 dust = vec3(0.52, 0.40, 0.27) * (0.85 + 0.3 * fine);
	col = mix(col, dust, clamp(lies * (0.35 + 0.65 * big) + (0.07 + 0.10 * smoothstep(0.45, 0.75, big)) * smoothstep(-0.05, 0.25, pale), 0.0, 0.85));
	ALBEDO = col;
	ROUGHNESS = mix(COLOR.a, 0.95, clamp(lies + 0.25 * big, 0.0, 1.0));
	SPECULAR = 0.3;
	vec4 l = lamp_light(UV2);
	EMISSION = col * l.rgb + vec3(0.86, 0.95, 1.0) * step(0.975, l.a) * 3.0;      // (letters with a light in them)
	AO = lamp_open(l.a);
}
