// The light the ridden blade leaves behind (BoyModel, PathSheet): a white-hot
// core between two soft edges that spread as they fade.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 u_glow = vec3(0.6, 0.8, 1.0);       // the blade's own colour

#include "res://game/shaders/path_sheet.gdshaderinc"

// six corners across: edge, core (as bright as its edge, as bright as itself)
// and the same back again
void vertex() {
	int i = point(VERTEX.x);
	int k = int(VERTEX.y * 5.0 + 0.5);
	int m = min(k, 5 - k);
	float tail = 1.0 - age_of(i);
	float w = 0.05 + 0.22 * (1.0 - tail * 0.5);
	float c = 0.022 * tail + 0.006;
	VERTEX = u_where[i].xyz + u_side[i].xyz * (k < 3 ? -1.0 : 1.0) * (m == 0 ? w : c);
	float a = u_side[i].w * tail * tail * max(begun(i), 0.35 * u_more[i].w);
	COLOR = m == 0 ? vec4(u_glow, 0.0) : vec4(mix(vec3(1.0), u_glow, 0.2), m == 1 ? a * 0.55 : a);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	// it runs back towards the chase camera: faded close to the lens, or a
	// carve swings it past as a screen-wide beam
	ALPHA = COLOR.a * smoothstep(1.5, 4.5, length(VERTEX));
}
