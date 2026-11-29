// Journey dune sand: the desert-drive revision of sand_ripple.gdshader (lower,
// filtered glitter; warm sun sheen; one diffuse bounce via terrain_transfer).
// Hafid sand: Journey-inspired, after John Edwards' GDC 2013 talk and Alan
// Zucconi's breakdown (parts 2-6), implemented from the owner's "Sand
// Rendering Master Specification". Original code; no Journey source.
//
// Dune normals carry the continuous sun reflection. Shallow ripples shade
// the diffuse surface, and sparse mineral facets add a separate near glint.
shader_type spatial;
render_mode cull_back;
#include "res://game/shaders/pixel_common.gdshaderinc"

uniform vec4 sand_color : source_color = vec4(0.89, 0.65, 0.54, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.78, 0.54, 0.47, 1.0);
uniform sampler2D sand_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float detail = 0.07;
// diffuse contrast (Zucconi part 2)
uniform float y_squash = 0.82;
uniform float lambert_gain = 1.52;
uniform float sun_scale : hint_range(0.0, 1.5) = 0.85;
// ripples (Zucconi part 6)
uniform vec2 wind_dir = vec2(0.92, 0.38);
uniform float ripple_freq = 12.1;         // rad/m along the wind (~0.52 m)
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.045;
uniform float steepness_sharpness = 3.0;
uniform vec4 ocean_color : source_color = vec4(1.0, 0.91, 0.72, 1.0);
uniform float ocean_strength = 1.5;
uniform float sheen_roughness : hint_range(0.3, 0.8) = 0.60;
uniform sampler2D terrain_transfer : filter_linear, repeat_disable;
uniform float terrain_span = 0.0;
// glitter (Zucconi part 5 / spec section 04)
uniform float grains_per_metre = 10.0;
uniform float grain_spread = 1.2;
uniform float glitter_power = 104.0;
uniform float glitter_strength = 6.0;
uniform vec4 glitter_color : source_color = vec4(1.0, 0.99, 0.95, 1.0);
// near-oasis ground (global soil_zone = centre x, z, inner, outer radius)
uniform vec4 soil : source_color = vec4(0.68, 0.52, 0.42, 1.0);
uniform vec4 moss : source_color = vec4(0.66, 0.6, 0.42, 1.0);
global uniform vec4 soil_zone;
// interaction mask (SandInteraction): R height (0.5 = none), G compaction,
// B stamp time; rect = origin x, z, size, enabled; now = current stamp time
global uniform sampler2D sand_mask : filter_linear, repeat_disable;
global uniform vec4 sand_mask_rect;
global uniform float sand_mask_now;
uniform float track_depth = 0.06;         // metres at full dent
uniform float track_fade_start = 25.0;    // seconds
uniform float track_fade_end = 55.0;
// kept for older materials (ignored unless > 0)
uniform float mottle = 0.0;
uniform vec4 tone_dark : source_color = vec4(0.95, 0.93, 0.92, 1.0);
uniform vec4 tone_light : source_color = vec4(1.04, 1.03, 1.02, 1.0);
uniform vec4 pebble_light : source_color = vec4(0.85, 0.75, 0.7, 1.0);
uniform vec4 pebble_dark : source_color = vec4(0.66, 0.52, 0.48, 1.0);
uniform float pebble_density = 0.0;
uniform bool pixel_mode = true;
// debug: 1 shows (N.L, N.H, grain visibility) as colour
uniform float debug_spec = 0.0;

varying vec3 world_p;
varying vec3 world_n;
varying vec3 v_macro;      // dune and track normal in world space
varying vec3 v_transfer;
varying vec3 v_micro;      // grain normal, world space
varying float v_grain;     // filtered coverage of a reflecting facet
varying vec3 v_flake_normal;
varying float v_flake;
varying float v_unresolved;
varying float v_wet;

// height (m) and compaction of the interaction mask at a world point
vec2 track_at(vec2 xz) {
	vec2 uv = (xz - sand_mask_rect.xy) / sand_mask_rect.z;
	if (sand_mask_rect.w < 0.5 || uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) {
		return vec2(0.0);
	}
	vec3 m = texture(sand_mask, uv).rgb;
	float age = mod(sand_mask_now - floor(m.b * 255.0 + 0.5) + 256.0, 256.0) * 0.5;
	float fade = 1.0 - smoothstep(track_fade_start, track_fade_end, age);
	return vec2((m.r - 128.0 / 255.0) * 2.0 * track_depth, m.g) * fade;
}

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// A few clusters of mineral facets catch enough light to resolve from a
// moving car. The tiny optical bloom is measured in screen pixels. Its
// centre and the direction at which the cluster reflects are world-fixed.
float flake_image(vec2 offset, vec2 dx, vec2 dy, float radius) {
	float det = dx.x * dy.y - dy.x * dx.y;
	vec2 pixel = vec2(dy.y * offset.x - dy.x * offset.y,
		dx.x * offset.y - dx.y * offset.x) * sign(det) / max(abs(det), 1e-7);
	float d2 = dot(pixel, pixel) / (radius * radius);
	return exp2(-1.65 * d2) + 0.18 * exp2(-0.4 * d2);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

// slope of a gently warped, slightly asymmetric ripple field along d
vec2 ripple_grad(vec2 p, vec2 d, float freq) {
	float warp = vnoise(p * 0.23) * 2.4 + sin(dot(p, vec2(-d.y, d.x)) * 0.38) * 1.3;
	float phase = dot(p, d) * freq + warp;
	float s = sin(phase);
	return d * cos(phase) * (1.0 + 0.4 * s);
}

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_transfer = vec3(0.0);
	if (terrain_span > 0.0) {
		vec2 count = vec2(textureSize(terrain_transfer, 0));
		vec2 uv = world_p.xz / terrain_span + 0.5;
		v_transfer = textureLod(terrain_transfer, (uv * (count - 1.0) + 0.5) / count, 0.0).rgb;
	}
}

