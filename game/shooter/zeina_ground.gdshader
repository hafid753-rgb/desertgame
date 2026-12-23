shader_type spatial;
// The district's ground: worn asphalt, trodden shell sand, interlocking
// pavers and loose blown sand, laid by the baked masks (tools/zeina/ground.py).
// The sand fills cracks and joints first and buries the rest as it deepens.
render_mode cull_back, diffuse_burley;
uniform int base = 0;                           // 0 open ground and roads, 1 the forecourt's pavers, 2 a sand drift
uniform sampler2D near_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D far_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shells_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shells_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sand_tint : source_color = vec3(1.0, 0.875, 0.70);
uniform vec3 shells_tint : source_color = vec3(1.0, 0.90, 0.76);
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 turn(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void fragment() {
	vec2 p = wpos.xz;
	float away = length(VERTEX);
	float lo = texture(noise, p * 0.021).r;
	float mi = texture(noise, p * 0.137 + 0.31).r;
	float hi = texture(noise, p * 0.93).r;
	// the masks
	vec2 un = (p - vec2(-96.0, -62.0)) / vec2(192.0, 96.0);
	vec2 uf = (p + 512.0) / 1024.0;
	vec3 far = texture(far_mask, uf).rgb;
	float road = (far.r - 0.5) * 16.0;
	float sand = far.g;
	float dirt = 0.0;
	vec2 e = min(un, 1.0 - un) * vec2(192.0, 96.0);
	float wn = smoothstep(0.0, 6.0, min(e.x, e.y));
	if (wn > 0.0) {
		vec3 nm = texture(near_mask, un).rgb;
		road = mix(road, (nm.r - 0.5) * 4.0, wn);
		sand = mix(sand, nm.g, wn);
		dirt = nm.b * wn;
	}
	float wall = far.b;
	// loose sand
	vec2 us = turn(p, 0.35) / 7.5;
	vec3 s_col = texture(sand_diff, us).rgb;
	vec2 s_n = texture(sand_nor, us).xy * 2.0 - 1.0;
	vec2 us2 = turn(p, 1.9) / 2.3;
	s_n = turn(s_n, -0.35) * 0.55 + turn(texture(sand_nor, us2).xy * 2.0 - 1.0, -1.9) * 0.30;
	float grain = dot(s_col, vec3(0.3333));
	s_col = mix(vec3(grain), s_col, 0.45) * sand_tint * (0.94 + 0.30 * lo) * 1.16;
	vec3 col = s_col;
	vec2 nn = s_n;
	float rgh = 0.96;
	float spec = 0.18;
	float ao = 1.0;
	if (base != 2) {
		vec3 b_col;
		vec2 b_n;
		float b_h;
		float b_r;
		float b_s;
		float deep = sand * 1.18 + (mi - 0.5) * 0.34 + (hi - 0.5) * 0.16;
		float on = smoothstep(-0.10, 0.10, road + (mi - 0.5) * 0.55 + (hi - 0.5) * 0.22);
		if (base == 1) {
			vec2 u = turn(p, 0.0) / 2.05;
			b_col = texture(paving_diff, u).rgb;
			vec3 nh = texture(paving_nh, u).rgb;
			b_n = nh.xy * 2.0 - 1.0;
			b_h = nh.z;
			b_col = mix(vec3(dot(b_col, vec3(0.333))), b_col, 0.35) * mix(vec3(1.02, 0.93, 0.82), vec3(1.30, 1.18, 1.02), lo) * (0.82 + 0.36 * mi);
			b_r = 0.86;
			b_s = 0.35;
			deep += -0.06 + wall * 0.28;
		} else {
			// trodden shell sand off the road
			vec2 u = turn(p, 0.7) / 2.7;
			vec3 g_col = texture(shells_diff, u).rgb;
			vec3 g_nh = texture(shells_nh, u).rgb;
			vec3 g2 = texture(shells_diff, turn(p, 2.2) / 6.1).rgb;
			g_col = mix(g_col, g2, 0.35) * shells_tint * (0.86 + 0.34 * lo) * 1.06;
			b_col = g_col;
			b_n = turn(g_nh.xy * 2.0 - 1.0, -0.7) * 0.9;
			b_h = g_nh.z * 0.7;
			b_r = 0.93;
			b_s = 0.25;
			deep += (1.0 - on) * (0.12 + 0.55 * smoothstep(0.35, 0.75, lo) + wall * 0.30 - 0.25 * smoothstep(-3.0, -0.4, road));
			if (on > 0.0) {
				vec2 ua = turn(p, 0.04) / 3.4;
				vec3 a_col = texture(asphalt_diff, ua).rgb;
				vec3 a_nh = texture(asphalt_nh, ua).rgb;
				vec3 a2 = texture(asphalt_diff, turn(p, 1.3) / 8.7 + 0.37).rgb;
				float v = dot(a_col, vec3(0.333));
				// bleached by the sun and rubbed with dust, darker where it was patched
				float patch_ = smoothstep(0.60, 0.64, texture(noise, floor(p / vec2(5.5, 3.7)) * 0.173).r);
				a_col = mix(a_col, vec3(v) * vec3(1.05, 0.98, 0.90), 0.6) * mix(0.8, 1.35, lo) * (0.84 + 0.32 * mi) * (0.72 + 0.56 * dot(a2, vec3(0.333)) / 0.34);
				a_col = mix(a_col * 1.22 + vec3(0.030, 0.022, 0.012), a_col * 0.72, patch_ * 0.55);
				float a_h = clamp(a_nh.z * 0.55 + smoothstep(0.10, 0.24, v) * 0.45, 0.0, 1.0);
				b_col = mix(b_col, a_col, on);
				b_n = mix(b_n, a_nh.xy * 2.0 - 1.0, on);
				b_h = mix(b_h, a_h, on);
				b_r = mix(b_r, 0.80, on);
				b_s = mix(b_s, 0.42, on);
				// the broken edge
				ao *= 1.0 - 0.45 * on * (1.0 - smoothstep(0.0, 0.16, road + (mi - 0.5) * 0.55 + (hi - 0.5) * 0.22));
			}
		}
		// dust lies thin over everything, then the sand closes from the hollows up
		float c = smoothstep(b_h * 0.62, b_h * 0.62 + 0.20, deep);
		float thin = clamp(0.16 + 0.55 * smoothstep(0.05, 0.6, deep) * (0.6 + 0.8 * hi), 0.0, 0.8);
		b_col = mix(b_col, s_col * 0.92, thin * 0.62);
		float dk = dirt * (0.55 + 0.45 * hi);
		b_col *= mix(vec3(1.0), vec3(0.16, 0.14, 0.13), clamp(dk, 0.0, 0.92));
		b_r = mix(b_r, 0.62, dk * 0.5);
		col = mix(b_col, s_col * mix(vec3(1.0), vec3(0.42, 0.38, 0.35), dirt * 0.8), c);
		nn = mix(b_n, s_n, c);
		// the lip of the sand
		nn += vec2(dFdx(c), -dFdy(c)) * 0.0;
		rgh = mix(b_r, 0.96, c);
		spec = mix(b_s, 0.18, c);
		ao *= mix(mix(0.62, 1.0, smoothstep(0.0, 0.45, b_h)), 1.0, c);
	}
	float flat_ = 1.0 / (1.0 + away * 0.02);
	nn *= mix(0.45, 1.0, flat_);
	vec3 n = normalize(wnrm + vec3(nn.x, 0.0, -nn.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rgh;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
}
