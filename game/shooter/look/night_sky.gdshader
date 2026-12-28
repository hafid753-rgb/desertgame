shader_type sky;
// The night over Nouakchott: dust in the air, brown with the town's own light,
// thicker towards the horizon, a few stars through it higher up, the moon.
// What it gives in light (the cube map) is more than one sees of it: the
// lamps of all the streets around, which are not there one by one.
uniform vec3 low = vec3(0.080, 0.0655, 0.0475);          // over the roofs
uniform vec3 high = vec3(0.0235, 0.0190, 0.0150);       // overhead
uniform vec3 town = vec3(0.40, 0.400, 0.400);           // the streets' lamps, from the side ...
uniform vec3 ground = vec3(0.115, 0.111, 0.103);        // ... and from the ground
uniform vec3 moon = vec3(0.55, 0.60, 0.70);
uniform float strength = 1.0;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	float up = EYEDIR.y;
	vec3 c = mix(high, low, exp(-max(up, 0.0) * 3.4));
	if (AT_CUBEMAP_PASS) {
		c += town * exp(-up * up * 11.0);
		c = mix(c, ground, smoothstep(0.02, -0.06, up)) * strength;
	} else {
		// stars: one to some of the cells of a grid on the sky, the lower ones lost in the dust
		vec3 g = EYEDIR * 118.0;
		vec3 cell = floor(g);
		float r = hash(cell);
		if (r > 0.9935 && up > 0.02) {
			vec3 at = cell + 0.3 + 0.4 * vec3(hash(cell + 7.0), hash(cell + 13.0), hash(cell + 29.0));
			float d = length(g - at);
			float much = pow(fract(r * 4731.0), 3.0) * 0.9 + 0.08;
			c += vec3(1.0, 0.93, 0.84) * much * 0.55 * smoothstep(0.16, 0.0, d) * smoothstep(0.05, 0.55, up);
		}
		if (LIGHT0_ENABLED) {
			float a = dot(EYEDIR, LIGHT0_DIRECTION);
			c += moon * (smoothstep(0.99996, 0.99998, a) * 1.8 + 0.035 * pow(max(a, 0.0), 900.0) + 0.010 * pow(max(a, 0.0), 40.0));
		}
	}
	COLOR = c;
}
