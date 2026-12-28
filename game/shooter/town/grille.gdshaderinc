// What one can look through: windows with their panes, grilles, pierced
// blocks, rails, spikes, off the shared sheet (fronts.gdshaderinc). Drawn
// twice from the same corners: blended, with soft edges and glass
// (grille.gdshader), and near by also as something solid that hides what is
// behind it and throws a shadow (grille_near.gdshader, BARS): so a window
// across the street can never be drawn over the bars before one's eyes.
// COLOR = the paint, a = how much of the glass is left; CUSTOM0 as in
// front.gdshader.
#include "fronts.gdshaderinc"
#include "lamp_air.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float eye_open;
global uniform float night;
const float NEAR_BY = 16.0;
varying flat vec4 cell;
varying vec4 mark;
varying vec3 lamps_;

void vertex() {
	mark = CUSTOM0;
	cell = cell_of(CUSTOM0.r);
	lamps_ = lamp_air_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(MODEL_NORMAL_MATRIX * NORMAL));
}

void fragment() {
	vec4 c;
	vec4 n;
	look_up(cell, UV, dFdx(UV), dFdy(UV), c, n);
	float a = c.a;
	// a pane that something went through: a star of a hole round one place
	if (COLOR.a < 0.99 && a < 0.9) {
		vec2 half_ = vec2(abs(cell.z), cell.w) * 0.5;
		vec2 p = UV - half_ * (0.6 + 0.8 * vec2(fract(mark.g * 13.7), fract(mark.g * 29.3)));
		float r = length(p) / length(half_);
		float t = atan(p.y, p.x) * 2.3 + mark.g * 40.0;
		float edge = (1.0 - COLOR.a) * (0.55 + 0.75 * abs(fract(t) - 0.5) + 0.8 * abs(fract(t * 0.37) - 0.5));
		a *= smoothstep(-0.004, 0.004, r - edge);
	}
	vec3 col = painted(c, n, COLOR.rgb);
#ifdef BARS
	ALPHA = a * step(length(VERTEX), NEAR_BY);
	ALPHA_SCISSOR_THRESHOLD = 0.6;
#else
	// (its own light goes with how much of it there is; what it mirrors does not)
	col *= a;
	ALPHA = a;
	SPECULAR = 0.60 * smoothstep(0.0, 0.03, a);       // (a pane has two faces)
#endif
	ALBEDO = col;
	ROUGHNESS = clamp(n.b, 0.08, 1.0);
#ifdef BARS
	SPECULAR = 0.45;
#endif
	NORMAL_MAP = vec3(n.xy, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	AO = max(mark.b, 0.13);
	AO_LIGHT_AFFECT = 0.0;
	IRRADIANCE = vec4(mix(vec3(0.34, 0.335, 0.32), vec3(0.60, 0.595, 0.575), eye_open) * mix(vec3(1.0), vec3(0.030, 0.026, 0.022), night), 1.0 - smoothstep(0.55, 0.92, mark.b));
	EMISSION = col * lamps_;
}
