shader_type spatial;
// Glazing with a room behind it: the view ray is followed into a box the
// size of a bay (interior mapping, van Dongen 2008), so depth and parallax
// cost no geometry. The mesh is in the district's own metres.
render_mode cull_disabled;
uniform float bay = 4.6;
uniform float porch = 4.4;
uniform float level = 3.8;
uniform float street = -0.05;
global uniform float night;            // 0 by day, 1 at night
varying vec3 pos;
varying vec3 nrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

void vertex() {
	pos = VERTEX;
	nrm = NORMAL;
}

void fragment() {
	vec3 d = normalize((MODEL_MATRIX * vec4(pos, 1.0)).xyz - CAMERA_POSITION_WORLD);
	vec3 n = normalize(nrm);
	if (dot(n, d) > 0.0) n = -n;
	bool front = abs(n.z) >= abs(n.x);
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	if ((front ? t.x : t.z) < 0.0) t = -t;
	float u = front ? pos.x : pos.z;
	// the storey this pane is on
	float k = floor((pos.y - porch) / level);
	bool ground = pos.y < porch - 0.3;
	float base = ground ? street : porch + k * level;
	float h = ground ? 4.0 : 3.36;
	float cell = floor(u / bay);
	float side = front ? (n.z < 0.0 ? 1.0 : 2.0) : (n.x < 0.0 ? 3.0 : 4.0);
	vec2 id = vec2(cell + side * 37.0, ground ? -3.0 : k);
	vec3 p = vec3(u - cell * bay, clamp(pos.y - base, 0.02, h - 0.02), 0.0);
	vec3 r = vec3(dot(d, t), d.y, max(-dot(d, n), 0.02));
	float depth = ground ? 7.0 : 4.6;
	float tx = r.x > 0.0 ? (bay - p.x) / r.x : (r.x < 0.0 ? -p.x / r.x : 1e4);
	float ty = r.y > 0.0 ? (h - p.y) / r.y : (r.y < 0.0 ? -p.y / r.y : 1e4);
	float tz = depth / r.z;
	float s = min(tx, min(ty, tz));
	vec3 q = p + r * s;
	float a = hash(id);
	float b = hash(id + 7.7);
	float c = hash(id + 19.1);
	vec3 col;
	if (s == ty) {
		// walnut boards / a pale ceiling with a recessed line
		float board = 0.82 + 0.18 * hash(vec2(floor(q.x * 6.0), id.x));
		col = r.y < 0.0 ? vec3(0.24, 0.13, 0.07) * board : vec3(0.62, 0.58, 0.51);
	} else if (s == tz) {
		col = mix(vec3(0.42, 0.33, 0.24), vec3(0.50, 0.47, 0.42), step(0.5, b));
		// the suites' teal headboard, a door, a picture
		if (!ground) {
			if (abs(q.x - 1.9) < 1.15 && q.y < 1.35) col = vec3(0.05, 0.20, 0.20);
			if (abs(q.x - 3.85) < 0.42 && q.y < 2.15) col = vec3(0.13, 0.07, 0.04);
			if (abs(q.x - 1.9) < 0.5 && abs(q.y - 1.95) < 0.28) col = vec3(0.55, 0.38, 0.18) * (0.6 + 0.6 * a);
		} else {
			col *= 0.72 + 0.28 * step(0.12, fract(q.x * 2.2));
		}
	} else {
		col = vec3(0.47, 0.41, 0.33);
	}
	// daylight dies away from the glass; some rooms have a lamp on
	float dark = mix(1.0, 0.03, night);
	float day = (0.30 * exp(-q.z * 0.62) + 0.012) * dark;
	vec3 lamp = vec3(bay * 0.5, h - 0.55, depth * 0.6);
	float on = step(ground ? 0.35 : 0.74, c);
	float glow = on * 1.05 / (0.55 + dot(q - lamp, q - lamp));
	vec3 inside = col * (vec3(0.80, 0.92, 1.0) * day + vec3(1.0, 0.66, 0.34) * glow);
	// drapes just behind the glass, drawn back by a different amount per room
	if (!ground) {
		float x = p.x + r.x / r.z * 0.12;
		float left = 0.25 + 1.5 * a * a;
		float right = 0.25 + 1.7 * b * b;
		if (c > 0.60 && c < 0.72) left = bay;
		if (x < left || x > bay - right) {
			float fold = 0.70 + 0.30 * sin(x * 34.0 + 3.0 * sin(x * 5.0));
			inside = vec3(0.60, 0.53, 0.43) * fold * (0.20 * dark + 0.22 * on);
		}
	}
	// a film of dust, thicker low on the pane
	float dust = 0.028 + 0.05 * smoothstep(0.7, 0.0, p.y) * (0.6 + 0.4 * hash(floor(pos.xy * 40.0)));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	vec3 albedo = vec3(0.52, 0.42, 0.31) * dust;
	ALBEDO = OUTPUT_IS_SRGB ? pow(albedo, vec3(0.4545)) : albedo;
	EMISSION = OUTPUT_IS_SRGB ? pow(inside * 0.9, vec3(0.4545)) : inside * 0.9;
	ROUGHNESS = 0.06;
	SPECULAR = 0.75;
	METALLIC = 0.0;
}
