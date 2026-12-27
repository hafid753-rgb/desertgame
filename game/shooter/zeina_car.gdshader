shader_type spatial;
// A car's painted sheet (tools/zeina/cars.py): the paint's colour goes where
// its alpha says, rust eats in from seams and arches, dust lies on top and is
// thrown up from the road. burnt: bare scaled steel, ash and soot.
render_mode cull_back;
uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D nor : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D rust_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// (each car's own, on one material for all: Godot then draws all of a kind together. Linear colours.)
instance uniform vec3 paint : instance_index(4) = vec3(0.60);
instance uniform vec3 paint2 : instance_index(5) = vec3(0.60);                  // below the belt line
instance uniform vec4 wear : instance_index(6) = vec4(-1.0, 0.4, 0.6, 0.0);
#define belt wear.x                                 // metres; -1 one colour
#define rust wear.y
#define dust wear.z
#define burnt wear.w
uniform vec3 dust_color : source_color = vec3(0.72, 0.57, 0.41);
varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec4 c = texture(diff, UV);
	vec3 k = texture(mask, UV).rgb;                 // rust, rough, metal
	vec2 a = abs(ln.y) > 0.6 ? lp.xz : (abs(ln.z) > abs(ln.x) ? lp.xy : lp.zy);
	float lo = texture(noise, a * 0.23 + lp.x * 0.05).r;
	float mi = texture(noise, a * 0.95 + 0.4).r;
	float hi = texture(noise, a * 4.3).r;
	float wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec3 body = lp.y < belt ? paint2 : paint;
	// sun-bleached clear coat, blotchy on the flat panels
	float bleach = smoothstep(0.35, 0.8, lo * 0.6 + mi * 0.4) * clamp(wn, 0.0, 1.0);
	body = mix(body, vec3(dot(body, vec3(0.3, 0.5, 0.2))) * 1.15 + 0.03, 0.10 + 0.35 * bleach);
	vec3 col = mix(c.rgb, c.rgb * body, c.a);
	float rgh = mix(k.g, mix(0.30, 0.68, bleach), c.a);
	float met = k.b;
	vec3 r_col = texture(rust_diff, a * 0.8).rgb;
	float r = smoothstep(0.0, 0.16, k.r * 0.55 + (mi * 0.55 + hi * 0.45) * 0.62 - 1.0 + rust * 0.62) * c.a;
	float lip = smoothstep(-0.10, 0.02, k.r * 0.55 + (mi * 0.55 + hi * 0.45) * 0.62 - 1.0 + rust * 0.62) * c.a;
	col = mix(col, col * vec3(0.60, 0.47, 0.38), lip * 0.7);
	col = mix(col, r_col * vec3(0.95, 0.80, 0.72), r);
	rgh = mix(rgh, 0.92, r);
	met = mix(met, 0.0, r);
	if (burnt > 0.0) {
		vec3 scale_ = mix(r_col * vec3(0.92, 0.74, 0.62), vec3(0.42, 0.38, 0.35), smoothstep(0.50, 0.72, mi * 0.6 + hi * 0.4) * 0.75);
		scale_ = mix(scale_, vec3(0.030, 0.027, 0.026), smoothstep(0.42, 0.66, lo * 0.7 + hi * 0.3) * 0.85);
		col = mix(col, scale_ * (0.55 + 0.6 * c.r), burnt);
		rgh = mix(rgh, 0.96, burnt);
		met = 0.0;
	}
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float g = texture(noise, wp.xz * 0.19 + wp.y * 0.2).r * 0.65 + hi * 0.35;
	float top = smoothstep(0.30, 0.95, wn) * mix(0.55, 1.0, smoothstep(0.25, 0.75, g)) * smoothstep(0.0, 0.7, dust);
	float low = (1.0 - smoothstep(0.25, 0.95, lp.y + (g - 0.5) * 0.5)) * 0.72 * dust;
	float d = clamp(max(max(top * 0.92, low), 0.30 * dust * (0.4 + g)), 0.0, 0.92);
	// rain has run down through it
	d *= 1.0 - 0.45 * smoothstep(0.55, 0.75, texture(noise, vec2(a.x * 3.1, a.y * 0.12)).r) * (1.0 - smoothstep(0.3, 0.8, wn));
	ALBEDO = mix(col, dust_color * (0.80 + 0.3 * g), d);
	ROUGHNESS = mix(rgh, 0.96, clamp(d * 1.3, 0.0, 1.0));
	METALLIC = met * (1.0 - d);
	SPECULAR = mix(0.5, 0.2, d);
	vec3 n3 = texture(nor, UV).rgb;
	NORMAL_MAP = n3;
	NORMAL_MAP_DEPTH = mix(1.0, 0.5, d);
}
