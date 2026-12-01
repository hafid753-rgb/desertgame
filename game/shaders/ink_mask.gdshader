// The pale mask of the shadow figures: chalky white paint on a curved plate,
// mottled and a little grey at the edges, one dark vertical hole (the
// reference image). Ragged painted outline (alpha scissor).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform vec4 paint : source_color = vec4(0.87, 0.87, 0.85, 1.0);
uniform vec4 shade : source_color = vec4(0.55, 0.55, 0.56, 1.0);
uniform vec4 hole : source_color = vec4(0.03, 0.03, 0.035, 1.0);
uniform float bulge = 0.04;
uniform float hole_w = 0.16;
uniform float form = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	vec2 q = UV * 2.0 - 1.0;
	VERTEX.z += bulge * (1.0 - dot(q, q));   // a shallow dome
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	// the plate: an egg shape, wider at the brow
	vec2 e = vec2(q.x / (0.82 + 0.12 * (-q.y)), q.y);
	float r = length(e) + (vnoise(UV * 9.0) - 0.5) * 0.12;
	float m = vnoise(UV * 6.0) * 0.6 + vnoise(UV * 17.0) * 0.4;
	vec3 col = mix(paint.rgb, shade.rgb, smoothstep(0.55, 1.0, r) * 0.7 + (m - 0.5) * 0.25);
	// one hole, a tall oval a little above centre, with a soft inked rim
	vec2 h = vec2(q.x / hole_w, (q.y + 0.05) / 0.36);
	float hd = length(h) + (vnoise(UV * 14.0) - 0.5) * 0.18;
	col = mix(col, hole.rgb, smoothstep(1.05, 0.85, hd));
	ALBEDO = col;
	ALPHA = step(r, 0.98) * step(vnoise(UV * 5.0) * 0.8 + 0.1, form);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
