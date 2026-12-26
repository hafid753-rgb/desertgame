shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The rifle seen from close by. AGLS's AK has four plain colours and no
// texture coordinates, so everything comes from where a point lies on it (its
// own metres, +Z the muzzle): laminated wood, its grain along the stock and
// the varnish gone dull in patches, a steel plate on the butt; blued steel
// worn bright where hands and sand have been; dust on what faces up.
uniform vec3 base : source_color = vec3(0.1);
uniform float wood : hint_range(0.0, 1.0) = 0.0;
uniform float metal : hint_range(0.0, 1.0) = 0.8;
uniform float rough : hint_range(0.0, 1.0) = 0.45;
uniform float butt = -0.302;                   // behind this the wood ends in its plate
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 way;

void vertex() {
	at = VERTEX;
	way = NORMAL;
}

float by_sides(vec3 p, vec3 k) {
	return texture(noise, p.zy).r * k.x + texture(noise, p.zx).r * k.y + texture(noise, p.xy).r * k.z;
}

void fragment() {
	vec3 k = pow(abs(normalize(way)), vec3(5.0));
	k /= k.x + k.y + k.z;
	float big = by_sides(at * 2.3 + 0.37, k);
	float mid = by_sides(at * 9.0, k);
	float fine = by_sides(at * 46.0, k);
	vec3 col;
	float r;
	float m;
	float plate = wood * step(at.z, butt);
	if (wood > 0.5 && plate < 0.5) {
		// layers of birch, dyed and pressed: thin lines along it, broken by the grain
		float grain = by_sides(vec3(at.x * 34.0, at.y * 34.0, at.z * 2.1), k);
		float layer = 0.5 + 0.5 * sin((at.y + at.z * 0.035 + (mid - 0.5) * 0.0035) * 3300.0);
		float far = smoothstep(0.0004, 0.0016, fwidth(at.y) + fwidth(at.z) * 0.035);
		layer = mix(layer, 0.5, far);
		float g = clamp(grain * 0.75 + layer * 0.22 + (fine - 0.5) * 0.15, 0.0, 1.0);
		col = mix(base * vec3(0.50, 0.40, 0.32), base * vec3(2.05, 1.95, 1.75), smoothstep(0.22, 0.85, g));
		float dull = smoothstep(0.36, 0.78, big * 0.75 + mid * 0.25);
		col = mix(col, col * 0.78 + vec3(0.030, 0.022, 0.014), dull * 0.5);
		r = mix(0.36, 0.62, dull) + (1.0 - g) * 0.10;
		m = 0.0;
	} else {
		vec3 b = mix(base, vec3(0.055, 0.054, 0.055), plate);
		// (rubbed along its length: fine streaks, not spots)
		float streak = by_sides(vec3(at.x * 60.0, at.y * 60.0, at.z * 7.0), k);
		float worn = smoothstep(0.62, 0.92, streak * 0.62 + big * 0.42);
		float rub = smoothstep(0.52, 0.80, fine);
		col = b * (0.80 + 0.35 * mid);
		col = mix(col, vec3(0.26, 0.25, 0.235), worn * 0.30);
		r = clamp(rough + (big - 0.5) * 0.25 - worn * 0.06 + rub * 0.06, 0.26, 0.9);
		m = mix(metal, 0.90, worn * 0.5);
	}
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float dust = smoothstep(0.35, 0.95, up) * smoothstep(0.25, 0.75, mid * 0.2 + big * 0.8) * 0.13 + 0.03;
	ALBEDO = mix(col, vec3(0.46, 0.35, 0.23), dust);
	ROUGHNESS = mix(r, 0.93, dust);
	METALLIC = m * (1.0 - dust);
	SPECULAR = mix(0.5, 0.42, wood);
}
