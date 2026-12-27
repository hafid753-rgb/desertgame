// Painterly cloud dab (owner's paintings): each cloud is built from many flat
// rectangular brush dabs, camera-facing, rolled a little, with ragged edges
// and dry-brush streaks inside. Two-tone light: pink-white where the puff
// faces the sun, lavender-blue in its shadow, a warm rim between.
// Per instance: COLOR.rgb = puff normal * 0.5 + 0.5, COLOR.a = opacity;
// INSTANCE_CUSTOM = (seed, kind + 2 * number of the cloud, roll, aspect)
// kind 0 = dab, 1 = base drag. The volume self-shadows: optical depth toward
// the sun through the cloud's own puffs.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 sun_dir = vec3(0.3, 0.5, -0.8);
uniform vec4 lit_col : source_color = vec4(0.97, 0.89, 0.82, 1.0);
uniform vec4 rim_col : source_color = vec4(1.0, 0.80, 0.78, 1.0);
uniform vec4 shade_col : source_color = vec4(0.55, 0.56, 0.72, 1.0);
uniform vec4 deep_col : source_color = vec4(0.40, 0.42, 0.60, 1.0);
uniform float opacity = 1.0;
uniform vec4 puffs[120];         // centre (from the middle of the ring) and radius, ten for each cloud
uniform vec3 ring;               // where the middle of the ring is
uniform float own_shadow = 0.0;  // how much of the shadow it throws on itself is painted

varying vec3 v_n;
varying float v_a;
varying vec4 v_c;
varying vec3 v_w;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Optical depth toward the sun through the cloud's puffs (analytic ray /
// sphere chords): 0 = in full sun, 1 = deep in the cloud's own shadow.
float occlusion(vec3 p, int cloud, vec3 to_sun) {
	float path = 0.0;
	for (int i = cloud * 10; i < cloud * 10 + 10; i++) {
		float r = puffs[i].w;
		if (r <= 0.0) {
			break;
		}
		vec3 oc = p - puffs[i].xyz;
		float b = dot(oc, to_sun);
		float disc = b * b - dot(oc, oc) + r * r;
		if (disc > 0.0) {
			float sq = sqrt(disc);
			path += max(-b + sq - max(-b - sq, 0.0), 0.0) / r;
		}
	}
	return 1.0 - exp(-path * 0.9);
}

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float roll = INSTANCE_CUSTOM.z;
	vec2 v = VERTEX.xy * vec2(sx * INSTANCE_CUSTOM.w, sx);
	v = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll))) * v;
	vec3 w = centre + INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
	v_w = centre;
	v_n = COLOR.rgb * 2.0 - 1.0;
	v_a = COLOR.a;
	v_c = INSTANCE_CUSTOM;
	int cloud = int(v_c.y * 0.5 + 0.01);
	v_c.y -= 2.0 * float(cloud);
	if (own_shadow > 0.0) {
		v_c.y += occlusion(centre - ring, cloud, normalize(sun_dir)) * 0.9 * own_shadow;
	}
}

void fragment() {
	float seed = v_c.x;
	float kind = floor(v_c.y + 0.05);
	float occ = clamp((v_c.y - kind) / 0.9, 0.0, 1.0);
	vec2 uv = UV;
	// ragged rectangle: the edges are eaten by noise along their length
	float ex = abs(uv.x - 0.5) * 2.0 + (vnoise(vec2(uv.y * 5.0, seed * 31.0)) - 0.5) * 0.16;
	float ey = abs(uv.y - 0.5) * 2.0 + (vnoise(vec2(uv.x * 6.0, seed * 17.0)) - 0.5) * 0.12;
	float shape = 1.0 - smoothstep(0.9, 0.97, max(ex, ey));
	// one end of the dab is dragged thin (the brush lifting)
	float drag = mix(1.0, smoothstep(0.0, 0.35, uv.x), step(0.5, fract(seed * 7.0)));
	// dry-brush streaks along the stroke
	float streak = vnoise(vec2(uv.x * 2.5, uv.y * 18.0 + seed * 40.0));
	float a = shape * drag * mix(0.78, 1.0, streak) * v_a * opacity;
	if (kind > 0.5) {
		// base drags: long, soft, flat smears under the cloud
		a *= 0.75 * (1.0 - smoothstep(0.4, 1.0, abs(uv.y - 0.5) * 2.0));
	}
	// two-tone light, banded, with a warm rim at the terminator
	// tops catch the light, undersides sit in the sky's lavender (the
	// paintings' cumulus), plus the true sun side
	vec3 nn = normalize(v_n);
	float nl = 0.55 * dot(nn, normalize(sun_dir)) + 0.75 * (nn.y - 0.05) + (hash(vec2(seed, 3.3)) - 0.5) * 0.35;
	// self-shadow: deep inside / behind the cloud the light is gone
	nl -= occ * 1.1;
	float lit = smoothstep(0.0, 0.12, nl);
	vec3 col = mix(shade_col.rgb, lit_col.rgb, lit);
	col = mix(col, rim_col.rgb, (1.0 - abs(lit - 0.5) * 2.0) * 0.5);
	col = mix(col, deep_col.rgb, smoothstep(0.0, -0.6, nl) * 0.6);
	if (kind > 0.5) col = mix(shade_col.rgb, deep_col.rgb, 0.5);
	// silver lining: thin edges glow when the camera looks toward the sun
	vec3 to_p = normalize(v_w - CAMERA_POSITION_WORLD);
	float fwd = pow(max(0.0, dot(to_p, normalize(sun_dir))), 6.0);
	col = mix(col, rim_col.rgb * 1.15, fwd * (1.0 - occ) * 0.7);
	col *= 0.94 + 0.12 * streak;
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
