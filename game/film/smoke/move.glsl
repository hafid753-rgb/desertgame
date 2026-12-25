#[compute]
#version 450
// One step of its smoke. It comes from the limbs and goes with them; what they leave behind keeps its way for a moment, then the air takes it: up, with the wind, round
// and round. (What a cell holds is looked up where it was a moment before: Stam, "Stable fluids", 1999. How it curls: Bridson and others, "Curl-noise for procedural fluid flow", 2007.)
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
#define ONE_AT 0
#include "smoke.glslinc"
layout(set = 0, binding = 1) uniform sampler3D was;                              // how dense | how fast
layout(rgba16f, set = 0, binding = 2) uniform restrict writeonly image3D now;
layout(set = 0, binding = 3) uniform sampler3D curl;                             // (seed.glsl)
layout(set = 0, binding = 4, std430) restrict readonly buffer Near { uint L[]; };
layout(push_constant, std430) uniform P { vec4 from; float part; float fresh; float a; float b; } p;       // from: where the box of the one before stood, seconds; part: which share of this picture's time is over after this step

vec3 air(vec3 x, float up) {                                                     // the way of the air about it
	vec3 q = (x - MID) / TALL; float s = sqrt(TALL); vec3 c = textureLod(curl, q * 0.62 + vec3(0.03, 0.05, -0.16) * CLOCK + SEED, 0.0).xyz * 0.80 + textureLod(curl, q.yzx * 1.55 + vec3(-0.11, 0.07, 0.19) * CLOCK + SEED * 3.0, 0.0).xyz * 0.50;
	vec3 v = c * s * (0.62 + 1.1 * TORN) + vec3(0.0, 0.0, (0.34 + 0.25 * TORN) * s) + WIND * (0.12 + 0.16 * clamp(up, 0.0, 1.2) + 0.30 * TORN);
	if (FORMED < 1.0) { vec2 o = x.xy - FEET.xy; float l = max(length(o), 0.02); float k = (1.0 - ss_(0.55, 1.0, FORMED)) * s; v += vec3(vec2(-o.y, o.x) / l * 1.9 - o * 1.3 / TALL, 0.85) * k; }        // while it rises the air turns round it and draws in
	vec3 w = x - WOUND.xyz; return v + HIT * (SHOCK * (1.6 + 3.4 * exp(-dot(w, w) / (0.16 * TALL * TALL))));                                  // (a blow: most of it where the blade is)
}

void main() {
	ivec3 q = ivec3(gl_GlobalInvocationID); ivec3 n = CELLS; if (any(greaterThanEqual(q, n))) { return; }
	vec3 x = BOX + (vec3(q) + 0.5) * CELL; vec3 whole = vec3(n) * CELL; float dt = p.from.w; float back = DT * (1.0 - p.part); vec3 c_ = (x - MID) / TALL;
	vec4 nz = textureLod(curl, c_ * 1.25 + vec3(0.0, 0.0, -0.30) * CLOCK + SEED, 0.0); float torn = nz.a - 0.5;
	float s = 0.0; vec3 v = vec3(0.0); float w = 0.0; float m = 0.0; float cut = 0.0; vec3 blow = vec3(0.0); vec3 push = vec3(0.0); float clear_ = 0.0;
	ivec3 nb = bricks(); ivec3 b = q / BRICK; uint o = uint((b.z * nb.y + b.y) * nb.x + b.x) * LIST; uint k = L[o];
	for (uint i = 1u; i <= k; i++) {
		Puff f = puff(L[o + i]); vec3 a0 = f.a.xyz - f.va.xyz * back; vec3 e = f.b.xyz - f.vb.xyz * back - a0; float t = clamp(dot(x - a0, e) / max(dot(e, e), 1e-9), 0.0, 1.0);
		vec3 d = x - a0 - e * t; float r = mix(f.a.w, f.b.w, t); float l = length(d); vec3 go = mix(f.va.xyz, f.vb.xyz, t); int what = int(f.vb.w + 0.5); float y = l / max(r, 0.5 * CELL);
		if (what < 2) {
			float g = f.va.w * (1.0 - ss_(0.55, 1.45, y + 0.50 * torn)); s = max(s, g); float h = f.va.w * (1.0 - ss_(0.75, what == 0 ? 1.75 : 1.4, y)); v += go * h; w += h; m = max(m, h);
		} else if (what == 2) { float h = 1.0 - ss_(0.5, 1.5, y); cut = max(cut, h * f.va.w); blow += go * h; }
		else if (what == 3) { float h = f.va.w * (1.0 - ss_(0.7, 1.5, y)); push = push * (1.0 - h) + (go * 0.8 + d / max(l, 1e-3) * 0.7) * h; m = max(m, 0.0); clear_ = max(clear_, h * 0.35); }
		else { clear_ = max(clear_, f.va.w * (1.0 - ss_(0.70, 1.30, y))); }
	}
	if (w > 0.0) { v /= w; } vec3 to = air(x, c_.z);
	vec3 u = p.fresh > 0.5 ? to : textureLod(was, (x - p.from.xyz) / whole, 0.0).yzw; float ease = 1.0 - exp(-dt * mix(4.5, 2.2, TORN)); u = mix(u, to, ease); u = mix(u, v, m);
	vec4 h = p.fresh > 0.5 ? vec4(s, to) : textureLod(was, (x - u * dt - p.from.xyz) / whole, 0.0); u = mix(mix(h.yzw, to, ease), v, m); float d = h.x;
	float life = mix(0.28, 0.95, nz.a) * mix(1.0, 1.7, ss_(0.0, 0.3, TORN)) * mix(1.0, 1.4, 1.0 - FORMED) * mix(1.0, 0.40, DOWN); d = max(d * exp(-dt / life) - dt * 0.05, 0.0);
	s *= 1.0 - clear_; if (s > d) { d += (s - d) * (1.0 - exp(-dt * 16.0)); }
	d *= 1.0 - clear_ * (1.0 - exp(-dt * 22.0)); if (cut > 0.0) { d *= 1.0 - 0.92 * cut; u += blow * 0.30; } u += push * (1.0 - exp(-dt * 14.0));
	vec3 g = min(vec3(q) + 0.5, vec3(n) - vec3(q) - 0.5) / 7.0; g.z = q.z < n.z / 2 ? 1.0 : g.z; d *= clamp(min(g.x, min(g.y, g.z)), 0.0, 1.0);
	float sp = length(u); if (sp > 14.0) { u *= 14.0 / sp; }
	imageStore(now, q, vec4(clamp(d, 0.0, 1.0), u));
}
