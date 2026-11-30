// Zawba'a sand: GPU particles advected by a Rankine vortex (Rankine.gd has
// the same formulas and the unit tests). Emitted on a ring at the ground,
// pulled in by the boundary-layer inflow, carried up the core by the
// updraft, flung out above the funnel top and falling out under gravity.
shader_type particles;

uniform float gamma = 60.0;       // circulation (m^2/s): v_max = gamma / (2 pi R)
uniform float core = 1.1;         // core radius R (m)
uniform float inflow = 3.0;       // m/s toward the axis in the ground layer
uniform float updraft = 6.0;      // m/s up the core
uniform float layer_h = 1.2;      // boundary layer height (m)
uniform float top = 7.0;          // funnel height: above it grains are flung out
uniform float spawn_r = 2.8;
uniform vec3 axis_velocity = vec3(0.0);   // the jinn's own motion

float hash(float n) { return fract(sin(n) * 43758.5453); }

vec3 vortex(vec3 rel) {
	vec2 d = rel.xz;
	float r = length(d);
	if (r < 1e-4) return vec3(0.0, updraft, 0.0);
	vec2 radial = d / r;
	vec2 tang = vec2(-radial.y, radial.x);
	float vt = r <= core ? gamma * r / (6.2831853 * core * core) : gamma / (6.2831853 * r);
	float ground = 1.0 - smoothstep(0.0, layer_h, rel.y);
	float vr = -inflow * ground * min(1.0, r / core);
	float vy = updraft * exp(-(r * r) / (core * core));
	vec2 h = tang * vt + radial * vr;
	return vec3(h.x, vy, h.y);
}

void start() {
	float a = hash(float(INDEX) * 1.37 + TIME) * 6.2831853;
	float rr = spawn_r * sqrt(hash(float(INDEX) * 7.11 + TIME * 0.3));
	vec3 origin = EMISSION_TRANSFORM[3].xyz;
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = origin + vec3(cos(a) * rr, 0.05, sin(a) * rr);
	VELOCITY = vec3(0.0);
	CUSTOM = vec4(0.0, hash(float(INDEX)), 0.0, 0.0);
}

void process() {
	vec3 origin = EMISSION_TRANSFORM[3].xyz;
	vec3 p = TRANSFORM[3].xyz;
	vec3 rel = p - origin;
	if (rel.y < top) {
		// grains follow the air (small particles: velocity relaxes to the
		// flow with a short response time tau)
		vec3 air = vortex(rel) + axis_velocity;
		float tau = 0.25;
		VELOCITY += (air - VELOCITY) * min(1.0, DELTA / tau);
	} else {
		// out of the top: ballistic fall-out, a little drag
		VELOCITY += vec3(0.0, -9.81, 0.0) * DELTA;
		VELOCITY *= 1.0 - 0.3 * DELTA;
	}
	TRANSFORM[3].xyz += VELOCITY * DELTA;
	if (TRANSFORM[3].y < origin.y - 0.2 && CUSTOM.x > 0.5) ACTIVE = false;
	CUSTOM.x += DELTA;
	// colour/alpha by life and height
	float life = clamp(CUSTOM.x / LIFETIME, 0.0, 1.0);
	COLOR = vec4(0.93, 0.78, 0.6, (1.0 - life) * smoothstep(0.0, 0.1, life));
	float s = mix(0.6, 1.4, CUSTOM.y);
	TRANSFORM[0].xyz = vec3(s, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, s, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, s);
}
