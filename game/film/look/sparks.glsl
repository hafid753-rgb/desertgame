#[vertex]
#version 450
// Every point of light in the film's finish, each a small soft disc added to the picture: stars, meteors and their trains, sparks,
// mica in the sand, the grains that run off the blade, his three constellations.
#define HORIZON_AT 9
#define WATER 10
#include "look.glslinc"
layout(set = 0, binding = 1, std430) restrict readonly buffer Stuff { float V[]; };
layout(set = 0, binding = 2, std430) restrict readonly buffer Curves { vec4 CURVE[]; };       // [event][1024]: colour, power; 240 a second
layout(set = 0, binding = 3, std430) restrict readonly buffer Rough { float NOISE[]; };       // [row][4096]
layout(set = 0, binding = 4) uniform sampler2D depth_tex;
layout(set = 0, binding = 5) uniform sampler2D high_tex;
layout(push_constant, std430) uniform P { float kind; float ev; float count; float cols; } p;
layout(location = 0) out vec2 at;
layout(location = 1) flat out vec4 light;      // rgb per pixel at the middle, a: 1 / (2 sigma^2), or the row of the star table when negative
layout(location = 2) flat out int kind;
layout(location = 3) flat out float half_;     // a grain that flies is a streak: half as long as it gets in its share of the exposure, pixels

float cube(int row, float x) {                 // smooth one-dimensional noise, about -2..2
	int i = int(floor(x)); float f = x - float(i); float g = 1.0 - f; int o = row * 4096;
	float a = NOISE[o + ((i - 1) & 4095)]; float b = NOISE[o + (i & 4095)]; float c = NOISE[o + ((i + 1) & 4095)]; float d = NOISE[o + ((i + 2) & 4095)];
	return ((a * g * g * g + b * (3.0 * f * f * f - 6.0 * f * f + 4.0) + c * (-3.0 * f * f * f + 3.0 * f * f + 3.0 * f + 1.0) + d * f * f * f) / 6.0) * 1.7;
}

vec4 curve(int e, float t) { float x = clamp((t - (EV(e, 0).x - 0.1)) * 240.0, 0.0, 1022.99); int i = int(x); return mix(CURVE[e * 1024 + i], CURVE[e * 1024 + i + 1], x - float(i)); }

vec3 head(int e, float t) {
	float x = clamp((t - EV(e, 0).x) / EV(e, 0).y, 0.0, 1.0); bool great = EV(e, 0).w > 0.5; float u = great ? x : 1.0 - pow(max(1.0 - x, 0.0), 1.35);
	vec2 a = EV(e, 1).xy; vec2 b = EV(e, 1).zw; vec2 q = mix(a, b, u); if (EV(e, 2).z > 0.5) { vec2 m = 2.0 * EV(e, 2).xy - (a + b) * 0.5; q = (1.0 - u) * (1.0 - u) * a + 2.0 * u * (1.0 - u) * m + u * u * b; }
	return dirn(q);
}

