// The crawler's legs: solid ink strokes (a loaded brush, not a dry one), the
// edge broken a little by the bristles, the tips slightly translucent wash.
// UV.x across the stroke, UV.y along it. The mesh is the same for every
// crawler; ink_crawler.gd gives the joints of its legs once a picture and the
// strokes are drawn between them here, turned to the eye.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.045, 0.043, 0.05, 1.0);
uniform vec4 wash : source_color = vec4(0.16, 0.16, 0.18, 1.0);
uniform float form = 1.0;

uniform vec4 u_joints[32];       // hip, knee, ankle, tip of each leg (.w: which way is out: x with the hip, z with the knee)
uniform vec3 u_up = vec3(0.0, 1.0, 0.0);

void vertex() {
	int i = int(VERTEX.x + 0.5);
	int part = i % 4;
	vec3 a = u_joints[i].xyz;
	if (UV2.x > 0.5) {               // the blob at the knee
		if (UV2.y > -0.5) {
			a += (INV_VIEW_MATRIX[0].xyz * cos(UV2.y) + INV_VIEW_MATRIX[1].xyz * sin(UV2.y)) * 0.038;
		}
		VERTEX = a;
	} else {
		vec3 b = u_joints[i + 1].xyz;
		float t = VERTEX.y;
		vec3 away = vec3(u_joints[i - part].w, 0.0, u_joints[i - part + 1].w);
		vec3 bow = part == 0 ? u_up * 0.03 : (part == 1 ? away * 0.025 : vec3(0.0));
		vec2 w = part == 0 ? vec2(0.05, 0.034) : (part == 1 ? vec2(0.032, 0.018) : vec2(0.018, 0.003));
		vec3 p = mix(a, b, t) + bow * sin(PI * t);
		vec3 side = cross(normalize(b - a + vec3(0.0, 1e-5, 0.0)), CAMERA_POSITION_WORLD - p);
		side = length(side) < 1e-3 ? INV_VIEW_MATRIX[0].xyz : normalize(side);   // seen end-on it keeps a width
		VERTEX = p + side * VERTEX.z * mix(w.x, w.y, t);
	}
}

float hash(float x) { return fract(sin(x * 91.7) * 43758.5453); }
float vn(float x) { float i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float edge = 1.0 - smoothstep(0.78, 1.0, x + (vn(UV.y * 22.0 + UV.x * 3.0) - 0.5) * 0.25);
	ALBEDO = mix(ink.rgb, wash.rgb, smoothstep(0.55, 1.0, x) * 0.5);
	ALPHA = edge * step(1.0 - form, hash(floor(UV.y * 9.0) + 1.7) * 0.9 + 0.05);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
