shader_type spatial;
// A wooden lattice of slanting bars one can look through (tools/town/parts.py).
// UV = metres, COLOR the paint. Where a bar is thinner than a pixel the holes
// close and the colour goes to what one would see from there: half wood, half
// the dark behind it.
render_mode cull_disabled, diffuse_burley;
#include "lamps.gdshaderinc"
uniform float step_ = 0.15;                   // from bar to bar, metres along
uniform float bar = 0.29;                     // a bar's share of it
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void fragment() {
	// where the bars would run together, the same pattern twice, four times ... as wide
	float px = max(fwidth(UV.x), fwidth(UV.y));
	float times = exp2(max(0.0, ceil(log2(max(px, 1e-5) * 3.6 / step_))));
	vec2 q = vec2(UV.x + UV.y, UV.x - UV.y) / (step_ * times);
	vec2 g = abs(fract(q) - 0.5) * 2.0;             // 1 on the bar's middle line
	float far = smoothstep(4.0, 9.0, times);
	float cut = mix(1.0 - bar, -0.05, far);
	float a = g.x - cut;
	float b = g.y - cut;
	ALPHA = step(0.0, max(a, b));
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	// one way of bars lies on the other, each a little round
	float e = clamp(mix(b, a, step(0.0, a)) / bar, 0.0, 1.0);
	vec3 col = COLOR.rgb * mix(0.80, 1.0, step(0.0, a)) * (0.78 + 0.30 * smoothstep(0.0, 0.45, e));
	col = mix(col, COLOR.rgb * 0.45, far);
	col *= 0.88 + 0.24 * texture(noise, UV * 0.31).r;
	ALBEDO = col;
	ROUGHNESS = COLOR.a;
	SPECULAR = 0.3;
	vec4 l = lamp_light(UV2);
	EMISSION = col * l.rgb;
	AO = lamp_open(l.a);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
