// Sand deformation field update (one ping-pong step per frame, see SandDeform).
//   Hdef(t + dt) = Hdef(t) * exp(-lambda dt)          decay (owner rule 5)
//                + upwind advection and a little diffusion: the wind softens
//                  rims and fills dents before they vanish
//                + this frame's stamps (footprints, sword carves, landings)
// The field is world-aligned and toroidal: texel uv covers world xz modulo
// `span`, so the window follows the player without copying texels; texels
// that newly enter the window (their world tile changed) start clean.
// R = height offset in metres (dents < 0, displaced rims > 0)
// G = disturbance 0..1 (darker, rougher, ripples erased)
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D prev : filter_linear, repeat_enable;
uniform float res = 512.0;
uniform float span = 32.0;
uniform vec2 center;
uniform vec2 prev_center;
uniform float decay = 1.0;
uniform float dist_decay = 1.0;
uniform vec2 wind_shift;          // texels this frame, downwind
uniform float diffuse = 0.0;      // blend toward the 4-neighbour mean this frame
uniform int count = 0;
// stamp i: a = (x, z, type, depth)  b = (bx|dirx, bz|dirz, width|a, berm|b)
//          c = (downslope x, z, rim, side)
uniform vec4 sa[32];
uniform vec4 sb[32];
uniform vec4 sc[32];

float cross2(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }

void fragment() {
	vec2 uv = UV;
	vec2 base = uv * span;
	vec2 w = base + span * round((center - base) / span);
	vec2 wp = base + span * round((prev_center - base) / span);
	vec2 o = vec2(0.0);
	if (all(lessThan(abs(w - wp), vec2(0.01)))) {
		float t = 1.0 / res;
		vec2 c = texture(prev, uv - wind_shift * t).rg;
		vec2 avg = (texture(prev, uv + vec2(t, 0.0)).rg + texture(prev, uv - vec2(t, 0.0)).rg
			+ texture(prev, uv + vec2(0.0, t)).rg + texture(prev, uv - vec2(0.0, t)).rg) * 0.25;
		c = mix(c, avg, diffuse);
		o = vec2(c.r * decay, c.g * dist_decay);
	}
	float h = o.r;
	float dist_ = o.g;
	for (int i = 0; i < count; i++) {
		vec4 a = sa[i];
		vec4 b = sb[i];
		vec4 s = sc[i];
		vec2 p = w - a.xy;
		int type = int(a.z + 0.5);
		if (type == 0) {
			// footprint: oriented ellipse, heel and toe pressed a little deeper,
			// a volume-conserving rim that spills toward the downslope side
			vec2 f = normalize(b.xy);
			float lx = dot(p, f);
			float lz = cross2(f, p);
			float e = length(vec2(lx / b.z, lz / b.w));
			if (e < 2.2) {
				float d = a.w * (0.85 + 0.25 * abs(lx / b.z)) * (1.0 - smoothstep(0.55, 1.0, e));
				float ring = exp(-pow((e - 1.32) / 0.3, 2.0));
				float spill = clamp(1.0 + 1.4 * dot(normalize(p + vec2(1e-5)), s.xy), 0.15, 2.4);
				if (d > 0.0005) h = min(h, -d);
				h += s.z * ring * spill * smoothstep(0.85, 1.05, e);
				dist_ = max(dist_, 1.0 - smoothstep(0.7, 1.5, e));
			}
		} else if (type == 1) {
			// sword carve: a continuous capsule from a to b; a rounded groove,
			// berms on both sides, the outer one of the turn much bigger
			vec2 ab = b.xy - a.xy;
			float L2 = max(dot(ab, ab), 1e-6);
			float tt = clamp(dot(p, ab) / L2, 0.0, 1.0);
			float dd = length(p - ab * tt);
			float hw = 0.5 * b.z;
			if (dd < b.z * 2.5) {
				float g = a.w * max(0.0, 1.0 - (dd / hw) * (dd / hw));
				float side = sign(cross2(ab, p));
				float outer = clamp(1.0 + s.w * side * 0.9, 0.1, 1.9);
				float berm = b.w * outer * exp(-pow((dd - 1.25 * hw) / (0.45 * hw + 0.015), 2.0));
				float spill = clamp(1.0 + 1.2 * dot(normalize(p - ab * tt + vec2(1e-5)), s.xy), 0.2, 2.2);
				if (g > 0.0005) h = min(h, -g);
				h += berm * spill * smoothstep(0.85 * hw, 1.05 * hw, dd);
				dist_ = max(dist_, 1.0 - smoothstep(hw, 2.4 * hw, dd));
			}
		} else {
			// landing crater: bowl + raised lip
			float r = b.z;
			float dd = length(p);
			if (dd < r * 2.2) {
				float g = a.w * max(0.0, 1.0 - (dd / r) * (dd / r));
				if (g > 0.0005) h = min(h, -g);
				h += s.z * exp(-pow((dd - 1.2 * r) / (0.3 * r), 2.0));
				dist_ = max(dist_, 1.0 - smoothstep(r, 1.8 * r, dd));
			}
		}
	}
	COLOR = vec4(h, clamp(dist_, 0.0, 1.0), 0.0, 1.0);
}
