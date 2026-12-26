shader_type spatial;
// The ruined city's ground (tools/ruins/city.py): one grid of heights every
// 2 m, lifted here, so that the sand sheets, the dunes and the marsh's bed are
// one surface. What lies on it is the street's ground (zeina_ground.gdshader:
// asphalt, trodden shell sand, blown sand), with the marsh's mud and salt.
// Beyond the grid the outer dunes are mirrored to the horizon.
render_mode cull_back, diffuse_burley;
uniform sampler2D relief : filter_linear, repeat_disable, hint_default_black;
uniform float span = 1024.0;
uniform float step_ = 2.0;
uniform float water = -0.45;
uniform float half_ = 448.0;
uniform sampler2D near_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D far_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D marsh_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shells_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shells_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sand_tint : source_color = vec3(1.0, 0.875, 0.70);
uniform vec3 shells_tint : source_color = vec3(1.0, 0.90, 0.76);
varying vec3 wpos;

vec2 fold(vec2 p) {
	vec2 a = abs(p);
	return sign(p) * mix(a, 2.0 * span - a, step(span, a));
}

float lift(vec2 p) {
	vec2 q = (fold(p) + span) / step_ + 0.5;
	return textureLod(relief, q / vec2(textureSize(relief, 0)), 0.0).r;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	w.y = lift(w.xz) + VERTEX.y;                 // (the skirts hang below the edge)
	wpos = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

vec2 turn(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void fragment() {
	vec2 p = wpos.xz;
	float away = length(VERTEX);
	vec3 up = normalize(vec3(lift(p - vec2(step_, 0.0)) - lift(p + vec2(step_, 0.0)), 2.0 * step_, lift(p - vec2(0.0, step_)) - lift(p + vec2(0.0, step_))));
	float lo = texture(noise, p * 0.021).r;
	float mi = texture(noise, p * 0.137 + 0.31).r;
	float hi = texture(noise, p * 0.93).r;
	vec2 uf = (p + 512.0) / 1024.0;
	vec3 far = texture(far_mask, uf).rgb;
	float road = (far.r - 0.5) * 16.0;
	float sand = far.g;
	float dirt = 0.0;
	vec2 un = (p - vec2(-96.0, -62.0)) / vec2(192.0, 96.0);
	vec2 e = min(un, 1.0 - un) * vec2(192.0, 96.0);
	float wn = smoothstep(0.0, 6.0, min(e.x, e.y));
	if (wn > 0.0) {
		vec3 nm = texture(near_mask, un).rgb;
		road = mix(road, (nm.r - 0.5) * 4.0, wn);
		sand = mix(sand, nm.g, wn);
		dirt = nm.b * wn;
	}
	float wall = far.b;
	// out of town there is only sand
	float out_ = max(abs(p.x), abs(p.y)) - half_;
	float erg = smoothstep(-30.0, 25.0, out_ + (lo - 0.5) * 60.0);
	sand = max(sand, erg);
	road = mix(road, -8.0, step(500.0, max(abs(p.x), abs(p.y))));
	// loose sand
	vec2 us = turn(p, 0.35) / 7.5;
	vec3 s_col = texture(sand_diff, us).rgb;
	vec2 s_n = texture(sand_nor, us).xy * 2.0 - 1.0;
#if CURRENT_RENDERER == RENDERER_MOBILE
	// (a phone: what the eye does not miss in the sun is left out, layer by layer)
	s_n = turn(s_n, -0.35) * 0.80;
#else
	vec2 us2 = turn(p, 1.9) / 2.3;
	s_n = turn(s_n, -0.35) * 0.55 + turn(texture(sand_nor, us2).xy * 2.0 - 1.0, -1.9) * 0.30;
#endif
	float grain = dot(s_col, vec3(0.3333));
	s_col = mix(vec3(grain), s_col, 0.45) * sand_tint * (0.94 + 0.30 * lo) * 1.16;
	// slip faces lie smooth, the backs are rippled
	s_n *= mix(1.0, 0.35, smoothstep(0.86, 0.82, up.y));
	vec3 col = s_col;
	vec2 nn = s_n;
	float rgh = 0.96;
	float spec = 0.18;
	float ao = 1.0;
	float deep = sand * 1.18 + (mi - 0.5) * 0.34 + (hi - 0.5) * 0.16;
	if (sand < 0.96) {
		float on = smoothstep(-0.10, 0.10, road + (mi - 0.5) * 0.55 + (hi - 0.5) * 0.22);
		vec2 u = turn(p, 0.7) / 2.7;
		vec3 g_col = texture(shells_diff, u).rgb;
		vec3 g_nh = texture(shells_nh, u).rgb;
#if CURRENT_RENDERER == RENDERER_MOBILE
		vec3 g2 = g_col;
#else
		vec3 g2 = texture(shells_diff, turn(p, 2.2) / 6.1).rgb;
#endif
		vec3 b_col = mix(g_col, g2, 0.35) * shells_tint * (0.86 + 0.34 * lo) * 1.06;
		vec2 b_n = turn(g_nh.xy * 2.0 - 1.0, -0.7) * 0.9;
		float b_h = g_nh.z * 0.7;
		float b_r = 0.93;
		float b_s = 0.25;
		deep += (1.0 - on) * (0.12 + 0.55 * smoothstep(0.35, 0.75, lo) + wall * 0.30 - 0.25 * smoothstep(-3.0, -0.4, road));
		if (on > 0.0) {
			vec2 ua = turn(p, 0.04) / 3.4;
			vec3 a_col = texture(asphalt_diff, ua).rgb;
			vec3 a_nh = texture(asphalt_nh, ua).rgb;
#if CURRENT_RENDERER == RENDERER_MOBILE
			vec3 a2 = vec3(0.34 * (0.80 + 0.40 * mi));
#else
			vec3 a2 = texture(asphalt_diff, turn(p, 1.3) / 8.7 + 0.37).rgb;
#endif
			float v = dot(a_col, vec3(0.333));
			float patch_ = smoothstep(0.60, 0.64, texture(noise, floor(p / vec2(5.5, 3.7)) * 0.173).r);
			a_col = mix(a_col, vec3(v) * vec3(1.05, 0.98, 0.90), 0.6) * mix(0.8, 1.35, lo) * (0.84 + 0.32 * mi) * (0.72 + 0.56 * dot(a2, vec3(0.333)) / 0.34);
			a_col = mix(a_col * 1.22 + vec3(0.030, 0.022, 0.012), a_col * 0.72, patch_ * 0.55);
			float a_h = clamp(a_nh.z * 0.55 + smoothstep(0.10, 0.24, v) * 0.45, 0.0, 1.0);
			b_col = mix(b_col, a_col, on);
			b_n = mix(b_n, a_nh.xy * 2.0 - 1.0, on);
			b_h = mix(b_h, a_h, on);
			b_r = mix(b_r, 0.80, on);
			b_s = mix(b_s, 0.42, on);
			ao *= 1.0 - 0.45 * on * (1.0 - smoothstep(0.0, 0.16, road + (mi - 0.5) * 0.55 + (hi - 0.5) * 0.22));
			// holes where the road has gone, the sand lies in them
			float hole = smoothstep(0.66, 0.70, texture(noise, p * 0.061 + 0.6).r * 0.75 + mi * 0.30) * (1.0 - wn);
			deep += hole * 0.9 * on;
			b_n += vec2(dFdx(hole), -dFdy(hole)) * 0.0;
		}
		float c = smoothstep(b_h * 0.62, b_h * 0.62 + 0.20, deep);
		float thin = clamp(0.16 + 0.55 * smoothstep(0.05, 0.6, deep) * (0.6 + 0.8 * hi), 0.0, 0.8);
		b_col = mix(b_col, s_col * 0.92, thin * 0.62);
		float dk = dirt * (0.55 + 0.45 * hi);
		b_col *= mix(vec3(1.0), vec3(0.16, 0.14, 0.13), clamp(dk, 0.0, 0.92));
		b_r = mix(b_r, 0.62, dk * 0.5);
		col = mix(b_col, s_col * mix(vec3(1.0), vec3(0.42, 0.38, 0.35), dirt * 0.8), c);
		nn = mix(b_n, s_n, c);
		rgh = mix(b_r, 0.96, c);
		spec = mix(b_s, 0.18, c);
		ao *= mix(mix(0.62, 1.0, smoothstep(0.0, 0.45, b_h)), 1.0, c);
	}
	// the marsh: mud that has cracked where it dried, dark and wet by the water, salt over it
	float m = texture(marsh_mask, uf).r * (1.0 - erg);
	float over = wpos.y - water;
	float mud = smoothstep(0.10, 0.26, m + (mi - 0.5) * 0.10) * (1.0 - smoothstep(0.45, 0.80, over + (hi - 0.5) * 0.12));
	if (mud > 0.0) {
		vec3 d = texture(mud_diff, p / 3.3).rgb;
		vec3 h = texture(mud_nh, p / 3.3).rgb;
		vec3 mc = mix(vec3(dot(d, vec3(0.333))), d, 0.55) * vec3(0.98, 0.92, 0.82);
		float wet = 1.0 - smoothstep(0.02, 0.16, over + (hi - 0.5) * 0.08 + (mi - 0.5) * 0.10);
		float salt = smoothstep(0.08, 0.17, over + (mi - 0.5) * 0.12) * (1.0 - smoothstep(0.26, 0.46, over + (mi - 0.5) * 0.16)) * smoothstep(0.36, 0.62, hi * 0.5 + lo * 0.5 + (h.z - 0.5) * 0.25);
		mc *= mix(vec3(1.0), vec3(0.34, 0.34, 0.30), wet);
		mc = mix(mc, vec3(0.74, 0.73, 0.69), salt * 0.85);
		vec2 mn = (h.xy * 2.0 - 1.0) * mix(1.1, 0.35, wet);
		col = mix(col, mc, mud);
		nn = mix(nn, mn, mud);
		rgh = mix(rgh, mix(mix(0.92, 0.80, salt), 0.30, wet), mud);
		spec = mix(spec, mix(0.25, 0.5, wet), mud);
		ao = mix(ao, mix(0.6, 1.0, h.z), mud * (1.0 - wet));
	}
	// the wind carries sand over all of it, in long streamers
	if (away < 95.0) {
		vec2 w = vec2(dot(p, vec2(0.8, 0.6)), dot(p, vec2(-0.6, 0.8)));
		float b1 = texture(noise, vec2(w.x * 0.017 - TIME * 0.060, w.y * 0.15 + (lo - 0.5) * 0.15)).r;
#if CURRENT_RENDERER == RENDERER_MOBILE
		float b2 = b1;
#else
		float b2 = texture(noise, vec2(w.x * 0.055 - TIME * 0.150, w.y * 0.52)).r;
#endif
		float blow = smoothstep(0.50, 0.78, b1 * 0.62 + b2 * 0.42) * smoothstep(95.0, 45.0, away) * (1.0 - mud);
		col = mix(col, s_col * 1.10, blow * 0.42);
		nn *= 1.0 - blow * 0.55;
	}
	float flat_ = 1.0 / (1.0 + away * 0.02);
	nn *= mix(0.45, 1.0, flat_);
	vec3 n = normalize(up + vec3(nn.x, 0.0, -nn.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rgh;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
}
