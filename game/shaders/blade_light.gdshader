// The light behind a blow (BoyModel, PathSheet): the blade from picture to
// picture (u_where: its tip, u_side: from a hand above the guard to the tip).
// Between two pictures it has swung round the hand by up to 40 degrees, so the
// gap is filled along a curve through the neighbouring pictures as well: with
// straight lines the arc is a polygon.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// The sun's colour and strength (black at night). It is light caught by the
// blade: as warm and strong as the day has it, pale and blue under the moon
// (added to a dark picture at daylight strength it was a solid cream band).
global uniform vec4 paint_sun_col;

#include "res://game/shaders/path_sheet.gdshaderinc"

// through b and c, coming from a and going on to d (Catmull and Rom)
vec3 curve(vec3 a, vec3 b, vec3 c, vec3 d, float s) {
	return b + 0.5 * s * (c - a + s * (2.0 * a - 5.0 * b + 4.0 * c - d + s * (3.0 * (b - c) + d - a)));
}

void vertex() {
	int i = point(VERTEX.x);
	int j = min(i + 1, max(u_count - 1, 0));
	float s = i == j ? 0.0 : clamp(VERTEX.x - float(i), 0.0, 1.0);
	float age = mix(age_of(i), age_of(j), s);
	float there = min(u_more[i].w, u_more[j].w);
	// what lies before and behind; at the ends the bend goes on as it was
	bool has_a = i > 0 && u_more[i - 1].w > 0.5;
	bool has_d = j + 1 < u_count && u_more[j + 1].w > 0.5 && j > i;
	vec3 tb = u_where[i].xyz;
	vec3 tc = u_where[j].xyz;
	vec3 gb = tb - u_side[i].xyz;
	vec3 gc = tc - u_side[j].xyz;
	vec3 ta = has_a ? u_where[i - 1].xyz : tb;
	vec3 ga = has_a ? ta - u_side[i - 1].xyz : gb;
	vec3 td = has_d ? u_where[j + 1].xyz : tc;
	vec3 gd = has_d ? td - u_side[j + 1].xyz : gc;
	if (!has_a) {
		ta = has_d ? 3.0 * (tb - tc) + td : 2.0 * tb - tc;
		ga = has_d ? 3.0 * (gb - gc) + gd : 2.0 * gb - gc;
	}
	if (!has_d) {
		td = has_a ? 3.0 * (tc - tb) + ta : 2.0 * tc - tb;
		gd = has_a ? 3.0 * (gc - gb) + ga : 2.0 * gc - gb;
	}
	vec3 from = curve(ga, gb, gc, gd, s);
	vec3 d = curve(ta, tb, tc, td, s) - from;
	float out_ = VERTEX.y;
	VERTEX = from + d * mix(0.25, 1.0 + 0.04 * (1.0 - age), out_);
	float day = clamp(dot(paint_sun_col.rgb, vec3(0.3, 0.59, 0.11)), 0.0, 1.0);
	vec4 inner = vec4(mix(vec3(0.55, 0.7, 1.0), vec3(1.0, 0.86, 0.62), day), 0.0);
	vec4 outer = vec4(mix(vec3(0.72, 0.84, 1.0), vec3(1.0, 0.95, 0.85), day), mix(0.32, 0.9, day) * (1.0 - age) * (1.0 - age) * smoothstep(0.0, 0.15, 1.0 - age) * there);
	COLOR = mix(inner, outer, out_);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
}