void fragment() {
	vec3 n = normalize(world_n);
	vec2 wind = normalize(wind_dir);
	// damp ground near the oasis: darker, no ripples, no glitter
	float wet = 0.0;
	if (soil_zone.w > 0.0) {
		float d = distance(world_p.xz, soil_zone.xy) + (vnoise(world_p.xz * 0.9) - 0.5) * 2.0;
		wet = 1.0 - smoothstep(soil_zone.z, soil_zone.w, d);
	}
	v_wet = wet;
	// meso ripples: wind-aligned on flats, following the slope on flanks,
	// faded on steep slip faces, gone on damp ground
	float flat_ = pow(clamp(n.y, 0.0, 1.0), steepness_sharpness);
	// Keep phase continuous across a crest. Slope controls the amplitude.
	vec2 g = ripple_grad(world_p.xz, wind, ripple_freq);
	// filter: ripples fade out before they alias into zebra noise
	float fp = length(fwidth(world_p));
	float wl = 6.2831853 / ripple_freq;
	float ripple_vis = 1.0 - smoothstep(wl * 0.07, wl * 0.32, fp);
	g *= ripple_strength * ripple_vis * (1.0 - wet) * flat_
		* mix(0.18, 1.0, vnoise(world_p.xz * 0.12));
	vec3 mn = n;
	// footprints / grooves / craters: normal from the mask's height gradient
	float e = sand_mask_rect.z / 256.0;
	vec2 tr = track_at(world_p.xz);
	float comp = 0.0;
	if (tr != vec2(0.0) || track_at(world_p.xz + vec2(e, 0.0)).x != 0.0) {
		float hx = track_at(world_p.xz + vec2(e, 0.0)).x - track_at(world_p.xz - vec2(e, 0.0)).x;
		float hz = track_at(world_p.xz + vec2(0.0, e)).x - track_at(world_p.xz - vec2(0.0, e)).x;
		mn = normalize(mn + vec3(-hx, 0.0, -hz) / (2.0 * e) * 2.6);
		comp = tr.y;
	}
	v_macro = mn;
	mn = normalize(mn + vec3(-g.x, 0.0, -g.y));
	// One jittered facet per cell. Its location and tilt stay on the ground
	// while the half-vector changes with the camera and the light.
	vec3 t = normalize(cross(vec3(0.0, 0.0, 1.0), mn) + vec3(1e-4));
	vec3 b = normalize(cross(mn, t));
	vec2 grid = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * world_p.xz * grains_per_metre;
	vec2 cell = floor(grid);
	vec3 seed = hash33(vec3(cell, 17.0));
	vec2 tilt = hash33(vec3(cell, 53.0)).xy * 2.0 - 1.0;
	v_micro = normalize(mn + (t * tilt.x + b * tilt.y) * grain_spread);
	float footprint = max(length(dFdx(grid)), length(dFdy(grid)));
	float radius = mix(0.12, 0.21, seed.z);
	float edge = max(0.015, 0.45 * footprint);
	float dist = length(fract(grid) - mix(vec2(0.24), vec2(0.76), seed.xy));
	float coverage = 1.0 - smoothstep(radius - edge, radius + edge, dist);
	v_unresolved = smoothstep(0.40, 1.05, footprint);
	v_grain = coverage * (1.0 - v_unresolved) * (1.0 - wet) * (1.0 - comp);
	vec2 flakes = mat2(vec2(0.6, -0.8), vec2(0.8, 0.6)) * world_p.xz * 2.2;
	vec2 id = floor(flakes);
	vec3 mica = hash33(vec3(id, 71.0));
	vec3 facet = hash33(vec3(id, 93.0));
	vec2 q = fract(flakes) - mix(vec2(0.20), vec2(0.80), mica.xy);
	vec2 dx = dFdx(flakes);
	vec2 dy = dFdy(flakes);
	float fp_mica = max(length(dx), length(dy));
	float core = clamp(0.022 / max(fp_mica, 0.001), 1.05, 2.0) * mix(0.9, 1.3, mica.z);
	float primary = flake_image(q, dx, dy, core);
	float satellite = flake_image(q - 0.10 * (facet.xy - 0.5), dx, dy, core * 0.68);
	v_flake = (primary + 0.55 * satellite) * (1.0 - smoothstep(0.32, 0.87, fp_mica))
		* (1.0 - wet) * (1.0 - comp) * smoothstep(0.18, 0.5, facet.z);
	vec2 tilt2 = (facet.xy * 2.0 - 1.0) * 1.05;
	v_flake_normal = normalize(n + t * tilt2.x + b * tilt2.y);
	// albedo: smooth warm sand, faint pixel micro-detail, broad soft drifts
	vec3 base = sand_color.rgb;
	if (pixel_mode) {
		vec3 tex = texture(sand_tex, pixel_uv(world_p, vec3(0.0, 1.0, 0.0), 128.0)).rgb / vec3(0.839, 0.745, 0.58);
		base *= mix(vec3(1.0), tex, detail);
	}
	base *= mix(0.98, 1.02, vnoise(world_p.xz * 0.035));
	if (wet > 0.0) {
		float m = vnoise(world_p.xz * 0.55 + 41.0);
		vec3 ground = mix(soil.rgb, moss.rgb, smoothstep(0.55, 0.7, m));
		base = mix(base, ground, smoothstep(0.0, 0.7, wet));
	}
	if (pebble_density > 0.0) {
		vec2 tc = floor(world_p.xz * PIXELS_PER_METRE);
		vec2 pc = floor(tc / 6.0);
		vec3 hp = hash33(vec3(pc, 7.0));
		if (hp.x < pebble_density) {
			vec2 lp = tc - pc * 6.0 - floor(1.0 + hp.yz * 3.0);
			if (abs(lp.x) + abs(lp.y) <= 0.0 || (lp.x >= 0.0 && lp.x <= 1.0 && lp.y == 0.0)) {
				base = lp.y < 0.0 ? pebble_light.rgb : pebble_dark.rgb;
			}
		}
	}
	// compacted sand in prints is a touch darker and smoother
	base *= 1.0 - 0.2 * comp;
	if (debug_spec > 1.5) {
		base = vec3(tr.y, 0.5 + tr.x * 12.0, sand_mask_rect.w);
	}
	ALBEDO = base;
	NORMAL = normalize((VIEW_MATRIX * vec4(mn, 0.0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	vec3 l = normalize((INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n = normalize(v_macro);
	vec3 h = (l + v) * inversesqrt(max(dot(l + v, l + v), 1e-6));
	vec3 nc = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	nc.y *= y_squash;
	float ndl = max(dot(normalize(nc), l), 0.0);
	vec3 shade = mix(shadow_color.rgb / max(sand_color.rgb, vec3(0.01)), vec3(1.0), smoothstep(0.0, 0.62, ndl));
	vec3 bounce = LIGHT_IS_DIRECTIONAL ? sand_color.rgb * max(dot(v_transfer, l), 0.0) : vec3(0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (shade * ndl * lambert_gain * ATTENUATION + bounce) * sun_scale / PI;
	// GGX distribution, height-correlated Smith visibility and dielectric Fresnel.
	// Use the continuous dune normal so the solar path spans successive faces.
	float nl = max(dot(n, l), 0.0);
	float nv = max(dot(n, v), 0.003);
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float vh = clamp(dot(v, h), 0.0, 1.0);
	float a2 = pow(sheen_roughness, 4.0);
	float denom = 1.0 + (a2 - 1.0) * nh * nh;
	float distribution = a2 / (denom * denom);
	float visibility = 0.5 / max(0.01, nl * sqrt(a2 + (1.0 - a2) * nv * nv)
		+ nv * sqrt(a2 + (1.0 - a2) * nl * nl));
	float fresnel = 0.045 + 0.955 * pow(1.0 - vh, 5.0);
	float ocean = distribution * visibility * fresnel * ocean_strength
		* nl * (1.0 + 0.06 * v_unresolved) * (1.0 - 0.65 * v_wet);
	// A finite solar highlight keeps the warm dune colour at grazing angles.
	ocean /= 1.0 + 1.25 * ocean;
	float grain = pow(max(dot(normalize(v_micro), h), 0.0), glitter_power) * v_grain;
	float mica = pow(max(dot(normalize(v_flake_normal), h), 0.0), 88.0) * v_flake;
	float glint = glitter_strength * (0.72 * grain + 2.2 * mica) * nl / (0.24 + nl);
	SPECULAR_LIGHT += LIGHT_COLOR * (ocean_color.rgb * ocean + glitter_color.rgb * glint)
		* ATTENUATION * sun_scale / PI;
	DIFFUSE_LIGHT += vec3(debug_spec) * vec3(nl, clamp(dot(n, h), 0.0, 1.0), v_grain);
}
