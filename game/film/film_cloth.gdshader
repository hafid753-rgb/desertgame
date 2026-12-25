shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform;
#include "res://game/film/film_common.gdshaderinc"
#include "res://game/film/film_boy.gdshaderinc"

uniform sampler2D u_slope_map : filter_linear_mipmap_anisotropic, repeat_disable;   // slopes of the creases along uv
uniform sampler2D u_colour_map : filter_linear_mipmap_anisotropic, repeat_disable;  // colour of what is dull (linear; gold thread is left out of it), alpha
uniform sampler2D u_metal_map : filter_linear_mipmap_anisotropic, repeat_disable;   // roughness, metal (gold thread)
uniform vec4 u_rect = vec4(0.0, 0.0, 1.0, 1.0);   // uv of the pattern's corner, 1 / its size
uniform vec4 u_tab[7];                            // base, velvet, lean a, lean b by angle of view
uniform vec2 u_soft[7];                           // what comes back of even light: base, velvet
uniform float u_velvet_w = 0.26;
uniform vec3 u_velvet_tint = vec3(1.0);
uniform float u_through = 0.06;                   // light that comes through the cloth
uniform float u_f0 = 0.0256;
uniform float u_least = 0.0;                      // under the robe: where it opens and one sees it, the sky sees it too, so much at least
uniform float u_hot = 0.0;                        // 1: the third lamp is a fire near by. His robe is as light a blue as the moon needs; orange light would make grey of it. There it is the deep dye that answers, and gold only runs along its edges
uniform float u_short = 100.0;                    // close up the loose end of the scarf waits out of sight
varying vec3 front_; varying vec3 back_; varying vec2 lamp_; varying vec3 see_f_; varying vec3 see_b_;

void vertex() {
	ivec2 at = spot_of(UV2.x); VERTEX = (VIEW_MATRIX * vec4(placed(at, MODEL_MATRIX[3].x > 0.0), 1.0)).xyz; NORMAL = (VIEW_MATRIX * vec4(texelFetch(u_facing, at, 0).xyz, 0.0)).xyz;
	vec4 f = texelFetch(u_front, at, 0); vec4 b = texelFetch(u_back, at, 0); front_ = f.rgb; back_ = b.rgb; lamp_ = vec2(f.a, b.a);
	if (u_close) { see_f_ = texelFetch(u_see_f, at, 0).rgb; see_b_ = texelFetch(u_see_b, at, 0).rgb; } else { see_f_ = vec3(1.0); see_b_ = vec3(1.0); }
}

// light given back, for one lamp of strength 1
vec3 shine(vec3 n, vec3 v, vec3 l, vec3 alb, float base, vec3 vel, vec2 ab) { return alb * rough_diffuse(n, v, l, 0.6, alb) * base + vel * velvet(n, v, l, ab.x, ab.y); }

const vec3 GOLD = vec3(0.66, 0.425, 0.125);      // the thread's mean colour. (Of the light around it steep stitches send only a sixth to the eye, measured in the film; the rest they throw at each other.)

const vec2 SPOT[8] = vec2[8](vec2(0.0625, -0.1875), vec2(-0.0625, 0.1875), vec2(0.3125, 0.0625), vec2(-0.1875, -0.3125), vec2(-0.3125, 0.3125), vec2(-0.4375, -0.0625), vec2(0.1875, 0.4375), vec2(0.4375, -0.4375));

// a stitch too steep to throw the look back above the cloth is leant back until it can, as the film's renderer does it
vec3 leant(vec3 g, vec3 v, vec3 n) {
	float iz = dot(v, g); float t = min(0.9 * iz, 0.01); if (iz <= 0.0 || 2.0 * dot(n, v) * dot(n, g) - iz >= t) { return n; } vec3 x = n - dot(n, g) * g; float k = length(x); if (k < 1e-5) { return n; }
	x /= k; float ix = dot(v, x); float a = ix * ix + iz * iz; float b = 2.0 * (a + iz * t); float c = (t + iz) * (t + iz); float d = sqrt(max(b * b - 4.0 * a * c, 0.0)); float z2 = clamp(0.25 * (ix < 0.0 ? b + d : b - d) / a, 0.0, 1.0); return sqrt(1.0 - z2) * x + sqrt(z2) * g;
}

vec3 gilt(vec3 c, vec3 v, vec3 l) { return c + (1.0 - c) * pow(1.0 - max(dot(v, normalize(v + l)), 0.0), 5.0); }                       // what gold gives back of a light

