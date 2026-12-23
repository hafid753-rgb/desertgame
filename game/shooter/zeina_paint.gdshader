shader_type spatial;
// Road paint: worn through where wheels pass, cracked with the asphalt and
// buried where the baked mask says there is sand.
render_mode depth_draw_never, cull_back;
uniform sampler2D near_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 un = (p - vec2(-96.0, -62.0)) / vec2(192.0, 96.0);
	vec2 e = min(un, 1.0 - un);
	float sand = min(e.x, e.y) > 0.0 ? texture(near_mask, un).g : 0.25;
	float mi = texture(noise, p * 0.137 + 0.31).r;
	float hi = texture(noise, p * 0.93).r;
	float fine = texture(noise, p * 4.1).r;
	vec2 ua = vec2(cos(0.04) * p.x - sin(0.04) * p.y, sin(0.04) * p.x + cos(0.04) * p.y) / 3.4;
	vec3 nh = texture(asphalt_nh, ua).rgb;
	float v = dot(texture(asphalt_diff, ua).rgb, vec3(0.333));
	float wear = smoothstep(0.34, 0.56, mi * 0.45 + hi * 0.30 + fine * 0.25 + 0.10 * nh.z) * smoothstep(0.10, 0.22, v);
	float deep = sand * 1.18 + (mi - 0.5) * 0.34 + (hi - 0.5) * 0.16;
	ALBEDO = COLOR.rgb * (0.72 + 0.28 * hi) * mix(vec3(1.0), vec3(0.86, 0.74, 0.58), 0.45 + 0.4 * mi);
	ROUGHNESS = 0.82;
	SPECULAR = 0.35;
	ALPHA = clamp(wear * 0.88, 0.0, 1.0) * (1.0 - smoothstep(0.25, 0.52, deep));
}
