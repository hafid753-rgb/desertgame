shader_type spatial;
// The windows, lattices and wooden bays of the large buildings as they look
// from afar, each painted on one flat piece (tools/town/parts.py: pic).
// UV = metres from its lower left corner; COLOR = the lattice's paint;
// CUSTOM0 = what it is + 8 x how many across, a number, width / 16 m, height / 16 m.
render_mode cull_back, diffuse_burley;
#include "lamps.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec4 mark;

void vertex() {
	mark = CUSTOM0;
}

// 1 where x > 0, the edge as wide as a pixel
float in_(float x, float px) {
	return clamp(x / px + 0.5, 0.0, 1.0);
}

// how much of the place slanting bars cover; the pattern grows wider before it melts away (lattice.gdshader)
float bars(vec2 p, float px) {
	float times = exp2(max(0.0, ceil(log2(max(px, 1e-5) * 24.0))));
	vec2 g = abs(fract(vec2(p.x + p.y, p.x - p.y) / (0.15 * times)) - 0.5) * 2.0;
	float w = clamp(px * 14.0 / times, 0.02, 1.0);
	float c = max(clamp((g.x - 0.71) / w + 0.5, 0.0, 1.0), clamp((g.y - 0.71) / w + 0.5, 0.0, 1.0));
	return mix(c, 0.52, smoothstep(2.0, 6.0, times));
}

void fragment() {
	float code = floor(mark.r * 255.0 + 0.5);
	float kind = mod(code, 8.0);
	float many = max(floor(code / 8.0), 1.0);
	float id = mark.g;
	vec2 size = max(mark.ba * 16.0, vec2(0.1));
	vec2 p = UV;
	float px = max(fwidth(UV.x), fwidth(UV.y));
	vec3 paint = COLOR.rgb * (0.90 + 0.2 * texture(noise, p * 0.31 + id).r);
	vec3 dark = vec3(0.034, 0.028, 0.022);
	// panes: a dark room, curtains drawn from both sides, the frame's bars
	float one = size.x / many;
	float pair = floor(p.x / (one * 2.0));
	float q = fract(id * 3.7 + pair * 0.37);
	float across = abs(p.x / (one * 2.0) - pair - 0.5) * 2.0;
	float cloth = in_(across - 0.12 - 0.80 * q, px / one) * step(0.20, fract(id * 11.3 + pair * 0.61)) * step(size.y, 4.0);
	vec3 glass = mix(vec3(0.052, 0.047, 0.040), vec3(0.235, 0.215, 0.180) * (0.72 + 0.28 * sin(p.x * 52.0) * step(px, 0.03)), cloth);
	glass = mix(glass, vec3(0.14, 0.12, 0.09), 0.10 + 0.25 * texture(noise, p * vec2(0.35, 0.13) + id).r);
	float f = p.x - one * floor(p.x / one);
	float side = min(min(f, one - f), min(p.y, size.y - p.y));
	float frame = 1.0 - in_(side - 0.05, px);
	glass = mix(glass, vec3(0.070, 0.048, 0.033), frame);
	vec3 grid = mix(dark, paint, bars(p, px));
	vec3 col = glass;
	float shiny = 1.0 - frame;
	if (kind < 0.5) {
		// a lattice with a flat arch in it, a lattice rail
		float k = size.x / 1.99;
		float x = abs(p.x - size.x * 0.5) / k;
		float top = 1.433 + sqrt(max(0.6675 - x * x, 0.0));
		float d = min(0.73 - x, top - p.y);
		float hole = in_(d, px) * in_(p.y - 0.96, px);
		float solid_ = max(in_(d + 0.05, px) * in_(p.y - 0.96, px), 1.0 - in_(abs(p.y - 0.925) - 0.035, px));
		col = mix(mix(grid, paint, solid_), glass, hole);
		shiny *= hole;
	} else if (kind < 1.5) {
		// only glass
	} else if (kind < 2.5) {
		float e = min(min(p.x, size.x - p.x), min(p.y, size.y - p.y));
		col = mix(paint, grid, in_(e - 0.05, px));
		shiny = 0.0;
	} else if (kind < 3.5) {
		// the wooden box before a balcony: rail, pointed arches, a band
		float x = abs(f - one * 0.5);
		float h = max(one * 0.5 - 0.20, 0.2);
		float R = (0.7225 + h * h) / (2.0 * h);
		float arch = 1.97 + sqrt(max(R * R - (x + R - h) * (x + R - h), 0.0));
		float d = min(h - x, arch - p.y);
		float hole = in_(d, px) * in_(p.y - 1.02, px);
		vec3 room = mix(vec3(0.150, 0.108, 0.052), vec3(0.045, 0.045, 0.048), step(abs(fract(p.x / (one * 2.0)) - 0.5), 0.27) * step(p.y, 2.62));
		room *= 0.55 + 0.45 * smoothstep(2.9, 1.2, p.y);
		float post = 1.0 - in_(min(f, one - f) - 0.10, px);
		float beam = 1.0 - in_(min(abs(p.y - 1.0), abs(p.y - 2.94)) - 0.05, px);
		float open_ = max(1.0 - in_(p.y - 1.0, px), in_(p.y - 2.94, px));
		col = mix(paint * 0.95, grid, open_ * (1.0 - max(post, beam)));
		col = mix(col, room, hole);
		shiny = 0.0;
	} else if (kind < 4.5) {
		// glass behind a lattice rail
		float r = 1.0 - in_(p.y - 1.0, px);
		float b = 1.0 - in_(min(abs(p.y - 0.965), abs(p.y - 0.03)) - 0.035, px);
		col = mix(glass, mix(grid, paint, b), r);
		shiny *= 1.0 - r;
	} else {
		// the tall panes in an arch: a band of lattice, a lattice foot
		float y = p.y / size.y;
		float r = max(1.0 - in_(p.y - 1.12, px), in_(p.y - 0.675 * size.y, px) * in_(0.80 * size.y - p.y, px));
		col = mix(glass, grid, r);
		shiny *= 1.0 - r;
	}
	ALBEDO = col;
	vec4 l = lamp_light(UV2);
	EMISSION = col * l.rgb + vec3(1.0, 0.70, 0.38) * l.a * shiny * mix(0.62, 0.45, cloth);         // (a: a lamp burns behind it)
	ROUGHNESS = mix(0.65, 0.10, shiny);
	SPECULAR = mix(0.3, 0.62, shiny);
	NORMAL = normalize(NORMAL + (TANGENT * (fract(id * 31.0 + pair * 0.7) - 0.5) + BINORMAL * (fract(id * 57.0) - 0.5)) * 0.05 * shiny);
}
