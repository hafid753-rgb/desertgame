shader_type spatial;
// The marsh: stagnant, shallow, brown salt water, nearly a mirror. How deep it
// stands comes from the relief; it clears towards its edge, where scum and salt
// have gathered. What stands on its shore is mirrored in it (mirrored).
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, shadows_disabled;
uniform sampler2D relief : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// (on a phone the water mirrors the sky alone: to read the picture back would part the one pass it is drawn in)
#if CURRENT_RENDERER != RENDERER_MOBILE
uniform sampler2D before : hint_screen_texture, filter_linear, repeat_disable;
#endif
uniform float span = 1024.0;
uniform float step_ = 2.0;
uniform vec3 murk : source_color = vec3(0.115, 0.108, 0.066);
uniform vec3 shoal : source_color = vec3(0.30, 0.24, 0.15);
uniform vec3 weed : source_color = vec3(0.235, 0.255, 0.115);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ripple(vec2 p) {
#if CURRENT_RENDERER == RENDERER_MOBILE
	return texture(noise, p * 0.31 + TIME * vec2(0.011, 0.007)).r * 1.3 + texture(noise, p * 0.052 + TIME * 0.003).r * 1.4;
#else
	return texture(noise, p * 0.31 + TIME * vec2(0.011, 0.007)).r + texture(noise, p * 0.83 - TIME * vec2(0.013, -0.018)).r * 0.55 + texture(noise, p * 0.052 + TIME * 0.003).r * 1.4;
#endif
}

#if CURRENT_RENDERER != RENDERER_MOBILE
// What stands on the shore, mirrored. The way over the water to the shore is known from the relief; there the mirrored
// ray meets what the picture shows at that place. (Not SSR: it needs the picture's depth, and this does as well for
// things at the water's edge.)
vec4 mirrored(vec3 at, vec3 r, vec3 r_world, mat4 proj) {
	float lying = max(length(r_world.xz), 0.15);
	vec2 way = r_world.xz / lying;
	vec2 size = vec2(textureSize(relief, 0));
	float t = 1.0;
	float d = 1.6;
	float was = -1.0;
	for (int i = 0; i < 24; i++) {
		float up = textureLod(relief, ((wpos.xz + way * t + span) / step_ + 0.5) / size, 0.0).r - wpos.y - 0.12;
		if (up > 0.0) {
			t -= d / 1.16 * up / max(up - was, 0.001);
			break;
		}
		was = up;
		t += d;
		d *= 1.16;
	}
	vec4 c = proj * vec4(at + r * ((t + 5.0) / lying), 1.0);
	vec2 uv = c.xy / c.w * 0.5 + 0.5;
	vec2 e = smoothstep(vec2(0.0), vec2(0.07, 0.10), uv) * smoothstep(vec2(0.0), vec2(0.07, 0.10), 1.0 - uv);
	return vec4(textureLod(before, clamp(uv, 0.001, 0.999), 0.0).rgb, c.w > 0.0 ? e.x * e.y : 0.0);
}
#endif

void fragment() {
	vec2 p = wpos.xz;
	vec2 q = (p + span) / step_ + 0.5;
	float bed = textureLod(relief, q / vec2(textureSize(relief, 0)), 0.0).r;
	float mi = texture(noise, p * 0.21).r;
	float hi = texture(noise, p * 1.3 + TIME * 0.0015).r;
	float deep = wpos.y - bed + (mi - 0.5) * 0.05;
	if (deep < 0.0) {
		discard;
	}
	// weed: a skin of green and dust, in rags the wind has drawn out, thickest where it is shallow
	vec2 bent = p + (vec2(texture(noise, p * 0.019).r, texture(noise, p * 0.019 + 0.47).r) - 0.5) * 15.0;
	float lie = texture(noise, bent * vec2(0.0145, 0.026) + 0.3).r * 0.72 + mi * 0.20 + hi * 0.14;
	float scum = smoothstep(0.600, 0.640, lie + 0.05 * (1.0 - smoothstep(0.15, 0.55, deep)));
	scum *= smoothstep(0.30, 0.46, texture(noise, p * 2.9).r + 0.55 * smoothstep(0.63, 0.72, lie));
	// the wind ruffles it in patches; between them it lies still
	float wind = smoothstep(0.47, 0.64, texture(noise, p * vec2(0.0062, 0.0095) + TIME * vec2(0.0021, 0.0013)).r);
	float e = 0.09;
	float dist = length(VERTEX);
	vec2 g = vec2(ripple(p + vec2(e, 0.0)) - ripple(p - vec2(e, 0.0)), ripple(p + vec2(0.0, e)) - ripple(p - vec2(0.0, e)));
	g *= mix(0.030, 0.115, wind) * (1.0 - scum * 0.85) / (1.0 + dist * 0.012);
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	float lip = (1.0 - smoothstep(0.015, 0.07, deep)) * smoothstep(0.35, 0.55, hi);
	vec3 col = mix(shoal, murk, smoothstep(0.03, 0.40, deep));
	col = mix(col, weed * (0.62 + 0.76 * hi), scum * 0.94);
	col = mix(col, vec3(0.55, 0.52, 0.45), lip * 0.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ALPHA = clamp(smoothstep(0.0, 0.30, deep) * 0.62 + 0.30 + scum * 0.5, 0.0, 0.97) * smoothstep(0.0, 0.02, deep);
	ROUGHNESS = mix(mix(0.03, 0.09, wind), 0.75, max(scum * 0.95, lip));
	SPECULAR = 0.5;
#if CURRENT_RENDERER != RENDERER_MOBILE
	if (scum < 0.9) {
		vec3 r = reflect(-VIEW, NORMAL);
		vec4 m = mirrored(VERTEX, r, (INV_VIEW_MATRIX * vec4(r, 0.0)).xyz, PROJECTION_MATRIX);
		RADIANCE = vec4(m.rgb, m.a * (1.0 - scum));
	}
#endif
}
