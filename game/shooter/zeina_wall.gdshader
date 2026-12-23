shader_type spatial;
// The houses' walls. UV = metres along and metres above the ground,
// COLOR = the paint, UV2 = (a number per house, 1 for bare block walls),
// COLOR.a = the wall's height / 20. Paint chalks, peels off in patches (most
// near the ground), runs from the parapet, and sand is blown against its foot.
render_mode cull_back, diffuse_burley;
uniform sampler2D plaster_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D peeling_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D peeling_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stained_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D block_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D block_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying float tall;

void vertex() {
	tall = COLOR.a * 20.0;
}

void fragment() {
	vec2 u = UV + vec2(UV2.x * 17.3, 0.0);
	float id = UV2.x;
	float lo = texture(noise, u * vec2(0.031, 0.043) + id).r;
	float mi = texture(noise, u * 0.17 + id * 3.0).r;
	float hi = texture(noise, u * 0.9).r;
	float up = UV.y;
	vec3 paint = COLOR.rgb;
	// two-tone houses: a darker band to the height of a hand
	float dado = step(fract(id * 7.31), 0.45) * (1.0 - step(1.12, up));
	paint = mix(paint, paint * mix(vec3(0.62, 0.50, 0.42), vec3(0.50, 0.58, 0.62), step(0.5, fract(id * 3.7))), dado);
	vec3 tx = texture(plaster_diff, u / 2.6).rgb;
	float v = dot(tx, vec3(0.333)) / 0.27;
	vec3 nh = texture(plaster_nh, u / 2.6).rgb;
	vec3 st = texture(stained_diff, u / vec2(6.1, 5.3) + 0.3).rgb;
	float grime = clamp(1.0 - dot(st, vec3(0.333)) / 0.62, 0.0, 1.0);
	vec3 col = paint * mix(1.0, v, 0.55) * (0.90 + 0.22 * lo);
	col = mix(col, col * (st / vec3(0.70, 0.58, 0.44)), 0.35);
	// what the rain draws down from the parapet and the sills
	float run = smoothstep(0.52, 0.80, texture(noise, vec2(u.x * 1.9, up * 0.05 + id)).r * 0.6 + texture(noise, vec2(u.x * 7.0, up * 0.11)).r * 0.4);
	col *= 1.0 - run * 0.42 * smoothstep(3.6, 0.0, tall - up);
	col *= 1.0 - grime * 0.45 * smoothstep(0.35, 0.75, mi);
	// patches where the coat has come off
	float damp = 1.0 - smoothstep(0.2, 1.7, up);
	vec3 pd = texture(peeling_diff, u / 3.1).rgb;
	vec3 pn = texture(peeling_nh, u / 3.1).rgb;
	float off = smoothstep(0.60, 0.64, mi * 0.55 + lo * 0.35 + damp * 0.22 + (0.5 - pn.z) * 0.12);
	float rim = smoothstep(0.575, 0.60, mi * 0.55 + lo * 0.35 + damp * 0.22 + (0.5 - pn.z) * 0.12) - off;
	col = mix(col, pd * vec3(0.72, 0.68, 0.62), off);
	col *= 1.0 + 0.25 * rim;
	vec3 n3 = mix(vec3(nh.xy, 1.0), vec3(pn.xy, 1.0), off);
	if (UV2.y > 0.5) {
		vec3 b = texture(block_diff, u / 1.92).rgb;
		col = mix(vec3(dot(b, vec3(0.333))), b, 0.25) * vec3(1.55, 1.45, 1.30) * (0.8 + 0.4 * mi);
		n3 = vec3(texture(block_nor, u / 1.92).xy, 1.0);
	}
	// sand at the foot, dust on everything
	float foot = 1.0 - smoothstep(0.0, 0.55, up + (hi - 0.5) * 0.5 + (mi - 0.5) * 0.5);
	vec3 dust = vec3(0.50, 0.36, 0.22);
	col = mix(col, dust * (0.9 + 0.3 * hi), clamp(foot * 0.8 + 0.07, 0.0, 0.9));
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	NORMAL_MAP = n3;
	NORMAL_MAP_DEPTH = 0.9;
}