// (read smoothly by hand: not every card can do that with pictures of 32 bits)
float hgt(vec2 p) {
	vec2 q = clamp((p - HIGH_AT) / 0.08, vec2(0.0), vec2(510.999)); ivec2 i = ivec2(q); vec2 f = q - vec2(i);
	float a = texelFetch(high_tex, i, 0).r; float b = texelFetch(high_tex, i + ivec2(1, 0), 0).r; float c = texelFetch(high_tex, i + ivec2(0, 1), 0).r; float d = texelFetch(high_tex, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
vec3 seen_at(vec3 d) { return onto(p.cols > 0.5 ? mirrored_(normalize(d)) : d); }                    // cols: 1: what the water shows of it
vec3 v3(int o) { return vec3(V[o], V[o + 1], V[o + 2]); }

// where a grain is, so long after it left
vec3 grain(int o, float s) {
	float td = V[o + 7]; float g = 1.15 * GUST; vec3 vt = vec3(0.830455 * g, 0.557013 * g, -9.81 * td); vec3 X = v3(o) + vt * s + (v3(o + 4) - vt) * td * (1.0 - exp(-s / td)); float f = V[o + 9]; float y0 = 5.1 * TIME; float wv = 0.055 * pow(s, 1.3) * (1.6 - clamp(td / 0.085, 0.0, 1.2));
	return X + wv * vec3(sin(17.0 * X.z + f + y0), sin(13.0 * X.z + 1.7 * f - y0), 0.6 * sin(19.0 * X.x + f + 1.3 * y0));
}

// a place as the lens has it so many seconds before or after the middle of the exposure: it moves on too
vec3 onto_then(vec3 X, float e) {
	float k = e * PER_STEP; vec3 r = RIGHT + (RIGHT - WAS_RIGHT) * k; vec3 u = UP + (UP - WAS_UP) * k; vec3 d = X - CAM - (CAM - WAS_CAM) * k; float z = -dot(d, cross(r, u)); float m = FOC / max(z, 1e-3);
	return vec3(dot(d, r) * m + SIZE.x * 0.5, -dot(d, u) * m + SIZE.y * 0.5, z);
}

void main() {
	int i = gl_InstanceIndex; vec2 corner = vec2(float(int[6](0, 1, 0, 1, 1, 0)[gl_VertexIndex]), float(int[6](0, 0, 1, 0, 1, 1)[gl_VertexIndex])) * 2.0 - 1.0; kind = int(p.kind + 0.5);
	vec3 xyz = vec3(-1e5); vec3 w = vec3(0.0); float sg = 1.0; float reach = 0.0; gl_Position = vec4(2.0, 2.0, 0.5, 1.0); at = vec2(0.0); light = vec4(0.0); half_ = 0.0;
	if (kind == 0) {                                                                                        // stars: direction, phase, light, size (negative: too faint to twinkle)
		int o = i * 8; vec3 d = v3(o); if (p.cols > 0.5 && d.z < 0.03) { return; } xyz = seen_at(d); if (xyz.z < 0.05) { return; }
		float ph = V[o + 3]; float tw = V[o + 7] > 0.0 ? 1.0 + (0.10 + 0.22 * exp(-max(d.z, 0.0) / 0.20)) * sin(ph + TIME * (9.0 + 5.0 * sin(ph * 7.0))) : 1.0;
		sg = abs(V[o + 7]) * max(SIZE.x / 1920.0, 0.8); w = v3(o + 4) * tw * pow(SIZE.x / 1920.0, 1.2) * U[6].w * PRINT1.z; float row = clamp((sg - 0.50) / 0.10, 0.0, 15.0); reach = 3.3 * sg + (R_INF > 0.7 ? R_INF + 0.5 : 0.0); light = vec4(w, -1.0 - row);
	} else if (kind == 1) {                                                                                 // a meteor: head, wake and the train that hangs after it
		int e = int(p.ev + 0.5); bool big = EV(e, 0).w > 0.5; float t0 = EV(e, 0).x; float dur = EV(e, 0).y; float now = TIME + 1.0 / 96.0; float t1 = min(now, t0 + dur * 1.02); float life = big ? 2.6 : 1.0; float s0 = max(t0, t1 - life);
		if (t1 <= t0 || TIME > t0 + dur + life) { return; }                                                     // (its train goes on ageing after it has burnt out, and has faded to nothing by then)
		float dt = (t1 - s0) / (p.count - 1.0); float s = s0 + dt * float(i); vec3 a = seen_at(head(e, max(s - dt, s0))); vec3 b = seen_at(head(e, min(s + dt, t1))); xyz = seen_at(head(e, s)); if (xyz.z <= 0.0) { return; }
		vec2 g = (b.xy - a.xy) / (i == 0 || i == int(p.count) - 1 ? 1.0 : 2.0); float st = length(g); vec2 tn = g / max(st, 1e-6); float age = now - s; vec4 c = curve(e, s); float pw = c.a; float alive = TIME <= t0 + dur ? 1.0 : 0.0;
		vec3 white = c.rgb * 0.42 + 0.58 * max(c.r, max(c.g, c.b)); vec3 train = c.rgb * 0.5 + vec3(0.30, 0.95, 0.72) * 0.5; float A = pow(EV(e, 0).z / 4.0, 0.8) * (big ? 2.75 : 1.0);
		float hd = exp(-age / (big ? 0.020 : 0.016)) * alive; float wk = exp(-age / (big ? 0.16 : 0.085)); float tr = exp(-age / (big ? 1.05 : 0.42)) * (1.0 - ss(0.0, life, now - t1)); float n = exp((0.34 * cube(0, s * 23.0) + 0.30 * cube(1, s * 61.0) + 0.22 * cube(2, s * 140.0)) * ss(0.02, 0.35, age));
		vec3 I = pw * (white * 34.0 * hd + (c.rgb * 0.75 + white * 0.25) * 5.5 * wk) + pw * train * (big ? 0.105 : 0.060) * tr * n; int q = 4 + e * 4;
		float off = K * pow(age, 1.3) * ((big ? 3.0 : 1.6) * cube(q, s * 3.1) + (big ? 1.3 : 0.8) * cube(q + 1, s * 7.5) + 0.45 * cube(q + 2, s * 19.0)); float al = K * pow(age, 1.1) * (big ? 2.6 : 1.4) * cube(q + 3, s * 5.0);
		xyz.xy += vec2(-tn.y, tn.x) * off + tn * al + K * vec2(2.0, 1.2) * pow(age, 1.5);
		sg = K * ((1.35 + 1.5 * min(pw, 1.3)) * (big ? 1.75 : 1.0) * (0.42 + 0.58 * exp(-age / 0.06)) + (big ? 1.7 : 1.1) * pow(age, 0.8)); w = I * A * 2.5066283 * sg * st; float s2 = sg * sg + (R_INF > 0.9 ? R_INF * R_INF * 0.25 : 0.0); reach = 3.3 * sqrt(s2); light = vec4(w / (2.0 * PI * s2), 0.5 / s2);
	} else if (kind == 2) {                                                                                 // pieces that break off the great one
		int e = int(p.ev + 0.5); int o = (i / 90) * 12; float a = float(i % 90) / 89.0 * 0.16; float t0 = V[o]; float amp = V[o + 1]; float fd = V[o + 2]; if (TIME <= t0 || TIME >= t0 + 3.2 * fd) { return; }
		vec3 P0 = head(e, t0); vec3 T = normalize(head(e, t0 + 0.02) - head(e, t0 - 0.02)); vec3 N = normalize(cross(P0, T)); vec3 pt[3];
		for (int j = 0; j < 3; j++) { float aj = clamp(a + float(j - 1) * 0.16 / 89.0, 0.0, 0.16); float tt = max(TIME - aj - t0, 0.0); pt[j] = seen_at(normalize(head(e, t0 + V[o + 3] * V[o + 4] * (1.0 - exp(-tt / V[o + 4]))) + (N * V[o + 5] - vec3(0.0, 0.0, V[o + 6])) * tt)); }
		float tt = max(TIME - a - t0, 0.0); if (tt <= 0.0) { return; }
		xyz = pt[1]; float st = max(length(pt[2].xy - pt[0].xy) * 0.5, 0.02); sg = K * (0.50 + 0.42 * amp); float A = pow(EV(e, 0).z / 4.0, 0.8) * 2.75; w = v3(o + 8) * amp * exp(-tt / fd) * exp(-a / 0.050) * (1.0 + 0.5 * sin(TIME * 90.0 + V[o + 7])) * 2.5066283 * sg * st * 9.0 * A;
		float s2 = sg * sg + (R_INF > 0.9 ? R_INF * R_INF * 0.25 : 0.0); reach = 3.3 * sqrt(s2); light = vec4(w / (2.0 * PI * s2), 0.5 / s2);
	} else if (kind == 3) {                                                                                 // mica: tiny mirrors that flash as lamp or lens moves
		int o = i * 8; vec3 P0 = v3(o); vec2 b = abs(P0.xy - vec2(0.0, 1.4)); float m = max(b.x, b.y); float side = m < 2.0 ? 4.0 : m < 5.0 ? 10.0 : 22.0;       // (the film's own grains; where he walks away from them they come round again, thickest near him)
		vec2 on = floor((MICA_AT - P0.xy) / side + 0.5) * side; if (dot(on, on) > 0.0) { P0.xy += on; P0.z = hgt(P0.xy) + 0.0012; } vec3 q = P0 - CAM; float D = length(q); xyz = onto(q); if (xyz.z < 0.3 || xyz.x < 1.0 || xyz.y < 1.0 || xyz.x > SIZE.x - 2.0 || xyz.y > SIZE.y - 2.0) { return; }
		vec3 N = v3(o + 4); vec3 E = -q / D; float h = max(dot(N, normalize(E + U[7].xyz)), 0.0); vec3 L = h > 0.985 ? pow(h, 1500.0) * U[8].xyz : vec3(0.0);
		for (int j = 0; j < NEV; j++) { if (EV(j, 3).w > 0.0) { h = max(dot(N, normalize(E + EV(j, 3).xyz)), 0.0); if (h > 0.985) { L += pow(h, 1500.0) * EV(j, 4).xyz; } } }
		w = L * V[o + 3] * 2.6 * K * K * min(1.0, pow(3.2 / D, 1.2)); if (max(w.r, max(w.g, w.b)) < 1e-5) { return; }
		float zb = metres(texelFetch(depth_tex, ivec2(xyz.xy * vec2(textureSize(depth_tex, 0)) / SIZE), 0).r); if (abs(zb - xyz.z) > 0.02 * xyz.z + 0.012) { return; }
		sg = 0.42 * K + 0.12; sg = max(sg, 0.45); reach = 3.3 * sg; light = vec4(w / (2.0 * PI * sg * sg), 0.5 / (sg * sg));
	} else if (kind == 4) {                                                                                 // sand off the blade: heavy grains drop, dust goes with the wind
		int o = (i / 6) * 12; float e_ = (float(i % 6) - 2.5) * 0.00348; float s = TIME + e_ - V[o + 3]; bool mine = p.ev > 0.5; if (s <= 0.0 || s > (mine ? V[o + 11] : 1.31)) { return; }
		vec3 X = grain(o, s); if (X.z <= hgt(X.xy)) { return; }
		vec3 d = X - CAM; xyz = onto(d); if (xyz.z < 0.2 || xyz.x < 1.0 || xyz.y < 1.0 || xyz.x > SIZE.x - 2.0 || xyz.y > SIZE.y - 2.0) { return; }
		if (xyz.z >= metres(texelFetch(depth_tex, ivec2(xyz.xy * vec2(textureSize(depth_tex, 0)) / SIZE), 0).r) * 1.01) { return; }
		vec3 a_ = onto_then(grain(o, max(s - 0.00174, 0.0)), e_ - 0.00174); vec3 b_ = onto_then(grain(o, s + 0.00174), e_ + 0.00174); vec2 run = vec2(1.0, 0.0);
		if (min(a_.z, b_.z) > 0.12) { run = b_.xy - a_.xy; half_ = min(0.5 * length(run), 160.0); run = half_ > 0.05 ? normalize(run) : vec2(1.0, 0.0); xyz.xy = 0.5 * (a_.xy + b_.xy); }
		d = normalize(d); float mu = dot(d, U[7].xyz); vec3 L = (0.70 * hg(mu, 0.55) + 0.30 * hg(mu, -0.1)) * U[8].xyz * (mine ? clear_of(X.xy, U[7].xyz) : 1.0); for (int j = 0; j < NEV; j++) { if (EV(j, 3).w > 0.0) { mu = dot(d, EV(j, 3).xyz); L += (0.70 * hg(mu, 0.55) + 0.30 * hg(mu, -0.1)) * EV(j, 4).xyz * (mine ? clear_of(X.xy, EV(j, 3).xyz) : 1.0); } }
		if (mine) { L += vec3(0.010, 0.014, 0.022); s *= 0.55 / V[o + 11]; }
		if (V[o + 8] < 0.0) {                                                                                // a spark: it cools from white to a dull red and is gone
			float t = clamp((TIME - V[o + 3]) / V[o + 11], 0.0, 1.0); vec3 c = mix(mix(vec3(1.0, 0.74, 0.42), vec3(1.0, 0.36, 0.085), ss(0.0, 0.35, t)), vec3(0.62, 0.075, 0.010), ss(0.3, 1.0, t));
			sg = max(K * (0.34 + 0.55 * V[o + 10]), 0.45); w = c * (-V[o + 8] * 1.5 * pow(1.0 - t, 2.0) * (0.75 + 0.25 * sin(TIME * 60.0 + V[o + 9]))) * K * K * pow(3.0 / xyz.z, 1.3); 
		} else {
			float so = V[o + 10]; w = L * vec3(0.9, 0.74, 0.55) * V[o + 8] * exp(-s / (0.34 + 0.5 * (1.0 - so))) * 0.0095 * K * K * pow(3.0 / xyz.z, 1.3); sg = max(K * (0.40 + so + 2.6 * so * clamp(s, 0.0, 1.0)) + 0.08, 0.45);
		}
		reach = 3.3 * sg; light = vec4(w / (2.0 * PI * sg * sg), 0.5 / (sg * sg)); at = corner * (vec2(half_, 0.0) + reach + 0.7);
		vec2 e = (xyz.xy + run * at.x + vec2(-run.y, run.x) * at.y) / SIZE * 2.0 - 1.0; gl_Position = vec4(e, 0.5, 1.0); return;
	} else {                                                                                                // the three figures he wears, waking star by star
		int o = i * 8; xyz = onto(v3(o)); if (xyz.z <= 0.0) { return; }
		float a = V[o + 3]; float A = V[o + 4]; float x = (TIME - a - 0.22) / 0.12; float g = ss(a, a + 0.30, TIME) * (1.0 + 1.5 * exp(-x * x)) * (1.0 + 0.07 * sin(TIME * 9.0 + V[o + 5])); sg = K * (0.72 + 0.30 * A); w = vec3(1.0, 0.86, 0.68) * g * A * 9.5 * K * K; reach = 3.3 * sg; light = vec4(w / (2.0 * PI * sg * sg), 0.5 / (sg * sg));
	}
	at = corner * (reach + 0.7); vec2 q = (xyz.xy + at) / SIZE * 2.0 - 1.0; gl_Position = vec4(q, 0.5, 1.0);
}

#[fragment]
#version 450
#include "look.glslinc"
layout(set = 0, binding = 6) uniform sampler2D geo_tex;
layout(set = 0, binding = 7) uniform sampler2D air_tex;
layout(set = 0, binding = 8) uniform sampler2D lut_tex;
layout(set = 0, binding = 11) uniform sampler2D glass_tex;
layout(push_constant, std430) uniform P { float kind; float ev; float count; float cols; } p;
layout(location = 0) in vec2 at;
layout(location = 1) flat in vec4 light;
layout(location = 2) flat in int kind;
layout(location = 3) flat in float half_;
layout(location = 0) out vec4 col;

float up_to(float x) { return 0.5 + 0.5 * tanh(clamp(0.8 * x, -9.0, 9.0)); }

void main() {
	float g; if (light.a < 0.0) { float row = -light.a - 1.0; g = textureLod(lut_tex, vec2(min(length(at) / (R_INF + 4.2 * (0.50 + 0.10 * row)) * 255.0, 255.0) + 0.5, row + 0.5) / vec2(256.0, 16.0), 0.0).r; }
	else if (half_ > 0.15) { float s = sqrt(0.5 / light.a); g = exp(-at.y * at.y * light.a) * 2.5066283 * s / (2.0 * half_) * (up_to((at.x + half_) / s) - up_to((at.x - half_) / s)); }      // (end to end the six pieces make one line, without beads)
	else { g = exp(-dot(at, at) * light.a); }
	float k = 1.0; if (p.cols > 0.5) { k = texelFetch(glass_tex, ivec2(gl_FragCoord.xy * vec2(textureSize(glass_tex, 0)) / SIZE), 0).r; } else if (kind <= 2 || kind == 5) { k = clamp(1.0 - texelFetch(geo_tex, ivec2(gl_FragCoord.xy), 0).a, 0.0, 1.0); }
	if (kind <= 3) { k *= textureLod(air_tex, gl_FragCoord.xy / SIZE, 0.0).a * FADE; } else { k *= kind == 4 ? FADE : LAST; }
	col = vec4(max(light.rgb, vec3(0.0)) * g * k, 0.0);
}
