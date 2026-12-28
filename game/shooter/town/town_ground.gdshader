shader_type spatial;
// The ground of a piece of the town (tools/town/piece.py). mask: r how far to
// the asphalt's edge (0.5 on it, 16 m over the range, inside above), g the
// trodden lanes, b the foot of the walls. Blown sand over all of it, thin on
// the wheels' tracks, deep by the walls.
render_mode cull_back, diffuse_burley;
uniform sampler2D mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shells_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shells_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nor : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 m = texture(mask, UV).rgb;
	float lo = texture(noise, p * 0.045).r;
	float mi = texture(noise, p * 0.23).r;
	float hi = texture(noise, p * 1.1).r;
	vec3 s = texture(sand_diff, p / 5.5).rgb;                 // (as the drifts have it: ruin_heap.gdshader)
	s = mix(vec3(dot(s, vec3(0.333))), s, 0.45) * vec3(1.0, 0.738, 0.448) * (0.94 + 0.30 * lo) * 1.16;
	vec2 sn = (texture(sand_nor, p / 2.4).xy * 2.0 - 1.0) * 0.6;
	vec3 e = texture(shells_diff, p / 3.2).rgb * vec3(1.0, 0.90, 0.76) * 1.05;
	vec3 en = texture(shells_nh, p / 3.2).rgb;
	vec3 a = texture(asphalt_diff, p / 3.6).rgb;
	vec3 an = texture(asphalt_nh, p / 3.6).rgb;
	a = mix(a, vec3(0.36, 0.30, 0.23), 0.16 + 0.22 * smoothstep(0.35, 0.7, lo)) * (0.85 + 0.3 * mi);
	float rag = (mi - 0.5) * 1.6 + (hi - 0.5) * 0.7;
	float lane = smoothstep(0.35, 0.65, m.g * 0.62 + (mi - 0.5) * 0.9 + (hi - 0.5) * 0.3 + (lo - 0.5) * 0.7 + 0.12);
	float road = (m.r - 0.502) * 16.0;
	float tar = smoothstep(0.0, 0.12, road + rag * 0.55);
	// sand lies over the asphalt's edges and in tongues across it
	float over = smoothstep(0.50, 0.66, lo * 0.55 + mi * 0.30 + hi * 0.15 + 0.22 * (1.0 - smoothstep(0.1, 1.1, road)) - 0.10);
	vec3 col = mix(s, e, lane * 0.75);
	vec2 n2 = mix(sn, (en.xy * 2.0 - 1.0) * 0.9, lane * 0.75);
	tar *= 1.0 - over * 0.93;
	col = mix(col, a, tar);
	n2 = mix(n2, (an.xy * 2.0 - 1.0) * 0.8, tar);
	col *= 1.0 - 0.16 * smoothstep(0.75, 1.0, m.b);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + vec3(n2.x, 0.0, -n2.y)), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(0.96, 0.86, tar);
	SPECULAR = 0.22;
}
