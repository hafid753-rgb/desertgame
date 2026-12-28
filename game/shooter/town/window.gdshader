shader_type spatial;
// A window of a house one cannot enter, or one far off, all in one flat piece:
// the grille, behind it the frame and its panes (off the shared sheet,
// fronts.gdshaderinc), and behind these a room that is not there (its walls
// found by following the look inwards). UV = metres in the window as the sheet
// has it; COLOR = the grille's paint, a = what the frame is made of; CUSTOM0 =
// the frame's number, a number per window, the real width / 4 m, the grille's
// number (255: none).
render_mode cull_back, diffuse_burley;
#include "fronts.gdshaderinc"
#include "lamp_air.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float night;
varying flat vec4 frame;
varying flat vec4 bars;
varying vec4 mark;
varying vec3 look;
varying vec3 lamps_;

void vertex() {
	mark = CUSTOM0;
	frame = cell_of(CUSTOM0.r);
	bars = cell_of(CUSTOM0.a);
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 d = VERTEX - eye;
	look = vec3(dot(d, TANGENT), d.y, -dot(d, NORMAL));
	lamps_ = lamp_air_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(MODEL_NORMAL_MATRIX * NORMAL));
}

void fragment() {
	float id = mark.g;
	float barred = 1.0 - step(0.9, mark.a);
	vec2 whole = vec2(frame.z, frame.w);
	float wide = max(mark.b * 4.0, 0.3);
	float k = whole.x / wide;                     // the sheet's metres in a real one
	vec3 d = normalize(look);
	d.z = max(d.z, 0.02);
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	// the frame stands 7 cm behind the grille
	vec2 q = UV + d.xy / max(d.z, 0.28) * 0.07 * k * barred;
	vec4 c;
	vec4 n;
	look_up(frame, clamp(q, vec2(0.004), whole - 0.004), dx, dy, c, n);
	vec3 made = COLOR.a < 0.17 ? vec3(0.80, 0.79, 0.75) : (COLOR.a < 0.5 ? vec3(0.085, 0.048, 0.026) : (COLOR.a < 0.84 ? vec3(0.38, 0.39, 0.38) : COLOR.rgb));
	vec3 pane = painted(c, n, made);
	// a room 3 m high, 4 m deep, as wide as the window and a metre each side
	vec3 lo = vec3(-1.0, -0.9, 0.0);
	vec3 hi = vec3(wide + 1.0, 2.1, 4.0);
	vec3 p = vec3(q / k, 0.0);
	vec3 far = (mix(lo, hi, step(0.0, d)) - p) / (d + vec3(1e-5));
	float t = min(far.x, min(far.y, far.z));
	vec3 r = p + d * t;
	vec3 room = mix(vec3(0.42, 0.40, 0.33), vec3(0.30, 0.38, 0.37), step(0.5, fract(id * 7.0)));
	if (t == far.y) {
		room = d.y > 0.0 ? vec3(0.45) : vec3(0.30, 0.22, 0.15);
	} else if (t == far.z && abs(r.x - wide * 0.5) < 0.45 && r.y < 1.2) {
		room = vec3(0.05, 0.045, 0.04);                    // the door out of it
	}
	room *= 0.34 * exp(-r.z * 0.42);
	// a curtain, drawn part of the way, or a sheet hung over all of it
	float kind = fract(id * 11.3);
	float drawn = kind < 0.45 ? 0.0 : (kind > 0.86 ? 1.1 : 0.15 + 0.5 * fract(id * 3.7));
	float side = fract(id * 5.9) < 0.5 ? p.x / wide : 1.0 - p.x / wide;
	vec3 cloth = mix(mix(vec3(0.33, 0.21, 0.12), vec3(0.30, 0.055, 0.045), step(0.5, fract(id * 17.1))), mix(vec3(0.10, 0.17, 0.20), vec3(0.46, 0.41, 0.31), step(0.4, fract(id * 23.7))), step(0.45, fract(id * 31.9)));
	room = mix(room, cloth * (0.42 + 0.13 * sin(p.x * 46.0) + 0.05 * sin(p.x * 17.0 + 1.0)), step(side, drawn));
	room *= mix(1.0, 0.02, night);
	float cover = c.a;
	vec3 col = mix(room, pane, cover);
	float rough = mix(0.14, n.b, smoothstep(0.55, 0.95, cover));
	vec2 slope = mix(vec2(0.5), n.xy, smoothstep(0.3, 0.95, cover));
	if (barred > 0.5) {
		vec4 g;
		vec4 gn;
		vec2 own = vec2(bars.z, bars.w) / whole;            // (it may be drawn for another size)
		look_up(bars, UV * own, dx * own, dy * own, g, gn);
		// the shade it throws on what is behind it
		vec4 s;
		vec4 sn;
		look_up(bars, clamp(UV * own + vec2(0.03, 0.045), vec2(0.0), vec2(bars.z, bars.w)), dx * own * 2.0, dy * own * 2.0, s, sn);
		col *= 1.0 - 0.45 * s.a * smoothstep(0.55, 0.95, cover);
		col = mix(col, painted(g, gn, COLOR.rgb), g.a);
		rough = mix(rough, gn.b, g.a);
		slope = mix(slope, gn.xy, g.a);
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.10, 1.0);
	SPECULAR = mix(0.6, 0.45, smoothstep(0.55, 0.95, cover));      // (a pane has two faces)
	NORMAL_MAP = vec3(slope, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	EMISSION = col * lamps_;
}
