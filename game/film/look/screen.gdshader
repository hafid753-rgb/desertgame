shader_type canvas_item;
// The very last step, at the screen's own fineness: the finished picture (film_look.gd) spread over the screen, and only then the silver grain. Grain that is spread with the picture gets
// as coarse as the picture is, and sharpened it crawls over everything like worms.
render_mode unshaded, blend_mix;
uniform sampler2D pic : filter_linear, repeat_disable, hint_default_black;      // as the eye sees it (not light)
uniform sampler2D grain : filter_linear, repeat_enable, hint_default_black;
uniform vec4 now = vec4(0.0105, 0.0, 0.0, 1.0);                                 // how strong the grain is, where in it this picture lies, how much there is of the picture
uniform float each = 1.0;                                                      // so many of the screen's points one grain is wide

varying float there;                                                            // (the picture comes up out of the dark; what the engine itself drew has no part in this, its sky is a hole)
void vertex() { there = COLOR.a; }

vec3 look(vec2 uv) { return textureLod(pic, uv, 0.0).rgb; }

// Catmull and Rom's curve in nine looks: through every point of the picture, without the soft diamonds of a straight line from one to the next
vec3 smooth_(vec2 uv, vec2 n) {
	vec2 s = uv * n; vec2 c = floor(s - 0.5) + 0.5; vec2 f = s - c;
	vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)); vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f); vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f)); vec2 w3 = f * f * (-0.5 + 0.5 * f);
	vec2 w = w1 + w2; vec2 a = (c - 1.0) / n; vec2 b = (c + w2 / w) / n; vec2 d = (c + 2.0) / n;
	vec3 m = look(b); vec3 r = m * w.x * w.y;
	r += (look(vec2(a.x, b.y)) * w0.x + look(vec2(d.x, b.y)) * w3.x) * w.y + (look(vec2(b.x, a.y)) * w0.y + look(vec2(b.x, d.y)) * w3.y) * w.x;
	r += (look(a) * w0.x + look(vec2(d.x, a.y)) * w3.x) * w0.y + (look(vec2(a.x, d.y)) * w0.x + look(d) * w3.x) * w3.y;
	return max(r, vec3(0.0));
}

void fragment() {
	vec2 n = vec2(textureSize(pic, 0)); vec2 px = 1.0 / fwidth(UV); vec3 c = abs(px.x - n.x) < 0.6 ? texelFetch(pic, ivec2(UV * n), 0).rgb : smooth_(UV, n);
	vec2 g = FRAGCOORD.xy; vec4 s = each > 1.01 ? textureLod(grain, (g / each + now.yz) / vec2(textureSize(grain, 0)), 0.0) * 1.4 : texelFetch(grain, ivec2(g + now.yz) % textureSize(grain, 0), 0);
	float l = clamp((c.r + c.g + c.b) / 3.0, 0.0, 1.0);
	c += now.x * (0.45 + 2.2 * clamp(l * (1.0 - l), 0.0, 0.25)) * (0.88 * s.r + 0.30 * s.gba);
	COLOR = vec4(clamp(c * now.w, vec3(0.0), vec3(1.0)), there);
}
