shader_type spatial;
// The marsh: still, shallow, brown salt water. How deep it stands comes from
// the relief; it clears towards its edge, where scum and salt have gathered.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, shadows_disabled;
uniform sampler2D relief : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float span = 1024.0;
uniform float step_ = 2.0;
uniform vec3 murk : source_color = vec3(0.105, 0.098, 0.060);
uniform vec3 shoal : source_color = vec3(0.30, 0.24, 0.15);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ripple(vec2 p) {
	return texture(noise, p * 0.31 + TIME * vec2(0.011, 0.007)).r + texture(noise, p * 0.83 - TIME * vec2(0.013, -0.018)).r * 0.55 + texture(noise, p * 0.052 + TIME * 0.003).r * 1.4;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 q = (p + span) / step_ + 0.5;
	float bed = textureLod(relief, q / vec2(textureSize(relief, 0)), 0.0).r;
	float mi = texture(noise, p * 0.21).r;
	float hi = texture(noise, p * 1.3 + TIME * 0.004).r;
	float deep = wpos.y - bed + (mi - 0.5) * 0.05;
	if (deep < 0.0) {
		discard;
	}
	float e = 0.09;
	float fade = 1.0 / (1.0 + length(VERTEX) * 0.035);
	vec2 g = vec2(ripple(p + vec2(e, 0.0)) - ripple(p - vec2(e, 0.0)), ripple(p + vec2(0.0, e)) - ripple(p - vec2(0.0, e)));
	vec3 n = normalize(vec3(-g.x * 0.42 * fade, 1.0, -g.y * 0.42 * fade));
	// scum: a skin of dust and green in the still corners
	float scum = smoothstep(0.58, 0.70, texture(noise, p * 0.047 + 0.3).r * 0.7 + mi * 0.42) * (0.55 + 0.45 * smoothstep(0.35, 0.6, hi));
	float lip = (1.0 - smoothstep(0.015, 0.07, deep)) * smoothstep(0.35, 0.55, hi);
	vec3 col = mix(shoal, murk, smoothstep(0.03, 0.40, deep));
	col = mix(col, vec3(0.20, 0.19, 0.085), scum * 0.75);
	col = mix(col, vec3(0.55, 0.52, 0.45), lip * 0.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ALPHA = clamp(smoothstep(0.0, 0.30, deep) * 0.62 + 0.30 + scum * 0.3, 0.0, 0.96) * smoothstep(0.0, 0.02, deep);
	ROUGHNESS = mix(0.055, 0.65, max(scum * 0.8, lip));
	SPECULAR = 0.5;
}
