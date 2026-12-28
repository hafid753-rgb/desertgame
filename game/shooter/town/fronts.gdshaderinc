// The sheet of doors, gates, shutters, windows, grilles, pierced blocks and
// tiles that all houses share (tools/town/fronts.py). UV = metres in the
// thing, from its lower left corner; CUSTOM0.r its number on the sheet. So a
// house's file does not change when the sheet is drawn anew.
uniform vec4 cells[64];                       // where its lower left corner is, metres wide (less than 0: one after the other in a row), metres high
uniform vec2 per_metre;
uniform sampler2D fronts_col : source_color, filter_linear_mipmap_anisotropic, repeat_disable;      // a: what is there, or how much a pane hides
uniform sampler2D fronts_nor : filter_linear_mipmap_anisotropic, repeat_disable;                    // slope x, slope y, roughness, how much of the house's paint it takes

vec4 cell_of(float number) {
	return cells[clamp(int(number * 255.0 + 0.5), 0, 63)];
}

// q: the place in the thing, dx and dy: what it changes by from pixel to pixel
void look_up(vec4 cell, vec2 q, vec2 dx, vec2 dy, out vec4 col, out vec4 nor) {
	vec2 k = per_metre * vec2(1.0, -1.0);
	if (cell.z < 0.0) {
		q.x = mod(q.x, -cell.z);
	}
	vec2 at = cell.xy + q * k;
	col = textureGrad(fronts_col, at, dx * k, dy * k);
	nor = textureGrad(fronts_nor, at, dx * k, dy * k);
}

vec3 painted(vec4 col, vec4 nor, vec3 paint) {
	return col.rgb * mix(vec3(1.0), paint * 1.25, nor.a);
}