// gold thread stands up from the cloth in stitches 0.75 mm apart, as steep as 65 degrees: one side of each catches a lamp the cloth itself hardly sees. Eight looks inside the pixel; what the lamps throw back from it
vec3 threads(vec3 n0, vec3 v, vec2 uv, vec2 q, vec2 qx, vec2 qy, vec3 px, vec3 py, vec2 ux, vec2 uy, vec3 open_, float fill_, mat4 view) {
	vec3 r1 = cross(py, n0); vec3 r2 = cross(n0, px); float det = dot(px, r1); if (abs(det) < 1e-20) { return vec3(0.0); } vec3 sum = vec3(0.0); float far_ = smoothstep(0.0002, 0.0005, max(length(ux), length(uy)));
	for (int j = 0; j < 8; j++) {
		vec2 a = q + qx * SPOT[j].x + qy * SPOT[j].y; vec2 rm = textureGrad(u_metal_map, a, qx * 0.3, qy * 0.3).rg; if (rm.g < 0.02) { continue; }
		vec2 sl = textureGrad(u_slope_map, a, qx * 0.3, qy * 0.3).rg;
		float st = mix(8400.0 * (uv.x + ux.x * SPOT[j].x + uy.x * SPOT[j].y), float(j) * 0.785398 + 0.4, far_); sl.x += 2.1 * sin(st) * rm.g / 0.55; vec3 c = mix(vec3(0.46, 0.27, 0.07), vec3(0.86, 0.58, 0.18), 0.5 - 0.5 * cos(st));
		vec3 g = (dot(sl, ux) * r1 + dot(sl, uy) * r2) / det; vec3 n = leant(n0, v, normalize(n0 - g * min(1.0, 2.5 / max(length(g), 1e-6)))); if (dot(n, v) < 0.02) { n = normalize(n + v * (0.02 - dot(n, v))); }
		vec3 lf = (view * vec4(from_film(film_lamp_dir), 0.0)).xyz; if (fill_ > 0.0 && dot(n, lf) > 0.0) { sum += film_lamp * (fill_ * rm.g) * gilt(c, v, lf) * ggx(n, v, lf, 0.32, 1.0); }
		for (int i = 0; i < 3; i++) {
			if (u_lamp_c[i].x + u_lamp_c[i].z < 1e-6) { continue; }
			vec3 l = (view * vec4(from_film(u_lamp_d[i]), 0.0)).xyz; if (dot(n, l) > 0.0 && dot(n0, l) > 0.0) { sum += u_lamp_c[i] * (open_[i] * rm.g) * gilt(c, v, l) * ggx(n, v, l, 0.2304, 1.0); }
			if (i > 0) { l = (view * vec4(from_film(u_tail_d[i - 1]), 0.0)).xyz; if (dot(n, l) > 0.0 && dot(n0, l) > 0.0) { sum += u_tail_c[i - 1] * (open_[i] * rm.g) * gilt(c, v, l) * ggx(n, v, l, 0.2304, 1.0); } }
		}
	}
	return sum * 0.125;
}

