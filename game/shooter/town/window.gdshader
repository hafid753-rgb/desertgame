shader_type spatial;
// A window of a house one cannot enter, or one far off: the pane, and behind
// it a room that is not there (its walls found by following the look inwards).
// UV = metres from the pane's lower left corner, UV2 unused, COLOR = the
// curtain, CUSTOM0.g = a number per window, CUSTOM0.b = width / 4 m.
render_mode cull_back;
varying vec4 mark;
varying vec3 look;

void vertex() {
	mark = CUSTOM0;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 d = VERTEX - eye;
	look = vec3(dot(d, TANGENT), d.y, -dot(d, NORMAL));
}

void fragment() {
	float id = mark.g;
	float wide = mark.b * 4.0;
	vec3 d = normalize(look);
	d.z = max(d.z, 0.02);
	// a room 3 m high, 4 m deep, as wide as the window and a metre each side
	vec3 lo = vec3(-1.0, -0.9, 0.0);
	vec3 hi = vec3(wide + 1.0, 2.1, 4.0);
	vec3 p = vec3(UV, 0.0);
	vec3 far = (mix(lo, hi, step(0.0, d)) - p) / (d + vec3(1e-5));
	float t = min(far.x, min(far.y, far.z));
	vec3 q = p + d * t;
	vec3 wall = mix(vec3(0.42, 0.40, 0.33), vec3(0.30, 0.38, 0.37), step(0.5, fract(id * 7.0)));
	vec3 col = wall;
	if (t == far.y) {
		col = d.y > 0.0 ? vec3(0.45) : vec3(0.30, 0.22, 0.15);
	} else if (t == far.z && abs(q.x - wide * 0.5) < 0.45 && q.y < 1.2) {
		col = vec3(0.05, 0.045, 0.04);                    // the door out of it
	}
	col *= 0.42 * exp(-q.z * 0.42);
	// a curtain, drawn part of the way
	float drawn = fract(id * 3.7) * 0.75;
	float c = step(UV.x / wide, drawn);
	col = mix(col, COLOR.rgb * (0.30 + 0.09 * sin(UV.x * 46.0)), c * step(0.25, fract(id * 11.3)));
	// dust on the pane, more of it below
	col += vec3(0.024, 0.021, 0.016) * (1.0 - 0.5 * UV.y);
	// the middle bar and the frame
	vec2 e = min(UV, vec2(wide, 9.0) - UV);
	float bar = 1.0 - step(0.022, min(min(e.x, e.y), abs(UV.x - wide * 0.5)));
	ALBEDO = mix(col, vec3(0.42), bar);
	ROUGHNESS = mix(0.10, 0.5, bar);
	SPECULAR = 0.6;
}
