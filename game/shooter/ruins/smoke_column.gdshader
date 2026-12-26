shader_type spatial;
// A column of smoke over the town: soft puffs (one MultiMesh, their places
// come from here) that rise, swell and lean with the wind, dark at the fire,
// thinner and lighter the older they are.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
#if CURRENT_RENDERER != RENDERER_MOBILE
uniform sampler2D depth : hint_depth_texture, filter_nearest;
#endif
uniform vec3 colour : source_color = vec3(0.13, 0.115, 0.105);
uniform vec3 lit : source_color = vec3(0.62, 0.54, 0.45);
uniform vec2 wind = vec2(0.8, 0.6);
uniform vec3 sun = vec3(-0.739, 0.309, -0.598);
uniform float count = 56.0;
uniform float tall = 90.0;
uniform float wide = 1.4;
uniform float lean = 0.6;
uniform float thick = 1.0;
uniform float id = 0.0;
uniform float rate = 0.020;
varying float age;
varying float own;
varying vec2 way;

void vertex() {
	float k = float(INSTANCE_ID);
	own = fract(sin(k * 12.9898 + id * 3.7) * 43758.5453);
	float own2 = fract(own * 71.3), own3 = fract(own * 137.7);
	age = fract(k / count + TIME * rate + id);
	float r = wide + tall * 0.135 * pow(age, 0.85) * (0.75 + 0.5 * own2);
	float bend = lean * tall * pow(age, 1.35);
	vec3 c = NODE_POSITION_WORLD + vec3(wind.x * bend, tall * pow(age, 0.85), wind.y * bend);
	c += (vec3(own, own2, own3) - 0.5) * r * 0.95;
	float a = own3 * 6.2831 + TIME * 0.12 * (own - 0.5);
	way = vec2(cos(a), sin(a));
	vec2 q = (UV - 0.5) * 2.0 * r * 1.5;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(c + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 t = vec2(way.x * p.x - way.y * p.y, way.y * p.x + way.x * p.y);
	float n = textureLod(noise, t * 0.055 + own * 3.1, 1.0).r * 0.62 + textureLod(noise, t * 0.17 + own * 7.3 - vec2(0.0, TIME * 0.004), 1.0).r * 0.38;
	float r = length(p);
	float a = smoothstep(1.0, 0.10, r + (n - 0.5) * 0.95) * smoothstep(1.0, 0.8, r);
	a *= mix(0.80, 0.16, pow(age, 0.55)) * smoothstep(0.0, 0.03, age) * smoothstep(1.0, 0.70, age);
	vec3 b = vec3(p.x, -p.y, sqrt(max(0.0, 1.0 - r * r)));
	float l = dot(normalize(b), normalize((VIEW_MATRIX * vec4(sun, 0.0)).xyz)) * 0.5 + 0.5;
	l = clamp(l * 0.75 + (n - 0.5) * 1.1 + 0.08, 0.0, 1.0);
	// soft where it meets the ground and the walls, and nothing right before the eye
#if CURRENT_RENDERER != RENDERER_MOBILE
	float z = texture(depth, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	a *= smoothstep(0.0, 2.0, -v.z / v.w + VERTEX.z);
#endif
	a *= smoothstep(2.0, 14.0, -VERTEX.z);
	ALBEDO = mix(colour * 0.35, lit, l * mix(0.28, 0.80, pow(age, 0.6)));
	ALPHA = clamp(a * thick, 0.0, 1.0);
}
