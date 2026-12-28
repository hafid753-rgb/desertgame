shader_type spatial;
// The walls of the ruins (tools/ruins). UV = metres along and up, COLOR = the
// paint (a: the wall's height / 20), CUSTOM0 = what it is (0 plaster, 0.5
// concrete, 1 blocks), a number per house, 1 indoors, how far the damp has
// come up; UV2 = the place in the baked light. Outside it is the houses' wall
// (zeina_wall.gdshader); where the coat is off, blocks of 40 x 20 cm in their
// bond, so that a wall's broken edge runs along its own joints.
render_mode cull_back, diffuse_burley;
#include "ruin_light.gdshaderinc"
#include "../town/lamps.gdshaderinc"
uniform sampler2D plaster_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D peeling_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D peeling_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stained_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cast_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cast_nh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughcast : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec4 mark;
varying float tall;

void vertex() {
	mark = CUSTOM0;
	tall = COLOR.a * (abs(CUSTOM0.r - 0.094) < 0.01 ? 40.0 : 20.0);   // (24: a large building, tools/town/parts.py)
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float id = mark.g;
	float inside = step(0.75, mark.b);
	vec2 u = UV + vec2(id * 17.3, 0.0);
	float lo = texture(noise, u * vec2(0.031, 0.043) + id).r;
	float mi = texture(noise, u * 0.17 + id * 3.0).r;
	float hi = texture(noise, u * 0.9).r;
	float up = UV.y;
	vec3 col;
	vec3 n3;
	float rgh = 0.92;
	if (mark.r > 0.75) {
		// blocks: the joints where the geometry breaks
		float row = floor(UV.y / 0.2 + 0.001);
		vec2 q = vec2(UV.x - 0.2 * mod(row, 2.0), UV.y);
		vec2 cell = vec2(floor(q.x / 0.4), row);
		vec2 f = vec2(q.x - cell.x * 0.4, q.y - row * 0.2);
		vec2 e = min(f, vec2(0.4, 0.2) - f) + (hi - 0.5) * 0.006;
		float w = max(fwidth(UV.x), fwidth(UV.y));
		float near_ = 1.0 - smoothstep(0.02, 0.09, w);
		float j = (1.0 - smoothstep(0.004, 0.009 + w, min(e.x, e.y))) * near_;
		float k = hash(cell + floor(id * 97.0));
		vec2 ub = f + vec2(k, fract(k * 7.7)) * 3.0;
		vec3 g = texture(cast_diff, ub / 1.9).rgb;
		vec3 g2 = texture(plaster_diff, ub / 1.1).rgb;
		float v = dot(g2, vec3(0.333)) / 0.27;
		col = vec3(0.395, 0.355, 0.300) * mix(1.0, v, 0.75) * (0.80 + 0.42 * k) * (0.84 + 0.30 * mi) * (0.75 + 0.55 * dot(g, vec3(0.333)) / 0.25 * 0.5);
		col = mix(col, vec3(0.40, 0.375, 0.335) * (0.8 + 0.4 * hi), j * 0.85);
		vec2 d = vec2(f.x < 0.2 ? -1.0 : 1.0, f.y < 0.1 ? -1.0 : 1.0) * smoothstep(0.016, 0.006, e) * near_;
		vec2 tn = texture(plaster_nh, ub / 1.1).xy;
		n3 = vec3(tn * 0.8 + 0.1 + d * 0.30, 1.0);
		rgh = 0.95;
		// what the rain has washed out of the coat above
		col = mix(col, col * vec3(1.18, 1.12, 1.0), smoothstep(0.5, 0.75, lo) * 0.6);
	} else if (mark.r > 0.25) {
		vec3 g = texture(cast_diff, u / 3.1).rgb;
		vec3 st = texture(stained_diff, u / 5.7 + 0.2).rgb;
		col = mix(vec3(dot(g, vec3(0.333))), g, 0.4) * COLOR.rgb * 2.6 * (0.82 + 0.36 * mi);
		col = mix(col, col * (st / vec3(0.70, 0.58, 0.44)), 0.35);
		n3 = vec3(texture(cast_nh, u / 3.1).xy, 1.0);
	} else {
		vec3 paint = COLOR.rgb;
		float kept = step(0.04, mark.r);                  // looked after until lately (0.078, tools/town)
		float grand = step(abs(mark.r - 0.094), 0.01);     // a large building's even plaster
		if (grand > 0.5) {
			lo = 0.5 + (lo - 0.5) * 0.25;
			mi = 0.5 + (mi - 0.5) * 0.12;
			hi = 0.5 + (hi - 0.5) * 0.20;
		}
		vec3 tx = texture(plaster_diff, u / 2.6).rgb;
		float v = dot(tx, vec3(0.333)) / 0.27;
		vec3 nh = texture(plaster_nh, u / 2.6).rgb;
		// thrown on with the broom and left so (0.118): the terracotta houses
		float thrown = step(abs(mark.r - 0.118), 0.008) * (1.0 - inside);
		if (thrown > 0.5) {
			vec3 g = texture(roughcast, u / 1.2).rgb;
			nh.xy = clamp((nh.xy - 0.5) * 0.4 + g.xy, 0.0, 1.0);
			v = mix(1.0, v, 0.45) * (0.42 + 0.92 * g.z);
		}
		vec3 st = texture(stained_diff, u / vec2(6.1, 5.3) + 0.3).rgb;
		float grime = clamp(1.0 - dot(st, vec3(0.333)) / 0.62, 0.0, 1.0);
		vec3 pd = texture(peeling_diff, u / 3.1).rgb;
		vec3 pn = texture(peeling_nh, u / 3.1).rgb;
		float wet = 1.0 - smoothstep(0.2, 1.7 + mark.a * 1.6, up);
		if (inside < 0.5) {
			if (mark.r > 0.12) {
				// a painted lattice (0.157: tools/town/villa.py), white on the house's colour, plain near the foot
				vec2 g = abs(fract(vec2(UV.x + up, UV.x - up) / 0.42) - 0.5);
				float line = 1.0 - smoothstep(0.055, 0.055 + max(fwidth(UV.x), fwidth(up)) * 3.0 + 0.012, min(g.x, g.y));
				paint = mix(paint, vec3(0.74, 0.72, 0.66), line * step(1.2, up));
			}
			// two-tone houses: a darker band to the height of a hand
			float dado = (1.0 - kept) * step(fract(id * 7.31), 0.45) * (1.0 - step(1.12, up));
			paint = mix(paint, paint * mix(vec3(0.62, 0.50, 0.42), vec3(0.50, 0.58, 0.62), step(0.5, fract(id * 3.7))), dado);
			col = paint * mix(1.0, v, 0.55) * (0.90 + 0.22 * lo);
			col = mix(col, col * (st / vec3(0.70, 0.58, 0.44)), 0.35 - 0.15 * kept - 0.13 * grand);
#if CURRENT_RENDERER == RENDERER_MOBILE
			float run = smoothstep(0.52, 0.80, texture(noise, vec2(u.x * 2.6, up * 0.06 + id)).r * 0.94);
#else
			float run = smoothstep(0.52, 0.80, texture(noise, vec2(u.x * 1.9, up * 0.05 + id)).r * 0.6 + texture(noise, vec2(u.x * 7.0, up * 0.11)).r * 0.4);
#endif
			// (here and there, and not all as long: side by side over a whole wall they look like ribbed iron)
			run *= smoothstep(0.34, 0.62, lo * 0.55 + mi * 0.45) * smoothstep(1.0 + 5.0 * mi, 0.0, tall - up);
			col *= 1.0 - (1.0 - 0.45 * kept) * run * vec3(0.46, 0.50, 0.56);
			col *= 1.0 - grime * (0.50 - 0.34 * kept - 0.11 * grand) * smoothstep(0.30, 0.70, mi);
			// years of wind and smoke: no wall is white any more
			float worn = smoothstep(0.28, 0.72, lo * 0.55 + mi * 0.45);
			worn = mix(worn, 1.0, 0.75 * kept);
			col *= mix(vec3(0.60, 0.55, 0.48), vec3(0.86, 0.84, 0.80), worn) * (1.0 + 0.10 * grand);
			// where one storey's plaster meets the next
			col *= 1.0 + grand * 0.07 * (1.0 - smoothstep(0.012, 0.02 + fwidth(UV.y), abs(mod(UV.y + 1.70, 4.0) - 2.0)));
			// the dust the wind leaves on every wall of the town, in clouds
			// (a veil: a strong paint stays what it is under it)
			col = mix(col, vec3(0.56, 0.43, 0.29) * (0.85 + 0.3 * v), kept * mix(0.03 + 0.10 * smoothstep(0.35, 0.75, lo * 0.7 + hi * 0.3), 0.40 * (0.10 + 0.26 * smoothstep(0.35, 0.75, lo * 0.7 + hi * 0.3)), grand));
			col = mix(col, vec3(0.50, 0.37, 0.24) * (0.8 + 0.4 * v), 0.30 * smoothstep(2.4, 0.2, up + (mi - 0.5) * 1.6));
		} else {
			// oil paint to the height of the chest, whitewash over it
			float band = step(fract(id * 5.13), 0.7) * (1.0 - smoothstep(1.205, 1.215, up));
			vec3 oil = mix(vec3(0.16, 0.24, 0.22), mix(vec3(0.30, 0.17, 0.10), vec3(0.17, 0.22, 0.30), step(0.66, fract(id * 9.7))), step(0.33, fract(id * 9.7)));
			paint = mix(paint, oil, band * 0.92);
			col = paint * mix(1.0, v, 0.30) * (0.88 + 0.22 * lo);
			rgh = mix(0.90, 0.52, band);
			// hands, smoke, the water that came through the roof
			float run = smoothstep(0.55, 0.85, texture(noise, vec2(u.x * 1.1, up * 0.04 + id)).r * 0.7 + hi * 0.3);
			col *= mix(vec3(1.0), vec3(0.60, 0.50, 0.38), run * 0.55 * smoothstep(0.6, 3.0, up));
			col *= 1.0 - grime * 0.35 * smoothstep(0.40, 0.8, mi);
			col *= 1.0 - 0.28 * smoothstep(0.42, 0.0, up);
		}
		float k = mi * 0.55 + lo * 0.35 + wet * (0.22 + mark.a * 0.2) + (0.5 - pn.z) * 0.12 - inside * 0.045 - kept * 0.12;
		float off = smoothstep(0.60, 0.64, k);
		float rim = smoothstep(0.575, 0.60, k) - off;
		col = mix(col, pd * vec3(0.72, 0.68, 0.62), off);
		col *= 1.0 + 0.25 * rim;
		rgh = mix(rgh, 0.95, off);
		n3 = mix(vec3(nh.xy, 1.0), vec3(pn.xy, 1.0), off);
		// the damp of the marsh: dark, with a white line of salt over it
		if (mark.a > 0.02) {
			float line = mark.a * 3.0 + (mi - 0.5) * 0.35 + (hi - 0.5) * 0.12;
			float sog = 1.0 - smoothstep(line - 0.25, line, up);
			float salt = smoothstep(line - 0.05, line + 0.02, up) * (1.0 - smoothstep(line + 0.04, line + 0.30, up));
			col = mix(col, col * vec3(0.50, 0.50, 0.44), sog * 0.85);
			col = mix(col, vec3(0.70, 0.68, 0.62), salt * 0.55 * smoothstep(0.35, 0.6, hi));
		}
	}
	// sand at the foot, dust on everything
	float foot = 1.0 - smoothstep(0.0, mix(0.55, 0.22, inside), up + (hi - 0.5) * 0.4 + (mi - 0.5) * 0.4);
	vec3 dust = vec3(0.50, 0.36, 0.22);
	col = mix(col, dust * (0.9 + 0.3 * hi), clamp(foot * mix(0.8, 0.55, inside) + 0.07, 0.0, 0.9) * (1.0 - step(0.02, mark.a) * 0.8));
	vec4 l = room_light(UV2, mark.b);
	ALBEDO = col;
	vec4 lamp = lamp_light(UV2);
	EMISSION = col * (l.rgb + lamp.rgb);
	AO = l.a * lamp_open(lamp.a);
	AO_LIGHT_AFFECT = 0.0;
	if ((lit && UV2.x >= 0.0) || mark.b > 0.75) {
		IRRADIANCE = vec4(room_sky(), 1.0);
	}
	ROUGHNESS = rgh;
	SPECULAR = 0.25;
	NORMAL_MAP = n3;
	NORMAL_MAP_DEPTH = 0.9;
}
