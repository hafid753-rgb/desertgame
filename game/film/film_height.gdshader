shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
// Seen from straight above: how high a thing stands (film metres; -10000: nothing) | the higher of that and the ground. The ground: the same curve through the
// journey's heights as land/land.glslinc draws, and the film's own crest where he sits
uniform sampler2D u_place_h : filter_nearest, repeat_disable;
uniform vec4 u_place = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 u_place_as = vec4(1.0, 1.0, 0.0, 0.0);          // heights along a side, half its size, its tilt, 1: he sits there
uniform bool u_none = false;
uniform float u_base = 0.0;                                   // heights are counted from here (half-precision numbers are fine only near 0)
varying float high;
varying vec2 spot;

void vertex() { vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; high = u_none ? -1e4 : w.y; spot = vec2(w.x, -w.z); }

float map_(ivec2 i) { return texelFetch(u_place_h, clamp(i, ivec2(0), ivec2(int(u_place_as.x) - 1)), 0).x; }
float curve_(float a, float b, float c, float d, float t) { return b + 0.5 * t * (c - a + t * (2.0 * a - 5.0 * b + 4.0 * c - d + t * (3.0 * (b - c) + d - a))); }
float row_(ivec2 i, float t) { return curve_(map_(i - ivec2(1, 0)), map_(i), map_(i + ivec2(1, 0)), map_(i + ivec2(2, 0)), t); }
float sp_(float x, float k) { return k * log(1.0 + exp(clamp(x / k, -60.0, 60.0))); }
float crest_(vec2 p) {
	float x = clamp(p.x, -30.0, 30.0); float l = sqrt(p.x * p.x + 25.0) - 5.0; float y = p.y + 0.0150 * l * l / (1.0 + l / 60.0) - (0.10 * sin(x * 0.23) + 0.018 * x * sin(x * 0.05)); float a = max(p.x - 1.25, 0.0); float b = max(-p.x - 1.35, 0.0);
	return -0.24 * sp_(-y, 0.25) - 0.36 * sp_(-y - 1.0, 0.35) - 0.085 * sp_(y, 0.35) - 0.055 * sp_(y - 5.0, 2.0) + 0.012 * sin(x * 0.8 + 0.4) + 0.25 * 0.69314718 * 0.24 + 0.35 * 0.69314718 * 0.085
		- 0.0032 * l * l / (1.0 + l / 45.0) - 0.105 * pow(a, 1.45) / (1.0 + a / 14.0) - 0.060 * pow(b, 1.45) / (1.0 + b / 14.0);
}
float ground_(vec2 p) {
	vec2 q = vec2(u_place.x - p.x / u_place.w, u_place.y + p.y / u_place.w); float h_ = u_place_as.y; float w = 2.0 * h_; vec2 m = w - abs(mod(q + h_, 2.0 * w) - w); float tilt = (clamp(q.y, -h_, h_) - (m.y - h_)) * u_place_as.z;
	vec2 g = m / w * (u_place_as.x - 1.0); ivec2 i = ivec2(floor(g)); vec2 f = g - vec2(i);
	float z = (curve_(row_(i - ivec2(0, 1), f.x), row_(i, f.x), row_(i + ivec2(0, 1), f.x), row_(i + ivec2(0, 2), f.x), f.y) + tilt - u_place.z) * u_place.w;
	return u_place_as.w > 0.5 ? mix(crest_(p), z, smoothstep(6.0, 16.0, length(p))) : z;
}

void fragment() { ALBEDO = vec3(high, max(high, ground_(spot)), 0.0) - u_base; }
