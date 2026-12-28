shader_type spatial;
// The lamps of a landmark as one sees them (tools/town/night.py): strips of
// light as ribbons that always turn to the eye, single lamps as round spots.
// VERTEX the lamp or one end of the strip, NORMAL the strip's way, UV which
// corner (across, along), UV2.x the strip's length (0: a single lamp),
// CUSTOM0 its colour as bright as it is, and half its width in metres.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float closer = 0.35;                  // metres nearer to the eye than it is: before the moulding it lights
varying flat vec4 lamp;
varying vec2 at;                              // across it, and along (from its first end), metres
varying flat vec3 size;                       // half its width as drawn, its length, the halo's reach

void vertex() {
	lamp = CUSTOM0;
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float px = max(-p.z, 0.1) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float r = max(lamp.a, px * 0.75);            // never thinner than the picture's points
	lamp.rgb *= pow(lamp.a / r, UV2.x > 0.0 ? 0.5 : 0.8);
	float reach = r * 5.0 + 0.12 + px * 4.0;
	vec3 way = UV2.x > 0.0 ? normalize(mat3(MODELVIEW_MATRIX) * NORMAL) : normalize(cross(vec3(1.0, 0.0, 0.0), p));
	vec3 side = cross(way, normalize(p));
	side = length(side) > 0.02 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	p += side * UV.x * reach + way * UV.y * reach;
	at = vec2(UV.x * reach, UV.y > 0.0 ? UV2.x + reach : -reach);
	size = vec3(r, UV2.x, reach);
	p *= 1.0 - min(closer / length(p), 0.5);
	POSITION = PROJECTION_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = length(vec2(at.x, max(max(-at.y, at.y - size.y), 0.0)));
	float edge = max(fwidth(at.x), 1e-4);
	float core = 1.0 - smoothstep(size.x - edge, size.x + edge * 0.75, d);
	core *= core * core;                         // (a tenth of something so bright is still white: its edge has to fall faster)
	float t = clamp((d - size.x) / (size.z - size.x), 0.0, 1.0);
	float halo = 0.0016 * (1.0 - t) * (1.0 - t) * (1.0 - t) / (0.005 + t * t);
	ALBEDO = lamp.rgb * max(core, halo);
}
