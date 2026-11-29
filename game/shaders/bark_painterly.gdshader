// Painted bark (journey): irregular plates in warm orange-browns separated by
// dark cracks, lighter plate edges, darker toward the base. Procedural in
// object space (cylindrical coordinates around the trunk), no textures.
// mode 1 = date-palm trunk: stacked leaf-base rings instead of plates.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;

uniform int mode = 0;
uniform vec4 plate_a : source_color = vec4(0.62, 0.34, 0.2, 1.0);
uniform vec4 plate_b : source_color = vec4(0.45, 0.24, 0.15, 1.0);
uniform vec4 crack : source_color = vec4(0.14, 0.07, 0.05, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.75, 0.5, 1.0);

varying vec3 opos;

vec2 h2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

void vertex() {
	opos = VERTEX;
}

void fragment() {
	float ang = atan(opos.x, opos.z);
	vec2 q = vec2(ang * 1.6, opos.y * (mode == 0 ? 2.2 : 6.5));
	vec3 c;
	if (mode == 0) {
		// voronoi plates stretched along the trunk
		vec2 i = floor(q);
		vec2 f = fract(q);
		float d1 = 8.0, d2 = 8.0;
		vec2 id = vec2(0.0);
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 p = o + h2(i + o) * 0.85;
			float d = length((f - p) * vec2(1.0, 0.55));
			if (d < d1) { d2 = d1; d1 = d; id = i + o; } else if (d < d2) { d2 = d; }
		}
		float e = d2 - d1;
		float t = h2(id).x;
		c = mix(plate_b.rgb, plate_a.rgb, t);
		c = mix(c, c * 1.25, smoothstep(0.05, 0.22, e) * smoothstep(0.5, 0.2, e));
		c = mix(crack.rgb, c, smoothstep(0.02, 0.07, e));
	} else {
		// palm: overlapping leaf-base boots, a ring every few cm
		float ring = fract(q.y + 0.25 * sin(ang * 3.0));
		float boot = smoothstep(0.0, 0.25, ring) * (1.0 - smoothstep(0.75, 1.0, ring));
		c = mix(crack.rgb, mix(plate_b.rgb, plate_a.rgb, ring), 0.35 + 0.65 * boot);
	}
	c *= mix(0.7, 1.0, smoothstep(0.0, 1.2, opos.y));
	ALBEDO = c;
	ROUGHNESS = 0.95;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = rim_color.rgb * rim * 0.08;
}
