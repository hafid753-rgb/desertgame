shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// What a cut shows: dried flesh round a bone. Its second map says which cut a
// face belongs to (10, 11: the body's end of the first and second; 20, 21: the
// piece's end); all others are folded away in the vertex shader.

#include "res://game/shooter/zombie_cut.gdshaderinc"

// as in tools/zombie/assemble.py: where the cuts are, metres down each limb
const vec2 CUTS[6] = {vec2(0.0), vec2(0.125, 0.365), vec2(0.125, 0.365), vec2(0.200, 0.505), vec2(0.200, 0.505), vec2(0.046, 0.0)};

void vertex() {
	limb = UV2;
	int r = clamp(int(round(UV2.x * 8.0)), 0, 5);
	float k = round(UV2.y);
	bool piece_end = k > 15.0;
	float at = CUTS[r][int(mod(k, 10.0))];
	bool show;
	if (cut_head.y > 0.5) {
		show = r == int(round(cut_head.y)) && abs((piece_end ? cut_head.z : cut_head.w) - at) < 0.02;
	} else {
		show = !piece_end && abs((r == 5 ? cut_head.x : cut_limbs[max(r, 1) - 1]) - at) < 0.02;
	}
	if (!show) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p), a = atan(p.y, p.x);
	float n = cut_noise(p * 7.0) * 0.6 + cut_noise(p * 19.0) * 0.4;
	float strands = cut_noise(vec2(a * 9.0, d * 3.0 + n)) * 0.5 + 0.5;
	vec3 c = mix(vec3(0.050, 0.007, 0.006), vec3(0.150, 0.020, 0.014), strands * smoothstep(-0.4, 0.6, n));
	c = mix(c, vec3(0.120, 0.075, 0.040), smoothstep(0.80, 0.92, d + 0.05 * n) * 0.55);             // fat under the skin
	float bone = smoothstep(0.235, 0.205, d + 0.012 * n) * smoothstep(0.075, 0.105, d);
	c = mix(c, vec3(0.20, 0.135, 0.085), bone * 0.85);
	c = mix(c, vec3(0.030, 0.006, 0.005), smoothstep(0.105, 0.075, d));                               // marrow
	c *= mix(1.0, 0.45, smoothstep(0.24, 0.30, d) * smoothstep(0.40, 0.30, d));
	ALBEDO = c;
	ROUGHNESS = mix(0.42, 0.75, bone);
	SPECULAR = 0.45;
	NORMAL = normalize(NORMAL + 0.35 * vec3(n, cut_noise(p.yx * 11.0), 0.0));
}
