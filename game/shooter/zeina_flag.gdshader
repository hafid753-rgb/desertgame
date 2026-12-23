// The flags before the hotel: cloth held along the pole (UV.x 0), running in
// waves towards the fly, each with its own beat. Drawn from both sides.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind = 1.0;

float wave(vec2 uv, float t) {
	float loose = uv.x * (0.45 + 0.55 * uv.x);
	return loose * wind * (sin(uv.x * 5.4 - t * 2.3 + uv.y * 2.6) * 0.17 + sin(uv.x * 9.5 - t * 4.1 - uv.y * 5.2) * 0.055
		+ sin(t * 0.7 + uv.y * 1.3) * 0.12);
}

void vertex() {
	float t = TIME + NODE_POSITION_WORLD.x * 1.37;
	float z = wave(UV, t);
	vec2 e = vec2(0.02, 0.0);
	float du = (wave(UV + e.xy, t) - z) / 0.02;
	float dv = (wave(UV + e.yx, t) - z) / 0.02;
	VERTEX.z += z;
	VERTEX.x *= 1.0 - 0.10 * abs(du);
	NORMAL = normalize(vec3(-du / 0.86, dv / 2.34, 1.0));
}

void fragment() {
	vec4 c = texture(cloth, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	BACKLIGHT = c.rgb * 0.45;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