void fragment() {
	vec2 q = (UV - u_rect.xy) * u_rect.zw; q.y = 1.0 - q.y;
	vec4 c = texture(u_colour_map, q, -1.25); vec2 rm = texture(u_metal_map, q, -1.25).rg; vec2 sl = texture(u_slope_map, q, -1.25).rg;
	if (c.a < 0.5 || UV.x > u_short) { discard; }
	vec3 n0 = normalize(NORMAL); vec3 n = press(n0, VERTEX, UV, sl); vec2 rim = across(dot(n, VIEW)); if (dot(n, VIEW) < 0.02) { n = normalize(n + VIEW * (0.02 - dot(n, VIEW))); }
	float nv = max(dot(n, VIEW), 0.0); vec4 T = tab7(u_tab, nv); vec2 so = soft7(u_soft, nv);
	vec3 f0_ = to_film((INV_VIEW_MATRIX * vec4(n0, 0.0)).xyz); vec3 f1_ = to_film((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 amb = (FRONT_FACING ? front_ : back_) * clamp(sky_light(f1_) / max(sky_light(f0_), vec3(1e-6)), vec3(0.6), vec3(1.6));
	if (u_least > 0.0) { amb = max(amb, u_least * sky_light(f1_)); c.rgb = mix(c.rgb, vec3(0.022, 0.048, 0.150), 0.85 * smoothstep(0.34, 0.54, UV.y)); }          // (and the robe's indigo comes off on what is under it)
	vec3 thr = (FRONT_FACING ? back_ : front_) * u_through * vec3(1.25, 1.18, 1.05) * c.rgb;
	float solid = 1.0 - u_through; vec3 vv = u_velvet_w * u_velvet_tint * solid; vec3 vel = vv * T.y; float base = T.x * solid; float al = broad(rm.r * rm.r, n); if (thin(rim)) { al = rm.r * rm.r; }          // (there it is looked at in five places instead)
	vec3 ld = (VIEW_MATRIX * vec4(from_film(film_lamp_dir), 0.0)).xyz; float nl = dot(n, ld); vec3 lb = normalize(ld + n * max(0.12 - nl, 0.0)); float w = FRONT_FACING ? lamp_.x : lamp_.y;
	vec3 dif = amb * (c.rgb * so.x * solid + vv * so.y) + thr + film_lamp * w * shine(n, VIEW, lb, c.rgb, base, vel, T.zw) * wide(nl) / max(dot(n, lb), 0.05);
	vec3 glo = amb * mix(vec3(mirrored_rim(nv, al, u_f0, rim) * solid), GOLD * 0.16, rm.g) + film_lamp * (w * solid * (1.0 - rm.g)) * ggx(n, VIEW, lb, max(al, 0.3), u_f0);
	float slant = abs(dFdx(VERTEX.z)) + abs(dFdy(VERTEX.z)); vec3 open_ = u_close ? (FRONT_FACING ? see_f_ : see_b_) : thin(rim) ? reached_rim(FRAGCOORD.xy, -VERTEX.z, slant, 0.0012) : reached(FRAGCOORD.xy, -VERTEX.z, slant); vec3 past_ = u_close ? (FRONT_FACING ? see_b_ : see_f_) : open_;
	vec2 qx = dFdx(q); vec2 qy = dFdy(q); vec3 px = dFdx(VERTEX); vec3 py = dFdy(VERTEX); vec2 ux = dFdx(UV); vec2 uy = dFdy(UV); if (rm.g > 0.01) { glo += threads(n0, VIEW, UV, q, qx, qy, px, py, ux, uy, open_, w, VIEW_MATRIX); }
	int many = thin(rim) ? 5 : 1; float part = 1.0 / float(many);                          // near an outline light can fall on less than a pixel: look at five places across it
	for (int i = 0; i < 3; i++) {
		vec3 irr = u_lamp_c[i]; if (irr.x + irr.z < 1e-6) { continue; } vec3 dye = i == 2 && u_hot > 0.0 ? c.rgb * pow(c.rgb / max(max(c.r, max(c.g, c.b)), 1e-4), vec3(1.4 * u_hot)) : c.rgb;
		vec3 l = (VIEW_MATRIX * vec4(from_film(u_lamp_d[i]), 0.0)).xyz; vec3 lt = i > 0 ? (VIEW_MATRIX * vec4(from_film(u_tail_d[i - 1]), 0.0)).xyz : l; vec3 back = vec3((1.0 - u_through) * (1.0 - rm.g) * open_[i] * part);
		for (int k = 0; k < many; k++) {
			vec3 m = many > 1 ? lean_(n, VIEW, rim, k) : n; vec3 m0 = many > 1 ? normalize(n0 + m - n) : n0;
			if (dot(m, l) > 0.0) { float g = gate(m0, m, l); dif += irr * (g * open_[i] * part) * shine(m, VIEW, l, dye, base, vel, T.zw); if (dot(m0, l) > 0.0) { glo += irr * back * ggx(m, VIEW, l, al, u_f0); } }      // (a relief dims what is dull where light grazes it, not what shines)
			if (i > 0 && dot(m, lt) > 0.0 && dot(m0, lt) > 0.0) { glo += u_tail_c[i - 1] * back * ggx(m, VIEW, lt, al, u_f0); }
		}
		if (dot(n0, l) < 0.0) { dif += irr * past_[i] * c.rgb * u_through * vec3(1.25, 1.18, 1.05) * max(-dot(n, l), 0.0) / PI; }
	}
	ALBEDO = film_dbg == 0 ? dif + glo : film_dbg == 1 ? c.rgb * (T.x * solid + u_through) + vel : film_dbg == 2 ? dif : film_dbg == 3 ? glo : film_dbg == 5 ? f1_ * 0.5 + 0.5 : film_dbg == 6 ? open_ : vec3(0.0);
}
