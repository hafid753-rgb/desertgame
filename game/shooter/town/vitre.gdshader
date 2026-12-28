shader_type spatial;
// The panes of the large buildings and what lies behind them (tools/town/
// parts.py). The room is not there: its walls are found by following the look
// inwards. UV = metres from the glass's lower left corner; COLOR the curtain
// (a: how many of the panes are broken); CUSTOM0 = panes across and up
// (16 x + y), a number, width / 16 m, height / 16 m.
render_mode cull_back, diffuse_burley;
#include "lamps.gdshaderinc"
varying vec4 mark;
varying vec3 look;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void vertex() {
	mark = CUSTOM0;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 d = VERTEX - eye;
	look = vec3(dot(d, TANGENT), d.y, -dot(d, NORMAL));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float id = mark.g;
	vec2 size = max(mark.ba * 16.0, vec2(0.1));
	float code = floor(mark.r * 255.0 + 0.5);
	vec2 many = max(vec2(floor(code / 16.0), mod(code, 16.0)), vec2(1.0));
	vec2 one = size / many;
	vec2 c = clamp(floor(UV / one), vec2(0.0), many - 1.0);
	vec2 f = UV - c * one;
	float px = max(fwidth(UV.x), fwidth(UV.y));
	// the frame round every pane
	vec2 e = min(f, one - f);
	float bar = 1.0 - smoothstep(0.045, 0.045 + px, min(e.x, e.y));
	float who = hash(c + floor(id * 251.0));
	// a broken pane: a jagged hole, pieces left along the frame
	vec2 m = (f - one * (0.35 + 0.3 * vec2(who, fract(who * 13.0)))) / one;
	float ang = atan(m.y, m.x);
	float jag = 0.30 + 0.16 * abs(fract(ang * (1.6 + who) + who * 7.0) - 0.5) + 0.20 * abs(fract(ang * 0.95 + who * 3.0) - 0.5);
	float gone = step(who, COLOR.a) * step(length(m), jag * (1.1 + 0.9 * fract(who * 5.0)));
	// the room: 2.7 m high, or a hall
	float hall = step(4.0, size.y);
	vec3 d = normalize(look);
	d.z = max(d.z, 0.02);
	vec3 lo = vec3(-1.3 - 2.0 * hall, -0.25, 0.0);
	vec3 hi = vec3(size.x + 1.3 + 2.0 * hall, mix(2.72, max(size.y + 0.6, 5.6), hall), mix(5.2, 13.0, hall));
	if (size.y < 2.0) {
		lo.y = -1.1;
		hi.y = 1.7;
	}
	vec3 p = vec3(UV, 0.0);
	vec3 reach = (mix(lo, hi, step(0.0, d)) - p) / (d + vec3(1e-5));
	float t = min(reach.x, min(reach.y, reach.z));
	vec3 q = p + d * t;
	vec3 col = mix(vec3(0.50, 0.45, 0.37), vec3(0.44, 0.41, 0.36), step(0.5, fract(id * 7.0)));
	if (t == reach.y) {
		col = d.y > 0.0 ? vec3(0.52, 0.50, 0.46) : vec3(0.30, 0.21, 0.16);
	} else if (t == reach.z) {
		float door_ = step(abs(q.x - size.x * (0.15 + 0.7 * fract(id * 17.0))), 0.48) * step(q.y, 1.95);
		col = mix(col, vec3(0.075, 0.055, 0.04), door_);
		// the bed's head, a dark board on the wall
		col = mix(col, vec3(0.20, 0.15, 0.11), (1.0 - hall) * (1.0 - door_) * step(0.45, fract(id * 23.0)) * step(q.y, 1.0));
	} else {
		col *= 0.8;
	}
	vec4 l = lamp_light(UV2);
	// a lamp burns in there: under the ceiling, in the middle of the room, or many of them in a hall
	vec3 bulb = q - vec3(size.x * 0.5, hi.y - 0.45, mix(2.2, 5.0, hall));
	vec3 shine = col * vec3(1.0, 0.70, 0.38) * l.a * mix(2.4 / (0.9 + dot(bulb, bulb) * 0.30), 1.9 * exp(-q.z * 0.05), hall);
	col *= mix(0.23, 0.26, hall) * exp(-q.z * mix(0.36, 0.16, hall));
	// curtains from both sides, in folds
	float open_ = 0.12 + 0.80 * fract(id * 3.7);
	float edge = abs(UV.x / size.x - 0.5) * 2.0 + 0.02 * sin(UV.y * 3.0 + id * 40.0);
	float cloth = step(open_, edge) * (1.0 - hall) * step(0.20, fract(id * 11.3));
	float fold = 0.72 + 0.28 * sin(UV.x * 52.0 + 2.0 * sin(UV.y * 0.7 + id * 9.0));
	col = mix(col, COLOR.rgb * COLOR.rgb * 0.75 * fold, cloth);
	shine = mix(shine, COLOR.rgb * vec3(1.0, 0.72, 0.42) * l.a * 0.55 * fold, cloth);
	// dust and rain marks on the pane
	float n = texture(noise, UV * vec2(0.35, 0.13) + id).r;
	float dirt = 0.30 + 0.5 * smoothstep(0.35, 0.75, n) + 0.35 * smoothstep(0.5, 0.0, f.y / one.y);
	vec3 glass = mix(col * 0.80, vec3(0.33, 0.28, 0.21) * 0.42, 0.02 + 0.11 * dirt);
	col = mix(glass, col, gone);
	vec3 metal = vec3(0.070, 0.048, 0.033);
	ALBEDO = mix(col, metal, bar);
	EMISSION = ALBEDO * l.rgb + shine * (1.0 - bar) * mix(1.0 - 0.35 * dirt, 1.0, gone);
	ROUGHNESS = mix(mix(0.05 + 0.16 * dirt, 1.0, gone), 0.5, bar);
	SPECULAR = mix(mix(0.62, 0.0, gone), 0.4, bar);
	// no two panes hang quite the same
	NORMAL = normalize(NORMAL + (TANGENT * (who - 0.5) + BINORMAL * (fract(who * 29.0) - 0.5)) * 0.035 * (1.0 - bar));
}
